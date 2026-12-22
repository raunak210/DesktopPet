import AppKit
import ImageIO

// Uses actual poses from the expanded user sheet after image generation failed.
// No face repainting: source drawings are cut out, registered, and animated with
// gentle whole-pose movement. Existing click, hit and dizzy rows stay untouched.
private let colorSpace = CGColorSpace(name: CGColorSpace.sRGB)!
private let cell = 181
private struct Raster {
    var w: Int, h: Int, px: [UInt8]
    init(_ w: Int, _ h: Int) { self.w=w; self.h=h; px = .init(repeating:0,count:w*h*4) }
    init(_ image: CGImage) {
        self.init(image.width,image.height)
        draw { $0.draw(image,in:CGRect(x:0,y:0,width:image.width,height:image.height)) }
    }
    mutating func draw(_ block: (CGContext)->Void) {
        let w=w,h=h
        px.withUnsafeMutableBytes {
            let ctx=CGContext(data:$0.baseAddress,width:w,height:h,bitsPerComponent:8,bytesPerRow:w*4,
                              space:colorSpace,bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
            ctx.interpolationQuality = .high
            block(ctx)
        }
    }
    var image: CGImage {
        CGImage(width:w,height:h,bitsPerComponent:8,bitsPerPixel:32,bytesPerRow:w*4,space:colorSpace,
                bitmapInfo:CGBitmapInfo(rawValue:CGImageAlphaInfo.premultipliedLast.rawValue),
                provider:CGDataProvider(data:Data(px) as CFData)!,decode:nil,shouldInterpolate:true,intent:.defaultIntent)!
    }
    func save(_ path:String) {
        let d=CGImageDestinationCreateWithURL(URL(fileURLWithPath:path) as CFURL,"public.png" as CFString,1,nil)!
        CGImageDestinationAddImage(d,image,nil); precondition(CGImageDestinationFinalize(d))
    }
    mutating func removeWhiteBackground() {
        // Only border-connected white is removed. Enclosed white body details
        // remain opaque; a largest-component pass drops detached motion marks.
        var outside=[Bool](repeating:false,count:w*h), queue:[Int]=[]
        func white(_ p:Int)->Bool { min(px[p*4],px[p*4+1],px[p*4+2]) > 233 }
        func neighbours(_ p:Int)->[Int] {
            let x=p%w,y=p/w
            return [(x-1,y),(x+1,y),(x,y-1),(x,y+1)].compactMap { x,y in
                x>=0 && x<w && y>=0 && y<h ? y*w+x:nil
            }
        }
        for p in 0..<w*h where p<w || p>=w*(h-1) || p%w==0 || p%w==w-1 {
            if white(p) && !outside[p] { outside[p]=true; queue.append(p) }
        }
        var head=0
        while head<queue.count {
            let p=queue[head]; head+=1
            for n in neighbours(p) where !outside[n] && white(n) { outside[n]=true; queue.append(n) }
        }
        var labels=[Int](repeating:-1,count:w*h), groups:[[Int]]=[]
        for start in 0..<w*h where !outside[start] && labels[start]<0 {
            var q=[start],i=0; labels[start]=groups.count
            while i<q.count {
                let p=q[i];i+=1
                for n in neighbours(p) where !outside[n] && labels[n]<0 { labels[n]=groups.count;q.append(n) }
            }
            groups.append(q)
        }
        let largest=groups.indices.max { groups[$0].count<groups[$1].count }!
        var keep=labels.map { $0==largest }
        // Retain one antialiased rim, without detached grey motion lines.
        let solid=keep
        for p in 0..<w*h where outside[p] && neighbours(p).contains(where:{solid[$0]}) { keep[p]=true }
        for p in 0..<w*h {
            if !keep[p] { for c in 0..<4 { px[p*4+c]=0 } }
            else if outside[p] {
                let brightness=Double(min(px[p*4],px[p*4+1],px[p*4+2]))
                let a=max(0,min(1,(255-brightness)/22))
                for c in 0..<3 { px[p*4+c]=UInt8(max(0,Double(px[p*4+c])-255*(1-a)).rounded()) }
                px[p*4+3]=UInt8((a*255).rounded())
            }
        }
    }
    var bounds:CGRect {
        var l=w,t=h,r=0,b=0
        for p in 0..<w*h where px[p*4+3]>32 {
            l=min(l,p%w);r=max(r,p%w+1);t=min(t,p/w);b=max(b,p/w+1)
        }
        return CGRect(x:l,y:t,width:r-l,height:b-t)
    }
    func trimmed()->Raster { Raster(image.cropping(to:bounds)!) }
}

@main struct ReviseWhitemon3Reactions {
    static func main() throws {
        func read(_ path:String)->CGImage {
            CGImageSourceCreateImageAtIndex(CGImageSourceCreateWithURL(URL(fileURLWithPath:path) as CFURL,nil)!,0,nil)!
        }
        let reference=read("Resources/whitemon3-reactions-reference.jpeg")
        let factor=Double(reference.width)/2048
        // Rectangles are expressed against the 2048-wide review image.
        let rectangles:[String:[Double]]=[
            "faint":[1782,888,1924,1006],
            "drag":[1038,228,1214,389],
            "droop":[283,447,411,590]
        ]
        var poses:[String:Raster]=[:]
        for (name,r) in rectangles {
            let rect=CGRect(x:r[0]*factor,y:r[1]*factor,width:(r[2]-r[0])*factor,height:(r[3]-r[1])*factor).integral
            var cut=Raster(reference.cropping(to:rect)!)
            cut.removeWhiteBackground();cut=cut.trimmed()
            cut.save("output/whitemon3-revision/\(name)-cutout.png")
            poses[name]=cut
        }
        let previous="output/whitemon3-revision/previous/Resources/whitemon3-reactions.png"
        var atlas=Raster(read(previous))
        let rest=read("Resources/whitemon3-rest.png")
        let report=try JSONSerialization.jsonObject(with:Data(contentsOf:URL(fileURLWithPath:"build/whitemon3/rest.json"))) as! [String:Any]
        let restCells=report["cells"] as! [[String:Any]]
        func wake(_ col:Int)->Raster {
            let r=restCells[5*8+col]["rect"] as! [Int]
            return Raster(rest.cropping(to:CGRect(x:r[0],y:r[1],width:r[2]-r[0],height:r[3]-r[1]))!).trimmed()
        }
        func placed(_ pose:Raster,width:Double,angle:Double=0,stretch:Double=1,lift:Double=0)->Raster {
            var frame=Raster(cell,cell)
            let k=width/Double(pose.w), height=Double(pose.h)*k
            frame.draw { c in
                c.translateBy(x:Double(cell)/2,y:34+height/2+lift)
                c.rotate(by:angle)
                c.scaleBy(x:1/sqrt(stretch),y:stretch)
                c.draw(pose.image,in:CGRect(x:-width/2,y:-height/2,width:width,height:height))
            }
            return frame
        }
        for row in [2,3,5] {
            for column in 0..<8 {
                let phase=Double(column)*Double.pi/4
                let frame:Raster
                if row==2 {
                    frame=placed(poses["faint"]!,width:137,angle:sin(phase)*0.005,
                                 stretch:1+cos(phase)*0.009,lift:sin(phase)*0.25)
                } else if row==5 {
                    frame=placed(poses["drag"]!,width:137,angle:sin(phase)*0.035,
                                 stretch:1+cos(phase)*0.012,lift:sin(phase)*1.0)
                } else {
                    // Roll up from the supplied fainted pose, then regain the
                    // supplied drooping stance before the approved wake poses.
                    switch column {
                    case 0...2:
                        frame=placed(poses["faint"]!,width:137,angle:-Double(column)*0.16,lift:Double(column)*2)
                    case 3...4:
                        frame=placed(poses["droop"]!,width:100,angle:Double(4-column)*0.10,stretch:0.95+Double(column-3)*0.05)
                    default:
                        frame=placed(wake(column),width:149,angle:Double(7-column)*0.015)
                    }
                }
                for y in 0..<cell {
                    let start=y*cell*4, destination=((row*cell+y)*atlas.w+column*cell)*4
                    atlas.px.replaceSubrange(destination..<destination+cell*4,with:frame.px[start..<start+cell*4])
                }
            }
        }
        atlas.save("Resources/whitemon3-reactions.png")
        let record:[String:Any]=[
            "source":"Resources/whitemon3-reactions-reference.jpeg",
            "sourceWidth":reference.width,"rectanglesAt2048Width":rectangles,
            "tool":"Tools/ReviseWhitemon3Reactions.swift",
            "replacedActions":["ko","recover","drag"],
            "retainedActions":["click","hit","dizzy"],
            "method":"Source pose cutouts, slight breathing/pendulum transforms, recovery through source and existing wake poses; no repainted faces",
            "generationAttempt":"Built-in image tool rejected the reaction sheet; prior approved source-sprite fallback used"
        ]
        try JSONSerialization.data(withJSONObject:record,options:[.prettyPrinted,.sortedKeys]).write(to:URL(fileURLWithPath:"output/whitemon3-revision/source-poses.json"))
        print("Replaced KO, recovery and drag using original reference poses; retained the other reaction rows")
    }
}
