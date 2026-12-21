import AppKit
import SwiftUI

struct TestRecord: Codable, Identifiable {
    var id=UUID(); var date=Date(); var connection:UInt64; var target:UInt8
    var command:String; var title:String; var result:String; var observation:String?; var deviceName:String?=nil
}
@MainActor final class RemoteController: ObservableObject {
    @Published var connections:[CECConnection]=[]
    @Published var devices:[CECDevice]=[]
    @Published var connection:UInt64=0
    @Published var target:UInt8=0 { didSet { UserDefaults.standard.set(Int(target),forKey:"target") } }
    @Published var audioTarget:UInt8=0 {
        didSet {
            UserDefaults.standard.set(Int(audioTarget),forKey:"audioTarget")
            if oldValue != audioTarget { volume=nil; muted=nil }
        }
    }
    @Published var manualAddressMode=false { didSet { normalizeTargets() } }
    @Published var busy=false
    @Published var scanning=false
    @Published var status=L("Looking for HDMI connections…")
    @Published var error=false
    @Published var page="remote"
    @Published var records:[TestRecord]=[]
    @Published var lastRecord:UUID?
    @Published var queryResults:[String:String]=[:]
    var ready:Bool { !scanning && connection != 0 && devices.contains { $0.address == target } }
    @Published var volume:Int?
    @Published var muted:Bool?
    @Published var tvOnOutput = UserDefaults.standard.string(forKey: "tvOnOutput") ?? "" {
        didSet { UserDefaults.standard.set(tvOnOutput, forKey: "tvOnOutput"); pollAudioIfConfigured() }
    }
    @Published var fallbackOutput = UserDefaults.standard.string(forKey: "tvFallbackOutput") ?? "" {
        didSet { UserDefaults.standard.set(fallbackOutput, forKey: "tvFallbackOutput"); pollAudioIfConfigured() }
    }
    @Published private(set) var audioOutputs: [SystemAudioOutput] = []
    @Published private(set) var audioOutputStatus = ""
    private var routeMonitor: Task<Void, Never>?
    private var monitoredConnection: UInt64 = 0
    private var activePath: UInt16?
    private var hardwarePoll: Task<Void, Never>?
    private var pending:[(String,UInt8,String?)]=[]
    private let storage=FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/MacCEC")
    init() {
        target=UInt8(clamping:UserDefaults.standard.integer(forKey:"target"))
        audioTarget=UInt8(clamping:UserDefaults.standard.integer(forKey:"audioTarget"))
        if let data=try? Data(contentsOf:storage.appendingPathComponent("tests.json")),let decoded=try? JSONDecoder().decode([TestRecord].self,from:data) { records=decoded }
    }
    func deviceName(_ address:UInt8) -> String { devices.first { $0.address == address }?.name ?? CECDevice.role(address) }
    func targetChoices(for selected:UInt8) -> [CECDevice] {
        var choices=devices
        if manualAddressMode,!devices.contains(where:{$0.address == selected}) {
            choices.append(CECDevice(address:selected,name:L("Manual address %@ (not discovered)", String(selected))))
        }
        return choices
    }
    private func normalizeTargets() {
        guard !manualAddressMode else { return }
        if !devices.contains(where:{$0.address == target}) { target=devices.first?.address ?? 0 }
        if !devices.contains(where:{$0.address == audioTarget}) { audioTarget=devices.first(where:{$0.address == 5})?.address ?? devices.first?.address ?? 0 }
    }
    var selectedName:String { targetChoices(for:target).first(where:{$0.address == target})?.name ?? L("No Devices Found") }
    var latest:TestRecord? { records.first { $0.id == lastRecord } }
    func call(_ args:[String],timeout:Double=14) async -> Result<CECResponse,Error> {
        guard let helper=Bundle.main.url(forAuxiliaryExecutable:"MacTVCEC")?.path else { return .failure(CECError.failure(L("The built-in control component is missing. Reinstall the app."))) }
        let result=await Task.detached(priority:.userInitiated) { CommandRunner.run(helper,arguments:args,timeout:timeout) }.value
        guard result.succeeded else { return .failure(CECError.failure(result.timedOut ? L("Connection timed out. Scan for HDMI connections again.") : result.output.trimmingCharacters(in:.whitespacesAndNewlines))) }
        do { return .success(try JSONDecoder().decode(CECResponse.self,from:Data(result.output.utf8))) }
        catch { return .failure(CECError.failure(L("The control component returned unreadable data"))) }
    }
    func refreshAudioOutputs() {
        let outputs = SystemAudioOutput.available()
        if audioOutputs != outputs { audioOutputs = outputs }
    }
    private var routesAudio: Bool { !tvOnOutput.isEmpty || !fallbackOutput.isEmpty }
    private func setAudioOutputStatus(_ value: String) {
        if audioOutputStatus != value { audioOutputStatus = value }
    }
    private func pollAudioIfConfigured() {
        if routesAudio { pollHardware(checkConnections: false) }
        else { monitorRoute(0); setAudioOutputStatus("") }
    }
    // The Mac need not receive its own Active Source announcement. Remember
    // the TV's routing broadcasts between power checks, even during discovery.
    private func monitorRoute(_ bus: UInt64) {
        guard bus != monitoredConnection || routeMonitor == nil else { return }
        routeMonitor?.cancel()
        routeMonitor = nil
        monitoredConnection = bus
        activePath = nil
        guard bus != 0 else { return }
        routeMonitor = Task.detached(priority: .utility) { [weak self] in
            do {
                let io = try NativeCEC(connectionID: bus)
                var previous = try TVRemoteSnapshot.read(io)?.frame
                var macPath: UInt16?
                while !Task.isCancelled {
                    try await Task.sleep(nanoseconds: 50_000_000)
                    guard let sample = try TVRemoteSnapshot.read(io), sample.frame != previous else { continue }
                    previous = sample.frame
                    let path: UInt16
                    if CECSession.targetsMac(sample.frame, localAddress: sample.address) {
                        if macPath == nil { macPath = try? NativeCEC.macPhysicalAddress(connectionID: bus) }
                        guard let macPath else { continue }
                        path = macPath
                    } else if let route = CECSession.routingPath(sample.frame) {
                        path = route
                    } else { continue }
                    await MainActor.run { [weak self] in
                        guard let self, !Task.isCancelled, self.activePath != path else { return }
                        self.activePath = path
                        self.pollAudioIfConfigured()
                    }
                }
            } catch {
                await MainActor.run { [weak self] in
                    if !Task.isCancelled { self?.routeMonitor = nil }
                }
            }
        }
    }
    func pollHardware(checkConnections: Bool = true) {
        guard !busy, hardwarePoll == nil else { return }
        hardwarePoll = Task {
            defer { hardwarePoll = nil; drain() }
            if checkConnections {
                let result = await call(["connections"])
                guard !busy else { return }
                if case .success(let response) = result,
                   (response.connections ?? []).map(\.id) != connections.map(\.id) {
                    refresh()
                    return
                }
            }
            guard routesAudio else { return }
            monitorRoute(connection)
            var showingMac = false
            if connection != 0,
               case .success(let response) = await call(["audioRoute", String(connection)], timeout: 7) {
                guard !busy, routesAudio else { return }
                showingMac = response.showsMac(lastPath: activePath)
                activePath = response.tvIsOn ? (response.activePath ?? activePath) : nil
            }
            guard !busy else { return }
            let outputID = showingMac ? tvOnOutput : fallbackOutput
            guard !outputID.isEmpty else { setAudioOutputStatus(""); return }
            guard let output = SystemAudioOutput.available().first(where: { $0.id == outputID }) else {
                setAudioOutputStatus(L("Selected audio output is unavailable"))
                return
            }
            setAudioOutputStatus(output.useAsDefault() ? "" : L("Could not switch audio output"))
        }
    }
    func refresh() {
        guard !busy else { return }
        devices=[]; volume=nil; muted=nil; queryResults=[:]
        busy=true; scanning=true; error=false; status=L("Looking for HDMI connections…")
        Task {
            await hardwarePoll?.value
            defer { busy=false; scanning=false; drain(); pollAudioIfConfigured() }
            switch await call(["connections"]) {
            case .failure(let failure): status=failure.localizedDescription; error=true; connections=[]; devices=[]; connection=0
            case .success(let response):
                connections=response.connections ?? []
                if !connections.contains(where:{$0.id == connection}) { connection=connections.first?.id ?? 0 }
                guard connection != 0 else { devices=[]; status=L("No controllable HDMI connection. Check the cable, port, and device CEC settings."); error=true; return }
                await scanCurrent()
            }
        }
    }
    func changeConnection(_ value:UInt64) {
        guard !busy else { return }
        connection=value; volume=nil; muted=nil; pending=[]; devices=[]; queryResults=[:]; lastRecord=nil
        busy=true; scanning=true
        Task {
            await hardwarePoll?.value
            await scanCurrent(); busy=false; scanning=false; drain(); pollAudioIfConfigured()
        }
    }
    private func scanCurrent() async {
        if routesAudio { monitorRoute(connection) }
        status=L("Looking for TVs, players, and audio systems…")
        switch await call(["discover",String(connection)],timeout:45) {
        case .success(let response): devices=response.devices ?? []; normalizeTargets(); status=devices.isEmpty ? L("No TV found. Check your TV’s HDMI-CEC settings.") : L("Connected · HDMI-CEC"); error=false
        case .failure(let failure): devices=[]; normalizeTargets(); status=failure.localizedDescription; error=true
        }
    }
    func perform(_ id:String, value:String?=nil) {
        guard !scanning, connection != 0 else { return }
        guard pending.count < 12 else { status=L("Commands are queued. Please wait."); return }
        let destination:UInt8=["audioOn","audioOff"].contains(id) ? 5 : (RemoteCommand.find(id)?.isAudio == true || id == "absoluteVolume") ? audioTarget : target
        guard manualAddressMode || devices.contains(where:{$0.address == destination}) else {
            status=L("Target device not found. Scan for connections again."); error=true; return
        }
        pending.append((id,destination,value)); drain()
    }
    func performMediaKey(_ id:String) {
        // Bound repeat backlog, so releasing a key stops changes promptly.
        guard pending.count < 2 else { return }
        perform(id)
    }
    private func drain() {
        guard !busy,hardwarePoll == nil,!pending.isEmpty else { return }
        let (id,destination,value)=pending.removeFirst()
        let bus=connection
        let title=RemoteCommand.find(id)?.title ?? L("Set Volume")
        busy=true; error=false; status=L("Sending “%@”…", String(title))
        Task {
            var args=[id,String(bus),String(destination)]
            if let value { args.append(value) }
            let response=await call(args)
            switch response {
            case .success(let value):
                status=value.message; error=false
                if id == "macInput", routesAudio, bus == connection {
                    monitorRoute(bus)
                    activePath = value.activePath
                }
                if id == "audioStatus", bus == connection, destination == audioTarget, let raw=value.raw, raw.count == 3 {
                    let level=Int(raw[2] & 127); volume=level <= 100 ? level : nil; muted=raw[2] & 128 != 0
                } else if ["volumeUp","volumeDown","mute"].contains(id) { volume=nil; muted=nil }
                if value.raw != nil || id == "macAddress" { queryResults["\(bus).\(destination).\(id)"]="\(deviceName(destination)) · \(Date().formatted(date:.omitted,time:.shortened))\n\(value.message)" }
                let record=TestRecord(connection:bus,target:destination,command:id,title:title,result:value.message + (value.acknowledged ? L(" · Transmission acknowledgment observed") : L(" · No transmission acknowledgment observed")),deviceName:deviceName(destination))
                records.insert(record,at:0); lastRecord=record.id
            case .failure(let failure):
                status=failure.localizedDescription; error=true; pending=[]
                if id == "audioStatus" { volume=nil; muted=nil }
                let record=TestRecord(connection:bus,target:destination,command:id,title:title,result:failure.localizedDescription,deviceName:deviceName(destination))
                records.insert(record,at:0); lastRecord=record.id
            }
            if records.count > 500 { records=Array(records.prefix(500)) }
            save(); busy=false; drain()
            if id == "macInput" { pollAudioIfConfigured() }
        }
    }
    func mark(_ observation:String) {
        guard let id=lastRecord,let index=records.firstIndex(where:{$0.id == id}) else { return }
        records[index].observation=observation; save()
    }
    private func save() {
        try? FileManager.default.createDirectory(at:storage,withIntermediateDirectories:true)
        if let data=try? JSONEncoder().encode(records) { try? data.write(to:storage.appendingPathComponent("tests.json"),options:.atomic) }
    }
    func copyReport() {
        let content=L("MacTV 0.1.1 · %@\n%@\n", Date().formatted(), String(ProcessInfo.processInfo.operatingSystemVersionString)) + records.map {
            L("%@ | HDMI %@ | %@ (target %@) | %@ | %@ | Observed: %@", String($0.date.formatted()), String($0.connection), String($0.deviceName ?? L("Device")), String($0.target), String($0.title), String($0.result), String($0.observation ?? L("Not Recorded")))
        }.joined(separator:"\n")
        NSPasteboard.general.clearContents(); NSPasteboard.general.setString(content,forType:.string)
        status=L("Diagnostic report copied"); error=false
    }
}
