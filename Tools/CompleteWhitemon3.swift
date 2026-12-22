import AppKit
import ImageIO

// Reproducible fallback for the three atlases image generation could not finish.
// Retains the completed character drawings and wing cycles, adds face expressions
// and restrained pose motion, and records the source of every action.
private let cell = 181
private let space = CGColorSpace(name: CGColorSpace.sRGB)!
private let ink = CGColor(red: 0.18, green: 0.20, blue: 0.25, alpha: 1)
private struct Pixels {
    var w: Int, h: Int, bytes: [UInt8]
    init(_ w: Int, _ h: Int) { self.w = w; self.h = h; bytes = .init(repeating: 0, count: w*h*4) }
    init(_ image: CGImage) {
        self.init(image.width, image.height)
        draw { $0.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height)) }
    }
    mutating func draw(_ body: (CGContext) -> Void) {
        let width = w, height = h
        bytes.withUnsafeMutableBytes {
            let c = CGContext(data: $0.baseAddress, width: width, height: height,
                              bitsPerComponent: 8, bytesPerRow: width*4, space: space,
                              bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
            c.interpolationQuality = .high
            body(c)
        }
    }
    var image: CGImage {
        CGImage(width: w, height: h, bitsPerComponent: 8, bitsPerPixel: 32,
                bytesPerRow: w*4, space: space,
                bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                provider: CGDataProvider(data: Data(bytes) as CFData)!, decode: nil,
                shouldInterpolate: true, intent: .defaultIntent)!
    }
    func save(_ path: String) {
        let d = CGImageDestinationCreateWithURL(URL(fileURLWithPath: path) as CFURL,
                                               "public.png" as CFString, 1, nil)!
        CGImageDestinationAddImage(d, image, nil)
        precondition(CGImageDestinationFinalize(d))
    }
    func darkPieces() -> [CGRect] {
        var dark = (0..<w*h).map { bytes[$0*4+3] > 180 && max(bytes[$0*4], bytes[$0*4+1], bytes[$0*4+2]) < 110 }
        var result: [CGRect] = []
        for start in dark.indices where dark[start] {
            var queue = [start], head = 0, l = w, t = h, r = 0, b = 0
            dark[start] = false
            while head < queue.count {
                let p = queue[head]; head += 1
                let x = p % w, y = p / w
                l = min(l,x); r = max(r,x); t = min(t,y); b = max(b,y)
                for (dx,dy) in [(-1,0),(1,0),(0,-1),(0,1)] {
                    let nx = x+dx, ny = y+dy
                    if nx >= 0 && nx < w && ny >= 0 && ny < h && dark[ny*w+nx] {
                        dark[ny*w+nx] = false; queue.append(ny*w+nx)
                    }
                }
            }
            if queue.count >= 3 && queue.count <= 85 {
                result.append(CGRect(x:l,y:t,width:r-l+1,height:b-t+1))
            }
        }
        return result
    }
    mutating func eraseFeature(_ box: CGRect) {
        // Interpolate the existing face color across just the old ink feature.
        let r = box.insetBy(dx: -2, dy: -2).integral
        for y in Int(r.minY)..<Int(r.maxY) {
            let x0 = Int(r.minX), x1 = Int(r.maxX)
            let l = (y*w+x0-1)*4, rr = (y*w+x1+1)*4
            for x in x0..<x1 {
                let f = Double(x-x0+1)/Double(x1-x0+2), p = (y*w+x)*4
                for k in 0..<3 {
                    bytes[p+k] = UInt8((Double(bytes[l+k])*(1-f)+Double(bytes[rr+k])*f).rounded())
                }
                bytes[p+3] = 255
            }
        }
    }
}

