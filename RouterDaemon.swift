import Foundation
import CryptoKit

private let queue=DispatchQueue(label:"RouteSwitch.controller")

private func consoleUser(_ uid:uid_t)->Bool {
    var info=stat()
    return uid != 0 && stat("/dev/console",&info)==0 && info.st_uid==uid
}

// The OpenVPN upstream is IPv4-only. A broken or absent IPv6 path otherwise
// leaves IPv6 connections hanging after DNS returns AAAA records. Rejecting
// off-link IPv6 makes connect fail immediately so clients fall back to IPv4.
private final class IPv6Suppression {
    private static let prefixes=["::/1","8000::/1"]
    private var installed=[String]()
    init() {
        for prefix in Self.prefixes where Self.run(["-n","add","-inet6",prefix,"::1","-reject"]) {
            installed.append(prefix)
        }
    }
    func restore() {
        for prefix in installed {_ = Self.run(["-n","delete","-inet6",prefix])}
        installed=[]
    }
    @discardableResult
    private static func run(_ arguments:[String]) -> Bool {
        let command=Process()
        command.executableURL=URL(fileURLWithPath:"/sbin/route")
        command.arguments=arguments
        command.standardInput=FileHandle.nullDevice
        command.standardOutput=FileHandle.nullDevice
        command.standardError=FileHandle.nullDevice
        do {
            try command.run()
            command.waitUntilExit()
            return command.terminationStatus==0
        } catch {return false}
    }
}

private final class Tunnel {
    private let folder=URL(fileURLWithPath:"/private/var/run/routeswitch."+UUID().uuidString)
    private let child=Process()
    private let request:RoutingRequest
    private var config:URL {folder.appendingPathComponent("config.yaml")}
    private var ipv6:IPv6Suppression?
    var running:Bool {child.isRunning}

    init(_ input:RoutingRequest) throws {
        request=input
        let data=try input.configuration(input.all)
        let fd=open(Settings.engine,O_RDONLY|O_NONBLOCK|O_CLOEXEC)
        guard fd>=0 else {throw CocoaError(.fileNoSuchFile)}
        let handle=FileHandle(fileDescriptor:fd,closeOnDealloc:true)
        defer {try? handle.close()}
        var info=stat()
        guard fstat(fd,&info)==0,info.st_mode & S_IFMT == S_IFREG,
              info.st_size>0, info.st_size<100_000_000,
              let bytes=try handle.read(upToCount:Int(info.st_size)),
              SHA256.hash(data:bytes).map({String(format:"%02x",$0)}).joined()==Settings.digest
        else {throw CocoaError(.fileReadCorruptFile)}
        guard mkdir(folder.path,0o700)==0 else {throw CocoaError(.fileWriteUnknown)}
        do {
            let engine=folder.appendingPathComponent("engine")
            try bytes.write(to:engine,options:.withoutOverwriting)
            guard chmod(engine.path,0o700)==0 else {throw CocoaError(.fileWriteUnknown)}
            try data.write(to:config)
            child.executableURL=engine
            child.currentDirectoryURL=folder
            child.arguments=["-d",folder.path]
            child.environment=["PATH":"/usr/bin:/bin:/usr/sbin:/sbin","HOME":folder.path]
            child.standardInput=FileHandle.nullDevice
            child.standardOutput=FileHandle.nullDevice
            child.standardError=FileHandle.nullDevice
            try child.run()
            Thread.sleep(forTimeInterval:0.8)
            guard running else {throw CocoaError(.executableLoad)}
            ipv6=IPv6Suppression()
            refreshDNS()
        } catch {ipv6?.restore();ipv6=nil;try? FileManager.default.removeItem(at:folder);throw error}
    }
    private func refreshDNS() {
        for (path,args) in [("/usr/bin/dscacheutil",["-flushcache"]),("/usr/bin/killall",["-HUP","mDNSResponder"])] {
            let command=Process()
            command.executableURL=URL(fileURLWithPath:path)
            command.arguments=args
            if (try? command.run()) != nil { command.waitUntilExit() }
        }
    }
    func update(_ all:Bool) throws -> Bool {
        guard running else {return false}
        try request.configuration(all).write(to:config,options:.atomic)
        return kill(child.processIdentifier,SIGHUP)==0
    }
    func stop() {
        if running { child.terminate(); child.waitUntilExit() }
        ipv6?.restore();ipv6=nil
        try? FileManager.default.removeItem(at:folder)
        refreshDNS()
    }
}

// One lease per signed XPC connection. Losing the connection ends its tunnel.
private final class Lease:NSObject,RouteControl {
    private static var owner:Lease?
    private var tunnel:Tunnel?
    private var closed=false
    let uid:uid_t
    init(_ uid:uid_t){self.uid=uid}
    func begin(_ data:Data,reply:@escaping (Bool)->Void) {
        queue.async {
            guard !self.closed, Self.owner==nil, consoleUser(self.uid),data.count<=524288,
                  let request=try? JSONDecoder().decode(RoutingRequest.self,from:data),
                  let tunnel=try? Tunnel(request) else {reply(false);return}
            self.tunnel=tunnel
            Self.owner=self
            reply(true)
        }
    }
    func change(_ all:Bool,reply:@escaping (Bool)->Void) {
        queue.async {reply(consoleUser(self.uid) && (try? self.tunnel?.update(all))==true)}
    }
    func running(_ reply:@escaping (Bool)->Void) {
        queue.async {reply(self.tunnel?.running==true && consoleUser(self.uid))}
    }
    func close() {
        queue.async {
            self.closed=true
            if Self.owner === self {self.tunnel?.stop();self.tunnel=nil;Self.owner=nil}
        }
    }
}

@main final class RouterDaemon:NSObject,NSXPCListenerDelegate {
    func listener(_ listener:NSXPCListener, shouldAcceptNewConnection connection:NSXPCConnection)->Bool {
        let uid=connection.effectiveUserIdentifier
        guard consoleUser(uid) else {return false}
        connection.setCodeSigningRequirement(RoutingService.requirement("local.biel.RouteSwitchFree"))
        let lease=Lease(uid)
        connection.exportedInterface=NSXPCInterface(with:RouteControl.self)
        connection.exportedObject=lease
        connection.invalidationHandler={lease.close()}
        connection.interruptionHandler={lease.close()}
        connection.resume()
        return true
    }
    static func main() {
        guard geteuid()==0 else {return}
        umask(0o077)
        let delegate=RouterDaemon()
        let listener=NSXPCListener(machServiceName:RoutingService.name)
        listener.delegate=delegate
        listener.resume()
        withExtendedLifetime((listener,delegate)){RunLoop.main.run()}
    }
}
