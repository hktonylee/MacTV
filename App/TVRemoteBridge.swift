import AppKit
import CoreAudio

@MainActor final class TVRemoteBridge: ObservableObject {
    @Published var enabled = UserDefaults.standard.bool(forKey: "tvRemoteControlsMac") {
        didSet {
            UserDefaults.standard.set(enabled, forKey: "tvRemoteControlsMac")
            configure(connection: connection, paused: paused)
        }
    }
    @Published var mode = TVRemoteMode(rawValue: UserDefaults.standard.string(forKey: "tvRemoteMode") ?? "") ?? .media {
        didSet {
            stopInput()
            UserDefaults.standard.set(mode.rawValue, forKey: "tvRemoteMode")
        }
    }
    @Published var pointerSpeedLevel = TVPointerSpeed(level: UserDefaults.standard.object(forKey: "tvRemotePointerSpeed") == nil ? 3 : UserDefaults.standard.integer(forKey: "tvRemotePointerSpeed")).level {
        didSet {
            pointerMotion.stop()
            UserDefaults.standard.set(pointerSpeedLevel, forKey: "tvRemotePointerSpeed")
        }
    }
    private var pointerSpeed: TVPointerSpeed { TVPointerSpeed(level: pointerSpeedLevel) }
    @Published var status = L("TV remote control is off")
    @Published var lastReceived = ""
    enum Recording: Equatable {
        case idle, listening, captured(TVRemoteAction)
    }
    @Published private(set) var recording = Recording.idle
    @Published private(set) var bindings: TVRemoteBindings = {
        guard let data = UserDefaults.standard.data(forKey: "tvRemoteBindings") else { return TVRemoteBindings() }
        return (try? PropertyListDecoder().decode(TVRemoteBindings.self, from: data)) ?? TVRemoteBindings()
    }()
    var canRecord: Bool { task != nil }
    private var editingBindings = false
    private var pointerMotion = TVPointerMotion()
    private var bindingPress = TVRemoteBindingPress()
    private var task: Task<Void, Never>?
    private var connection: UInt64 = 0
    private var activeConnection: UInt64 = 0
    private var paused = false
    private var generation = UUID()
    private let onProfileSwitch: (String) -> Void

    init(onProfileSwitch: @escaping (String) -> Void = { _ in }) {
        self.onProfileSwitch = onProfileSwitch
    }

    func setBinding(_ binding: TVRemoteBinding, for button: TVRemoteAction, in mode: TVRemoteMode) {
        var updated = bindings
        updated[mode, button] = binding
        guard let data = try? PropertyListEncoder().encode(updated) else { return }
        UserDefaults.standard.set(data, forKey: "tvRemoteBindings")
        bindings = updated
    }

    func setEditingBindings(_ editing: Bool) {
        editingBindings = editing
        stopInput()
        cancelRecording()
    }

    func recordButton() {
        guard editingBindings, canRecord else { return }
        recording = .listening
    }

    func cancelRecording() {
        if recording != .idle { recording = .idle }
    }

    private func stopInput() {
        pointerMotion.stop()
        bindingPress.cancel()
    }

    func configure(connection: UInt64, paused: Bool) {
        self.connection = connection; self.paused = paused
        let desired = enabled && !paused ? connection : 0
        guard desired != activeConnection || (desired != 0 && task == nil) else {
            if desired == 0 {
                let value = enabled ? L("Waiting for the HDMI connection to be ready") : L("TV remote control is off")
                if status != value { status = value }
            }
            return
        }
        stopInput(); cancelRecording()
        task?.cancel(); task = nil; activeConnection = desired
        generation = UUID()
        guard desired != 0 else {
            status = enabled ? L("Waiting for the HDMI connection to be ready") : L("TV remote control is off")
            return
        }
        let token = generation
        status = L("Waiting for a TV remote button…")
        task = Task.detached(priority: .utility) { [weak self] in
            do {
                let io = try NativeCEC(connectionID: desired)
                var decoder = TVRemoteDecoder()
                while !Task.isCancelled {
                    let sample = try TVRemoteSnapshot.read(io)
                    let input = sample.flatMap {
                        decoder.consumeInput(frame: $0.frame, localAddress: $0.address,
                                             time: ProcessInfo.processInfo.systemUptime)
                    }
                    await self?.poll(input, valid: sample != nil, token: token)
                    try await Task.sleep(nanoseconds: 20_000_000)
                }
            } catch is CancellationError {
            } catch {
                await self?.failed(error.localizedDescription, token: token)
            }
        }
    }
    private func failed(_ message: String, token: UUID) {
        guard token == generation else { return }
        stopInput(); cancelRecording()
        status = message; task = nil
    }
    private func poll(_ input: TVRemoteInput?, valid: Bool, token: UUID) {
        guard enabled, token == generation else { return }
        let time = ProcessInfo.processInfo.systemUptime
        // Empty or torn snapshots can occur between a press and its release.
        if let button = bindingPress.expire(time: time) {
            status = L("No release received for %@. Try a Press binding.", button.buttonTitle)
        }
        guard valid else { pointerMotion.stop(); return }
        if let input {
            switch input {
            case .release:
                pointerMotion.stop()
                if let action = bindingPress.release(time: time) { perform(action, time: time, continuous: false) }
            case .press(let button):
                receive(button, time: time)
            }
        }
        if let movement = pointerMotion.step(time: time) {
            performPointer(movement.direction, distance: movement.distance * pointerSpeed.multiplier)
        }
    }

