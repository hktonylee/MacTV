import AppKit
import ApplicationServices
import CoreAudio
import SwiftUI

struct SystemAudioOutput: Identifiable, Equatable {
    let id: String
    let name: String
    private let device: AudioDeviceID
    private static let system = AudioObjectID(kAudioObjectSystemObject)

    private static func property(_ selector: AudioObjectPropertySelector,
                                 scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain)
    }

    private static func stringProperty(_ selector: AudioObjectPropertySelector, of device: AudioDeviceID) -> String? {
        var address = property(selector)
        var value: Unmanaged<CFString>?
        var size = UInt32(MemoryLayout.size(ofValue: value))
        guard AudioObjectGetPropertyData(device, &address, 0, nil, &size, &value) == noErr else { return nil }
        return value?.takeRetainedValue() as String?
    }

    static func available() -> [Self] {
        var address = property(kAudioHardwarePropertyDevices)
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(system, &address, 0, nil, &size) == noErr else { return [] }
        let deviceSize = MemoryLayout<AudioDeviceID>.stride
        guard Int(size) >= deviceSize else { return [] }
        var devices = [AudioDeviceID](repeating: 0, count: Int(size) / deviceSize)
        let result = devices.withUnsafeMutableBufferPointer {
            AudioObjectGetPropertyData(system, &address, 0, nil, &size, $0.baseAddress!)
        }
        guard result == noErr else { return [] }
        return devices.prefix(Int(size) / deviceSize).compactMap { device in
            var address = property(kAudioDevicePropertyDeviceCanBeDefaultDevice, scope: kAudioDevicePropertyScopeOutput)
            var eligible: UInt32 = 0
            var size = UInt32(MemoryLayout.size(ofValue: eligible))
            guard AudioObjectGetPropertyData(device, &address, 0, nil, &size, &eligible) == noErr, eligible != 0,
                  let id = stringProperty(kAudioDevicePropertyDeviceUID, of: device), !id.isEmpty,
                  let name = stringProperty(kAudioObjectPropertyName, of: device) else { return nil }
            return Self(id: id, name: name, device: device)
        }.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    static func currentDevice() -> AudioDeviceID? {
        var address = property(kAudioHardwarePropertyDefaultOutputDevice)
        var device = AudioDeviceID(kAudioObjectUnknown)
        var size = UInt32(MemoryLayout.size(ofValue: device))
        guard AudioObjectGetPropertyData(system, &address, 0, nil, &size, &device) == noErr,
              device != kAudioObjectUnknown else { return nil }
        return device
    }

    func useAsDefault() -> Bool {
        if Self.currentDevice() == device { return true }
        var address = Self.property(kAudioHardwarePropertyDefaultOutputDevice)
        var device = device
        return AudioObjectSetPropertyData(Self.system, &address, 0, nil, UInt32(MemoryLayout.size(ofValue: device)), &device) == noErr
    }
}

