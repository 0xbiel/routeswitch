import ServiceManagement
import Foundation
import CryptoKit
import SwiftUI

struct Failure: LocalizedError {
    let message:String
    init(_ text:String) { message = text }
    var errorDescription:String? { message }
}
func digest(_ data:Data) -> String { SHA256.hash(data:data).map{String(format:"%02x",$0)}.joined() }

@MainActor final class Engine: ObservableObject {
    @Published var paths = UserDefaults.standard.stringArray(forKey:"AppPaths") ?? Settings.defaults {
        didSet { UserDefaults.standard.set(paths,forKey:"AppPaths") }
    }
    @Published var tcp = false
    @Published var index = -1
    @Published var user = "" {didSet { if user != oldValue {credentialsChanged()} }}
    @Published var password = "" {didSet { if password != oldValue {credentialsChanged()} }}
    @Published var saved=false
    @Published var vaultNotice="Save & test stores both fields in Keychain."
    @Published var attempts=[String]()
    private let vault:LoginVault
    init(vault:LoginVault=LoginVault()) {
        self.vault=vault
        do {
            if let login=try vault.read() {
                user=login.username
                password=login.password
                saved=true
                vaultNotice="Loaded from Keychain"
            }
        } catch {vaultNotice=error.localizedDescription}
    }
    private func credentialsChanged() {
        saved=false
        vaultNotice="Changes will be saved when you test."
        reset()
    }
    @discardableResult func remember() -> Bool {
        guard readyToTest else {return false}
        do {
            let item=ServiceLogin(user,password)
            try vault.save(item)
            saved=true
            vaultNotice="Saved in Keychain"
            return true
        } catch {vaultNotice=error.localizedDescription;return false}
    }
    func forget() {
        guard !active && !busy else {return}
        do {
            try vault.forget()
            user=""
            password=""
            saved=false
            reset()
            vaultNotice="Removed from Keychain"
        } catch {vaultNotice=error.localizedDescription}
    }
    @Published var profile = "auto" {didSet { if profile != oldValue {reset()} }}
    @Published var destinations=Destinations()
    @Published var favorites=UserDefaults.standard.stringArray(forKey:"FavoriteLocations") ?? [String]() {
        didSet {UserDefaults.standard.set(favorites,forKey:"FavoriteLocations")}
    }
    @Published var recents=UserDefaults.standard.stringArray(forKey:"RecentLocations") ?? [String]() {
        didSet {UserDefaults.standard.set(recents,forKey:"RecentLocations")}
    }
    @Published var directoryError=false
    private var loadedTCP:Bool?
    var automatic:Bool {profile=="auto" || profile.contains(":")}
    var awaitingChoice:Bool {automatic && winner==nil}
    var selectedNode:VPNNode? {destinations.node(server)}
    func titleFor(_ id:String)->String {
        if id=="auto" {return "Fastest US"}
        if let n=destinations.node(id) {
            return id.hasPrefix("country:") ? n.country:n.city
        }
        return id=="es145" ? "Madrid":Settings.servers.contains(id) ? "New York":id.uppercased()
    }
    var countryName:String {selectedNode?.country ?? (server=="es145" ? "Spain":"United States")}
    var focusPoint:GeoPoint? {
        guard server != "auto" else {return nil}
        if let n=selectedNode {return GeoPoint(n.longitude,n.latitude)}
        return Atlas.cities[titleFor(server)].map{GeoPoint($0.0,$0.1)}
    }
    @Published var loading=false
    @Published var tested=[String]()
    @Published var usedTCP:Bool?
    @Published var usedIndex:Int?
    var effectiveIndex:Int {usedIndex ?? index}
    private var relay:SessionRelay?
    private var expiry:Task<Void,Never>?
    var poolLabel:String {
        if let count=destinations.groups[profile]?.count {return count.formatted()+(count==1 ? " server":" servers")}
        return loading ? "Updating…":"Automatic"
    }
    var catalogSummary:String {poolLabel+" · Tests up to 3 at once"}
    func city(_ id:String)->String {titleFor(id)}
    func refresh(force:Bool=false) async {
        guard !busy && !loading && (force || loadedTCP != tcp || destinations.countries.isEmpty) else {return}
        loading=true
        defer {loading=false}
        let current=tcp
        do {
            let nodes=try await DirectoryCache.shared.nodes(tcp:current)
            if current==tcp && !busy {
                destinations=Destinations(nodes)
                loadedTCP=current
                directoryError=false
            }
        } catch {directoryError=true}
    }
    @Published var winner:String?
    @Published var times=[String:Int]()
    var server:String { winner ?? profile }
    var location:String { titleFor(server) }
    var readyToTest:Bool { !user.isEmpty && !password.isEmpty && !busy && !active }

