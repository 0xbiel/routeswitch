import Foundation
@main struct Tests {
 static func main() throws {
    let custom = try Settings.rules(["/Applications/My (Test)+.app","/Applications/My (Test)+.app"],all:false)
    precondition(custom.count==2 && custom.last=="MATCH,DIRECT")
    let expr=String(custom[0].split(separator:",")[1])
    precondition("/Applications/My (Test)+.app/Contents/MacOS/App".range(of:expr,options:.regularExpression) != nil)
    precondition("/Applications/My (Test)+.app-other/Contents/MacOS/App".range(of:expr,options:.regularExpression)==nil)
    let empty=try Settings.rules([],all:false)
    precondition(empty==["MATCH,DIRECT"])
    precondition((try? Settings.rules(["/Applications/a,b.app"],all:false))==nil)
    for s in Settings.servers {
        for tcp in [true,false] { for index in -1...3 { for mode in 0...2 {
            let data = try Settings.make(s,user:"test",password:"test",all:mode==1,port:mode==2 ? 39412:nil,token:"test",tcp:tcp,index:index)
            let obj = try JSONSerialization.jsonObject(with:data) as! [String:Any]
            precondition(obj["ipv6"] as? Bool == false)
            let rules = obj["rules"] as! [String]
            if mode != 0 { precondition(rules==["MATCH,Nord"]) }
            else {
                precondition(rules.count==3 && rules.last=="MATCH,DIRECT")
                precondition(rules.allSatisfy{!$0.contains("DOMAIN")})
                let regex = rules.prefix(2).map { String($0.split(separator:",")[1]) }
                func selected(_ path:String) -> Bool { regex.contains{path.range(of:$0,options:.regularExpression) != nil} }
                precondition(selected("/Applications/ChatGPT.app/Contents/MacOS/ChatGPT"))
                precondition(selected("/Applications/ChatGPT.app/Contents/Resources/codex-cli/CodexCLI.app/Contents/MacOS/codex"))
                precondition(selected(NSHomeDirectory()+"/.codex/skydive/Skydive.app/Contents/MacOS/Skydive"))
                precondition(selected(NSHomeDirectory()+"/.codex/skydive/Skydive.app/Contents/SharedSupport/SkydiveHelper.app/Contents/MacOS/SkydiveHelper"))
                for other in ["","/Applications/Zen.app/Contents/MacOS/zen","/opt/homebrew/bin/codex","/Applications/ChatGPT.app.backup/Test","/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"] {
                    precondition(!selected(other))
                }
            }
            if mode != 2 {
                let dns=obj["dns"] as! [String:Any]
                precondition(dns["enhanced-mode"] as? String == "fake-ip")
                precondition(dns["ipv6"] as? Bool == false)
                precondition(dns["nameserver"] as? [String] == ["https://1.1.1.1/dns-query#" + (mode==0 ? "DIRECT":"Nord")])
                precondition((obj["tun"] as? [String:Any])?["dns-hijack"] as? [String] == ["any:53","tcp://any:53"])
                precondition((obj["tun"] as? [String:Any])?["inet6-address"] == nil)
                precondition((obj["profile"] as? [String:Bool])?["store-fake-ip"] == true)
            } else {precondition(obj["dns"] == nil)}
            let proxy=(obj["proxies"] as! [[String:Any]])[0]
            if index == -1 {precondition(proxy["port"] as? Int == (tcp ? 443:1194))}
            else {precondition(proxy["port"] as? Int == 1231+index)}
            precondition(proxy["comp-lzo"] as? String=="yes")
            precondition((proxy["ip-stack"] as? [String:String])?["mode"]=="gvisor")
            precondition(proxy["proto"] as? String == (tcp ? "tcp":"udp"))
            precondition((obj["tun"] == nil) == (mode==2))
            let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            try FileManager.default.createDirectory(at:dir,withIntermediateDirectories:true)
            defer {try? FileManager.default.removeItem(at:dir)}
            try data.write(to:dir.appendingPathComponent("config.yaml"))
            let p = Process()
            p.executableURL=URL(fileURLWithPath:Settings.engine)
            p.arguments=["-t","-d",dir.path]
            try p.run()
            p.waitUntilExit()
            precondition(p.terminationStatus==0)
        }
    }
    }}
    print("120 configurations passed")
 }
}