@MainActor final class SystemVolumeBridge:ObservableObject {
    @Published var enabled:Bool { didSet { UserDefaults.standard.set(enabled,forKey:"systemVolumeKeys"); update() } }
    @Published var status=L("Checking volume key permissions…")
    @Published var needsPermission=false
    @Published var lastKey=L("No volume key received yet")
    private var tap:CFMachPort?
    private var source:CFRunLoopSource?
    private var timer:Timer?
    private var hdmiOutput=false
    private var held=Set<Int>()
    private var lastSent=0.0
    private let ready:()->Bool
    private let action:(String)->Void
    init(ready:@escaping ()->Bool,action:@escaping (String)->Void, monitoring:Bool = true) {
        self.ready=ready;self.action=action
        enabled=UserDefaults.standard.object(forKey:"systemVolumeKeys") == nil ? true : UserDefaults.standard.bool(forKey:"systemVolumeKeys")
        guard monitoring else { return }
        update()
        timer=Timer.scheduledTimer(withTimeInterval:2,repeats:true) { [weak self] _ in
            Task { @MainActor in self?.update() }
        }
    }
    private func isHDMIOutput() -> Bool {
        guard let device = SystemAudioOutput.currentDevice() else { return false }
        var property=AudioObjectPropertyAddress(mSelector:kAudioDevicePropertyTransportType,mScope:kAudioObjectPropertyScopeGlobal,mElement:kAudioObjectPropertyElementMain)
        var transport: UInt32 = 0
        var size = UInt32(MemoryLayout.size(ofValue: transport))
        guard AudioObjectGetPropertyData(device,&property,0,nil,&size,&transport) == noErr else { return false }
        return transport == kAudioDeviceTransportTypeHDMI || transport == kAudioDeviceTransportTypeDisplayPort
    }
    func update() {
        hdmiOutput=isHDMIOutput()
        let permissionRequired = enabled && !AXIsProcessTrusted()
        if needsPermission != permissionRequired { needsPermission = permissionRequired }
        if !enabled { stop();setStatus(L("Volume key control is off"));return }
        if needsPermission { stop();setStatus(L("Allow MacTV in Accessibility settings"));return }
        if tap == nil { start() }
        guard tap != nil else { setStatus(L("Volume key monitoring did not start. Reopen the app."));return }
        setStatus(!hdmiOutput ? L("Audio is not using HDMI; macOS controls volume keys") : !ready() ? L("Waiting for an available HDMI display") : L("HDMI volume and mute keys are enabled"))
    }
    // Unchanged @Published assignments still invalidate hidden SwiftUI views.
    private func setStatus(_ value: String) {
        if status != value { status = value }
    }
    func requestPermission() {
        _=AXIsProcessTrustedWithOptions([kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String:true] as CFDictionary)
        if let url=URL(string:"x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") { NSWorkspace.shared.open(url) }
    }
    private func start() {
        let callback:CGEventTapCallBack = { _,type,event,context in
            guard let context else { return Unmanaged.passUnretained(event) }
            return MainActor.assumeIsolated {
                Unmanaged<SystemVolumeBridge>.fromOpaque(context).takeUnretainedValue().handle(type:type,event:event)
            }
        }
        // Only system-defined media-key events, never ordinary typed text.
        guard let port=CGEvent.tapCreate(tap:.cgSessionEventTap,place:.headInsertEventTap,options:.defaultTap,eventsOfInterest:CGEventMask(1) << 14,callback:callback,userInfo:Unmanaged.passUnretained(self).toOpaque()) else { return }
        tap=port;source=CFMachPortCreateRunLoopSource(kCFAllocatorDefault,port,0)
        CFRunLoopAddSource(CFRunLoopGetMain(),source,.commonModes)
        CGEvent.tapEnable(tap:port,enable:true)
    }
    private func stop() {
        if let tap { CGEvent.tapEnable(tap:tap,enable:false);CFMachPortInvalidate(tap) }
        if let source { CFRunLoopRemoveSource(CFRunLoopGetMain(),source,.commonModes) }
        source=nil;tap=nil;held.removeAll()
    }
    private func handle(type:CGEventType,event:CGEvent) -> Unmanaged<CGEvent>? {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            if let tap,enabled { CGEvent.tapEnable(tap:tap,enable:true) }
            held.removeAll();return Unmanaged.passUnretained(event)
        }
        guard type.rawValue == 14,let native=NSEvent(cgEvent:event),let key=VolumeKey.decode(subtype:Int(native.subtype.rawValue),data:native.data1) else { return Unmanaged.passUnretained(event) }
        if !key.down {
            return held.remove(key.code) != nil ? nil : Unmanaged.passUnretained(event)
        }
        // Refresh at the key press so switching to headphones never changes a display.
        guard enabled,isHDMIOutput(),ready() else { return Unmanaged.passUnretained(event) }
        // Preserve Option-volume's native sound-settings shortcut.
        guard event.flags.intersection([.maskAlternate,.maskCommand,.maskControl]).isEmpty else { return Unmanaged.passUnretained(event) }
        let wasHeld=held.contains(key.code);held.insert(key.code)
        if key.code == 7 && (wasHeld || key.repeating) { return nil }
        let now=ProcessInfo.processInfo.systemUptime
        if key.code != 7 && now-lastSent < 0.10 { return nil }
        lastSent=now
        lastKey=L("Received: ") + (key.code == 0 ? L("Volume Up") : key.code == 1 ? L("Volume Down") : L("Mute")) + " · " + Date().formatted(date:.omitted,time:.standard)
        action(key.command)
        return nil
    }
}
