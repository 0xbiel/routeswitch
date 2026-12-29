import SwiftUI
import UniformTypeIdentifiers
import ServiceManagement

@MainActor
final class LoginPreference: ObservableObject {
    @Published private(set) var status = SMAppService.mainApp.status
    @Published private(set) var problem: String?

    func refresh() {
        status = SMAppService.mainApp.status
        if status == .enabled { problem = nil }
    }

    func setEnabled(_ enabled: Bool) {
        problem = nil
        let service = SMAppService.mainApp
        do {
            if enabled && service.status == .requiresApproval {
                SMAppService.openSystemSettingsLoginItems()
            } else if enabled && service.status != .enabled {
                try service.register()
            } else if !enabled && service.status != .notRegistered {
                try service.unregister()
            }
        } catch {
            problem = error.localizedDescription
        }
        refresh()
    }
}

struct LoginSwitch: View {
    @StateObject private var preference = LoginPreference()
    var body: some View {
        VStack(alignment:.leading,spacing:5) {
            HStack {
                Label("Start at login",systemImage:"arrow.right.to.line")
                Spacer()
                Toggle("Start at login",isOn:Binding(
                    get:{preference.status == .enabled},
                    set:{preference.setEnabled($0)}
                )).toggleStyle(RouteToggle())
            }.help("Open RouteSwitch when you sign in to your Mac. VPN routing stays off until you connect.")
            if preference.status == .requiresApproval || preference.problem != nil {
                Text(preference.problem ?? "Allow RouteSwitch in Login Items to finish setup.")
                    .font(.caption).foregroundStyle(Brand.muted).fixedSize(horizontal:false,vertical:true)
                Button("Open Login Items") { SMAppService.openSystemSettingsLoginItems() }
                    .buttonStyle(.link).font(.caption)
            }
        }
        .onAppear { preference.refresh() }
        .onReceive(NotificationCenter.default.publisher(for:NSApplication.didBecomeActiveNotification)) { _ in
            preference.refresh()
        }
    }
}

