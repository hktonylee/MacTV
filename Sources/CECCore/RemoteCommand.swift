import Foundation

public struct RemoteCommand: Identifiable, Sendable {
    public let id: String
    public let title: String
    public let symbol: String
    public let group: String
    public let key: UInt8?
    public let opcode: UInt8?
    public let operands: [UInt8]
    public let reply: UInt8?
    public var isAudio: Bool { group == L("Audio") }
    public init(_ id: String, _ title: String, _ symbol: String, _ group: String, key: UInt8? = nil, opcode: UInt8? = nil, operands: [UInt8] = [], reply: UInt8? = nil) {
        self.id=id; self.title=title; self.symbol=symbol; self.group=group; self.key=key; self.opcode=opcode; self.operands=operands; self.reply=reply
    }
    public static let all: [RemoteCommand] = [
        .init("wake",L("Wake"),"power",L("Power"),key:0x6d),
        .init("standby",L("Standby"),"moon",L("Power"),opcode:0x36),
        .init("powerToggle",L("Toggle Power"),"power.circle",L("Power"),key:0x6b),
        .init("viewOn",L("Wake TV Picture"),"tv",L("Power"),opcode:0x04),
        .init("up",L("Up"),"chevron.up",L("Navigation"),key:1),
        .init("down",L("Down"),"chevron.down",L("Navigation"),key:2),
        .init("left",L("Left"),"chevron.left",L("Navigation"),key:3),
        .init("right",L("Right"),"chevron.right",L("Navigation"),key:4),
        .init("select",L("Select"),"circle",L("Navigation"),key:0),
        .init("back",L("Back"),"chevron.backward",L("Navigation"),key:0x0d),
        .init("home",L("TV Home"),"house",L("Navigation"),key:9),
        .init("settings",L("Device Settings"),"gearshape",L("Navigation"),key:0x0a),
        .init("contents",L("Contents Menu"),"square.grid.2x2",L("Navigation"),key:0x0b),
        .init("context",L("Context Menu"),"ellipsis.circle",L("Navigation"),key:0x11),
        .init("favorites",L("Favorites Menu"),"star",L("Navigation"),key:0x0c),
        .init("info",L("Program Information"),"info.circle",L("Navigation"),key:0x35),
        .init("pageUp",L("Page Up"),"arrow.up.doc",L("Navigation"),key:0x37),
        .init("pageDown",L("Page Down"),"arrow.down.doc",L("Navigation"),key:0x38),
        .init("play",L("Play"),"play.fill",L("Play"),key:0x44),
        .init("pause",L("Pause"),"pause.fill",L("Play"),key:0x46),
        .init("stop",L("Stop"),"stop.fill",L("Play"),key:0x45),
        .init("rewind",L("Rewind"),"backward.fill",L("Play"),key:0x48),
        .init("fastForward",L("Fast Forward"),"forward.fill",L("Play"),key:0x49),
        .init("previous",L("Previous"),"backward.end.fill",L("Play"),key:0x4c),
        .init("next",L("Next"),"forward.end.fill",L("Play"),key:0x4b),
        .init("eject",L("Eject"),"eject.fill",L("Play"),key:0x4a),
        .init("subtitles",L("Subtitles"),"captions.bubble",L("Play"),key:0x51),
        .init("volumeDown",L("Decrease Volume"),"minus",L("Audio"),key:0x42),
        .init("volumeUp",L("Increase Volume"),"plus",L("Audio"),key:0x41),
        .init("mute",L("Mute / Unmute"),"speaker.slash",L("Audio"),key:0x43),
        .init("muteOn",L("Mute On"),"speaker.slash.fill",L("Audio"),key:0x65),
        .init("muteOff",L("Mute Off"),"speaker.wave.2",L("Audio"),key:0x66),
        .init("sound",L("Change Audio Track"),"waveform",L("Audio"),key:0x33),
        .init("macInput",L("Switch to This Mac"),"desktopcomputer",L("Inputs and Channels")),
        .init("macAddress",L("Mac Connection Address"),"cable.connector",L("Device Information")),
        .init("audioOn",L("Enable External Audio"),"hifispeaker.fill",L("Audio")),
        .init("audioOff",L("Disable External Audio"),"hifispeaker",L("Audio")),
        .init("input",L("Input Menu"),"rectangle.on.rectangle",L("Inputs and Channels"),key:0x34),
        .init("channelUp",L("Channel Up"),"plus.rectangle",L("Inputs and Channels"),key:0x30),
        .init("channelDown",L("Channel Down"),"minus.rectangle",L("Inputs and Channels"),key:0x31),
        .init("lastChannel",L("Previous Channel"),"arrow.uturn.backward",L("Inputs and Channels"),key:0x32),
        .init("guide",L("Program Guide"),"list.bullet.rectangle",L("Inputs and Channels"),key:0x53),
        .init("record",L("Record"),"record.circle",L("Record"),key:0x47),
        .init("stopRecord",L("Stop Recording"),"stop.circle",L("Record"),key:0x4d),
        .init("pauseRecord",L("Pause Recording"),"pause.circle",L("Record"),key:0x4e),
        .init("timerMenu",L("Recording Timer Menu"),"clock",L("Record"),key:0x54),
        .init("red",L("Red Key"),"r.circle",L("Color Keys"),key:0x72),
        .init("green",L("Green Key"),"g.circle",L("Color Keys"),key:0x73),
        .init("yellow",L("Yellow Key"),"y.circle",L("Color Keys"),key:0x74),
        .init("blue",L("Blue Key"),"b.circle",L("Color Keys"),key:0x71),
        .init("powerStatus",L("Power Status"),"power",L("Device Information"),opcode:0x8f,reply:0x90),
        .init("name",L("Device Name"),"tag",L("Device Information"),opcode:0x46,reply:0x47),
        .init("physical",L("Physical Address"),"point.3.connected.trianglepath.dotted",L("Device Information"),opcode:0x83,reply:0x84),
        .init("vendor",L("Vendor ID"),"building.2",L("Device Information"),opcode:0x8c,reply:0x87),
        .init("version",L("CEC Version"),"number",L("Device Information"),opcode:0x9f,reply:0x9e),
        .init("features",L("CEC 2.0 Features"),"checklist",L("Device Information"),opcode:0xa5,reply:0xa6),
        .init("audioStatus",L("Volume and Mute Status"),"speaker.wave.2",L("Audio"),opcode:0x71,reply:0x7a),
        .init("systemAudioStatus",L("System Audio Status"),"hifispeaker",L("Audio"),opcode:0x7d,reply:0x7e),
        .init("deckStatus",L("Playback Device Status"),"play.rectangle",L("Device Information"),opcode:0x1a,operands:[3],reply:0x1b),
        .init("menuStatus",L("Device Menu Status"),"list.bullet",L("Device Information"),opcode:0x8d,operands:[2],reply:0x8e)
    ] + (1...4).map { .init("route\($0)","HDMI \($0)","rectangle.on.rectangle",L("Inputs and Channels")) } + (0...9).map { .init("digit\($0)","\($0)","\($0).circle",L("Number Keys"),key:UInt8(0x20+$0)) } + [
        .init("enter",L("Enter"),"return",L("Number Keys"),key:0x2b),
        .init("clear",L("Clear Entry"),"delete.left",L("Number Keys"),key:0x2c)
    ]
    public static var adjustmentMenu: RemoteCommand { find("settings")! }
    public static func find(_ id: String) -> RemoteCommand? { all.first { $0.id == id } }
}
public struct CECConnection: Codable, Identifiable, Sendable { public var id: UInt64; public var name: String }
public struct CECDevice: Codable, Identifiable, Sendable {
    public var address: UInt8
    public var name: String
    public var id: UInt8 { address }
    public init(address: UInt8, name: String) { self.address=address; self.name=name }
    public static func role(_ address: UInt8) -> String {
        switch address { case 0: return L("TV / Display"); case 5: return L("Audio System"); case 4,8,11: return L("Player"); case 1,2,9: return L("Recorder"); case 3,6,7,10: return L("Tuner"); default: return L("CEC Device") }
    }
}
public struct CECResponse: Codable, Sendable {
    public var message: String
    public var acknowledged: Bool
    public var raw: [UInt8]?
    public var devices: [CECDevice]?
    public var connections: [CECConnection]?
    public var macPath: UInt16?
    public var activePath: UInt16?
    public var tvIsOn: Bool {
        guard let raw, raw.count == 3, raw[0] >> 4 == 0, raw[1] == 0x90 else { return false }
        return raw[2] == 0
    }
    func showsMac(lastPath: UInt16?) -> Bool {
        guard tvIsOn, let macPath, EDIDAddress.valid(macPath) else { return false }
        return (activePath ?? lastPath) == macPath
    }
    public init(message:String, acknowledged:Bool = false, raw:[UInt8]? = nil, devices:[CECDevice]? = nil, connections:[CECConnection]? = nil) {
        self.message=message; self.acknowledged=acknowledged; self.raw=raw; self.devices=devices; self.connections=connections
    }
}

