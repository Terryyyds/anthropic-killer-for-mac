import Cocoa
let root="/var/db/local.claude.menu/"
let file=root+"status"
// Capture before the updater replaces the bundle. Read the installed plist uncached.
let runningVersion=Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "—"
func appUpdateLine(_ line:String, running:String, installed:String?, recorded:String?)->String {
 let current=line.isEmpty ? "App · Not checked" : line
 let fields=current.components(separatedBy:" · ")
 let prefix=fields.dropLast().joined(separator:" · ")+" · "
 guard let installed=installed, installed==recorded, running != "—" else {
    return fields.last=="Up to date" ? prefix+"Version mismatch" : current
 }
 if installed != running {return prefix+"Reopen for v"+installed}
 return current
}
// The installed list already includes the baseline, cached sources and any
// unexpired supplements. Count distinct entries, never expand a prefix.
func rangeCount(_ list:String?)->String {
    guard let list=list else {return "—"}
    let items=Set(list.split { $0=="," || $0.isWhitespace })
    return items.isEmpty ? "—" : String(items.count)
}
func installedCount()->String {
    rangeCount(try? String(contentsOfFile:root+"ranges",encoding:.utf8))
}
func readStatus()->[String]{
 let time=(try? FileManager.default.attributesOfItem(atPath:file)[.modificationDate]) as? Date
 guard let t=time, t.timeIntervalSinceNow > -35,let raw=try? String(contentsOfFile:file,encoding:.utf8) else{return ["Connecting…"]}
 var rows=raw.components(separatedBy:"\n").filter{!$0.isEmpty}
 for key in ["software","networks"] {
 if let line=try? String(contentsOfFile:root+key+".result",encoding:.utf8){rows.append(line.trimmingCharacters(in:.whitespacesAndNewlines))}
 }
 rows.append("Updated "+DateFormatter.localizedString(from:t,dateStyle:.none,timeStyle:.medium))
 var display=rows.map(english)
 let recorded=(try? String(contentsOfFile:root+"version",encoding:.utf8))?.trimmingCharacters(in:.whitespacesAndNewlines)
 let installed=NSDictionary(contentsOfFile:"/Applications/Anthropic Killer for Mac.app/Contents/Info.plist")?["CFBundleShortVersionString"] as? String
 let index=display.firstIndex { $0.hasPrefix("App · ") }
 let line=appUpdateLine(index.map { display[$0] } ?? "",running:runningVersion,installed:installed,recorded:recorded)
 if let i=index {display[i]=line} else {display.insert(line,at:display.count-1)}
 if let bytes=FileManager.default.contents(atPath:root+"feeds.json"),
    let feeds=try? JSONSerialization.jsonObject(with:bytes) as? [String:Any],
    let report=feeds["report"] as? [String] {
    let stale=(feeds["checked"] as? Int).map { Date().timeIntervalSince1970-Double($0)>172800 } ?? true
    display.append(contentsOf:report.map { stale ? $0.replacingOccurrences(of:"· Current",with:"· Outdated") : $0 })
    let formatter=DateFormatter()
    formatter.dateFormat="yyyy-MM-dd HH:mm"
    for (key,name) in [("checked","Last checked"),("changed","Last changed")] {
        if let seconds=feeds[key] as? Int {
            let date=Date(timeIntervalSince1970:Double(seconds))
            display.append(name+": "+formatter.string(from:date))
            if key=="checked" && stale {
                display.append("Sources: Outdated")
                if let index=display.firstIndex(where:{$0.hasPrefix("IP ranges · ")}) {
                    display[index]="IP ranges · Outdated"
                }
            }
        }
    }
 } else if let i=display.firstIndex(where:{$0.hasPrefix("IP ranges · ") && $0.hasSuffix("Up to date")}) {
    display[i]="IP ranges · Not checked"
 }
 return display
}
// Older services and cached update results use the original status protocol.
func english(_ line:String)->String {
 var text=line
 for (a,b) in [
 ("防护正常","Protected"),("已停止","Stopped"),("暂停至","Paused until"),
 ("防护恢复异常","Resume failed"),("防护异常","Protection unavailable"),
 ("pf 状态","PF"),("自动守护","Service"),("未运行","Offline"),("运行中","Running"),
 ("物理接口覆盖及阻断规则","Interface coverage"),("：是",": All"),("：否",": Incomplete"),
 ("官方入站 IPv4 网段","IPv4 ranges"),("不完整（请重新运行 install）","Incomplete"),("完整","Complete"),
 ("物理出口 Anthropic IPv6","IPv6 protection"),("已阻断（保留局域网与链路本地）","Enabled"),
 ("未确认有效阻断","Unverified"),(" 当前路由类别"," route"),("代理隧道","Tunnel"),
 ("物理接口","Physical"),("其他接口","Other"),("不可用","Unavailable"),("未知","Unknown"),
 ("规则命中包数","Packets"),("：",": "),("网段 ·","IP ranges ·"),("软件 ·","App ·"),
 ("已是最新","Up to date"),("检查失败","Check failed"),("稍后重试","Try later"),
 ("回退失败","Rollback failed"),("恢复防护后重试","Resume first"),("应用失败","Apply failed"),
 ("已更新并验证","Updated"),("暂无发布版本","No release"),("签名校验失败","Invalid signature"),
 ("安装失败","Install failed"),("已安装","Installed")
 ] where text.contains(a) {text=text.replacingOccurrences(of:a,with:b)}
 return text
}
import SwiftUI

