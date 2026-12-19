import SwiftUI
import simd

struct GeoPoint: Equatable {
    var lon:Double
    var lat:Double
    init(_ lon:Double,_ lat:Double) {self.lon=lon;self.lat=lat}
    static func focus(_ city:String)->GeoPoint {
        if let p=Atlas.cities[city] {return GeoPoint(p.0,p.1)}
        return GeoPoint(-98,38)
    }
    var vector:SIMD3<Double> {
        let a=lon*Double.pi/180,b=lat*Double.pi/180
        return SIMD3(cos(b)*sin(a),sin(b),cos(b)*cos(a))
    }
}

struct OrbitCamera {
    typealias V = SIMD3<Double>
    let center:CGPoint
    let r:Double
    let right:V, up:V, front:V
    let distance=5.0
    init(_ size:CGSize,_ focus:GeoPoint) {
        center=CGPoint(x:size.width*0.54,y:size.height*0.5)
        r=min(size.width*0.39,size.height*0.445)
        front=GeoPoint(focus.lon+10,focus.lat-9).vector
        right=simd_normalize(simd_cross(V(0,1,0),front))
        up=simd_cross(front,right)
    }
    func rotate(_ p:V)->V { V(simd_dot(p,right),simd_dot(p,up),simd_dot(p,front)) }
    func project(_ v:V)->CGPoint {
        let k=r*sqrt(distance*distance-1)/(distance-v.z)
        return CGPoint(x:center.x+v.x*k,y:center.y-v.y*k)
    }
    func visible(_ v:V)->Bool {
        if v.z >= 1/distance {return true}
        let p=project(v)
        return hypot(p.x-center.x,p.y-center.y)>r+0.2
    }
    static let land=Atlas.land.map{GeoPoint($0.0,$0.1).vector}
    static let grid:[[V]] = {
        var lines=[[V]]()
        for lat in stride(from:-75,through:75,by:15) {
            lines.append(stride(from:-180,through:180,by:3).map{GeoPoint(Double($0),Double(lat)).vector})
        }
        for lon in stride(from:-180,to:180,by:15) {
            lines.append(stride(from:-90,through:90,by:3).map{GeoPoint(Double(lon),Double($0)).vector})
        }
        return lines
    }()
    func draw(_ ctx:inout GraphicsContext) {
        let disk=Path(ellipseIn:CGRect(x:center.x-r,y:center.y-r,width:2*r,height:2*r))
        let light=simd_normalize(V(-0.67,0.78,0.48))
        let lit=CGPoint(x:center.x-r*0.52,y:center.y-r*0.68)
        ctx.fill(Path(ellipseIn:CGRect(x:center.x-r*1.35,y:center.y-r*1.35,width:2.7*r,height:2.7*r)),with:.radialGradient(Gradient(colors:[.cyan.opacity(0.26),.clear]),center:center,startRadius:r*0.92,endRadius:r*1.28))
        ctx.fill(disk,with:.radialGradient(Gradient(colors:[Color(red:0.16,green:0.38,blue:0.8),Color(red:0.07,green:0.17,blue:0.44),Color(red:0.04,green:0.085,blue:0.24),Color(red:0.018,green:0.03,blue:0.11)]),center:lit,startRadius:0,endRadius:r*1.7))
        var lines=Path()
        for line in Self.grid {
            var start=true
            for v in line {
                let p=rotate(v)
                if p.z<1/distance {start=true;continue}
                if start {lines.move(to:project(p))} else {lines.addLine(to:project(p))}
                start=false
            }
        }
        ctx.stroke(lines,with:.color(.white.opacity(0.12)),lineWidth:0.45)
        var dots=Array(repeating:Path(),count:8)
        for v in Self.land {
            let p=rotate(v)
            if p.z<1/distance {continue}
            let point=project(p)
            let illumination=max(0,min(7,Int((simd_dot(p,light)+0.4)*5.5)))
            let width=r*(0.012+0.012*p.z)
            dots[illumination].addEllipse(in:CGRect(x:point.x-width/2,y:point.y-width/2,width:width,height:width))
        }
        for i in dots.indices {ctx.fill(dots[i],with:.color(Color(red:0.66,green:0.89,blue:1).opacity(0.22+Double(i)*0.11)))}
        ctx.stroke(disk,with:.linearGradient(Gradient(colors:[.cyan.opacity(0.97),.blue.opacity(0.25),.cyan.opacity(0.6)]),startPoint:lit,endPoint:CGPoint(x:center.x+r*0.68,y:center.y+r*0.72)),lineWidth:0.9)
    }
}

