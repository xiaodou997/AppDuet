import AppKit

public enum Tint: String, CaseIterable {
    case blue, violet, orange, rose, jade, slate
    public var label: String {
        switch self {
        case .blue: return L("tint.blue")
        case .violet: return L("tint.violet")
        case .orange: return L("tint.orange")
        case .rose: return L("tint.rose")
        case .jade: return L("tint.jade")
        case .slate: return L("tint.slate")
        }
    }

    private var colors: (Int, Int) {
        switch self {
        case .blue: return (0x3dc4ff, 0x2936d4)
        case .violet: return (0xc38bff, 0x642ac4)
        case .orange: return (0xffbe43, 0xdb4809)
        case .rose: return (0xff8baa, 0xbf185b)
        case .jade: return (0x33dfc4, 0x006874)
        case .slate: return (0x91a4b9, 0x223141)
        }
    }
    private func rgb(_ code: Int) -> NSColor {
        NSColor(
            srgbRed: CGFloat(code >> 16) / 255, green: CGFloat((code >> 8) & 255) / 255,
            blue: CGFloat(code & 255) / 255, alpha: 1)
    }
    public var light: NSColor { rgb(colors.0) }
    public var deep: NSColor { rgb(colors.1) }
}

public enum Badge {
    public static func make(in root: URL, slot: Slot? = nil, tint: Tint = .blue) throws -> URL {
        let name = slot == nil ? "DualMac" : "Badge"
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
                let main = slot == nil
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
                    : tint.light
                let deep =
                    main
                    ? NSColor(srgbRed: 0.01, green: 0.36, blue: 0.48, alpha: 1)
                    : tint.deep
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
                        roundedRect: NSRect(x: 204, y: 282, width: 616, height: 512), xRadius: 175,
                        yRadius: 175)
                    NSColor.white.setFill()
                    bubble.fill()
                    let tail = NSBezierPath()
                    tail.move(to: NSPoint(x: 344, y: 380))
                    tail.line(to: NSPoint(x: 302, y: 187))
                    tail.line(to: NSPoint(x: 521, y: 345))
                    tail.close()
                    tail.fill()
                    let digits = String(slot?.id ?? 2)
                    let text = NSAttributedString(
                        string: digits,
                        attributes: [
                            .font: NSFont.systemFont(
                                ofSize: min(420, 770 / CGFloat(digits.count)), weight: .heavy),
                            .foregroundColor: deep,
                        ])
                    let extent = text.size()
                    text.draw(at: NSPoint(x: 512 - extent.width / 2, y: 546 - extent.height / 2))
                }
                NSGraphicsContext.restoreGraphicsState()
                let filename = "icon_\(size)x\(size)" + (scale == 2 ? "@2x" : "") + ".png"
                guard let png = image.representation(using: .png, properties: [:]) else {
                    throw DualError(L("errors.icon"), .icon)
                }
                try png.write(
                    to: folder.appendingPathComponent(filename))
            }
        }

        let out = root.appendingPathComponent(name + ".icns")
        _ = try command("/usr/bin/iconutil", ["-c", "icns", folder.path, "-o", out.path])
        return out
    }
}