private func expression(_ name: String, phase: Int, pixels: inout Pixels, anchor: Double, bounds: [Int]) {
    let pieces = pixels.darkPieces(), top = Double(bounds[1]), height = Double(bounds[3]-bounds[1])
    let eyes = pieces.filter { $0.width <= 11 && $0.height <= 14 && $0.midY > top+height*0.37 && $0.midY < top+height*0.60 }
    let pairs = eyes.flatMap { l in eyes.compactMap { r -> (CGRect,CGRect)? in
        guard l.midX >= anchor-33 && l.midX <= anchor-17,
              r.midX > anchor-17 && r.midX < anchor+10,
              r.midX-l.midX > 18 && r.midX-l.midX < 30, abs(r.midY-l.midY) < 4 else { return nil }
        return (l,r)
    } }
    guard let (left,right) = pairs.max(by: { $0.0.width*$0.0.height+$0.1.width*$0.1.height < $1.0.width*$1.0.height+$1.1.width*$1.1.height }) else {
        fatalError("Missing face landmarks for \(name) frame \(phase)")
    }
    let eyeY = (left.midY+right.midY)/2, midX = (left.midX+right.midX)/2
    let mouth = pieces.filter { $0.midX > left.midX+3 && $0.midX < right.midX-3 && $0.midY > eyeY+5 && $0.midY < eyeY+17 && $0.width < 14 && $0.height < 12 }.min { abs($0.midX-midX) < abs($1.midX-midX) }
    pixels.eraseFeature(left); pixels.eraseFeature(right)
    if let mouth { pixels.eraseFeature(mouth) }
    let mouthY = mouth?.midY ?? eyeY+10
    let wave = sin(Double(phase)*Double.pi/4)
    pixels.draw { c in
        // Face landmarks use image coordinates (row zero at the top).
        c.translateBy(x:0,y:CGFloat(cell)); c.scaleBy(x:1,y:-1)
        c.setStrokeColor(ink); c.setFillColor(ink); c.setLineWidth(1.35); c.setLineCap(.round)
        func curve(_ x: Double, _ y: Double, _ width: Double, _ bend: Double) {
            c.move(to:CGPoint(x:x-width/2,y:y)); c.addQuadCurve(to:CGPoint(x:x+width/2,y:y),control:CGPoint(x:x,y:y+bend)); c.strokePath()
        }
        func oval(_ x: Double,_ y: Double,_ width: Double = 4,_ height: Double = 8) {
            c.setFillColor(ink); c.fillEllipse(in:CGRect(x:x-width/2,y:y-height/2,width:width,height:height))
            c.setFillColor(CGColor(gray:1,alpha:0.95)); c.fillEllipse(in:CGRect(x:x-width*0.22,y:y-height*0.3,width:1.2,height:1.6)); c.setFillColor(ink)
        }
        func smile(_ size: Double = 6) { curve(midX,mouthY-1,size,3) }
        func openMouth(_ height: Double) { c.fillEllipse(in:CGRect(x:midX-2.5,y:mouthY-2,width:5,height:height)) }
        let xs = [left.midX,right.midX]
        switch name {
        case "smug", "pout":
            for (i,x) in xs.enumerated() {
                curve(x,eyeY+1,6,1)
                c.move(to:CGPoint(x:x-3,y:eyeY-5+(i == 0 ? -1:1)))
                c.addLine(to:CGPoint(x:x+3,y:eyeY-5+(i == 0 ? 1:-1))); c.strokePath()
            }
            curve(midX,mouthY, name == "pout" ? 4:6,-2)
        case "cry":
            for x in xs {
                curve(x,eyeY,7,-3)
                c.setFillColor(CGColor(red:0.44,green:0.75,blue:0.96,alpha:0.9))
                c.fillEllipse(in:CGRect(x:x-1.3,y:eyeY+3+wave,width:2.6,height:5))
                c.setFillColor(ink)
            }
            curve(midX,mouthY,6,-3)
        case "confused", "think", "drag":
            oval(left.midX,eyeY-0.5); oval(right.midX,eyeY+0.5)
            curve(left.midX,eyeY-7,6,-2); curve(right.midX,eyeY-7,6,name == "drag" ? -2:2)
            curve(midX,mouthY,4,name == "drag" ? -2:0)
        case "shocked", "surprised":
            let openness = name == "shocked" ? min(1,Double(phase)/3):0.8+0.2*wave
            for x in xs { oval(x,eyeY,4.2,7+2*openness); curve(x,eyeY-8,5,-2) }
            openMouth(3+3*openness)
        case "chatty":
            for x in xs { if phase == 3 { curve(x,eyeY,6,1) } else { oval(x,eyeY) } }
            openMouth(2+4*(0.5+0.5*wave))
        case "hit":
            for (i,x) in xs.enumerated() {
                let d: Double = i == 0 ? 1:-1
                c.move(to:CGPoint(x:x-3*d,y:eyeY-3)); c.addLine(to:CGPoint(x:x+2*d,y:eyeY)); c.addLine(to:CGPoint(x:x-3*d,y:eyeY+3)); c.strokePath()
            }
            curve(midX,mouthY,6,-2)
        case "dizzy":
            for x in xs {
                for j in 0...30 {
                    let t = Double(j)/30, a = t*Double.pi*3.8+wave*0.2, r = 0.3+t*3.5
                    let p = CGPoint(x:x+cos(a)*r,y:eyeY+sin(a)*r)
                    if j == 0 { c.move(to:p) } else { c.addLine(to:p) }
                }
                c.strokePath()
            }
            curve(midX,mouthY,5,-1)
        case "click":
            for x in xs { if phase > 2 && phase < 6 { curve(x,eyeY,7,-3) } else { oval(x,eyeY) } }
            smile(7)
        default:
            for x in xs { oval(x,eyeY) }; smile()
        }
    }
}

private struct Recipe {
    let action: String, sheet: String, row: Int, face: Bool, tilt: Double
}