// Connect from the signed app itself so launchd's service can verify our audit token.
func control(_ op:String)->Bool {
    let actions=["pause","pause30","pause60","resume","restart","quit","manualstart","test","autoon","autooff"]
    guard let index=actions.firstIndex(of:op) else {return false}
    var address=sockaddr_un()
    address.sun_family=sa_family_t(AF_UNIX)
    address.sun_len=UInt8(MemoryLayout<sockaddr_un>.size)
    let path="/var/run/local.claude.control.sock"
    withUnsafeMutableBytes(of:&address.sun_path) { $0.copyBytes(from:Array(path.utf8)+[0]) }
    let fd=socket(AF_UNIX,SOCK_STREAM,0)
    guard fd>=0 else {return false}
    defer {close(fd)}
    var one:Int32=1
    guard setsockopt(fd,SOL_SOCKET,SO_NOSIGPIPE,&one,socklen_t(MemoryLayout.size(ofValue:one)))==0 else {return false}
    let connected=withUnsafePointer(to:&address) {
        $0.withMemoryRebound(to:sockaddr.self,capacity:1) {
            connect(fd,$0,socklen_t(MemoryLayout<sockaddr_un>.size))
        }
    }
    guard connected==0 else {return false}
    var code=UInt8(index), reply:UInt8=255
    var pending=pollfd(fd:fd,events:Int16(POLLIN),revents:0)
    guard write(fd,&code,1)==1 else {return false}
    while poll(&pending,1,120000)<0 && errno==EINTR {}
    return pending.revents & Int16(POLLIN) != 0 && read(fd,&reply,1)==1 && reply==0
}

