import AppKit

let root = URL(fileURLWithPath: CommandLine.arguments[1])
for name in ["DualMac", "Second"] {
    let folder = root.appendingPathComponent("\(name).iconset")
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    for size in [16, 32, 128, 256, 512] {
        for scale in [1, 2] {
            let side = size * scale
            let image = NSBitmapImageRep(
                bitmapDataPlanes: nil, pixelsWide: side, pixelsHigh: side, bitsPerSample: 8,
                samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                bytesPerRow: 0, bitsPerPixel: 0)!
            let graphics = NSGraphicsContext(bitmapImageRep: image)!
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = graphics
            let c = graphics.cgContext
            c.scaleBy(x: CGFloat(side) / 1024, y: CGFloat(side) / 1024)
            let main = name == "DualMac"
            func square(_ x: Int, _ y: Int, _ width: Int, _ radius: CGFloat) -> NSBezierPath {
                NSBezierPath(
                    roundedRect: NSRect(x: x, y: y, width: width, height: width), xRadius: radius,
                    yRadius: radius)
            }
            let tile = square(92, 92, 840, 198)
            c.saveGState()
            c.setShadow(
                offset: CGSize(width: 0, height: -15), blur: 30,
                color: NSColor.black.withAlphaComponent(0.22).cgColor)
            NSColor.white.setFill()
            tile.fill()
            c.restoreGState()
            let light =
                main
                ? NSColor(srgbRed: 0.13, green: 0.84, blue: 0.74, alpha: 1)
                : NSColor(srgbRed: 0.24, green: 0.77, blue: 1, alpha: 1)
            let deep =
                main
                ? NSColor(srgbRed: 0.01, green: 0.36, blue: 0.48, alpha: 1)
                : NSColor(srgbRed: 0.16, green: 0.21, blue: 0.83, alpha: 1)
            NSGradient(starting: light, ending: deep)!.draw(in: tile, angle: -68)
            NSColor.white.withAlphaComponent(0.5).setStroke()
            tile.lineWidth = 5
            tile.stroke()
            if main {
                NSColor.white.withAlphaComponent(0.58).setFill()
                square(228, 384, 410, 96).fill()
                NSColor.white.setFill()
                let face = square(390, 230, 404, 96)
                c.setShadow(
                    offset: CGSize(width: 0, height: -12), blur: 26,
                    color: deep.withAlphaComponent(0.5).cgColor)
                face.fill()
                deep.setFill()
                for x in [488, 616] {
                    square(x, 335, 76, 30).fill()
                    square(x, 470, 76, 30).fill()
                }
            } else {
                let bubble = NSBezierPath(
                    roundedRect: NSRect(x: 204, y: 282, width: 616, height: 512), xRadius: 175, yRadius: 175)
                NSColor.white.setFill()
                bubble.fill()
                let tail = NSBezierPath()
                tail.move(to: NSPoint(x: 344, y: 380))
                tail.line(to: NSPoint(x: 302, y: 187))
                tail.line(to: NSPoint(x: 521, y: 345))
                tail.close()
                tail.fill()
                let text = NSAttributedString(
                    string: "2",
                    attributes: [
                        .font: NSFont.systemFont(ofSize: 420, weight: .heavy), .foregroundColor: deep,
                    ])
                let extent = text.size()
                text.draw(at: NSPoint(x: 512 - extent.width / 2, y: 546 - extent.height / 2))
            }
            NSGraphicsContext.restoreGraphicsState()
            let filename = "icon_\(size)x\(size)" + (scale == 2 ? "@2x" : "") + ".png"
            try image.representation(using: .png, properties: [:])!.write(
                to: folder.appendingPathComponent(filename))
        }
    }
}
