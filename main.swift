import Cocoa
let root="/var/db/local.claude.menu/"
let file=root+"status"
func readStatus()->[String]{
 let time=(try? FileManager.default.attributesOfItem(atPath:file)[.modificationDate]) as? Date
 guard let t=time, t.timeIntervalSinceNow > -35,let raw=try? String(contentsOfFile:file,encoding:.utf8) else{return ["连接中…"]}
 var rows=raw.components(separatedBy:"\n").filter{!$0.isEmpty}
 for key in ["software","networks"] {
 if let line=try? String(contentsOfFile:root+key+".result",encoding:.utf8){rows.append(line.trimmingCharacters(in:.whitespacesAndNewlines))}
 }
 rows.append("更新于 "+DateFormatter.localizedString(from:t,dateStyle:.none,timeStyle:.medium))
 return rows
}
import SwiftUI

class Controller:NSObject,NSApplicationDelegate,ObservableObject {
 let bar=NSStatusBar.system.statusItem(withLength:NSStatusItem.squareLength)
 let pop=NSPopover()
 @Published var rows=readStatus()
 @Published var operation=""
 @Published var checking=""
 @Published var feedback=""
 @Published var details=false
 @Published var testResult=""
 var busy:Bool {!operation.isEmpty}
 var progress:String {
    switch operation {
    case "test":return "测试中…"
    case "restart":return "重启中…"
    case "manualstart","resume":return "启动中…"
    case "autoon","autooff":return "保存中…"
    default:return "处理中…"
    }
 }
 @Published var login:Bool?
 @Published var systemStart="检测中"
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
 systemStart=on && menu==true ? "已启用" : off && menu==false ? "已禁用":"设置未同步"
 }
 func setLogin(_ value:Bool){
 guard !busy else{return}
 run(value ? "autoon":"autooff")
 }
 func logs(){
 if !NSWorkspace.shared.open(URL(fileURLWithPath:root+"startup.log")){feedback="暂无日志"}
 }
 var title:String {rows.first ?? "连接中…"}
 var active:Bool {title=="防护正常"}
 var paused:Bool {title.hasPrefix("暂停")}
 var stopped:Bool {title=="已停止"}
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
 if next != rows {rows=next}
 if bar.button?.toolTip=="Anthropic Killer · "+title {return}
 let img=NSImage(systemSymbolName:symbol,accessibilityDescription:title)
 bar.button?.image=img
 bar.button?.contentTintColor=active ? nil : paused ? .systemOrange:.systemRed
 bar.button?.toolTip="Anthropic Killer · "+title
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
                if !self.rows.contains(where: { $0.hasPrefix(op=="software" ? "软件 ·" : "网段 ·") }) {
                    self.feedback="检查失败"
                }
            case 4: self.feedback="更新中，稍后重试"
            default: self.feedback="更新服务不可用"
            }
        }
    }
    return
 }
 operation=op
 let setting=op=="autoon" || op=="autooff"
 let command=setting ? op+" "+String(getuid()):op
 DispatchQueue.global().async{
 let task=Process(),p=Pipe()
 task.executableURL=URL(fileURLWithPath:"/usr/bin/osascript")
 task.arguments=["-e","do shell script \"/bin/bash "+root+"monitor "+command+" 2>&1\" with administrator privileges"]
 task.standardOutput=p;task.standardError=p
 var text="",ok=false
 do{try task.run();text=String(decoding:p.fileHandleForReading.readDataToEndOfFile(),as:UTF8.self);task.waitUntilExit();ok=task.terminationStatus==0}catch{text=error.localizedDescription}
 let result=text,success=ok
 DispatchQueue.main.async {
    self.operation=""
    self.refresh()
    if setting {self.inspect()}
    if result.contains("(-128)") {return}
    if op=="test" {
        self.testResult=success ? "网卡测试通过" : "网卡测试未通过"
        self.feedback=self.testResult
    } else if !success {
        if result.contains("正在更新") || result.contains("更新正在进行") {
            self.feedback="更新中，稍后重试"
        } else {
            self.feedback=setting ? "设置未保存" : "操作失败"
        }
    } else if setting && self.login != (op=="autoon") {
        self.feedback="设置未同步"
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
    var version: String { Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "—" }

    func value(_ prefix: String) -> String {
        guard let line = model.rows.first(where: { $0.hasPrefix(prefix) }) else { return "—" }
        return String(line.split(separator: "：").last ?? "—")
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
        let status = raw.isEmpty ? "未检查" : raw
        return HStack(spacing: 8) {
            Text(name)
            if key == "software" { Text("v" + version).font(.caption).foregroundStyle(.secondary) }
            Spacer()
            Text(model.checking == key ? "检查中…" : status)
                .font(.callout).foregroundStyle(.secondary).help(line)
            Button("检查") { model.run(key) }
                .controlSize(.small).disabled(!model.checking.isEmpty).accessibilityLabel("检查" + name + "更新")
        }
    }

    var protection: some View {
        VStack(spacing: 12) {
            HStack(spacing: 10) {
                Image(systemName: model.symbol).font(.system(size: 24)).foregroundStyle(tint)
                Text(model.title).font(.system(size: 17, weight: .semibold))
                Spacer()
                if model.active {
                    Menu("暂停") {
                        Button("5 分钟") { model.run("pause") }
                        Button("30 分钟") { model.run("pause30") }
                        Button("1 小时") { model.run("pause60") }
                    }.fixedSize()
                } else {
                    Button(model.paused ? "恢复" : model.stopped ? "开启" : "重试") {
                        model.run(model.paused || model.stopped ? "resume" : "restart")
                    }.buttonStyle(.borderedProminent)
                }
            }
            if model.active {
                HStack(spacing: 0) {
                    metric("IPv4", value("Anthropic IPv4"))
                    Divider()
                    metric("IPv6", value("Anthropic IPv6"))
                    Divider()
                    metric("拦截包数", value("规则命中"))
                }.frame(height: 36).padding(.vertical, 10)
                    .background(.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 10))
            }
        }
    }

    var overview: some View {
        VStack(spacing: 13) {
            HStack {
                Text("Anthropic Killer for Mac").font(.headline)
                Spacer()
                Menu {
                    Button("测试网卡") { model.run("test") }.disabled(!model.active)
                    Button("重启防护") { model.run("restart") }
                    if model.active {
                        Button("停止防护", role: .destructive) { model.run("stop") }
                    }
                    Divider()
                    Button("退出菜单栏") { NSApp.terminate(nil) }
                } label: {
                    Image(systemName: "ellipsis.circle").font(.title3)
                }.menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize().accessibilityLabel("更多")
            }
            protection
            Divider()
            VStack(spacing: 9) {
                Text("每周自动更新").font(.caption).foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                updateRow("software", "软件")
                updateRow("networks", "网段")
            }
            Divider()
            HStack {
                Text("登录时自动启动")
                Spacer()
                if model.login == nil || model.systemStart == "设置未同步" {
                    Text(model.systemStart).font(.caption).foregroundStyle(.secondary)
                }
                Toggle("登录时自动启动", isOn: Binding(get: { model.login == true }, set: model.setLogin))
                    .labelsHidden().toggleStyle(.switch).controlSize(.small).disabled(model.login == nil)
            }
            HStack {
                Button("诊断") { model.details = true }
                Button("启动日志") { model.logs() }
                Spacer()
                if model.busy {
                    ProgressView().controlSize(.small)
                    Text(model.progress)
                } else if !model.feedback.isEmpty {
                    Text(model.feedback)
                }
            }.buttonStyle(.link).font(.callout).foregroundStyle(.secondary).frame(height: 18)
        }
    }

    var diagnostics: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Button { model.details = false } label: { Label("返回", systemImage: "chevron.left") }
                    .buttonStyle(.plain)
                Spacer()
                Text("诊断").font(.headline)
            }
            Divider()
            ForEach(model.rows, id: \.self) { line in
                Text(line).font(.callout).textSelection(.enabled)
            }
            if !model.testResult.isEmpty { Text(model.testResult) }
            Divider()
            HStack {
                Button("测试网卡") { model.run("test") }.disabled(!model.active)
                Spacer()
                if model.busy { Text(model.progress).foregroundStyle(.secondary) }
            }
        }
    }

    var body: some View {
        Group {
            if model.details { diagnostics } else { overview }
        }.padding(16).frame(width: 330).fixedSize(horizontal: false, vertical: true)
            .disabled(model.busy)
    }
}