final class PresentationDelegate:NSObject,NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification:Notification) {
        if CommandLine.arguments.contains("--enable-at-login") {
            LoginPreference().setEnabled(true)
        }
        let dock=UserDefaults.standard.bool(forKey:"showInDock")
        NSApp.setActivationPolicy(dock ? .regular:.accessory)
        if CommandLine.arguments.contains("--dashboard") { NSApp.activate(ignoringOtherApps:true) }
    }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender:NSApplication)->Bool {false}
}
@main struct SwitchFree: App {
    @NSApplicationDelegateAdaptor(PresentationDelegate.self) var presentation
    @AppStorage("showInDock") private var dock=false
    @StateObject private var engine=Engine()
    var body: some Scene {
        Window("RouteSwitch",id:"main") { Dashboard(e:engine) }
        .defaultLaunchBehavior(CommandLine.arguments.contains("--dashboard") || dock ? .presented:.suppressed)
        .defaultSize(width:988,height:640).windowStyle(.hiddenTitleBar)
        MenuBarExtra {
            Quick(e:engine)
        } label: {
            Image(nsImage:engine.active ? StatusArt.active:StatusArt.idle)
                .accessibilityLabel("RouteSwitch, "+engine.summary)
        }.menuBarExtraStyle(.window)
        .onChange(of:dock) {
            NSApp.setActivationPolicy(dock ? .regular:.accessory)
            NSApp.activate(ignoringOtherApps:true)
        }
    }
}
extension Engine {
    var summary:String {active ? (all ? "All apps":"Selected apps") : (busy ? "Working…" : "Disconnected")}
    var endpoint:String {"\(server.uppercased())  ·  \((usedTCP ?? tcp) ? "TCP":"UDP") \(Settings.port(usedTCP ?? tcp,effectiveIndex))"}
    var canStart:Bool {validated && !busy && (all || !paths.isEmpty)}
}
struct Modes:View {
    @ObservedObject var e:Engine
    var body:some View {
        ChoiceStrip(labels:["Selected apps","All apps"],icons:["macwindow","square.grid.2x2"],
                    selection:Binding(get:{ e.all ? 1:0 },set:{e.choose(allApps:$0 == 1)}))
            .disabled(e.busy).accessibilityElement(children:.contain).accessibilityLabel("VPN mode")
    }
}
struct Box<Content:View>:View {
    @ViewBuilder var content:Content
    var body:some View {
        VStack(alignment:.leading,spacing:12){content}
            .frame(maxWidth:.infinity,alignment:.leading).padding(16)
            .background(Brand.panel,in:RoundedRectangle(cornerRadius: Brand.Radius.panel))
            .overlay(RoundedRectangle(cornerRadius: Brand.Radius.panel).strokeBorder(Brand.border))
    }
}
struct Dashboard:View {
    @ObservedObject var e:Engine
    @AppStorage("showInDock") private var dock=false
    @State private var choosingServer=false
    @State private var showDetails=false
    @State private var onlySelected=false
    @State private var search=""
    @State private var installed=[String]()
    @State private var warning=""
    let pages=["Overview","Applications","Connection","Locations"]
    let icons=["square.grid.2x2","macwindow.on.rectangle","network","globe.americas"]
    var indicator:some View {Circle().fill(e.active ? Brand.connected : e.busy ? Brand.ready : Brand.disconnected).frame(width:6,height:6)}
    var sidebar:some View {
        VStack(alignment:.leading,spacing:4){
            Wordmark(size:17)
                .padding(.leading,8).padding(.top,46).padding(.bottom,20)
            ForEach([0,3,1,2],id:\.self){ i in
                Button{e.page=i} label:{
                    HStack(spacing:10){Image(systemName:icons[i]).frame(width:18).foregroundStyle(e.page==i ? Brand.link:Color.secondary);Text(pages[i]).foregroundStyle(Color.primary);Spacer();if i==1{Text("\(e.paths.count)").font(.caption).padding(.horizontal,7).padding(.vertical,2).background(Color.primary.opacity(0.08),in:Capsule())}}
                        .font(.system(size:14,weight:e.page==i ? .medium:.regular)).padding(.horizontal,10).padding(.vertical,9)
                        .background(e.page==i ? Brand.selection:.clear,in:RoundedRectangle(cornerRadius: Brand.Radius.control)).contentShape(Rectangle())
                }.buttonStyle(.plain).accessibilityAddTraits(e.page == i ? .isSelected : [])
            }
            Spacer()
            VStack(alignment:.leading,spacing:9){
                Divider()
                LoginSwitch()
                HStack{Label("Show in Dock",systemImage:"dock.rectangle").fixedSize();Spacer();Toggle("Show in Dock",isOn:$dock).toggleStyle(RouteToggle())}
                Button { e.stop(); NSApp.terminate(nil) } label: {
                    Label("Quit RouteSwitch",systemImage:"rectangle.portrait.and.arrow.right").frame(height:30)
                }.buttonStyle(.plain).disabled(e.busy)
            }.padding(8).padding(.bottom,12)
        }.padding(.horizontal,12).frame(width:212)
    }
    var body:some View {
        HStack(spacing:0){
            sidebar
            VStack(spacing:0){
                if e.page==3 {
                    Locations(e:e,full:true).padding(18)
                } else if e.page==1 {
                    VStack(alignment:.leading,spacing:14) {
                        pageHeader
                        library
                    }.frame(maxWidth:900).padding(.horizontal,24).padding(.vertical,16)
                } else {
                ScrollView {
                    VStack(alignment:.leading,spacing:14){
                        if e.page==0 { overview }
                        else { pageHeader; connection }
                    }.frame(maxWidth:900,alignment:.leading).padding(.horizontal,24).padding(.vertical,20).frame(maxWidth:.infinity)
                }.id(e.page)
                }
            }.background(Brand.base).clipShape(RoundedRectangle(cornerRadius: Brand.Radius.window))
                .overlay(RoundedRectangle(cornerRadius: Brand.Radius.window).strokeBorder(Brand.border)).padding(8)
        }.ignoresSafeArea(.container,edges:.top).background(Brand.ink).tint(Brand.link)
            .frame(minWidth:920,minHeight:640).onAppear{reload()}.task {await e.refresh()}
            .onReceive(NotificationCenter.default.publisher(for:NSApplication.didBecomeActiveNotification)){_ in e.refreshRouter()}
            .onAppear {
                if CommandLine.arguments.contains("--setup-routing") && !e.didBeginSetup {
                    e.didBeginSetup=true
                    e.page=2
                    e.setupRouter()
                }
            }
    }
    var pageHeader:some View {
        HStack {
            Text(pages[e.page]).font(.system(size:23,weight:.semibold)).tracking(-0.7)
            Spacer()
            indicator
            Text(e.summary).foregroundStyle(Brand.muted).font(.callout)
        }
    }
    var action:some View {
        HStack {
            if e.busy {ProgressView().controlSize(.small)}
            Text(e.status).font(.callout).foregroundStyle(Brand.muted).fixedSize(horizontal:false,vertical:true).textSelection(.enabled)
            Spacer()
            if e.busy { CancelAttempt(e:e) }
            else if e.active { Button("Disconnect"){e.stop()} }
            else {Button("Start routing…"){e.runAttempt {await e.start()}}.disabled(!e.canStart).buttonStyle(PrimaryAction())}
        }
    }
    var overview:some View {
        Group {
            VPNCard(e:e){e.page=2}
            HStack(alignment:.top,spacing:14){
                Box {Locations(e:e)}
                routingSummary.frame(width:300)
            }.fixedSize(horizontal:false,vertical:true)
        }
    }