class Controller:NSObject,NSApplicationDelegate,ObservableObject {
 let bar=NSStatusBar.system.statusItem(withLength:NSStatusItem.squareLength)
 let pop=NSPopover()
 @Published var rows=readStatus()
 @Published var rangeTotal=installedCount()
 @Published var operation=""
 @Published var checking=""
 @Published var feedback=""
 @Published var details=false
 @Published var testResult=""
 var busy:Bool {!operation.isEmpty}
 var progress:String {
    switch operation {
    case "quit":return "Stopping…"
    case "test":return "Testing…"
    case "restart":return "Restarting…"
    case "manualstart","resume":return "Starting…"
    case "autoon","autooff":return "Saving…"
    default:return "Working…"
    }
 }
 @Published var login:Bool?
 @Published var systemStart="Checking"
 func ctl(_ args:String...)->String?{
 let t=Process(),out=Pipe()
 t.executableURL=URL(fileURLWithPath:"/bin/launchctl")
 t.arguments=args;t.standardOutput=out;t.standardError=FileHandle.nullDevice
 do {try t.run()} catch {return nil}
 let data=out.fileHandleForReading.readDataToEndOfFile()
 t.waitUntilExit()
 return t.terminationStatus==0 ? String(decoding:data,as:UTF8.self):nil
 }
 func enabled(_ domain:String,_ id:String,_ path:String)->Bool?{
 guard let dict=NSDictionary(contentsOfFile:path),dict["Label"] as? String==id,dict["RunAtLoad"] as? Bool==true else{return nil}
 guard let listing=ctl("print-disabled",domain),listing.contains("disabled services") else{return nil}
 if let line=listing.split(separator:"\n").first(where:{$0.contains("\""+id+"\"")}) {return !line.contains("=> disabled")}
 return dict["Disabled"] as? Bool != true
 }
 var domain:String{"gui/"+String(getuid())}
 let jobs=["io.github.claude-killswitch.macos","local.claude.monitor","local.claude.update"]
 func inspect(){
 let menu=enabled(domain,"local.claude.menu",NSHomeDirectory()+"/Library/LaunchAgents/local.claude.menu.plist")
 let fm=FileManager.default
 let automatic=jobs.allSatisfy{enabled("system",$0,"/Library/LaunchDaemons/"+$0+".plist")==true}
 let manual=jobs.allSatisfy{fm.fileExists(atPath:root+"manual/"+$0+".plist") && !fm.fileExists(atPath:"/Library/LaunchDaemons/"+$0+".plist")}
 let pf=(try? String(contentsOfFile:"/etc/pf.conf",encoding:.utf8))?.components(separatedBy:"\n") ?? []
 let rule="load anchor \""+jobs[0]+"\" from \"/etc/pf.anchors/"+jobs[0]+"\""
 let on=automatic && pf.contains(rule)
 let off=manual && pf.contains("# manual "+rule) && !pf.contains(rule)
 login=menu.map{$0 && on}
 systemStart=on && menu==true ? "On" : off && menu==false ? "Off":"Out of sync"
 }
 func setLogin(_ value:Bool){
 guard !busy else{return}
 run(value ? "autoon":"autooff")
 }
 func logs(){
 if !NSWorkspace.shared.open(URL(fileURLWithPath:root+"startup.log")){feedback="No log available"}
 }
 var title:String {rows.first ?? "Connecting…"}
 var active:Bool {title=="Protected"}
 var paused:Bool {title.hasPrefix("Paused")}
 var stopped:Bool {title=="Stopped"}
 var symbol:String {active ? "checkmark.shield.fill" : paused ? "pause.circle.fill" : stopped ? "xmark.shield.fill":"exclamationmark.shield.fill"}
 func applicationDidFinishLaunching(_ n:Notification){
 bar.button?.target=self
 bar.button?.action=#selector(toggle)
 pop.behavior = .transient
 pop.contentViewController=NSHostingController(rootView:Panel(model:self))
 refresh()
 if FileManager.default.fileExists(atPath:root+"manual/"+jobs[0]+".plist"),
    ctl("print","system/"+jobs[0]) == nil {run("manualstart")}
 Timer.scheduledTimer(withTimeInterval:2,repeats:true){_ in self.refresh()}
 }
 @objc func toggle(){
 if pop.isShown {pop.performClose(nil);return}
 details=false;inspect();refresh()
 if let b=bar.button {NSApp.activate(ignoringOtherApps:true);pop.show(relativeTo:b.bounds,of:b,preferredEdge:.minY)}
 }
 func refresh(){
 let next=readStatus()
 let count=installedCount()
 if count != rangeTotal {rangeTotal=count}
 if next != rows {rows=next}
 if bar.button?.toolTip=="Anthropic Killer · "+title {return}
 let img=NSImage(systemSymbolName:symbol,accessibilityDescription:title)
 bar.button?.image=img
 bar.button?.contentTintColor=active ? nil : paused ? .systemOrange:.systemRed
 bar.button?.toolTip="Anthropic Killer · "+title
 }
 func applicationShouldTerminate(_ sender:NSApplication)->NSApplication.TerminateReply {
    guard !busy else {return .terminateCancel}
    run("quit")
    return .terminateLater
 }
 func run(_ requested:String){
 let op = requested=="restart" && FileManager.default.fileExists(atPath:root+"manual/"+jobs[0]+".plist") && ctl("print","system/"+jobs[0]) == nil ? "manualstart":requested
 guard !busy else{return}
 feedback=""
 if op=="test" {testResult=""}
 if op=="software" || op=="networks" {
    guard checking.isEmpty else{return}
    checking=op
    DispatchQueue.global().async {
        let check=Process()
        check.executableURL=URL(fileURLWithPath:root+"Request")
        check.arguments=[op]
        var code:Int32=3
        do {try check.run();check.waitUntilExit();code=check.terminationStatus} catch {}
        let status=code
        DispatchQueue.main.async {
            self.checking=""
            self.refresh()
            switch status {
            case 0: break
            case 1:
                if !self.rows.contains(where: { $0.hasPrefix(op=="software" ? "App ·" : "IP ranges ·") }) {
                    self.feedback="Check failed"
                }
            case 4: self.feedback="Update in progress"
            default: self.feedback="Updater unavailable"
            }
        }
    }
    return
 }
 operation=op
 let setting=op=="autoon" || op=="autooff"
 DispatchQueue.global().async {
 let success=control(op)
 DispatchQueue.main.async {
    self.operation=""
    self.refresh()
    if op=="quit" {
        if !success { self.feedback="Couldn’t stop protection" }
        NSApp.reply(toApplicationShouldTerminate:success)
        return
    }
    if setting {self.inspect()}
    if op=="test" {
        self.testResult=success ? "Test passed" : "Test failed"
        self.feedback=self.testResult
    } else if !success {
        self.feedback=setting ? "Settings not saved" : "Action failed"
    } else if setting && self.login != (op=="autoon") {
        self.feedback="Out of sync"
    }
 }
 }
 }
}
let app=NSApplication.shared
let controller=Controller()
app.delegate=controller
app.setActivationPolicy(.accessory)
app.run()