    private func receive(_ button: TVRemoteAction, time: TimeInterval) {
        lastReceived = L("TV remote button received: %@", button.buttonTitle)
        if editingBindings {
            if recording == .listening { recording = .captured(button) }
            return
        }
        pointerMotion.stop()
        if let action = bindingPress.press(button, binding: bindings[mode, button], time: time) {
            perform(action, time: time, continuous: true)
        }
    }

    private func perform(_ action: TVRemoteBindingAction, time: TimeInterval, continuous: Bool) {
        if let direction = action.pointerDirection {
            if continuous { pointerMotion.press(direction, time: time) }
            performPointer(direction, distance: pointerSpeed.tapDistance)
            return
        }
        switch action {
        case .none: break
        case .switchProfile:
            mode = mode.other
            status = L("Remote profile: %@", mode.title)
            onProfileSwitch(status)
        case .click, .rightClick: performPointer(.togglePlayPause, rightClick: action == .rightClick)
        case .back: postKeyboard(key: 53)
        case .left: postKeyboard(key: 123)
        case .right: postKeyboard(key: 124)
        case .previousApp: postKeyboard(key: 48, flags: [.maskCommand, .maskShift])
        case .nextApp: postKeyboard(key: 48, flags: .maskCommand)
        case .volumeUp, .volumeDown, .mute:
            status = Self.adjustVolume(action) ? L("Mac output volume adjusted") : L("This output does not support Mac software volume. Use the TV’s own volume control.")
        case .play, .pause, .togglePlayPause, .stop, .next, .previous:
            let commands: [TVRemoteBindingAction: UInt32] = [.play: 0, .pause: 1, .togglePlayPause: 2, .stop: 3, .next: 4, .previous: 5]
            guard let command = commands[action], let send = Self.sendCommand else {
                status = L("Playback control is unavailable on this version of macOS"); return
            }
            status = send(command, nil) ? L("Playback command requested; response depends on the player") : L("The player did not accept the control request")
        case .moveUp, .moveDown, .moveLeft, .moveRight: break
        }
    }
    private func performPointer(_ action: TVRemoteAction, distance: Double = 24, rightClick: Bool = false) {
        guard AXIsProcessTrusted() else {
            stopInput()
            status = L("Mouse control requires Accessibility permission. Allow it in the Keyboard section of settings.")
            return
        }
        guard let position = CGEvent(source: nil)?.location else { return }
        if let offset = action.pointerOffset {
            // Use Quartz coordinates throughout, including displays above or left of the main display.
            var count: UInt32 = 0
            var displays = [CGDirectDisplayID](repeating: 0, count: 32)
            guard CGGetActiveDisplayList(32, &displays, &count) == .success, count > 0 else { return }
            let target = CGPoint(x: position.x + offset.x / 24 * distance, y: position.y + offset.y / 24 * distance)
            let candidates = displays.prefix(Int(count)).map { display -> CGPoint in
                let bounds = CGDisplayBounds(display)
                return CGPoint(x: min(max(target.x, bounds.minX), bounds.maxX - 1),
                               y: min(max(target.y, bounds.minY), bounds.maxY - 1))
            }
            let point = candidates.min {
                hypot($0.x - target.x, $0.y - target.y) < hypot($1.x - target.x, $1.y - target.y)
            } ?? position
            guard let event = CGEvent(mouseEventSource: nil, mouseType: .mouseMoved,
                                      mouseCursorPosition: point, mouseButton: .left) else { return }
            event.post(tap: .cghidEventTap)
            status = L("Mouse movement requested")
        } else {
            guard let down = CGEvent(mouseEventSource: nil, mouseType: rightClick ? .rightMouseDown : .leftMouseDown,
                                     mouseCursorPosition: position, mouseButton: rightClick ? .right : .left),
                  let up = CGEvent(mouseEventSource: nil, mouseType: rightClick ? .rightMouseUp : .leftMouseUp,
                                   mouseCursorPosition: position, mouseButton: rightClick ? .right : .left) else { return }
            down.setIntegerValueField(.mouseEventClickState, value: 1)
            up.setIntegerValueField(.mouseEventClickState, value: 1)
            down.post(tap: .cghidEventTap)
            up.post(tap: .cghidEventTap)
            status = rightClick ? L("Context menu requested") : L("Mouse click requested")
        }
    }

