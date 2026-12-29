import SwiftUI

struct PrimaryAction:ButtonStyle {
    @Environment(\.isEnabled) private var enabled
    func makeBody(configuration:Configuration)->some View {
        configuration.label.font(.system(size:12,weight:.semibold))
            .padding(.horizontal,14).frame(height:33)
            .foregroundStyle(.white)
            .background(Brand.blue,in:RoundedRectangle(cornerRadius: Brand.Radius.control))
            .opacity(enabled ? (configuration.isPressed ? 0.72:1):0.42)
    }
}

struct SecondaryAction: ButtonStyle {
    var height:CGFloat = 33
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.system(size:13,weight:.medium))
            .padding(.horizontal,14).frame(height:height)
            .background(Brand.disconnect,in:RoundedRectangle(cornerRadius:Brand.Radius.control))
            .overlay(RoundedRectangle(cornerRadius:Brand.Radius.control).strokeBorder(Color.primary.opacity(0.16)))
            .opacity(configuration.isPressed ? 0.65:1)
    }
}

struct CancelAttempt: View {
    @ObservedObject var e:Engine
    var height:CGFloat = 33
    var body:some View {
        if let attempt=e.attempt, !attempt.isCancelled {
            Button("Cancel") { e.cancelAttempt() }.buttonStyle(SecondaryAction(height:height)).fixedSize()
                .keyboardShortcut(.cancelAction)
        }
    }
}

private struct RouteDither: View {
    @Environment(\.colorScheme) private var scheme
    // Bayer thresholds keep the fade stable as the panel resizes.
    private static let thresholds = [0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5]

    var body: some View {
        Canvas { context, size in
            guard size.width > 0, size.height > 0 else { return }
            var pixels = Path()
            let pitch: CGFloat = 2
            let rows = Int(ceil(size.height / pitch))
            for column in 0..<Int(ceil(size.width / pitch)) {
                let x = CGFloat(column) * pitch
                let u = x / size.width
                // A denser band across the top, with a second peak at the right edge.
                let band = 0.22 + 0.34 * pow(sin(.pi * u), 4) + 0.22 * pow(u, 8)
                for row in 0..<rows {
                    let y = CGFloat(row) * pitch
                    let density = band * (1 - y / size.height)
                    let threshold = Self.thresholds[(row % 4) * 4 + column % 4]
                    if density * 16 > CGFloat(threshold) + 0.5 {
                        pixels.addRect(CGRect(x:x, y:y, width:pitch, height:pitch))
                    }
                }
            }
            context.fill(pixels, with: .color(.blue.opacity(scheme == .dark ? 0.14 : 0.10)))
        }
        .mask(LinearGradient(colors:[.black,.black.opacity(0.4),.clear],
                             startPoint:.top,endPoint:UnitPoint(x:0.5,y:0.85)))
        .mask(LinearGradient(colors:[.black.opacity(0.45),.black],startPoint:.leading,endPoint:.center))
        .allowsHitTesting(false).accessibilityHidden(true)
    }
}