struct Panel: View {
    @ObservedObject var model: Controller
    var tint: Color { model.active ? .green : model.paused ? .orange : .secondary }
    var version: String { runningVersion }

    func value(_ prefix: String) -> String {
        guard let line = model.rows.first(where: { $0.hasPrefix(prefix) }) else { return "—" }
        return line.components(separatedBy: ": ").last ?? "—"
    }

    func metric(_ name: String, _ text: String) -> some View {
        VStack(spacing: 4) {
            Text(name).font(.caption).foregroundStyle(.secondary)
            Text(text).fontWeight(.medium).monospacedDigit().lineLimit(1).minimumScaleFactor(0.75)
        }.frame(maxWidth: .infinity)
    }

    func updateRow(_ key: String, _ name: String) -> some View {
        let line = model.rows.first { $0.hasPrefix(name + " ·") } ?? ""
        let raw = line.components(separatedBy: " · ").last ?? ""
        let status = raw.isEmpty ? "Not checked" : raw
        return HStack(spacing: 8) {
            Text(name)
            if key == "software" {
                Text("v" + version).font(.caption).foregroundStyle(.secondary)
            } else {
                Text(model.rangeTotal).font(.caption).monospacedDigit().foregroundStyle(.secondary)
                    .help("Unique IPv4 and IPv6 entries, including individual IPs")
            }
            Spacer()
            Text(model.checking == key ? "Checking…" : status)
                .font(.callout).foregroundStyle(.secondary).help(line)
            Button("Check") { model.run(key) }
                .controlSize(.small).disabled(!model.checking.isEmpty).accessibilityLabel("Check for " + name + " updates")
        }
    }

