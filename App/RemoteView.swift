import AppKit
import SwiftUI

struct RemoteKey: View {
    let title: String
    let symbol: String
    var size: CGFloat = 44
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 18, weight: .medium))
                .frame(width: size, height: size).contentShape(Circle())
        }
        .buttonStyle(.borderless).clipShape(Circle())
        .accessibilityLabel(title).help(title)
    }
}

struct RemoteView: View {
    @ObservedObject var model: RemoteController
    @ObservedObject var volumeKeys: SystemVolumeBridge
    var openSettings: () -> Void
    @AppStorage("largeText") var largeText = false
    @Environment(\.accessibilityReduceTransparency) var reduceTransparency
    @Environment(\.colorSchemeContrast) var contrast
    private var secondary: Color { contrast == .increased ? .primary : .secondary }
    private func key(_ id: String, size: CGFloat = 44) -> some View {
        let command = RemoteCommand.find(id)!
        return RemoteKey(title: command.title, symbol: command.symbol, size: size) { model.perform(id) }
            .disabled(!model.ready)
    }
    var body: some View {
        VStack(spacing: 0) {
            header
            if model.devices.isEmpty { empty.padding(.vertical, 26) }
            else {
                VStack(spacing: 18) {
                    directionPad.padding(.top, 6)
                    HStack(spacing: 12) {
                        labeledKey("back", title: L("Back"))
                        labeledKey(RemoteCommand.adjustmentMenu.id, title: L("Menu"))
                        Button { InputMenuActions.show(model: model) } label: {
                            VStack(spacing: 7) {
                                Image(systemName: "rectangle.on.rectangle").font(.system(size: 19))
                                Text(L("Inputs")).font(.system(size: largeText ? 16 : 12))
                            }.frame(width: 74, height: 62)
                        }.buttonStyle(.borderless).disabled(!model.ready).accessibilityLabel(L("Switch Input"))
                    }
                    volume
                }
            }
            feedback.padding(.top, 16).padding(.bottom, 12)
            Divider()
            HStack {
                Button(action: openSettings) {
                    Label(volumeKeys.needsPermission ? L("Enable Volume Keys") : L("Settings"), systemImage: volumeKeys.needsPermission ? "keyboard" : "gearshape")
                        .frame(minHeight: 30)
                }.buttonStyle(.borderless)
                Spacer()
                if model.busy { ProgressView().controlSize(.mini).accessibilityLabel(L("Communicating")) }
                Menu {
                    Button(L("TV Home")) { model.perform("home") }.disabled(!model.ready)
                    Button(L("Scan for TV Again")) { model.refresh() }.disabled(model.busy)
                    Button(L("Read TV Volume")) { model.perform("audioStatus") }.disabled(!model.ready)
                    Button(L("Settings…"), action: openSettings).keyboardShortcut(",")
                    Divider()
                    Button(L("Quit MacTV")) { NSApp.terminate(nil) }.keyboardShortcut("q")
                } label: {
                    Image(systemName: "ellipsis").frame(width: 30, height: 30)
                }.menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize().accessibilityLabel(L("More Actions"))
            }.font(.system(size: largeText ? 16 : 12)).foregroundStyle(secondary)
        }
        .padding(.horizontal, 22).padding(.top, 20).padding(.bottom, 10)
        .frame(width: largeText ? 372 : 320)
        .background(reduceTransparency ? Color(nsColor: .windowBackgroundColor) : .clear)
        .tint(.primary)
    }
    private var header: some View {
        HStack(spacing: 10) {
            Image(systemName: "tv").font(.system(size: 22, weight: .regular)).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                if model.devices.count > 1 {
                    Menu {
                        ForEach(model.devices) { device in
                            Button(device.name) { model.target = device.address }
                        }
                    } label: { Text(model.selectedName).font(.system(size: largeText ? 21 : 16, weight: .semibold)) }
                    .menuStyle(.borderlessButton).disabled(model.busy)
                } else {
                    Text(model.devices.isEmpty ? L("MacTV") : model.selectedName)
                        .font(.system(size: largeText ? 21 : 16, weight: .semibold)).lineLimit(1)
                }
                Text(model.scanning ? L("Looking for a TV…") : model.devices.isEmpty ? L("Make your TV a better Mac display") : L("HDMI · Connected"))
                    .font(.system(size: largeText ? 16 : 12)).foregroundStyle(secondary)
            }
            Spacer(minLength: 0)
            Menu {
                Button(L("Wake TV")) { model.perform("wake") }
                Button(L("Put TV in Standby")) { model.perform("standby") }
                Divider()
                Button(L("Read Power Status")) { model.perform("powerStatus") }
            } label: {
                Image(systemName: "power").font(.system(size: 19)).frame(width: 36, height: 36)
                    .background(.primary.opacity(0.06), in: Circle())
            }.menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
                .disabled(!model.ready).accessibilityLabel(L("TV Power"))
        }.padding(.bottom, 20)
    }
    private var directionPad: some View {
        ZStack {
            Circle().fill(.primary.opacity(0.055))
            Circle().strokeBorder(.primary.opacity(contrast == .increased ? 0.5 : 0.08), lineWidth: 1)
            VStack(spacing: 4) {
                key("up")
                HStack(spacing: 4) {
                    key("left")
                    Button { model.perform("select") } label: {
                        Text("OK").font(.system(size: 17, weight: .semibold)).frame(width: 62, height: 62)
                            .background(.primary.opacity(0.055), in: Circle())
                    }.buttonStyle(.borderless).disabled(!model.ready)
                        .accessibilityLabel(L("Select")).help(L("Select · Return"))
                    key("right")
                }
                key("down")
            }
        }.frame(width: 192, height: 192)
    }
    private func labeledKey(_ id: String, title: String) -> some View {
        let command = RemoteCommand.find(id)!
        return Button { model.perform(id) } label: {
            VStack(spacing: 7) {
                Image(systemName: command.symbol).font(.system(size: 19))
                Text(title).font(.system(size: largeText ? 16 : 12))
            }.frame(width: 74, height: 62).contentShape(RoundedRectangle(cornerRadius: 12))
        }.buttonStyle(.borderless).disabled(!model.ready).help(command.title)
    }
    private var volume: some View {
        HStack(spacing: 6) {
            key("mute")
            HStack(spacing: 0) {
                key("volumeDown", size: 50)
                VStack(spacing: 3) {
                    Image(systemName: "speaker.wave.2").font(.system(size: 16))
                    Text(model.volume.map { "\($0)%" } ?? L("Volume"))
                        .font(.system(size: largeText ? 16 : 12)).monospacedDigit()
                }.frame(maxWidth: .infinity).accessibilityElement(children: .combine)
                key("volumeUp", size: 50)
            }.padding(.horizontal, 4).frame(height: 60)
                .background(.primary.opacity(0.055), in: Capsule())
        }
    }
    private var empty: some View {
        VStack(spacing: 14) {
            Image(systemName: model.scanning ? "antenna.radiowaves.left.and.right" : "tv.and.mediabox")
                .font(.system(size: 40, weight: .regular)).foregroundStyle(secondary)
            Text(model.scanning ? L("Checking HDMI-CEC") : L("Connect Your TV")).font(.headline)
            Text(L("Connect using a CEC-capable HDMI port,\nand enable HDMI-CEC on your TV."))
                .font(.system(size: largeText ? 18 : 13)).foregroundStyle(secondary).multilineTextAlignment(.center)
            Button(L("Scan Again")) { model.refresh() }.disabled(model.busy)
        }
    }
    private var feedback: some View {
        HStack(alignment: .top, spacing: 6) {
            if model.error { Image(systemName: "exclamationmark.circle").accessibilityHidden(true) }
            Text(model.status).fixedSize(horizontal: false, vertical: true)
        }.font(.system(size: largeText ? 16 : 12)).foregroundStyle(secondary)
            .frame(maxWidth: .infinity, minHeight: 28, alignment: .center)
            .accessibilityElement(children: .combine)
    }
}

