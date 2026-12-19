import Foundation
enum Settings {
    static let defaults = ["/Applications/ChatGPT.app", NSHomeDirectory()+"/.codex/skydive/Skydive.app"]
    static func rules(_ paths:[String], all:Bool) throws -> [String] {
        if all {return ["MATCH,Nord"]}
        var result=[String]()
        for path in Set(paths).sorted() {
            guard path.hasPrefix("/"), path.hasSuffix(".app"), !path.contains(","), path.rangeOfCharacter(from:.controlCharacters)==nil else {throw CocoaError(.fileReadInvalidFileName)}
            let literal=NSRegularExpression.escapedPattern(for:path).replacingOccurrences(of:"\\/",with:"/")
            result.append("PROCESS-PATH-REGEX,^"+literal+"/.*,Nord")
        }
        return result+["MATCH,DIRECT"]
    }
    static let servers = ["us8379","us5829","us14363","es145"]
    static let engine = "/opt/homebrew/bin/mihomo"
    static let digest = "2525882c735ed2cb5303b1bab851a93339bc0cccfffd73e17ab4d0597d67b32c"
    static func port(_ tcp:Bool,_ index:Int)->Int { index == -1 ? (tcp ? 443:1194) : 1231+index }
    static func make(_ profile:String, user:String, password:String, all:Bool, port:Int? = nil, token:String = "", tcp:Bool = false, index:Int = 0, paths:[String] = defaults, downloaded:String? = nil) throws -> Data {
        let text:String
        if let downloaded {
            guard Catalog.validID(profile) else {throw Catalog.Issue.invalidProfile}
            text=downloaded
        } else {
            guard servers.contains(profile), let file = Bundle.main.url(forResource: profile + (tcp ? "-tcp" : ""), withExtension: "ovpn") else { throw CocoaError(.fileNoSuchFile) }
            text = try String(contentsOf:file,encoding:.utf8)
        }
        func block(_ tag:String) throws -> String {
            guard let start = text.range(of:"<\(tag)>"), let end = text.range(of:"</\(tag)>"), start.upperBound < end.lowerBound else { throw CocoaError(.fileReadCorruptFile) }
            return text[start.upperBound..<end.lowerBound].trimmingCharacters(in:.whitespacesAndNewlines)
        }
        let remotes = text.split(separator:"\n").filter{$0.hasPrefix("remote ")}
        let slot=index == -1 ? 0:index
        guard remotes.indices.contains(slot), text.contains(tcp ? "proto tcp" : "proto udp") else { throw CocoaError(.fileReadCorruptFile) }
        let remote=remotes[slot].split(separator:" ")
        guard remote.count == 3, let number = Int(remote[2]), text.contains("verify-x509-name CN=\(profile).nordvpn.com") else { throw CocoaError(.fileReadCorruptFile) }
        if downloaded != nil {
            var addr=in_addr()
            guard inet_pton(AF_INET,String(remote[1]),&addr)==1, number==1231+slot,
                  let file=Bundle.main.url(forResource:"us8379",withExtension:"ovpn") else {throw Catalog.Issue.invalidProfile}
            let reference=try String(contentsOf:file,encoding:.utf8)
            let ca=try block("ca")
            guard reference.contains(ca), ca.hasPrefix("-----BEGIN CERTIFICATE-----"),ca.hasSuffix("-----END CERTIFICATE-----") else {throw Catalog.Issue.invalidProfile}
        }
        // Mihomo 1.19.34 uses "yes" for the uncompressed 0xFA header required by
        // OpenVPN comp-lzo no. Its pinned writer does not compress the payload.
        let vpn:[String:Any] = ["name":"Nord","type":"openvpn","server":String(remote[1]),"port":index == -1 ? (tcp ? 443:1194):number,"proto":tcp ? "tcp" : "udp","username":user,"password":password,"ca":try block("ca"),"tls-auth":try block("tls-auth"),"key-direction":"1","cipher":"AES-256-CBC","auth":"SHA512","comp-lzo":"yes","data-ciphers":["AES-256-GCM","AES-128-GCM","AES-256-CBC"],"ip-stack":["mode":"gvisor"],"udp":true,"ip-version":"ipv4","mtu":1280]
        let rules = try rules(paths,all:all)
        var c:[String:Any] = ["mode":"rule","log-level":"error","find-process-mode":"always","ipv6":true,"proxies":[vpn],"rules":rules,"profile":["store-selected":false]]
        if let port {
            c["port"] = port
            c["allow-lan"] = false
            c["authentication"] = ["probe:"+token]
            c["log-level"] = "debug"
            c["rules"] = ["MATCH,Nord"]
        } else {
            try configureTunnel(&c,all:all,endpoint:nil)
        }
        return try JSONSerialization.data(withJSONObject:c,options:[.sortedKeys,.withoutEscapingSlashes])
    }

    static func routing(paths:[String],all:Bool,port:Int,token:String,endpoint:String) throws -> Data {
        let proxy:[String:Any]=["name":"Nord","type":"socks5","server":"127.0.0.1","port":port,
                                "username":"probe","password":token,"udp":true]
        var c:[String:Any]=["mode":"rule","log-level":"error","find-process-mode":"always",
                            "ipv6":true,"proxies":[proxy],"rules":try rules(paths,all:all)]
        try configureTunnel(&c,all:all,endpoint:endpoint)
        return try JSONSerialization.data(withJSONObject:c,options:[.sortedKeys,.withoutEscapingSlashes])
    }
    private static func configureTunnel(_ c:inout [String:Any],all:Bool,endpoint:String?) throws {
        var tun:[String:Any] = ["enable":true,"stack":"mixed","auto-route":true,"auto-detect-interface":true,"mtu":1400,"inet6-address":["fdfe:dcba:9876::1/126"]] as [String:Any]
        // Keep the virtual address pool intact when the supervisor reloads the rules.
        // Selected resolves directly. Only process matches use the VPN for traffic.
        tun["dns-hijack"] = ["any:53","tcp://any:53"]
        let resolver = all ? "https://1.1.1.1/dns-query#Nord" : "https://1.1.1.1/dns-query#DIRECT"
        c["dns"] = ["enable":true,"ipv6":true,"enhanced-mode":"fake-ip",
                "nameserver":[resolver],"fake-ip-filter":["*.local","localhost"]] as [String:Any]
        c["profile"] = ["store-selected":false,"store-fake-ip":true]
        if let endpoint {
            var addr=in_addr()
            guard inet_pton(AF_INET,endpoint,&addr)==1 else {throw Catalog.Issue.invalidProfile}
            tun["route-exclude-address"]=[endpoint+"/32"]
        }
        c["tun"]=tun
    }
}