    var protection: some View {
        VStack(spacing: 12) {
            HStack(spacing: 10) {
                Image(systemName: model.symbol).font(.system(size: 24)).foregroundStyle(tint)
                Text(model.title).font(.system(size: 17, weight: .semibold))
                Spacer()
                if model.active {
                    Menu("Pause") {
                        Button("5 minutes") { model.run("pause") }
                        Button("30 minutes") { model.run("pause30") }
                        Button("1 hour") { model.run("pause60") }
                    }.fixedSize()
                } else {
                    Button(model.paused ? "Resume" : model.stopped ? "Start" : "Retry") {
                        model.run(model.paused || model.stopped ? "resume" : "restart")
                    }.buttonStyle(.borderedProminent)
                }
            }
            if model.active {
                VStack(spacing: 0) {
                HStack(spacing: 0) {
                    metric("IPv4", value("Anthropic IPv4"))
                    Divider()
                    metric("IPv6", value("Anthropic IPv6"))
                    Divider()
                    metric("Blocked", value("Packets"))
                }.frame(height: 36).padding(.vertical, 10)
                Divider().padding(.horizontal, 12)
                let links = model.rows.filter { $0.hasPrefix("Uplink: ") }
                VStack(spacing: 6) {
                    if links.isEmpty {
                        Text("Physical interface unavailable").foregroundStyle(.secondary)
                    }
                    if links.count > 1 && !links.contains(where: { $0.hasSuffix(" · Default") }) {
                        Text("Available uplinks").font(.caption).foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    ForEach(links, id: \.self) { link in
                        HStack(spacing: 6) {
                            Image(systemName: link.contains("Wi-Fi") ? "wifi" : "network")
                            Text(String(link.dropFirst(8))).lineLimit(1).minimumScaleFactor(0.8)
                            Spacer()
                            Image(systemName: "checkmark.shield.fill").foregroundStyle(.green)
                            Text("Protected")
                        }
                    }
                }.font(.callout).padding(.horizontal, 12).padding(.vertical, 9)
                }.background(.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 10))
            }
        }
    }

    var overview: some View {
        VStack(spacing: 13) {
            HStack {
                Text("Anthropic Killer for Mac").font(.headline)
                Spacer()
                Menu {
                    Button("Test Interfaces") { model.run("test") }.disabled(!model.active)
                    Button("Restart Protection") { model.run("restart") }
                    Divider()
                    Button("Diagnostics") { model.details = true }
                    Button("Startup Log") { model.logs() }
                    Divider()
                    Button("Stop Protection and Quit") { NSApp.terminate(nil) }
                } label: {
                    Image(systemName: "ellipsis.circle").font(.title3)
                }.menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize().accessibilityLabel("More")
            }
            protection
            Divider()
            VStack(spacing: 9) {
                Text("App weekly · IP ranges daily").font(.caption).foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                updateRow("software", "App")
                updateRow("networks", "IP ranges")
            }
            Divider()
            HStack {
                Text("Start at login")
                Spacer()
                if model.login == nil || model.systemStart == "Out of sync" {
                    Text(model.systemStart).font(.caption).foregroundStyle(.secondary)
                }
                Toggle("Start at login", isOn: Binding(get: { model.login == true }, set: model.setLogin))
                    .labelsHidden().toggleStyle(.switch).controlSize(.small).disabled(model.login == nil)
            }
            if model.busy || !model.feedback.isEmpty {
              HStack {
                if model.busy {
                    ProgressView().controlSize(.small)
                    Text(model.progress)
                } else if !model.feedback.isEmpty {
                    Text(model.feedback)
                }
            }.buttonStyle(.link).font(.callout).foregroundStyle(.secondary).frame(height: 18)
            }
        }
    }

    var diagnostics: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Button { model.details = false } label: { Label("Back", systemImage: "chevron.left") }
                    .buttonStyle(.plain)
                Spacer()
                Text("Diagnostics").font(.headline)
            }
            Divider()
            ScrollView {
                VStack(alignment: .leading, spacing: 7) {
                    ForEach(model.rows, id: \.self) { line in
                        Text(line).font(.callout).textSelection(.enabled)
                    }
                }.frame(maxWidth: .infinity, alignment: .leading)
            }.frame(height: 350)
            if !model.testResult.isEmpty { Text(model.testResult) }
            Divider()
            HStack {
                Button("Test Interfaces") { model.run("test") }.disabled(!model.active)
                Spacer()
                if model.busy { Text(model.progress).foregroundStyle(.secondary) }
            }
        }
    }

    var body: some View {
        Group {
            if model.details { diagnostics } else { overview }
        }.padding(16).frame(width: 350).fixedSize(horizontal: false, vertical: true)
            .disabled(model.busy)
    }
}