struct VPNCard:View {
    @ObservedObject var e:Engine
    var compact=false
    var tall=false
    var open:()->Void
    var color:Color {
        if e.active { return Brand.connected }
        return e.busy ? Brand.ready : Brand.disconnected
    }
    var button:String {
        if e.active {return "Disconnect"}
        if !e.readyToTest {return "Set up NordVPN"}
        if e.canStart {return "Connect"}
        return "Test connection"
    }
    var state:String {
        if e.busy && !e.active {return e.validated ? "Connecting…" : "Working…"}
        if e.active {return "Connected"}
        return "Disconnected"
    }
    var body:some View {
        VStack(alignment:.leading,spacing:compact ? 12:24){
            if tall {Color.clear.frame(height:138)}
            HStack(spacing:compact ? 6:10) {
                Image(systemName:e.busy ? "clock":e.active ? "checkmark.shield.fill":"shield.slash.fill")
                    .font(.system(size:compact ? 16:32)).foregroundStyle(color)
                Text(state).font(.system(size:compact ? 17:30,weight:.semibold)).tracking(-0.7)
                if !compact && e.active {
                    Text(e.all ? "All apps" : e.paths.count == 1 ? "1 app" : "\(e.paths.count) apps")
                        .font(.system(size:13,weight:.medium)).foregroundStyle(Brand.connected)
                        .padding(.horizontal,8).padding(.vertical,4)
                        .background(Brand.connected.opacity(0.10),in:RoundedRectangle(cornerRadius:6))
                }
                if !compact, let start=e.sessionStart {
                    Elapsed(start:start).font(.system(size:14,weight:.medium,design:.monospaced))
                        .foregroundStyle(Brand.muted).padding(.leading,4)
                }
            }.frame(height:compact ? nil:40)
            VStack(alignment:.leading,spacing:6) {
                HStack(spacing:8) {
                    CountryFlag(code:e.selectedNode?.code ?? (e.server=="es145" ? "ES":"US"),size:compact ? 18:22)
                    Text(e.location).font(.system(size:compact ? 15:18,weight:.medium))
                        .lineLimit(1).minimumScaleFactor(0.75)
                    if !compact && (e.active || e.canStart) {
                        Text("·").foregroundStyle(Brand.muted)
                        Text(e.profile == "auto" ? "Fastest US" : e.countryName).font(.system(size:16)).foregroundStyle(Brand.muted).lineLimit(1)
                    }
                }
                if !e.busy && e.hasIssue {
                    HStack(alignment:.firstTextBaseline,spacing:5) {
                        Image(systemName:"exclamationmark.triangle").foregroundStyle(Brand.disconnected)
                        Text(e.status).textSelection(.enabled).fixedSize(horizontal:false,vertical:true)
                    }.font(.system(size:13)).foregroundStyle(Brand.muted)
                } else if compact, let start=e.sessionStart {
                    Elapsed(start:start).foregroundStyle(Brand.muted)
                } else if e.busy && !e.active {
                    Text("Traffic still uses your regular connection.").font(.callout).foregroundStyle(Brand.muted)
                } else if !e.active && !e.busy && !e.readyToTest {
                    Text("Add your service credentials to connect.").font(.system(size:compact ? 12:14)).foregroundStyle(Brand.muted)
                } else if !e.active && e.canStart {
                    Text(e.all ? "All apps will use the VPN." : e.paths.count == 1 ? "1 app will use the VPN." : "\(e.paths.count) apps will use the VPN.")
                        .font(.system(size:compact ? 12:14)).foregroundStyle(Brand.muted)
                } else {
                    Text(e.awaitingChoice ? e.poolLabel : e.endpoint).foregroundStyle(Brand.muted)
                        .font(.system(size:compact ? 12:13))
                }
            }.frame(maxWidth:tall ? .infinity:compact ? 192:365,minHeight:compact ? nil:48,alignment:.leading)
            HStack(spacing:10){
                if e.busy {
                    HStack(spacing:10) {
                        HStack(spacing:8) {
                            ProgressView().controlSize(.small)
                            Text(e.status).font(.system(size:13,weight:.medium))
                                .fixedSize(horizontal:false,vertical:true)
                        }
                        .padding(.horizontal,10)
                        .frame(maxWidth:.infinity,minHeight:compact ? 38:44,alignment:.leading)
                        .background(Brand.selection,in:RoundedRectangle(cornerRadius:Brand.Radius.control))
                        CancelAttempt(e:e,height:compact ? 38:44)
                    }.frame(maxWidth:compact ? .infinity:264)
                } else {
                    Button {
                        if e.active {e.stop()}
                        else if !e.readyToTest {open()}
                        else if e.canStart {e.runAttempt {await e.start()}}
                        else {e.runAttempt {await e.test()}}
                    } label:{
                        HStack(spacing:9) {
                            Image(systemName:e.active ? "power":"bolt.fill")
                            Text(button).fontWeight(.semibold)
                        }.foregroundStyle(e.active ? Color.primary : Color.white)
                            .font(.system(size:14)).frame(maxWidth:compact ? .infinity:264).frame(height:compact ? 38:44)
                            .background(e.active ? Brand.disconnect:Brand.blue,in:RoundedRectangle(cornerRadius: Brand.Radius.control)).overlay(RoundedRectangle(cornerRadius: Brand.Radius.control).strokeBorder(Color.primary.opacity(e.active ? 0.16:0))).contentShape(Rectangle())
                    }.buttonStyle(.plain).disabled(!e.all && e.paths.isEmpty && e.readyToTest)
                }
                if !compact {Spacer()}
            }
        }.frame(maxWidth:.infinity,alignment:.leading).foregroundStyle(.primary).padding(compact ? 16:32)
            .background {
                ZStack(alignment:.trailing) {
                    Brand.globePanel
                    RouteDither()
                    GeometryReader { geo in
                        Globe(destination:e.focusPoint,active:e.active,searching:e.busy)
                            .scaleEffect(0.94)
                            .frame(width:geo.size.width*(tall ? 1:compact ? 0.43:0.51),height:tall ? 165:geo.size.height*(compact ? 0.59:1)).padding(.top,compact ? 4:0).padding(.trailing,tall ? 0:compact ? 5:0)
                            .frame(maxWidth:.infinity,alignment:.trailing)
                            .mask(LinearGradient(colors:[tall ? .black:.clear,.black,.black],startPoint:UnitPoint(x:compact ? 0.27:0.4,y:0.5),endPoint:UnitPoint(x:compact ? 0.64:0.65,y:0.5)))
                    }
                }
            }.clipShape(RoundedRectangle(cornerRadius: Brand.Radius.panel)).overlay(RoundedRectangle(cornerRadius: Brand.Radius.panel).strokeBorder(Color.primary.opacity(0.12)))
    }
}
struct Quick:View {
    @ObservedObject var e:Engine
    @Environment(\.openWindow) var open

    func show(_ page:Int){e.page=page;open(id:"main");NSApp.activate(ignoringOtherApps:true)}
    var body:some View {
        VStack(alignment:.leading,spacing:13){
            HStack {
                Button{show(0)}label:{HStack(spacing:9){Wordmark(size:16);Image(systemName:"arrow.up.right").font(.caption).foregroundStyle(Brand.muted)}}.help("Open dashboard")
                Spacer()
                Button{show(2)}label:{Image(systemName:"gearshape").frame(width:28,height:28).contentShape(Rectangle())}.help("Connection settings")
                Button{e.stop();NSApp.terminate(nil)}label:{Image(systemName:"rectangle.portrait.and.arrow.right").frame(width:28,height:28).contentShape(Rectangle())}.help("Quit and stop routing").disabled(e.busy)
            }
            VPNCard(e:e,compact:true){show(2)}
            Modes(e:e)
            Divider()
            Locations(e:e,compact:true,onSelect:{})
            Divider()
            Button{show(1)}label:{HStack{Image(systemName:"square.grid.2x2");Text("Manage apps").fontWeight(.medium);Spacer();ForEach(e.paths.prefix(4),id:\.self){p in Image(nsImage:NSWorkspace.shared.icon(forFile:p)).resizable().frame(width:22,height:22)};Image(systemName:"chevron.right").foregroundStyle(.secondary)}}
        }.buttonStyle(.plain).padding(16).frame(width:382).background(Brand.base).tint(Brand.link)
    }
}
