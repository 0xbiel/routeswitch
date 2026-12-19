import Foundation
@main struct RelayTests {
 static func main() async throws {
    let port=Int.random(in:50000...55000), token=UUID().uuidString
    let data=try Settings.make("us5829",user:"test",password:"test",all:false,port:port,token:token,tcp:true)
    var obj=try JSONSerialization.jsonObject(with:data) as! [String:Any]
    obj["rules"]=["MATCH,DIRECT"]
    var mock=(obj["proxies"] as! [[String:Any]])[0]
    mock["server"]="127.0.0.1"
    mock["port"]=port+1
    obj["proxies"]=[mock]
    let result=try await Probe.check(JSONSerialization.data(withJSONObject:obj),port:port,token:token,retain:true)
    guard let relay=result.relay else {print(result.message);exit(1)}
    defer {relay.close()}
    let ok=try await relay.verify()
    precondition(ok)
    for all in [true,false] {
        let config=try relay.routing(paths:Settings.defaults,all:all)
        var routing=try JSONSerialization.jsonObject(with:config) as! [String:Any]
        let rules=try Settings.rules(Settings.defaults,all:all)
        precondition(routing["rules"] as? [String]==rules)
        precondition((routing["tun"] as? [String:Any])?["route-exclude-address"] as? [String]==["127.0.0.1/32"])
        let dir=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at:dir,withIntermediateDirectories:true)
        defer {try? FileManager.default.removeItem(at:dir)}
        try config.write(to:dir.appendingPathComponent("config.yaml"))
        let p=Process()
        p.executableURL=URL(fileURLWithPath:Settings.engine)
        p.arguments=["-t","-d",dir.path]
        try p.run()
        p.waitUntilExit()
        precondition(p.terminationStatus==0)
        if all {
            routing["tun"]=nil
            routing["port"]=port+2
            routing["authentication"]=["probe:"+token]
            let check=try await Probe.check(JSONSerialization.data(withJSONObject:routing,options:[.withoutEscapingSlashes]),port:port+2,token:token)
            guard check.ms != nil else {print(check.message);exit(1)}
        }
    }
    print("Relay HTTPS, session reuse and routing configurations passed")
 }
}