    private var vpnDestination:some View {
        Text(e.active ? "VPN":"VPN on connect")
            .font(.system(size:13,weight:e.active ? .medium:.regular))
            .foregroundStyle(e.active ? Brand.connected:Brand.muted)
            .accessibilityLabel(e.active ? "Routed through VPN":"Uses VPN when connected")
    }

    private func routeRow(_ title:String, icon:String, viaVPN:Bool) -> some View {
        HStack(spacing:10) {
            Image(systemName:icon).frame(width:32,height:32).foregroundStyle(Brand.muted)
            Text(title).font(.system(size:14,weight:.medium))
            Spacer()
            if viaVPN { vpnDestination } else { Text("Direct").foregroundStyle(Brand.muted) }
        }
    }

    private var routingSummary:some View {
        Box {
            HStack {
                Text("VPN routing").font(.system(size:15,weight:.semibold))
                Spacer()
                if !e.all {
                    Button {e.page=1} label: {
                        HStack(spacing:4) {
                            Text(e.paths.count > 3 ? "View all \(e.paths.count)" : "Manage apps")
                            Image(systemName:"chevron.right").font(.caption2)
                        }
                    }.buttonStyle(.plain).foregroundStyle(Brand.link)
                }
            }
            Modes(e:e)
            VStack(alignment:.leading,spacing:8) {
                if e.all {
                    routeRow("App traffic",icon:"square.stack.3d.up",viaVPN:true)
                    routeRow("DNS queries",icon:"point.3.connected.trianglepath.dotted",viaVPN:true)
                    routeRow("Unknown apps",icon:"questionmark.diamond",viaVPN:true)
                        .help("Traffic that RouteSwitch cannot match to an app")
                } else if e.paths.isEmpty {
                    Button("Choose apps"){e.page=1}.buttonStyle(.link)
                } else {
                    ForEach(e.paths.prefix(3),id:\.self) { path in
                        HStack(spacing:10) {
                            Image(nsImage:NSWorkspace.shared.icon(forFile:path)).resizable().frame(width:32,height:32)
                            Text(title(path)).lineLimit(1).font(.system(size:14,weight:.medium))
                            Spacer()
                            vpnDestination
                        }
                    }
                    if e.paths.count <= 2 {
                        routeRow("Other apps",icon:"square.stack.3d.up",viaVPN:false)
                    }
                }
            }.frame(maxWidth:.infinity,minHeight:117,alignment:.topLeading)
            Divider()
            Button {showDetails.toggle()} label: {
                HStack {
                    Label("Connection details",systemImage:"slider.horizontal.3")
                    Spacer()
                    if let ms=e.times[e.server] {
                        Text("\(ms) ms").monospacedDigit().foregroundStyle(Brand.muted)
                    }
                    Image(systemName:"chevron.right").font(.caption2)
                }.frame(height:24).contentShape(Rectangle())
            }.buttonStyle(.plain).popover(isPresented:$showDetails) {
                Grid(alignment:.leading,horizontalSpacing:24,verticalSpacing:10) {
                    GridRow {Text("Provider"); Text("NordVPN")}
                    GridRow {Text("Protocol"); Text((e.usedTCP ?? e.tcp) ? "OpenVPN TCP":"OpenVPN UDP")}
                    GridRow {Text("Port"); Text(e.awaitingChoice && e.index == -1 ? "Auto":String(Settings.port(e.usedTCP ?? e.tcp,e.effectiveIndex)))}
                    GridRow {Text("HTTPS test"); Text(e.times[e.server].map{"\($0) ms"} ?? "Not tested")}
                }.padding(16)
            }
            Label(e.all ? "No kill switch. Traffic can bypass the VPN if it disconnects." : "No kill switch. DNS and traffic from unknown apps bypass the VPN.",systemImage:"info.circle")
                .font(.system(size:13)).foregroundStyle(Color.primary.opacity(0.8))
                .fixedSize(horizontal:false,vertical:true).help("If the VPN drops, your internet connection stays open.")
        }
    }
    func reload(){
        let fm=FileManager.default
        let dirs=["/Applications","/System/Applications","/System/Applications/Utilities",NSHomeDirectory()+"/Applications"]
        installed=Array(Set(dirs.flatMap{d in ((try? fm.contentsOfDirectory(atPath:d)) ?? []).filter{!$0.hasPrefix(".") && $0.hasSuffix(".app")}.map{d+"/"+$0}}+Settings.defaults)).sorted{title($0).localizedCaseInsensitiveCompare(title($1)) == .orderedAscending}
    }
    func title(_ path:String)->String {URL(fileURLWithPath:path).deletingPathExtension().lastPathComponent}
    func appRow(_ path:String,_ editable:Bool)->some View {
        HStack(spacing:12){
            Image(nsImage:NSWorkspace.shared.icon(forFile:path)).resizable().frame(width:32,height:32)
            VStack(alignment:.leading,spacing:2){Text(title(path)).fontWeight(.medium)
                Text(FileManager.default.fileExists(atPath:path) ? (path as NSString).abbreviatingWithTildeInPath:"Application missing").font(.caption).foregroundStyle(Brand.muted).lineLimit(1).truncationMode(.middle)}
            Spacer()
            if editable {Toggle(title(path),isOn:Binding(get:{e.paths.contains(path)},set:{on in
                if on {add(path)} else {e.paths.removeAll{$0==path}}
            })).toggleStyle(RouteToggle()).disabled(e.active || e.busy)}
        }
    }
    func add(_ path:String){
        guard (try? Settings.rules([path],all:false)) != nil else {warning="This path contains unsupported characters.";return}
        if !e.paths.contains(path){ e.paths.append(path) }
    }
    var library:some View {
        let list=(e.paths+(onlySelected ? [] : installed.filter{!e.paths.contains($0)})).filter{search.isEmpty || title($0).localizedCaseInsensitiveContains(search)}
        return VStack(alignment:.leading,spacing:12){
            HStack {
                SearchBar(prompt:"Search applications",text:$search)
                ChoiceStrip(labels:["All","Selected"],icons:["square.grid.2x2","checkmark.square"],selection:Binding(get:{onlySelected ? 1:0},set:{onlySelected = $0==1})).frame(width:189)
                Button("Add app…"){
                    let picker=NSOpenPanel()
                    picker.allowedContentTypes=[.applicationBundle];picker.allowsMultipleSelection=true
                    if picker.runModal() == .OK {for url in picker.urls {add(url.path)};search=""}
                }.buttonStyle(PrimaryAction()).disabled(e.active || e.busy)
                Menu{Button("Reset to ChatGPT and Skydive"){e.paths=Settings.defaults;search=""}}label:{Image(systemName:"ellipsis.circle")}.menuStyle(.borderlessButton).fixedSize().disabled(e.active || e.busy)
            }
            if e.active {
                HStack {Label("Disconnect to change the app list.",systemImage:"lock").foregroundStyle(Brand.muted);Spacer();Button("Disconnect"){e.stop()}}
                    .padding(12).background(Brand.panel,in:RoundedRectangle(cornerRadius: Brand.Radius.control))
            }
            if !warning.isEmpty {Text(warning).foregroundStyle(.orange)}
            HStack(spacing:10) {
                Image(systemName:"checkmark.shield.fill").foregroundStyle(Brand.link)
                Text("\(e.paths.count) selected").fontWeight(.semibold)
                Text("Includes app helpers").foregroundStyle(Brand.muted)
                Spacer()
            }.font(.callout).padding(.horizontal,4)
            ScrollView {
            LazyVStack(spacing:0){
                if list.isEmpty {Text("No matching apps").padding()}
                ForEach(list,id:\.self){path in
                    appRow(path,true).padding(.horizontal,14).padding(.vertical,10)
                        .background(e.paths.contains(path) ? Brand.selection:Color.clear)
                    if path != list.last {Divider().padding(.leading,58)}
                }
            }
            }.id(search+String(onlySelected)).background(Brand.panel).clipShape(RoundedRectangle(cornerRadius: Brand.Radius.window))
        }
    }
    var tcpDefault:String {e.automatic ? "Auto" : e.tcp ? "443":"1194"}
    var helperPanel:some View {
        Box {
            HStack {
                Label("Routing helper",systemImage:"lock.shield").font(.headline)
                Spacer()
                if e.helperState == .enabled {
                    Label("Approved",systemImage:"checkmark.circle.fill").foregroundStyle(.green)
                    Button("Remove"){Task{await e.removeRouter()}}
                } else {
                    Button(e.helperState == .requiresApproval ? "Open Login Items":"Set up once"){e.setupRouter()}.buttonStyle(PrimaryAction())
                }
            }
            if e.helperState != .enabled {
                Text("Approve the helper in macOS to connect without a password prompt.")
                    .font(.caption).foregroundStyle(Brand.muted)
            }
        }.disabled(e.busy || e.active)
    }
    var connection:some View {
        Group {
            Box { HStack { Text("VPN routing").font(.headline); Spacer(); Modes(e:e).frame(width:328) } }
            helperPanel
            Box {
                HStack {
                    Label("Server",systemImage:"globe.americas").font(.headline)
                    Spacer()
                    Button { choosingServer.toggle() } label: {
                        HStack {
                            Text(e.automatic ? e.titleFor(e.profile) : e.city(e.profile)+" · "+e.profile.uppercased())
                            Image(systemName:"chevron.up.chevron.down").font(.caption)
                        }.padding(.horizontal,6).frame(height:26)
                    }.popover(isPresented:$choosingServer) {
                        Locations(e:e,onSelect:{choosingServer=false}).frame(width:365).padding(16)
                    }
                }
                if e.automatic {
                    Text(e.catalogSummary).font(.caption).foregroundStyle(Brand.muted)
                }
                Divider()
                HStack {
                    Text("Transport");ChoiceStrip(labels:[e.automatic ? "UDP first":"UDP","TCP"],icons:["bolt","arrow.left.arrow.right"],selection:Binding(get:{e.tcp ? 1:0},set:{e.tcp = $0==1})).frame(width:212);Spacer()
                    Picker("Port",selection:$e.index){Text(tcpDefault).tag(-1);ForEach(0..<4,id:\.self){i in Text(String(1231+i)).tag(i)}}.frame(width:145)
                }
            }.disabled(e.busy || e.active)
            Box {
                HStack{Label("Service credentials",systemImage:"key").font(.headline);Spacer();Link("Get credentials ↗",destination:URL(string:"https://my.nordaccount.com/dashboard/nordvpn/manual-configuration/service-credentials/")!).foregroundStyle(Color.primary)}
                SecureField("Service username",text:$e.user).textFieldStyle(.plain).padding(10).background(Brand.base,in:RoundedRectangle(cornerRadius: Brand.Radius.control))
                SecureField("Service password",text:$e.password).textFieldStyle(.plain).padding(10).background(Brand.base,in:RoundedRectangle(cornerRadius: Brand.Radius.control))
                HStack{
                    Image(systemName:e.saved ? "checkmark.shield.fill":"key.fill").foregroundStyle(e.saved ? Color.green:Color.secondary)
                    Text(e.vaultNotice).font(.caption).foregroundStyle(Brand.muted)
                    Spacer()
                    Button("Save"){e.remember()}.disabled(!e.readyToTest || e.saved)
                    Button("Forget"){e.forget()}.help("Remove saved credentials from Keychain")
                }
                HStack{Text("Keep the NordVPN app disconnected.").font(.caption).foregroundStyle(Brand.muted);Spacer()
                    Button(e.saved ? "Test connection" : "Save & test"){e.runAttempt {await e.test()}}.buttonStyle(PrimaryAction()).disabled(e.user.isEmpty || e.password.isEmpty)}
            }.disabled(e.busy || e.active)
            Box{action}
            if !e.attempts.isEmpty {
                Box {
                    Text("Connection attempts").font(.headline)
                    ForEach(e.attempts.indices,id:\.self){i in Text(e.attempts[i]).font(.caption).textSelection(.enabled)}
                }
            }
        }.onChange(of:e.tcp){e.reset();Task{await e.refresh()}}.onChange(of:e.index){e.reset()}
    }
}
