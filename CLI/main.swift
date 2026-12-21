import Foundation
import Darwin
let lockPath = FileManager.default.temporaryDirectory.appendingPathComponent("screenvolume-cec.lock").path
let fd = open(lockPath,O_CREAT | O_RDWR,0o600)
guard fd >= 0, flock(fd,LOCK_EX | LOCK_NB) == 0 else { fputs(L("CEC control is busy. Try again shortly.\n"),stderr); exit(1) }
defer { flock(fd,LOCK_UN); close(fd) }
func emit(_ response: CECResponse) throws { print(String(data:try JSONEncoder().encode(response),encoding:.utf8)!) }
func describe(_ frame: [UInt8]) -> String {
    guard frame.count >= 3 else { return L("Device reply received") }
    switch frame[1] {
    case 0x47: return L("Device name: ") + (String(bytes:frame.dropFirst(2),encoding:.ascii) ?? L("Unknown"))
    case 0x90: return L("Power: ") + ([0:L("Powered On"),1:L("Standby"),2:L("Turning On"),3:L("Entering Standby")][frame[2]] ?? L("Unknown Status"))
    case 0x7a:
        let volume=frame[2] & 127
        return L("Volume: ") + (volume <= 100 ? "\(volume)%" : L("Value not provided by device")) + (frame[2] & 128 != 0 ? L(" · Muted") : L(" · Not Muted"))
    case 0x7e: return L("External audio mode: ") + (frame[2] == 1 ? L("On") : frame[2] == 0 ? L("Off") : L("Unknown"))
    case 0x9e: return L("CEC version: ") + ([4:"1.3a",5:"1.4",6:"2.0"][frame[2]] ?? L("Code %@", String(frame[2])))
    case 0x84 where frame.count >= 5: return String(format:L("Physical address: %X.%X.%X.%X"),frame[2] >> 4,frame[2] & 15,frame[3] >> 4,frame[3] & 15)
    case 0x87 where frame.count >= 5: return String(format:L("Vendor ID: %02X%02X%02X"),frame[2],frame[3],frame[4])
    default: return L("Device reply: ") + frame.map{ String(format:"%02X",$0) }.joined(separator:" ")
    }
}
do {
    let args=Array(CommandLine.arguments.dropFirst())
    let action=args.first ?? "connections"
    if action == "connections" {
        let connections=try NativeCEC.connections()
        try emit(.init(message:connections.isEmpty ? L("No available CEC connection found") : L("HDMI connections found: %@", String(connections.count)),connections:connections))
    } else {
        let connectionID=args.count > 1 ? UInt64(args[1]) : nil
        if args.count > 1,connectionID == nil { throw CECError.failure(L("Invalid HDMI connection ID")) }
        let target=args.count > 2 ? UInt8(args[2]) : 0
        guard let target, target < 15 else { throw CECError.failure(L("Invalid target address")) }
        let session=CECSession(io:try NativeCEC(connectionID:connectionID))
        if action == "audioRoute" {
            let power = try session.query([0x8f], to: 0, reply: 0x90)
            var response = CECResponse(message: describe(power), raw: power)
            if response.tvIsOn {
                response.macPath = try NativeCEC.macPhysicalAddress(connectionID: connectionID)
                response.activePath = try session.requestActiveSource()
            }
            try emit(response)
        } else if action == "discover" {
            let devices=try session.discover()
            try emit(.init(message:devices.isEmpty ? L("No device reply yet. You can select a target manually to test.") : L("Devices found: %@", String(devices.count)),devices:devices))
        } else if action == "macInput" || action == "macAddress" || action == "audioOn" {
            let address=try NativeCEC.macPhysicalAddress(connectionID:connectionID)
            if action == "macInput" {
                try session.activateMac(physical:address)
                try emit(.init(message:L("Requested switch to this Mac"),acknowledged:session.acknowledged))
            } else if action == "audioOn" {
                guard target == 5 else { throw CECError.failure(L("External audio control must target audio system address 5")) }
                try session.command([0x70,UInt8(address >> 8),UInt8(address & 255)],to:5)
                try emit(.init(message:L("Requested external audio activation"),acknowledged:session.acknowledged))
            } else {
                try emit(.init(message:String(format:L("Mac physical address: %X.%X.%X.%X"),address >> 12,(address >> 8) & 15,(address >> 4) & 15,address & 15)))
            }
        } else if action == "audioOff" {
            guard target == 5 else { throw CECError.failure(L("External audio control must target audio system address 5")) }
            try session.command([0x70],to:5)
            try emit(.init(message:L("Requested external audio deactivation"),acknowledged:session.acknowledged))
        } else if action.hasPrefix("route"), let port = Int(action.dropFirst(5)), (1...4).contains(port) {
            try session.route(to: UInt16(port) << 12)
            try emit(.init(message:L("Requested switch to HDMI %@", String(port)),acknowledged:session.acknowledged))
        } else if action == "absoluteVolume" {
            guard args.count == 4, let volume=UInt8(args[3]),volume <= 100 else { throw CECError.failure(L("Volume must be between 0 and 100")) }
            try session.command([0x73,volume],to:target)
            try emit(.init(message:L("Sent volume %@%; requires CEC 2.0 support", String(volume)),acknowledged:session.acknowledged))
        } else if action == "probe" {
            try emit(.init(message:try session.probe()))
        } else if let command=RemoteCommand.find(action) {
            if let key=command.key {
                try session.sendKey(key,to:target)
                try emit(.init(message:L("Sent “%@”", String(command.title)),acknowledged:session.acknowledged))
            } else if let opcode=command.opcode {
                if let reply=command.reply {
                    let frame=try session.query([opcode]+command.operands,to:target,reply:reply)
                    try emit(.init(message:describe(frame),acknowledged:session.acknowledged,raw:frame))
                } else {
                    try session.command([opcode]+command.operands,to:target)
                    try emit(.init(message:L("Sent “%@”", String(command.title)),acknowledged:session.acknowledged))
                }
            }
        } else { throw CECError.failure(L("Unknown action")) }
    }
} catch { fputs(error.localizedDescription + "\n",stderr); exit(1) }