    @Published var status = "Ready for a connection test" {
        didSet { hasIssue = false }
    }
    @Published private(set) var hasIssue = false

    func reportIssue(_ message: String) {
        status = message
        hasIssue = true
    }

    @Published var all = false
    @Published var page = 0
    @Published var busy = false
    @Published private(set) var attempt: Task<Void,Never>?

    func runAttempt(_ work: @escaping @MainActor () async -> Void) {
        guard attempt == nil, !busy else { return }
        attempt = Task {
            defer { attempt = nil }
            guard !Task.isCancelled else { return }
            await work()
            if Task.isCancelled {
                clean()
                reset()
            }
        }
    }

    func cancelAttempt() {
        guard let attempt, !attempt.isCancelled else { return }
        attempt.cancel()
        if busy {
            status = "Cancelling…"
            // Invalidate any pending helper lease before its reply can arrive.
            router?.connection.invalidate()
        }
    }

    @Published var sessionStart:Date?
    @Published var active = false {
        didSet { if active != oldValue { sessionStart = active ? Date() : nil } }
    }
    @Published var validated = false
    @Published var helperState=SMAppService.daemon(plistName:RoutingService.plist).status
    var didBeginSetup=false
    private var router:RouterClient?
    var watcher: Task<Void,Never>?
    func clean() {
        expiry?.cancel()
        relay?.close()
        relay=nil
        router?.connection.invalidate()
        router=nil
        active=false
        validated=false
    }
    func reset() { if !busy && !active { validated=false; winner=nil;usedTCP=nil;usedIndex=nil;relay=nil;times=[:];tested=[];attempts=[];status="Ready to test this connection" } }
    func test() async {
        guard readyToTest else { return }
        if !saved {remember()}
        attempts=[]
        busy=true
        defer { busy=false }
        status="Testing the selected location without changing routes…"
        clean()
        do {
            guard digest(try Data(contentsOf:URL(fileURLWithPath:Settings.engine))) == Settings.digest else { throw Failure("Mihomo has changed. Check the installed version before rebuilding.") }
            times=[:]
            winner=nil
            usedTCP=nil;usedIndex=nil
            relay=nil
            tested=[]
            let auto=automatic
            if auto || !Settings.servers.contains(profile) {
                status="Checking servers…"
                let nodes=try await DirectoryCache.shared.nodes(tcp:tcp)
                try Task.checkCancellation()
                destinations=Destinations(nodes)
                loadedTCP=tcp
                directoryError=false
                guard destinations.node(profile) != nil else {throw Failure("This location is unavailable for this transport. Choose another location.")}
            }
            let candidates=auto ? destinations.shortlist(profile):[profile]
            var last=""
            var relays=[String:SessionRelay]()
            var transports=[String:Bool]()
            let login=user.trimmingCharacters(in:.whitespacesAndNewlines)
            let secret=password.trimmingCharacters(in:.whitespacesAndNewlines)
            let apps=paths
            let plans=Selection.plans(auto:auto,tcp:tcp,index:index)
            batches: for offset in stride(from:0,to:candidates.count,by:3) {
                let batch=Array(candidates.dropFirst(offset).prefix(3))
                tested += batch
                for (viaTCP,portIndex) in plans {
                    let proto="\(viaTCP ? "TCP":"UDP") \(Settings.port(viaTCP,portIndex))"
                    status="Testing \(batch.map{city($0)}.reduce(into:[String]()){if !$0.contains($1){$0.append($1)}}.joined(separator:", ")) · \(proto)…"
                    let trials=try await Selection.race(batch) { s,port in
                        let token=UUID().uuidString
                        do {
                            let text=auto || !Settings.servers.contains(s) ? try await Catalog.profile(s,tcp:viaTCP) : nil
                            try Task.checkCancellation()
                            let data=try Settings.make(s,user:login,password:secret,all:false,port:port,token:token,tcp:viaTCP,index:portIndex,paths:apps,downloaded:text)
                            let result=try await Probe.check(data,port:port,token:token,quick:auto && portIndex != -1,retain:true)
                            return Trial(id:s,text:text,result:result)
                        } catch {
                            try Task.checkCancellation()
                            return Trial(id:s,text:nil,result:.init(ms:nil,message:error.localizedDescription))
                        }
                    }
                    try Task.checkCancellation()
                    for trial in trials {
                        let s=trial.id
                        let detail="\(s.uppercased()) · \(proto)"
                        if let ms=trial.result.ms {
                            times[s]=ms
                            relays[s]=trial.result.relay
                            transports[s]=viaTCP
                            attempts.append(detail+" · \(ms) ms")
                        } else {
                            last=detail+" — "+trial.result.message
                            attempts.append(last)
                            if trial.fatal {reportIssue(last);return}
                        }
                    }
                    if !times.isEmpty {usedIndex=portIndex;break batches}
                }
            }
            guard let choice=auto ? destinations.best(profile,times) : times.keys.first,let ms=times[choice] else {
                reportIssue(last.isEmpty ? "No usable profiles found." : "No HTTPS test passed. Last attempt · "+last)
                return
            }
            guard let selected=relays[choice] else {throw Failure("VPN test session ended. Test again.")}
            relay=selected
            expiry=Task { [weak self,weak selected] in
                try? await Task.sleep(nanoseconds:180_000_000_000)
                guard !Task.isCancelled,let self,let selected,self.relay === selected,!self.active,!self.busy else {return}
                self.reset()
                self.reportIssue("The test expired. Test again to connect.")
            }
            usedTCP=transports[choice]
            winner=choice
            validated=true
            status="\(city(choice)) · \(choice.uppercased()) · \(ms) ms HTTPS · \(times.count) verified. Ready to connect."
        } catch { reportIssue(error.localizedDescription) }
    }