public enum EDIDAddress {
    public static func physical(_ bytes:[UInt8]) -> UInt16? {
        guard bytes.count >= 128,Array(bytes.prefix(8)) == [0,255,255,255,255,255,255,0], bytes.prefix(128).reduce(0, { ($0 + Int($1)) & 255 }) == 0 else { return nil }
        let count=min(Int(bytes[126]),bytes.count/128-1)
        guard count > 0 else { return nil }
        for block in 1...count {
            let data=Array(bytes[(block*128)..<((block+1)*128)])
            guard data[0] == 2,data.reduce(0, { ($0 + Int($1)) & 255 }) == 0 else { continue }
            let end=Int(data[2]);guard end >= 4,end <= 127 else { continue }
            var offset=4
            while offset < end {
                let length=Int(data[offset] & 31),tag=data[offset] >> 5
                guard offset+1+length <= end else { break }
                if tag == 3,length >= 5,Array(data[(offset+1)...(offset+3)]) == [3,12,0] {
                    let address=UInt16(data[offset+4]) << 8 | UInt16(data[offset+5])
                    return valid(address) ? address : nil
                }
                offset += length+1
            }
        }
        return nil
    }
    public static func valid(_ address:UInt16) -> Bool {
        guard address != 0,address != 0xffff else { return false }
        var zero=false
        for shift in [12,8,4,0] {
            let digit=(address >> shift) & 15
            if zero && digit != 0 { return false }
            if digit == 0 { zero=true }
        }
        return true
    }
}