struct SettingsView: View {
    @ObservedObject var tvRemote: TVRemoteBridge
    @ObservedObject var model: RemoteController
    @ObservedObject var volumeKeys: SystemVolumeBridge
    @State private var showRemoteBindings = false
    @AppStorage("largeText") var largeText = false
    init(model: RemoteController, volumeKeys: SystemVolumeBridge, tvRemote: TVRemoteBridge) {
        self.model = model; self.volumeKeys = volumeKeys; self.tvRemote = tvRemote
    }
    private func audioOutputPicker(_ title: String, selection: Binding<String>) -> some View {
        Picker(title, selection: selection) {
            Text(L("Keep Current Output")).tag("")
            ForEach(model.audioOutputs) { Text($0.name).tag($0.id) }
            let selected = selection.wrappedValue
            if !selected.isEmpty && !model.audioOutputs.contains(where: { $0.id == selected }) {
                Text(L("Unavailable Output")).tag(selected)
            }
        }
    }
    var body: some View {
        Form {
            Section(L("TV and Audio")) {
                Picker(L("HDMI Connection"), selection: Binding(get: { model.connection }, set: { model.changeConnection($0) })) {
                    if model.connections.isEmpty { Text(L("Not Connected")).tag(UInt64(0)) }
                    ForEach(model.connections) { Text($0.name).tag($0.id) }
                }.disabled(model.busy)
                Picker(L("Volume Control"), selection: $model.audioTarget) {
                    if model.devices.isEmpty { Text(L("No Devices Found")).tag(UInt8(0)) }
                    ForEach(model.devices) { Text($0.name).tag($0.address) }
                }.disabled(model.busy)
                audioOutputPicker(L("Audio Output When TV Shows This Mac"), selection: $model.tvOnOutput)
                audioOutputPicker(L("Audio Output Otherwise"), selection: $model.fallbackOutput)
                if !model.audioOutputStatus.isEmpty {
                    Text(model.audioOutputStatus).font(.callout).foregroundStyle(.secondary)
                }
            }
            Section(L("Keyboard")) {
                Toggle(L("Control TV with Mac volume keys"), isOn: $volumeKeys.enabled)
                Text(L("Applies when audio plays through HDMI."))
                    .font(.callout).foregroundStyle(.secondary)
                if volumeKeys.needsPermission {
                    Button(L("Allow Accessibility…")) { volumeKeys.requestPermission() }
                }
            }
            Section(L("TV Remote")) {
                Toggle(L("Control Mac with the TV remote"), isOn: $tvRemote.enabled)
                if tvRemote.enabled {
                    Picker(L("Active Profile"), selection: $tvRemote.mode) {
                        ForEach(TVRemoteMode.allCases, id: \.self) { Text($0.title).tag($0) }
                    }
                    Button { showRemoteBindings = true } label: {
                        Label(L("Edit Remote Bindings…"), systemImage: "button.programmable")
                    }
                    HStack(spacing: 12) {
                        Text(L("Pointer Speed"))
                        Slider(value: Binding(get: { Double(tvRemote.pointerSpeedLevel) },
                                              set: { tvRemote.pointerSpeedLevel = Int($0) }),
                               in: 1...6, step: 1)
                            .accessibilityLabel(L("Pointer Speed"))
                            .accessibilityValue(L("Level %@", String(tvRemote.pointerSpeedLevel)))
                        Text("\(tvRemote.pointerSpeedLevel) / 6")
                            .monospacedDigit().foregroundStyle(.secondary)
                            .accessibilityHidden(true)
                    }
                    if !AXIsProcessTrusted() {
                        Button(L("Allow Accessibility…")) { volumeKeys.requestPermission() }
                    }
                }
            }
            Section {
                DisclosureGroup(L("Connection Help")) {
                    VStack(alignment: .leading, spacing: 12) {
                        Text(L("Enable HDMI-CEC in your TV settings. Available remote buttons vary by TV."))
                        Text(L("If HDMI volume cannot be adjusted, use the TV volume buttons. Some Macs also interpret the remote’s OK button as Return."))
                        Button(L("Scan for Devices Again")) { model.refresh() }.disabled(model.busy)
                        Divider()
                        Text(model.status).textSelection(.enabled)
                        Text(volumeKeys.status)
                        if tvRemote.enabled {
                            Text(tvRemote.status)
                            if !tvRemote.lastReceived.isEmpty { Text(tvRemote.lastReceived) }
                        }
                        HStack {
                            Button(L("Power Status")) { model.perform("powerStatus") }
                            Button(L("CEC Version")) { model.perform("version") }
                            Button(L("TV Volume")) { model.perform("audioStatus") }
                        }.disabled(!model.ready)
                        ForEach(model.records.prefix(6)) { record in
                            VStack(alignment: .leading, spacing: 3) {
                                Text(record.title).fontWeight(.medium)
                                Text(record.result).textSelection(.enabled)
                            }
                        }
                        Button(L("Copy Diagnostic Report")) { model.copyReport() }
                    }
                    .font(.callout).foregroundStyle(.secondary)
                    .padding(.vertical, 8)
                }
            }
        }.formStyle(.grouped).font(.system(size: largeText ? 17 : 13)).frame(minWidth: 480, minHeight: 460)
        .sheet(isPresented: $showRemoteBindings) {
            RemoteBindingsView(tvRemote: tvRemote, profile: tvRemote.mode)
        }
    }
}

