import Foundation
import ServiceManagement

final class RouterClient {
    let connection=NSXPCConnection(machServiceName:RoutingService.name,options:.privileged)
    init() {
        connection.remoteObjectInterface=NSXPCInterface(with:RouteControl.self)
        connection.setCodeSigningRequirement(RoutingService.requirement(RoutingService.name))
        connection.resume()
    }
    deinit {connection.invalidate()}
    func call(_ send:@escaping (RouteControl,@escaping (Bool)->Void)->Void) async throws -> Bool {
        try await withCheckedThrowingContinuation { continuation in
            let proxy=connection.remoteObjectProxyWithErrorHandler { _ in
                continuation.resume(throwing:Failure("Could not reach the routing helper. Check Login Items or remove and set up the helper again."))
            }
            guard let remote=proxy as? RouteControl else {
                continuation.resume(throwing:Failure("Routing helper unavailable."));return
            }
            send(remote){continuation.resume(returning:$0)}
        }
    }
    func begin(_ request:RoutingRequest) async throws -> Bool {
        let data=try JSONEncoder().encode(request)
        return try await call { $0.begin(data,reply:$1) }
    }
    func running() async throws -> Bool {try await call { $0.running($1) }}
    func change(_ mode:Bool) async throws -> Bool {try await call { $0.change(mode,reply:$1) }}
}

@MainActor extension Engine {
    var service:SMAppService {SMAppService.daemon(plistName:RoutingService.plist)}
    func setupRouter() {
        do {
            if service.status != .enabled && service.status != .requiresApproval {try service.register()}
            helperState=service.status
            switch helperState {
            case .enabled: status="Routing helper approved."
            case .requiresApproval:
                reportIssue("Allow RouteSwitch in Login Items & Extensions, then return to RouteSwitch.")
                SMAppService.openSystemSettingsLoginItems()
            default: reportIssue("macOS couldn’t find the routing helper. Check the installed app.")
            }
        } catch {
            helperState=service.status
            reportIssue("Routing helper setup failed. "+error.localizedDescription+" ("+String((error as NSError).code)+")")
        }
    }
    func removeRouter() async {
        guard !active && !busy else {return}
        busy=true
        status="Removing the routing helper…"
        defer {busy=false;helperState=service.status}
        do {try await service.unregister();status="Routing helper removed."}
        catch {reportIssue(error.localizedDescription)}
    }
    func refreshRouter() {
        let previous=helperState
        helperState=service.status
        if previous != .enabled && helperState == .enabled && !busy && !active {status="Routing helper approved."}
    }
}
