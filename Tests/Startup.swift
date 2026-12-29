import Foundation
@main struct Startup {
    static func main() throws {
        let config=Probe.ipv6Fallback
        guard let skip=config["skip-dst-address"] as? [String],
              let protocols=config["sniff"] as? [String:[String:[Int]]],
              protocols["TLS"]?["ports"] == [443],protocols["QUIC"]?["ports"] == [443],
              skip.contains("0.0.0.0/0"), skip.contains("fc00::/7") else {fatalError()}
        let routing=try Settings.routing(paths:Settings.defaults,all:false,port:51234,token:"test",endpoint:"192.0.2.1")
        let obj=try JSONSerialization.jsonObject(with:routing) as! [String:Any]
        precondition(obj["sniffer"] == nil)
        precondition(obj["ipv6"] as? Bool == false)
        precondition((obj["dns"] as? [String:Any])?["ipv6"] as? Bool == false)
        precondition((obj["tun"] as? [String:Any])?["inet6-address"] == nil)
        precondition((obj["rules"] as? [String])?.last == "MATCH,DIRECT")
        try FileHandle.standardOutput.write(contentsOf:JSONSerialization.data(withJSONObject:config))
    }
}