private struct RemoteBindingsView: View {
    @ObservedObject var tvRemote: TVRemoteBridge
    @State var profile: TVRemoteMode
    @State private var button = TVRemoteAction.togglePlayPause
    @Environment(\.dismiss) private var dismiss

    private var listening: Bool { tvRemote.recording == .listening }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text(L("Remote Bindings")).font(.title2.weight(.semibold))
                Spacer()
                Button(L("Done")) { dismiss() }
            }
            Picker(L("Edit Profile"), selection: $profile) {
                ForEach(TVRemoteMode.allCases, id: \.self) { Text($0.title).tag($0) }
            }.pickerStyle(.segmented).disabled(listening)

            HStack {
                if listening {
                    Text(L("Press a button on your TV remote…"))
                    Spacer()
                    Button(L("Cancel Recording")) { tvRemote.cancelRecording() }
                } else {
                    Text(tvRemote.canRecord ? L("Select a button or record it.") : L("Connect via HDMI-CEC to record."))
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button(L("Record Button")) { tvRemote.recordButton() }
                        .buttonStyle(.borderedProminent).disabled(!tvRemote.canRecord)
                }
            }

            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 4), spacing: 8) {
                ForEach(TVRemoteBinding.buttons, id: \.self) { key in
                    Button { button = key } label: {
                        Text(key.buttonTitle)
                            .fontWeight(button == key ? .semibold : .regular)
                            .frame(maxWidth: .infinity, minHeight: 34)
                            .background(button == key ? Color.accentColor.opacity(0.19) : Color.primary.opacity(0.06),
                                        in: RoundedRectangle(cornerRadius: 7))
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(button == key ? .isSelected : [])
                }
            }.disabled(listening)

            Divider()
            VStack(alignment: .leading, spacing: 9) {
                actionPicker(L("Press"), action: \.press)
                actionPicker(L("Hold"), action: \.hold)
                Text(L("Hold actions run on release. Assign Switch Profile in both profiles to switch back and forth."))
                    .font(.callout).foregroundStyle(.secondary)
            }.disabled(listening)
        }
        .padding(24)
        .frame(width: 510)
        .onAppear { tvRemote.setEditingBindings(true) }
        .onDisappear { tvRemote.setEditingBindings(false) }
        .onChange(of: tvRemote.recording) { _, recording in
            if case .captured(let key) = recording { button = key }
        }
    }

    private func actionPicker(_ title: String, action: WritableKeyPath<TVRemoteBinding, TVRemoteBindingAction>) -> some View {
        Picker(title, selection: Binding(get: { tvRemote.bindings[profile, button][keyPath: action] },
                                         set: { value in
                                             var binding = tvRemote.bindings[profile, button]
                                             binding[keyPath: action] = value
                                             tvRemote.setBinding(binding, for: button, in: profile)
                                         })) {
            ForEach(TVRemoteBindingAction.allCases, id: \.self) { Text($0.title).tag($0) }
        }
    }
}

