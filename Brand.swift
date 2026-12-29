import SwiftUI

enum Brand {
    enum Radius {
        static let window: CGFloat = 10
        static let panel: CGFloat = 8
        static let control: CGFloat = 6
    }

    static func surface(_ dark:UInt32,_ light:UInt32)->Color {
        Color(nsColor:NSColor(name:nil){appearance in
            let hex=appearance.bestMatch(from:[.darkAqua,.aqua]) == .darkAqua ? dark:light
            return NSColor(srgbRed:CGFloat(hex>>16)/255,green:CGFloat((hex>>8)&255)/255,blue:CGFloat(hex&255)/255,alpha:1)
        })
    }
    static let blue=Color(red:0.24,green:0.36,blue:0.96)
    static let link=surface(0x92ACFF,0x294DCB)
    static let ink = surface(0x101010,0xEBEBEB)
    static let base = surface(0x191919,0xF6F6F6)
    static let panel = surface(0x232323,0xFFFFFF)
    static let globePanel = surface(0x1D1D1D,0xFFFFFF)
    static let disconnect = surface(0x363636,0xFAFAFA)
    static let connected = surface(0x8FE8B8,0x086746)
    static let ready = surface(0x56D5FF,0x005C91)
    static let disconnected = surface(0xFF957B,0xD34625)
    static let ivory = Color(red:0.975,green:0.964,blue:0.925)
    static let muted = surface(0xB3B3B3,0x5C5C5C)
    static let segment = surface(0x494949,0xFFFFFF)
    static let selection = Color.primary.opacity(0.09)
    static let border = Color.primary.opacity(0.07)
}

// A fork in a single route, cut on the diagonal. Same outline at menu and icon sizes.
struct RouteMark: Shape {
    func path(in rect:CGRect) -> Path {
        let scale=min(rect.width/230,rect.height/130)
        let x=rect.midX-115*scale, y=rect.midY-65*scale
        var path=Path()
        for points in [
            [(35,134),(92,52),(159,0),(226,0),(123,81),(86,134)],
            [(7,0),(65,0),(91,39),(57,87)]
        ] {
            for (i,p) in points.enumerated() {
                let v=CGPoint(x:x+CGFloat(p.0)*scale,y:y+CGFloat(p.1)*scale)
                if i==0 {path.move(to:v)} else {path.addLine(to:v)}
            }
            path.closeSubpath()
        }
        return path
    }
}
struct Crest:View {
    var size:CGFloat=36
    var body:some View {
        let tile=RoundedRectangle(cornerRadius:size*0.235,style:.continuous)
        ZStack {
            tile.fill(LinearGradient(stops:[
                .init(color:Color(white:0.32),location:0),
                .init(color:Color(white:0.265),location:0.22),
                .init(color:Color(red:0.135,green:0.14,blue:0.15),location:0.66)
            ],startPoint:.top,endPoint:.bottom))
            tile.strokeBorder(LinearGradient(colors:[.white.opacity(0.56),.white.opacity(0.08),.black.opacity(0.25),.white.opacity(0.12)],startPoint:.topLeading,endPoint:.bottomTrailing),lineWidth:max(0.6,size*0.012)).blur(radius:size*0.005)
            RouteMark().fill(LinearGradient(colors:[Color(red:1,green:0.99,blue:0.96),Color(red:0.91,green:0.90,blue:0.87)],startPoint:.top,endPoint:.bottom))
                .frame(width:size*0.50,height:size*0.285)
        }.frame(width:size,height:size)
    }
}
struct Wordmark:View {
    var size:CGFloat=17
    var body:some View {
        HStack(spacing:size*0.38) {
            RouteMark().fill(LinearGradient(colors:[Brand.link,Brand.blue],startPoint:.topLeading,endPoint:.bottomTrailing)).frame(width:size*1.6,height:size*0.92)
            Text("RouteSwitch").font(.system(size:size,weight:.bold)).tracking(-size*0.055)
        }.fixedSize()
    }
}
@MainActor enum StatusArt {
    static let idle=render(false)
    static let active=render(true)
    static func render(_ on:Bool)->NSImage {
        let content=HStack(alignment:.bottom,spacing:1) {
            RouteMark().frame(width:21,height:16)
            if on {Circle().frame(width:4,height:4).padding(.bottom,2)}
        }.foregroundStyle(.white).fixedSize()
        let renderer=ImageRenderer(content:content)
        renderer.scale=3
        let image=renderer.nsImage ?? NSImage(systemSymbolName:"network",accessibilityDescription:nil)!
        image.isTemplate=true
        return image
    }
}