struct EarthView:View,Animatable {
    var longitude:Double
    var latitude:Double
    let target:GeoPoint?
    let active:Bool
    let moving:Bool
    var phase:Double?
    var animatableData:AnimatablePair<Double,Double> {
        get { .init(longitude,latitude) }
        set {longitude=newValue.first;latitude=newValue.second}
    }
    var body:some View {
        GeometryReader { geo in
            let camera=OrbitCamera(geo.size,GeoPoint(longitude,latitude))
            Canvas { context,_ in camera.draw(&context) }
            TimelineView(.animation(minimumInterval:1/24,paused: !moving || phase != nil)) { tick in
                let t=phase ?? (moving ? tick.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy:3.6)/3.6:0.52)
                Canvas { ctx,_ in
                    let end=camera.rotate((target ?? GeoPoint(longitude,latitude)).vector)
                    let tangent=simd_normalize(simd_cross(SIMD3<Double>(0.35,1,0),end))
                    func arc(_ u:Double)->SIMD3<Double> {
                        let angle=(1-u)*2.12
                        return (cos(angle)*end+sin(angle)*tangent)*(1+0.38*sin(.pi*u))
                    }
                    var path=Path(),first=true
                    for i in 0...96 {
                        let pos=arc(Double(i)/96)
                        if !camera.visible(pos){first=true;continue}
                        if first {path.move(to:camera.project(pos))} else {path.addLine(to:camera.project(pos))}
                        first=false
                    }
                    let color=active ? Color(red:0.56,green:0.91,blue:0.72):Color.white
                    ctx.stroke(path,with:.color(color.opacity(0.72)),style:StrokeStyle(lineWidth:1,lineCap:.round,dash:active ? []:[2,3]))
                    func dot(_ v:SIMD3<Double>,_ diameter:Double,_ c:Color) {
                        let p=camera.project(v)
                        ctx.fill(Path(ellipseIn:CGRect(x:p.x-diameter/2,y:p.y-diameter/2,width:diameter,height:diameter)),with:.color(c))
                    }
                    if moving && camera.visible(arc(t)) {
                        dot(arc(t),11,color.opacity(0.18));dot(arc(t),4,color)
                    }
                    if target != nil && camera.visible(end) {
                        dot(end,20+10*t,color.opacity(0.15*(1-t)))
                        dot(end,15,color.opacity(0.3));dot(end,9,.black.opacity(0.75));dot(end,6,color)
                    }
                }
            }
        }
    }
}

struct Globe: View {
    let destination:GeoPoint?
    let active:Bool
    var searching=false
    @Environment(\.accessibilityReduceMotion) var reduced
    @State private var camera=GeoPoint(-20,25)
    var body: some View {
        EarthView(longitude:camera.lon,latitude:camera.lat,
                  target:destination,
                  active:active,moving: !reduced && (active || searching))
            .onChange(of:destination,initial:true) {
                var next=destination ?? GeoPoint(-98,38)
                while next.lon-camera.lon>180 {next.lon-=360}
                while next.lon-camera.lon < -180 {next.lon+=360}
                withAnimation(reduced ? nil:.easeInOut(duration:1.15)) {camera=next}
            }
            .accessibilityHidden(true).allowsHitTesting(false)
    }
}
struct Elapsed:View {
    let start:Date
    var body: some View {
        TimelineView(.periodic(from:start,by:1)) { context in
            let t=max(0,Int(context.date.timeIntervalSince(start)))
            Text(String(format:"%02d:%02d:%02d",t/3600,t/60%60,t%60)).monospacedDigit()
        }
    }
}

struct SearchBar:View {
    let prompt:String
    @Binding var text:String
    var body:some View {
        HStack(spacing:8) {
            Image(systemName:"magnifyingglass").foregroundStyle(.secondary)
            TextField(prompt,text:$text).textFieldStyle(.plain)
            if !text.isEmpty {
                Button {text=""} label:{ Image(systemName:"xmark.circle.fill").foregroundStyle(.secondary) }.buttonStyle(.plain).accessibilityLabel("Clear search")
            }
        }.padding(.horizontal,11).frame(height:33).background(Color.primary.opacity(0.05),in:RoundedRectangle(cornerRadius:9))
    }
}