private extension TVRemoteBindingAction {
    var title: String {
        switch self {
        case .none: return L("No Action")
        case .switchProfile: return L("Switch Profile")
        case .left: return L("Send Left Arrow")
        case .right: return L("Send Right Arrow")
        case .previousApp: return L("Switch to Previous App")
        case .nextApp: return L("Switch to Next App")
        case .back: return L("Send Escape")
        case .play: return L("Play")
        case .pause: return L("Pause")
        case .stop: return L("Stop")
        case .togglePlayPause: return L("Play / Pause")
        case .next: return L("Next track")
        case .previous: return L("Previous track")
        case .volumeUp: return L("Volume Up")
        case .volumeDown: return L("Volume Down")
        case .mute: return L("Mute")
        case .moveUp: return L("Move Pointer Up")
        case .moveDown: return L("Move Pointer Down")
        case .moveLeft: return L("Move Pointer Left")
        case .moveRight: return L("Move Pointer Right")
        case .click: return L("Left Click")
        case .rightClick: return L("Right Click")
        }
    }
}

@MainActor private final class InputMenuActions: NSObject {
    let model: RemoteController
    init(model: RemoteController) { self.model = model }
    @objc func perform(_ item: NSMenuItem) {
        if let id = item.representedObject as? String { model.perform(id) }
    }
    static func show(model: RemoteController) {
        let handler = InputMenuActions(model: model)
        let menu = NSMenu()
        func add(_ title: String, command: String, to parent: NSMenu) {
            let item = NSMenuItem(title: title, action: #selector(perform(_:)), keyEquivalent: "")
            item.target = handler; item.representedObject = command; parent.addItem(item)
        }
        add(L("Open TV Input Menu"), command: "input", to: menu)
        add(L("Switch to This Mac"), command: "macInput", to: menu)
        menu.addItem(.separator())
        for port in 1...4 {
            add("HDMI \(port)", command: "route\(port)", to: menu)
            menu.items.last?.toolTip = L("Request an HDMI-CEC input switch; support depends on your TV")
        }
        _ = withExtendedLifetime(handler) { menu.popUp(positioning: nil, at: NSEvent.mouseLocation, in: nil) }
    }
}