    private func postKeyboard(key: CGKeyCode, flags: CGEventFlags = []) {
        guard AXIsProcessTrusted() else {
            status = L("Allow Accessibility to use remote keyboard controls.")
            return
        }
        guard let down = CGEvent(keyboardEventSource: nil, virtualKey: key, keyDown: true),
              let up = CGEvent(keyboardEventSource: nil, virtualKey: key, keyDown: false) else { return }
        // Post balanced modifier events so the application switcher cannot remain open.
        let commandDown = flags.contains(.maskCommand) ? CGEvent(keyboardEventSource: nil, virtualKey: 55, keyDown: true) : nil
        let commandUp = flags.contains(.maskCommand) ? CGEvent(keyboardEventSource: nil, virtualKey: 55, keyDown: false) : nil
        let shiftDown = flags.contains(.maskShift) ? CGEvent(keyboardEventSource: nil, virtualKey: 56, keyDown: true) : nil
        let shiftUp = flags.contains(.maskShift) ? CGEvent(keyboardEventSource: nil, virtualKey: 56, keyDown: false) : nil
        commandDown?.flags = .maskCommand; commandUp?.flags = []
        shiftDown?.flags = flags; shiftUp?.flags = flags.subtracting(.maskShift)
        commandDown?.post(tap: .cghidEventTap); shiftDown?.post(tap: .cghidEventTap)
        down.flags = flags; up.flags = flags
        down.post(tap: .cghidEventTap); up.post(tap: .cghidEventTap)
        shiftUp?.post(tap: .cghidEventTap); commandUp?.post(tap: .cghidEventTap)
        status = L("Keyboard shortcut sent")
    }

    // Use discrete play/pause commands, not a toggle for every incoming key.
    // No synthetic volume key events: those would loop through SystemVolumeBridge back to the TV.
    private typealias SendCommand = @convention(c) (UInt32, CFDictionary?) -> Bool
    private static let mediaRemote = dlopen("/System/Library/PrivateFrameworks/MediaRemote.framework/MediaRemote", RTLD_LAZY)
    private static let sendCommand: SendCommand? = {
        guard let library = mediaRemote, let function = dlsym(library, "MRMediaRemoteSendCommand") else { return nil }
        return unsafeBitCast(function, to: SendCommand.self)
    }()

    private static func adjustVolume(_ action: TVRemoteBindingAction) -> Bool {
        var property = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        var device = AudioDeviceID(0), size = UInt32(MemoryLayout<AudioDeviceID>.size)
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &property, 0, nil, &size, &device) == noErr else { return false }
        property = AudioObjectPropertyAddress(mSelector: action == .mute ? kAudioDevicePropertyMute : kAudioDevicePropertyVolumeScalar,
            mScope: kAudioDevicePropertyScopeOutput, mElement: kAudioObjectPropertyElementMain)
        var writable = DarwinBoolean(false)
        guard AudioObjectIsPropertySettable(device, &property, &writable) == noErr, writable.boolValue else { return false }
        if action == .mute {
            var value: UInt32 = 0; size = 4
            guard AudioObjectGetPropertyData(device, &property, 0, nil, &size, &value) == noErr else { return false }
            value = value == 0 ? 1 : 0
            return AudioObjectSetPropertyData(device, &property, 0, nil, 4, &value) == noErr
        }
        var value: Float32 = 0; size = 4
        guard AudioObjectGetPropertyData(device, &property, 0, nil, &size, &value) == noErr else { return false }
        value = min(1, max(0, value + (action == .volumeUp ? 1 : -1) / 16))
        return AudioObjectSetPropertyData(device, &property, 0, nil, 4, &value) == noErr
    }
}


extension TVRemoteAction {
    var buttonTitle: String {
        switch self {
        case .up: return L("Up")
        case .down: return L("Down")
        case .left: return L("Left")
        case .right: return L("Right")
        case .togglePlayPause: return L("Select")
        case .back: return L("Back")
        case .play: return L("Play")
        case .pause: return L("Pause")
        case .stop: return L("Stop")
        case .next: return L("Next track")
        case .previous: return L("Previous track")
        case .volumeUp: return L("Volume Up")
        case .volumeDown: return L("Volume Down")
        case .mute: return L("Mute")
        case .previousApp, .nextApp: return rawValue
        }
    }
}

extension TVRemoteMode {
    var title: String { self == .media ? L("Media Controls") : L("Mouse Controls") }
}
