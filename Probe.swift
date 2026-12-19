import Foundation

final class SessionRelay: @unchecked Sendable {
    let process:Process
    let port:Int
    let token:String
    let endpoint:String
    let dir:URL
    init(_ process:Process,_ port:Int,_ token:String,_ endpoint:String,_ dir:URL) {
        self.process=process; self.port=port; self.token=token; self.endpoint=endpoint; self.dir=dir
    }
    func close() {
        if process.isRunning {process.terminate()}
        try? FileManager.default.removeItem(at:dir)
    }
    deinit {close()}
    func verify() async throws -> Bool {
        guard process.isRunning else {return false}
        let sample=try await Probe.measure(port:port,token:token,quick:false,samples:1)
        return process.isRunning && !sample.0.isEmpty
    }
    func routing(paths:[String],all:Bool) throws -> Data {
        try Settings.routing(paths:paths,all:all,port:port,token:token,endpoint:endpoint)
    }
}

enum Probe {
    // The local SOCKS relay only receives traffic that matched a VPN rule.
    // Recover the hostname from an IPv6 ClientHello when the app cached an AAAA
    // answer before the IPv4-only OpenVPN session started.
    static var ipv6Fallback:[String:Any] {
        ["enable":true, "parse-pure-ip":true, "force-dns-mapping":false,
         "override-destination":true,
         "sniff":["TLS":["ports":[443]], "QUIC":["ports":[443]]],
         "skip-dst-address":["0.0.0.0/0","::1/128","fe80::/10","fc00::/7","ff00::/8"]]
    }
    static func diagnose(_ text:String, code:Int32) -> String {
        let log=text.lowercased()
        func has(_ terms:String...) -> Bool { terms.contains { log.contains($0) } }
        if has("auth_failed","authentication failed","auth failed","auth-failed","authentication rejected") {
            return "Nord rejected authentication. Use the manual service credentials from Nord Account."
        }
        if has("x509","certificate","unknown authority") { return "Certificate check failed. Do not start routing. Check the Mac clock and profile." }
        if has("address already in use","bind:") { return "Local test port unavailable. Run the test again." }
        if has("cipher","compression","unsupported","options error") { return "OpenVPN negotiation failed. The server and engine could not agree on settings." }
        if has("handshake complete") {
            if has("stack device","create openvpn stack") { return "OpenVPN connected, but its network stack failed to start." }
            if has("error reading packet","error writing packet","decrypt error","bad packet") { return "OpenVPN connected, but data transfer failed. Try TCP." }
            return "OpenVPN connected. HTTPS data transfer failed (curl \(code)). Try another transport."
        }
        if has("no such host","can't resolve","dns lookup") {return "The test destination could not be resolved."}
        if has("refused","network is unreachable","no route to host") {return "The connection was refused or unreachable. Try another port."}
        if has("timeout","deadline exceeded","timed out") || code == 28 { return "Connection timed out. Try another server or port." }
        if has("handshake","tls:","unexpected eof") {return "OpenVPN handshake failed. Try another server or port."}
        if code == 7 {return "The local test proxy did not accept a connection."}
        return "HTTPS probe failed (curl \(code)). Authentication was not confirmed."
    }