@main struct CompleteWhitemon3 {
    static func main() throws {
        let recipes: [(String,[Recipe])] = [
            ("moods", [
                .init(action:"smug",sheet:"movement",row:0,face:true,tilt:0),
                .init(action:"cry",sheet:"movement",row:0,face:true,tilt:1),
                .init(action:"confused",sheet:"movement",row:0,face:true,tilt:3),
                .init(action:"pout",sheet:"movement",row:0,face:true,tilt:0),
                .init(action:"shocked",sheet:"movement",row:0,face:true,tilt:2),
                .init(action:"surprised",sheet:"movement",row:0,face:true,tilt:1)]),
            ("gestures", [
                .init(action:"thumbsUp",sheet:"joy",row:1,face:false,tilt:1.5),
                .init(action:"chatty",sheet:"movement",row:0,face:true,tilt:1),
                .init(action:"flex",sheet:"joy",row:5,face:false,tilt:1),
                .init(action:"wave",sheet:"affection",row:2,face:false,tilt:2),
                .init(action:"think",sheet:"movement",row:0,face:true,tilt:2),
                .init(action:"idea",sheet:"joy",row:0,face:false,tilt:1.5)]),
            ("reactions", [
                .init(action:"click",sheet:"movement",row:0,face:true,tilt:2),
                .init(action:"hit",sheet:"movement",row:0,face:true,tilt:4),
                .init(action:"ko",sheet:"rest",row:3,face:false,tilt:2),
                .init(action:"recover",sheet:"rest",row:5,face:false,tilt:1.5),
                .init(action:"dizzy",sheet:"movement",row:0,face:true,tilt:3),
                .init(action:"drag",sheet:"movement",row:0,face:true,tilt:2)])
        ]
        var sheets: [String:CGImage] = [:], reports: [String:[[String:Any]]] = [:]
        for name in ["movement","joy","affection","rest"] {
            sheets[name] = CGImageSourceCreateImageAtIndex(CGImageSourceCreateWithURL(URL(fileURLWithPath:"Resources/whitemon3-\(name).png") as CFURL,nil)!,0,nil)!
            let report = try JSONSerialization.jsonObject(with:Data(contentsOf:URL(fileURLWithPath:"build/whitemon3/\(name).json"))) as! [String:Any]
            reports[name] = report["cells"] as? [[String:Any]]
        }
        var provenance: [[String:Any]] = []
        for (name, rows) in recipes {
            var atlas = Pixels(cell*8,cell*6)
            for (row,recipe) in rows.enumerated() {
                for column in 0..<8 {
                    let report = reports[recipe.sheet]![recipe.row*8+column]
                    let r = report["rect"] as! [Int], anchor = report["registrationX"] as! Double
                    let cut = sheets[recipe.sheet]!.cropping(to:CGRect(x:r[0],y:r[1],width:r[2]-r[0],height:r[3]-r[1]))!
                    var pose = Pixels(cut)
                    if recipe.face { expression(recipe.action,phase:column,pixels:&pose,anchor:anchor,bounds:report["bounds"] as! [Int]) }
                    let phase = Double(column)*Double.pi/4
                    let oneShot = ["hit","click","shocked","recover"].contains(recipe.action)
                    let envelope = oneShot ? sin(Double(column)*Double.pi/7):sin(phase)
                    var frame = Pixels(cell,cell)
                    frame.draw { c in
                        c.translateBy(x:Double(cell)/2,y:Double(cell)/2)
                        c.rotate(by:recipe.tilt*Double.pi/180*envelope)
                        c.translateBy(x:-Double(cell)/2,y:-Double(cell)/2)
                        c.draw(pose.image,in:CGRect(x:Double(cell)/2-anchor,y:envelope*0.8,width:Double(cell),height:Double(cell)))
                    }
                    for y in 0..<cell {
                        let from = y*cell*4, to = ((row*cell+y)*atlas.w+column*cell)*4
                        atlas.bytes.replaceSubrange(to..<(to+cell*4),with:frame.bytes[from..<(from+cell*4)])
                    }
                }
                provenance.append(["action":recipe.action,"atlas":name,"sourceAtlas":recipe.sheet,
                                   "sourceRow":recipe.row,"redrawnExpression":recipe.face,"tiltDegrees":recipe.tilt])
            }
            atlas.save("Resources/whitemon3-\(name).png")
            print("Completed \(name): 48 adapted airborne frames")
        }
        let data = try JSONSerialization.data(withJSONObject:["method":"Existing generated flight drawings, local face redrawing and small pose transforms","tool":"Tools/CompleteWhitemon3.swift","actions":provenance],options:[.prettyPrinted,.sortedKeys])
        try data.write(to:URL(fileURLWithPath:"output/whitemon3/adapted-frames.json"))
    }
}
