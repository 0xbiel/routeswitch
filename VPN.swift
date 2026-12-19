import SwiftUI

struct PrimaryAction:ButtonStyle {
    @Environment(\.isEnabled) private var enabled
    func makeBody(configuration:Configuration)->some View {
        configuration.label.font(.system(size:12,weight:.semibold))
            .padding(.horizontal,14).frame(height:33)
            .foregroundStyle(.white)
            .background(Brand.blue,in:RoundedRectangle(cornerRadius:9))
            .opacity(enabled ? (configuration.isPressed ? 0.72:1):0.42)
    }
}

struct VPNCard:View {
    @ObservedObject var e:Engine
    var compact=false
    var tall=false
    var open:()->Void
    var color:Color {e.active ? Color(red:0.56,green:0.91,blue:0.72) : (e.validated || e.busy ? .cyan : Color(red:1,green:0.73,blue:0.5))}
    var button:String {
        if e.busy {return "Please wait…"}
        if e.active {return "Disconnect"}
        if !e.readyToTest {return "Set up VPN"}
        if e.canStart {return "Connect"}
        return e.profile=="auto" ? "Find fastest US server":e.automatic ? "Find fastest server":"Test connection"
    }
    var state:String {
        if e.busy {return "Working…"}
        if e.active {return "Routing enabled"}
        if e.validated {return "Ready to connect"}
        return "Disconnected"
    }
    var body:some View {
        VStack(alignment:.leading,spacing:compact ? 8:13){
            if tall {Color.clear.frame(height:138)}
            HStack(spacing:7) {
                Image(systemName:e.active ? "checkmark.shield.fill":e.busy ? "clock":e.validated ? "checkmark.circle.fill":"shield.slash.fill").font(.system(size:14))
                Text(e.active && compact ? "Connected":state).fontWeight(.medium)
                if let start=e.sessionStart {Text("·");Elapsed(start:start)}
            }.font(.system(size:12)).foregroundStyle(color).padding(.horizontal,9).padding(.vertical,5).background(color.opacity(0.11),in:Capsule())

            VStack(alignment:.leading,spacing:5){
                Text((e.selectedNode?.flag).map{$0+"  "+e.location} ?? e.location).font(.system(size:compact ? 23:34,weight:.semibold)).tracking(-1.15).lineLimit(1).minimumScaleFactor(0.7)
                Text(e.awaitingChoice ? (compact || e.profile.hasPrefix("country:") ? e.poolLabel : e.countryName+"  ·  "+e.poolLabel):(compact ? "" : e.countryName+"  ·  ")+e.endpoint).foregroundStyle(.white.opacity(0.79)).font(.system(size:compact ? 12:13,weight:.medium))
            }.frame(maxWidth:tall ? .infinity:compact ? 192:350,alignment:.leading)
            HStack(spacing:10){
                Button {
                    if e.active {e.stop()}
                    else if !e.readyToTest {open()}
                    else if e.canStart {Task{await e.start()}}
                    else {Task{await e.test()}}
                } label:{
                    HStack(spacing:9) {Image(systemName:e.active ? "power":"bolt.fill");Text(button).fontWeight(.bold)}.foregroundStyle(Color.white)
                        .font(.system(size:14)).frame(maxWidth:compact ? .infinity:224).frame(height:43)
                        .background(e.active ? Color.white.opacity(0.11):Brand.blue,in:RoundedRectangle(cornerRadius:22)).overlay(RoundedRectangle(cornerRadius:22).strokeBorder(.white.opacity(e.active ? 0.16:0))).contentShape(Capsule())
                }.buttonStyle(.plain).disabled(e.busy || (!e.all && e.paths.isEmpty && !e.active))
                if !compact {Spacer()}
            }
        }.frame(maxWidth:.infinity,alignment:.leading).foregroundStyle(.white).padding(compact ? 15:22)
            .background {
                ZStack(alignment:.trailing) {
                    LinearGradient(colors:[Color(red:0.075,green:0.113,blue:0.225),Color(red:0.026,green:0.044,blue:0.114)],startPoint:.leading,endPoint:.trailing)
                    RadialGradient(colors:[(e.active ? Color.mint:Color.blue).opacity(0.27),.clear],center:UnitPoint(x:tall ? 0.5:0.76,y:tall ? 0.25:0.48),startRadius:0,endRadius:compact ? 115:225)
                    Canvas { ctx,size in
                        for i in 0..<82 {
                            let x=CGFloat((i*631)%997)/997*size.width
                            let y=CGFloat((i*i*17+71)%257)/257*size.height
                            let d:CGFloat=i%4==0 ? 1.7:1
                            if tall ? y<165:x>size.width*0.41 {
                                ctx.fill(Path(ellipseIn:CGRect(x:x,y:y,width:d,height:d)),with:.color(.white.opacity(0.32)))
                            }
                        }
                    }
                    GeometryReader { geo in
                        Globe(destination:e.focusPoint,active:e.active,searching:e.busy)
                            .frame(width:geo.size.width*(tall ? 1:compact ? 0.43:0.51),height:tall ? 165:geo.size.height*(compact ? 0.59:1)).padding(.top,compact ? 4:0).padding(.trailing,tall ? 0:compact ? 5:0)
                            .frame(maxWidth:.infinity,alignment:.trailing)
                            .mask(LinearGradient(colors:[tall ? .black:.clear,.black,.black],startPoint:UnitPoint(x:compact ? 0.27:0.4,y:0.5),endPoint:UnitPoint(x:compact ? 0.64:0.65,y:0.5)))
                            .opacity(compact && !tall ? 0.82:1)
                    }
                }
            }.clipShape(RoundedRectangle(cornerRadius:14)).overlay(RoundedRectangle(cornerRadius:14).strokeBorder(Color.white.opacity(0.12)))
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
                Button{show(2)}label:{Image(systemName:"gearshape").frame(width:34,height:34).overlay(Circle().stroke(Color.primary.opacity(0.14)))}.help("Connection settings")
                Button{e.stop();NSApp.terminate(nil)}label:{Image(systemName:"power").frame(width:34,height:34).overlay(Circle().stroke(Color.primary.opacity(0.14)))}.help("Quit and stop routing").disabled(e.busy)
            }
            VPNCard(e:e,compact:true){show(2)}
            VStack(spacing:12){
                HStack{Text("VPN mode").fontWeight(.medium);Spacer();Button{show(1)}label:{HStack(spacing:5){Text("\(e.paths.count) selected");Image(systemName:"chevron.right").font(.caption2)}.foregroundStyle(Brand.muted)}}
                Modes(e:e)
            }.padding(14).background(Brand.panel,in:RoundedRectangle(cornerRadius:16))
            Locations(e:e,compact:true,onSelect:{})
            if e.busy || (!e.active && e.status.contains("—")) {Text(e.status).font(.caption).foregroundStyle(.secondary).lineLimit(3)}
            else {Button{show(1)}label:{HStack{Image(systemName:"square.grid.2x2");Text("Manage apps").fontWeight(.medium);Spacer();ForEach(e.paths.prefix(4),id:\.self){p in Image(nsImage:NSWorkspace.shared.icon(forFile:p)).resizable().frame(width:22,height:22)};Image(systemName:"chevron.right").foregroundStyle(.secondary)}}}
        }.buttonStyle(.plain).padding(16).frame(width:382).background(Brand.base).tint(Brand.link)
    }
}
