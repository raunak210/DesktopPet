import AppKit
import ImageIO

// Read-only atlas measurements used to map generated cells without editing their alpha.
@main struct InspectAtlas {
    static func main() throws {
        let args = CommandLine.arguments
        let url = URL(fileURLWithPath: args[1])
        let columns = Int(args[2])!, rows = Int(args[3])!
        // Optional per-row crop offsets account for a generated pose sitting too
        // close to a nominal grid boundary. This measures different rectangles;
        // the source pixels and their alpha are never edited.
        let offsetArgument = args.dropFirst(4).first { !$0.hasPrefix("--") }
        let rowOffsets = offsetArgument?.split(separator: ",").map { Int($0)! }
                                       ?? [Int](repeating: 0, count: rows)
        let registerX = args.contains("--register-x")
        precondition(rowOffsets.count == rows, "Supply one vertical crop offset per row")
        let src = CGImageSourceCreateWithURL(url as CFURL, nil)!
        let image = CGImageSourceCreateImageAtIndex(src, 0, nil)!
        let w = image.width, h = image.height
        var pixels = [UInt8](repeating: 0, count: w * h * 4)
        pixels.withUnsafeMutableBytes { bytes in
            let context = CGContext(data: bytes.baseAddress, width: w, height: h, bitsPerComponent: 8,
                                    bytesPerRow: w * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
            context.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        }
        // Optional registration finds the main connected drawing in each nominal
        // cell, then centres an equally sized crop around it. This corrects sheet
        // placement drift, including poses that cross an invisible grid boundary.
        // It changes only metadata: source pixels and authored alpha stay intact.
        struct Component {
            var count = 0, minX = Int.max, minY = Int.max, maxX = -1, maxY = -1
        }
        var mainComponents: [Int: Component] = [:]
        if registerX {
            var visited = [Bool](repeating: false, count: w * h)
            for start in 0..<(w * h) where !visited[start] && pixels[start * 4 + 3] > 32 {
                var queue = [start], head = 0, component = Component()
                visited[start] = true
                while head < queue.count {
                    let p = queue[head]; head += 1
                    let x = p % w, y = p / w
                    component.count += 1
                    component.minX = min(component.minX, x); component.maxX = max(component.maxX, x)
                    component.minY = min(component.minY, y); component.maxY = max(component.maxY, y)
                    for (dx, dy) in [(-1,0),(1,0),(0,-1),(0,1)] {
                        let nx = x + dx, ny = y + dy
                        guard nx >= 0 && nx < w && ny >= 0 && ny < h else { continue }
                        let next = ny * w + nx
                        if !visited[next] && pixels[next * 4 + 3] > 32 {
                            visited[next] = true; queue.append(next)
                        }
                    }
                }
                guard component.count > 200 else { continue }
                let col = min(columns - 1, ((component.minX + component.maxX) / 2) * columns / w)
                let row = min(rows - 1, ((component.minY + component.maxY) / 2) * rows / h)
                let key = row * columns + col
                if component.count > (mainComponents[key]?.count ?? 0) { mainComponents[key] = component }
            }
        }
        var cells: [[String: Any]] = []
        for row in 0..<rows { for col in 0..<columns {
            var x0 = col * w / columns, x1 = (col + 1) * w / columns
            var registrationX = Double(x1 - x0) / 2
            if registerX {
                guard let component = mainComponents[row * columns + col] else {
                    throw NSError(domain: "InspectAtlas", code: 1,
                                  userInfo: [NSLocalizedDescriptionKey: "Missing drawing at row \(row), column \(col)"])
                }
                let cropWidth = x1 - x0
                x0 = max(0, min(w - cropWidth, (component.minX + component.maxX + 1 - cropWidth) / 2))
                x1 = x0 + cropWidth
                registrationX = Double(component.minX + component.maxX + 1) / 2 - Double(x0)
            }
            let y0 = row * h / rows + rowOffsets[row], y1 = (row + 1) * h / rows + rowOffsets[row]
            precondition(y0 >= 0 && y1 <= h, "Crop offset exceeds image bounds")
            let cw = x1 - x0, ch = y1 - y0
            var minX = cw, maxX = -1, minY = ch, maxY = -1
            var transparent = 0, solid = 0, edge = 0
            for y in y0..<y1 { for x in x0..<x1 {
                let a = pixels[(y * w + x) * 4 + 3]
                if a < 8 { transparent += 1 }
                if a >= 240 { solid += 1 }
                if a > 32 {
                    minX = min(minX, x - x0); maxX = max(maxX, x - x0)
                    minY = min(minY, y - y0); maxY = max(maxY, y - y0)
                    if x == x0 || x == x1 - 1 || y == y0 || y == y1 - 1 { edge += 1 }
                }
            } }
            var bowWidth = 0
            if maxX >= minX {
                var black = [Bool](repeating: false, count: cw * ch)
                let limit = min(ch, minY + max(24, (maxY - minY + 1) / 3))
                for y in minY..<limit { for x in 0..<cw {
                    let p = ((y0 + y) * w + x0 + x) * 4
                    black[y * cw + x] = pixels[p + 3] > 200 && max(pixels[p], pixels[p + 1], pixels[p + 2]) < 65
                } }
                for _ in 0..<2 {
                    var next = [Bool](repeating: false, count: cw * ch)
                    for y in 1..<(ch - 1) { for x in 1..<(cw - 1) {
                        let p = y * cw + x
                        next[p] = black[p] && black[p - 1] && black[p + 1] && black[p - cw] && black[p + cw]
                    } }
                    black = next
                }
                var best = 0
                for start in black.indices where black[start] {
                    var queue = [start], head = 0, left = cw, right = 0
                    black[start] = false
                    while head < queue.count {
                        let p = queue[head]; head += 1
                        let x = p % cw, y = p / cw
                        left = min(left, x); right = max(right, x)
                        for (dx, dy) in [(-1,0),(1,0),(0,-1),(0,1)] {
                            let nx = x + dx, ny = y + dy
                            if nx >= 0 && nx < cw && ny >= 0 && ny < ch && black[ny * cw + nx] {
                                black[ny * cw + nx] = false; queue.append(ny * cw + nx)
                            }
                        }
                    }
                    if queue.count > best { best = queue.count; bowWidth = right - left + 5 }
                }
            }
            var cell: [String: Any] = ["row": row, "column": col, "rect": [x0,y0,x1,y1], "registrationX": registrationX,
                          "bounds": [minX,minY,maxX + 1,maxY + 1], "bowWidth": bowWidth,
                          "edgePixels": edge, "transparentFraction": Double(transparent) / Double(cw * ch),
                          "solidPixels": solid]
            if let component = mainComponents[row * columns + col] {
                cell["mainBounds"] = [component.minX, component.minY, component.maxX + 1, component.maxY + 1]
            }
            cells.append(cell)
        } }
        let report: [String: Any] = ["file": url.lastPathComponent, "width": w, "height": h,
                                    "registeredX": registerX, "cells": cells]
        let data = try JSONSerialization.data(withJSONObject: report, options: [.prettyPrinted, .sortedKeys])
        FileHandle.standardOutput.write(data)
    }
}