    // Only return a fixed diagnostic category. Never persist or display engine output.
    struct Result {
        let ms:Int?
        let message:String
        var relay:SessionRelay? = nil
    }
    static func winner(_ samples:[String:Int]) -> String? {
        samples.filter{$0.key.hasPrefix("us") && $0.value>0}.min { l,r in l.value == r.value ? l.key < r.key : l.value < r.value }?.key
    }
    static func check(_ config:Data, port:Int, token:String, quick:Bool=false,retain:Bool=false) async throws -> Result {
        let fm=FileManager.default
        let tmp=fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try fm.createDirectory(at:tmp,withIntermediateDirectories:false,attributes:[.posixPermissions:0o700])
        var handedOff=false
        defer { if !handedOff {try? fm.removeItem(at:tmp)} }
        var staged=config
        var endpoint=""
        if retain {
            guard var object=try JSONSerialization.jsonObject(with:config) as? [String:Any],
                  let address=(object["proxies"] as? [[String:Any]])?.first?["server"] as? String else {throw CocoaError(.fileReadCorruptFile)}
            endpoint=address
            object["port"]=nil
            object["mixed-port"]=port
            object["sniffer"]=ipv6Fallback
            object["log-level"]="warning"
            object["bind-address"]="127.0.0.1"
            object["dns"]=["enable":true,"ipv6":false,"enhanced-mode":"redir-host","nameserver":["https://1.1.1.1/dns-query#Nord"]] as [String:Any]
            staged=try JSONSerialization.data(withJSONObject:object,options:[.withoutEscapingSlashes])
        }
        try staged.write(to:tmp.appendingPathComponent("config.yaml"))
        let p=Process(), logs=Pipe()
        p.executableURL=URL(fileURLWithPath:"/bin/sh")
        p.arguments=["-c","""
        "$1" -d "$2" &
        child=$!
        trap 'kill -TERM "$child" 2>/dev/null || true; wait "$child"; exit' TERM INT HUP
        while kill -0 "$child" 2>/dev/null && kill -0 "$3" 2>/dev/null; do /bin/sleep 1; done
        kill -TERM "$child" 2>/dev/null || true
        wait "$child"
        ""","RouteSwitch",Settings.engine,tmp.path,String(ProcessInfo.processInfo.processIdentifier)]
        p.standardOutput=logs
        p.standardError=logs
        try p.run()
        let reader=Task.detached { () -> String in
            var kept=Data()
            while true {
                let bytes=logs.fileHandleForReading.availableData
                if bytes.isEmpty {break}
                kept.append(bytes)
                if kept.count>65536 { kept.removeFirst(kept.count-65536) }
            }
            return String(decoding:kept,as:UTF8.self)
        }
        defer { if !handedOff && p.isRunning {p.terminate()} }
        try await Task.sleep(nanoseconds:quick ? 600_000_000 : 900_000_000)
        guard p.isRunning else {return Result(ms:nil,message:"Local engine stopped. Check for an app or port conflict.")}
        try fm.removeItem(at:tmp.appendingPathComponent("config.yaml"))
        let (times,code)=try await measure(port:port,token:token,quick:quick,samples:3)
        if p.isRunning && !times.isEmpty {
            handedOff=retain
            return Result(ms:times.sorted()[times.count/2],message:"HTTPS passed",
                relay:retain ? SessionRelay(p,port,token,endpoint,tmp):nil)
        }
        if p.isRunning {p.terminate()}
        let log=await reader.value
        return Result(ms:nil,message:diagnose(log,code:code))
    }
    static func measure(port:Int,token:String,quick:Bool,samples:Int) async throws -> ([Int],Int32) {
        var code:Int32=0
        var times=[Int]()
        let directIP="https://1.1.1.1/cdn-cgi/trace"
        for url in [directIP,"https://www.apple.com/library/test/success.html"] {
            for attempt in 0...samples {
                try Task.checkCancellation()
                let curl=Process(), input=Pipe(), response=Pipe()
                curl.executableURL=URL(fileURLWithPath:"/usr/bin/curl")
                curl.arguments=["-q","--config","-","--noproxy","","--proxy","http://127.0.0.1:\(port)","--silent","--max-time",quick ? "7":"14","--output","/dev/null","--write-out","%{http_code} %{time_total}",url]
                curl.standardInput=input
                curl.standardOutput=response
                curl.standardError=FileHandle.nullDevice
                try curl.run()
                input.fileHandleForWriting.write(Data("proxy-user = \"probe:\(token)\"\n".utf8))
                try input.fileHandleForWriting.close()
                defer {if curl.isRunning {curl.terminate()}}
                while curl.isRunning {try await Task.sleep(nanoseconds:40_000_000)}
                let status=String(decoding:response.fileHandleForReading.readDataToEndOfFile(),as:UTF8.self)
                code=curl.terminationStatus
                let fields=status.split(separator:" ")
                guard code==0, fields.count==2, fields[0]=="200", let seconds=Double(fields[1]) else {break}
                if attempt>0 { times.append(max(1,Int((seconds*1000).rounded()))) }
            }
            if (quick && code==28) || !times.isEmpty || (code != 28 && code != 35 && code != 0) {break}
        }
        return (times,code)
    }
}

struct Trial: Sendable {
    let id:String
    let text:String?
    let result:Probe.Result
    var fatal:Bool {result.message.hasPrefix("Nord rejected") || result.message.hasPrefix("Certificate")}
}

enum Selection {
    static func plans(auto:Bool,tcp:Bool,index:Int) -> [(Bool,Int)] {
        let transports = tcp || !auto ? [tcp] : [false,true]
        let slots = auto && index == -1 ? [0,-1] : [index]
        return slots.flatMap { slot in transports.map { ($0,slot) } }
    }

    // At most three local test proxies. A slow peer cannot block a verified winner.
    static func race(_ ids:[String], run:@escaping @Sendable (String,Int) async throws -> Trial) async throws -> [Trial] {
        precondition(ids.count<=3)
        return try await withThrowingTaskGroup(of:Trial?.self) { group in
            defer {group.cancelAll()}
            let base=Int.random(in:50000...59996)
            for (i,id) in ids.enumerated() {
                group.addTask {try await run(id,base+i)}
            }
            var completed=[Trial]()
            var timer=false
            while let next=try await group.next(), let trial=next {
                completed.append(trial)
                if trial.fatal || completed.count==ids.count {break}
                if !timer && trial.result.ms != nil {
                    timer=true
                    group.addTask {
                        try await Task.sleep(nanoseconds:750_000_000)
                        return nil
                    }
                }
            }
            return completed
        }
    }
}
