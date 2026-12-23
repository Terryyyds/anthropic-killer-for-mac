import AppKit
import CryptoKit

enum Invalid: Error { case input }
let args = CommandLine.arguments
func data(_ i:Int) throws -> Data {try Data(contentsOf:URL(fileURLWithPath:args[i]))}
func version(_ v:String) throws -> [Int] {
    guard v.range(of:"^[0-9]{1,6}\\.[0-9]{1,6}\\.[0-9]{1,6}$", options:.regularExpression) != nil,
          !v.contains("\n") else {throw Invalid.input}
    return v.split(separator:".").compactMap{Int($0)}
}
func cidr(_ input:String, v6:Bool) throws -> String {
    let parts = input.components(separatedBy:"/")
    let family = v6 ? AF_INET6 : AF_INET
    let count = v6 ? 16 : 4
    var bytes = [UInt8](repeating:0,count:count)
    guard parts.count == 2, let mask=Int(parts[1]), mask >= (v6 ? 32 : 16), mask <= count*8,
          inet_pton(family,parts[0],&bytes)==1 else {throw Invalid.input}
    if v6 {
        guard bytes[0] & 224 == 32, !bytes.starts(with:[32,1,13,184]) else {throw Invalid.input}
    } else {
        let a=Int(bytes[0]), b=Int(bytes[1])
        guard a>0, a<224, ![10,127].contains(a), !(a==100 && (64...127).contains(b)),
          !(a==169 && b==254), !(a==172 && (16...31).contains(b)),
          !(a==192 && [0,168].contains(b)), !(a==198 && [18,19,51].contains(b)),
          !(a==203 && b==0) else {throw Invalid.input}
    }
    for i in mask..<(count*8) where bytes[i/8] & (128 >> (i%8)) != 0 {throw Invalid.input}
    var buf=[CChar](repeating:0,count:46)
    guard inet_ntop(family,&bytes,&buf,46) != nil else {throw Invalid.input}
    return String(cString:buf)+"/"+String(mask)
}
struct Feed:Decodable {
    struct Logs:Decodable {let prefixes_ipv4, prefixes_ipv6:[String]}
    let logs:Logs
}
func parse(_ doc:String,_ dd:Data) throws -> String {
    let lines=doc.components(separatedBy:"\n").map{$0.trimmingCharacters(in:.whitespacesAndNewlines)}
    guard let start=lines.firstIndex(of:"## Inbound IP addresses"),
          let end=lines[(start+1)...].firstIndex(where:{$0.hasPrefix("## ")}) else {throw Invalid.input}
    let section=Array(lines[start..<end])
    let logs=try JSONDecoder().decode(Feed.self,from:dd).logs
    var output=""
    for six in [false,true] {
        let name=six ? "### IPv6":"### IPv4"
        guard let i=section.firstIndex(of:name),i+3<section.count,section[i+2].hasPrefix("```"),
              let j=section[(i+3)...].firstIndex(of:"```"),j>i+3 else {throw Invalid.input}
        let tele=six ? logs.prefixes_ipv6:logs.prefixes_ipv4
        guard !tele.isEmpty,tele.count<=128,j-i<=67 else {throw Invalid.input}
        let values=try (Array(section[(i+3)..<j])+tele).map{try cidr($0,v6:six)}
        output += Set(values).sorted().joined(separator:", ")+"\n"
    }
    return output
}
// Invoked only as the logged-in user, after a successful installation.
// Normal termination would call Stop Protection and Quit. Keep the old process
// alive until Launch Services confirms that its replacement has launched.
func relaunchMenu(_ pid:pid_t) throws {
    let url=URL(fileURLWithPath:"/Applications/Anthropic Killer for Mac.app")
    let id="local.claude.menu"
    guard geteuid() != 0, pid>1, let old=NSRunningApplication(processIdentifier:pid),
          old.bundleIdentifier==id, !old.isTerminated else {throw Invalid.input}
    let config=NSWorkspace.OpenConfiguration()
    config.activates=false
    config.createsNewApplicationInstance=true
    config.promptsUserIfNeeded=false
    var replacement:NSRunningApplication?
    var finished=false
    NSWorkspace.shared.openApplication(at:url,configuration:config) { app,error in
        DispatchQueue.main.async {
            if error==nil {replacement=app}
            finished=true
        }
    }
    func waitFor(_ condition:()->Bool)->Bool {
        let limit=ProcessInfo.processInfo.systemUptime+12
        while !condition() && ProcessInfo.processInfo.systemUptime<limit {
            RunLoop.current.run(until:Date(timeIntervalSinceNow:0.1))
        }
        return condition()
    }
    guard waitFor({finished}), let next=replacement, next.processIdentifier != pid,
          next.bundleIdentifier==id, next.bundleURL?.path==url.path else {throw Invalid.input}
    guard waitFor({next.isFinishedLaunching || next.isTerminated}), !next.isTerminated else {
        if !next.isTerminated {next.forceTerminate()}
        throw Invalid.input
    }
    guard old.isTerminated || old.forceTerminate(), waitFor({old.isTerminated}),
          !next.isTerminated else {throw Invalid.input}
    print("Menu switched from \(pid) to \(next.processIdentifier)")
}
do {
    switch args[1] {
    case "relaunch":
        guard args.count==3,let pid=pid_t(args[2]) else {throw Invalid.input}
        try relaunchMenu(pid)
    case "ranges": print(try parse(String(decoding:data(2),as:UTF8.self),data(3)),terminator:"")
    case "latest":
        guard let meta=try JSONSerialization.jsonObject(with:data(2)) as? [String:Any],
              meta["draft"] as? Bool == false, meta["prerelease"] as? Bool == false,
              let tag=meta["tag_name"] as? String, tag.hasPrefix("v") else {throw Invalid.input}
        let next=try version(String(tag.dropFirst()))
        if try version(args[3]).lexicographicallyPrecedes(next){print(tag)}
    case "verify":
        let raw=try String(decoding:data(2),as:UTF8.self).trimmingCharacters(in:.whitespacesAndNewlines)
        guard let bytes=Data(base64Encoded:raw),try Curve25519.Signing.PublicKey(rawRepresentation:bytes).isValidSignature(data(3),for:data(4)) else {throw Invalid.input}
    default: throw Invalid.input
    }
} catch {fputs("校验失败，拒绝更新。\n",stderr);exit(1)}
