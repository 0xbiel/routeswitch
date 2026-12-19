import SwiftUI
@main struct Icon {
    @MainActor static func main() throws {
        for size in [16,32,128,256,512] {
            for factor in [1,2] {
                let w=CGFloat(size*factor)
                let view=Crest(size:w*0.82)
                    .shadow(color:.black.opacity(0.3),radius:w*0.025,y:w*0.024)
                    .frame(width:w,height:w)
                let renderer=ImageRenderer(content:view)
                let file="icon_\(size)x\(size)"+(factor==2 ? "@2x":"")+".png"
                let rep=NSBitmapImageRep(cgImage:renderer.cgImage!)
                try rep.representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:CommandLine.arguments[1]+"/"+file))
            }
        }
    }
}