    func start() async {
        guard canStart && !active else {return}
        if service.status != .enabled {
            page=2
            setupRouter()
            guard helperState == .enabled else {return}
        }
        busy=true
        defer { busy=false }
        do {
            expiry?.cancel()
            status="Verifying session…"
            guard let relay,try await relay.verify() else {throw Failure("The tested VPN session stopped responding. Test again.")}
            try Task.checkCancellation()
            status="Starting VPN…"
            let client=RouterClient()
            router=client
            let request=RoutingRequest(paths:paths,all:all,port:relay.port,token:relay.token,endpoint:relay.endpoint)
            guard try await client.begin(request) else {throw Failure("Routing could not start. Check for an existing session or a changed Mihomo installation.")}
            try Task.checkCancellation()
            active=true
            recents=Array(([profile]+recents.filter{$0 != profile}).prefix(8))

            status="Engine launched. Confirm the exit IP before relying on routing."
            watcher=Task { [weak self] in
                while !Task.isCancelled {
                    try? await Task.sleep(nanoseconds:2_000_000_000)
                    guard let self, self.active, !Task.isCancelled else {return}
                    let running=try? await client.running()
                    guard self.router === client,!Task.isCancelled else {return}
                    if running != true || self.relay?.process.isRunning != true {
                        self.clean()
                        self.reportIssue("VPN stopped. System routing resumed.")
                        return
                    }
                }
            }
        } catch { clean(); reportIssue(error.localizedDescription) }
    }

    func choose(allApps:Bool) {
        guard !busy, all != allApps else {return}
        if active {toggle(); return}
        all=allApps
    }
    func toggle() {
        guard active,!busy,let client=router else {return}
        busy=true
        status="Updating app routing…"
        let mode = !all
        Task {
            defer {busy=false}
            let changed=try? await client.change(mode)
            guard router === client else {return}
            guard changed==true else {reportIssue("Could not switch routing modes.");return}
            all=mode
            status="Mode change requested. Reopen existing connections and verify the exit IP."
        }
    }

    func stop() {
        watcher?.cancel()
        clean()
        reset()
        status="Stop requested. Allow a few seconds for system routing to return."
    }
}
