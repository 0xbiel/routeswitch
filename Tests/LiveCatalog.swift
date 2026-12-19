import Foundation
@main struct Live {
 static func main() async throws {
  for tcp in [false,true] {
   let all=try await Catalog.live(tcp:tcp)
   let few=Catalog.shortlist(all)
   print(tcp ? "TCP":"UDP",all.count,Set(all.map(\.city)).count,few.map{$0.city+" "+$0.id})
   precondition(Set(few.map(\.city)).count==6)
   precondition(Probe.winner([few[1].id:190,few[3].id:139,"es145":20])==few[3].id)
   for s in few {
    let text=try await Catalog.profile(s.id,tcp:tcp)
    var destination=""
    for index in [-1,0] { for mode in 0...2 {
     let data=try Settings.make(s.id,user:"placeholder",password:"placeholder",all:mode==1,port:mode==0 ? 38157:nil,token:"test",tcp:tcp,index:index,downloaded:text)
     let obj=try JSONSerialization.jsonObject(with:data) as! [String:Any]
     let proxy=(obj["proxies"] as! [[String:Any]])[0]
     let host=proxy["server"] as! String
     if mode==0 {destination=host}
     precondition(destination==host && text.contains("remote "+host+" 1231"))
     precondition(proxy["port"] as? Int == (index==0 ? 1231 : (tcp ? 443:1194)))
     precondition(proxy["proto"] as? String == (tcp ? "tcp":"udp"))
     let dir=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
     try FileManager.default.createDirectory(at:dir,withIntermediateDirectories:true)
     defer {try? FileManager.default.removeItem(at:dir)}
     try data.write(to:dir.appendingPathComponent("config.yaml"))
     let p=Process()
     p.executableURL=URL(fileURLWithPath:Settings.engine)
     p.arguments=["-t","-d",dir.path]
     p.standardOutput=FileHandle.nullDevice
     try p.run()
     p.waitUntilExit()
     precondition(p.terminationStatus==0)
    }}
   }
  }
  print("72 live-profile checks passed")
 }
}
