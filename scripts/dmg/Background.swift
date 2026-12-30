// Render at 1x and 2x. Finder supplies the two draggable icons and their labels.
import AppKit
import Foundation

let folder = URL(fileURLWithPath: CommandLine.arguments[1])
let version = CommandLine.arguments[2]
let ink = NSColor(srgbRed: 0.055, green: 0.19, blue: 0.22, alpha: 1)
let teal = NSColor(srgbRed: 0.02, green: 0.45, blue: 0.46, alpha: 1)
let pale = NSColor(srgbRed: 0.88, green: 0.97, blue: 0.96, alpha: 1)
let muted = NSColor(srgbRed: 0.24, green: 0.39, blue: 0.43, alpha: 1)
let size = NSSize(width: 660, height: 460)

func label(
    _ value: String, center: CGFloat, y: CGFloat, size: CGFloat,
    weight: NSFont.Weight, color: NSColor
) {
    let font = NSFont.systemFont(ofSize: size, weight: weight)
    let string = NSAttributedString(
        string: value,
        attributes: [
            .font: font, .foregroundColor: color,
        ])
    string.draw(at: NSPoint(x: center - string.size().width / 2, y: y - string.size().height / 2))
}

for scale in [1, 2] {
    let bitmap = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: Int(size.width) * scale,
        pixelsHigh: Int(size.height) * scale, bitsPerSample: 8, samplesPerPixel: 4,
        hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    bitmap.size = size
    NSGraphicsContext.saveGraphicsState()
    let context = NSGraphicsContext(bitmapImageRep: bitmap)!
    NSGraphicsContext.current = context
    let ctx = context.cgContext
    ctx.translateBy(x: 0, y: 54)
    let canvas = NSRect(origin: .zero, size: size)
    NSGradient(starting: pale, ending: .white)!.draw(in: canvas, angle: 88)
    // A small double-square mark matches the menu bar symbol.
    for (x, y, color) in [(34, 348, teal.withAlphaComponent(0.37)), (43, 339, teal)] {
        color.setFill()
        NSBezierPath(roundedRect: NSRect(x: x, y: y, width: 23, height: 23), xRadius: 6, yRadius: 6).fill()
    }
    label("AppDuet", center: 126, y: 356, size: 23, weight: .bold, color: ink)
    label("v" + version + "   /   Universal", center: 551, y: 355, size: 13, weight: .medium, color: muted)

    for x in [158, 502] {
        let box = NSRect(x: x - 100, y: 116, width: 200, height: 187)
        NSColor.white.withAlphaComponent(0.88).setFill()
        NSBezierPath(roundedRect: box, xRadius: 29, yRadius: 29).fill()
        teal.withAlphaComponent(0.13).setStroke()
        NSBezierPath(roundedRect: box.insetBy(dx: 0.5, dy: 0.5), xRadius: 29, yRadius: 29).stroke()
    }
    teal.setStroke()
    let arrow = NSBezierPath()
    arrow.move(to: NSPoint(x: 296, y: 219))
    arrow.line(to: NSPoint(x: 363, y: 219))
    arrow.move(to: NSPoint(x: 346, y: 236))
    arrow.line(to: NSPoint(x: 363, y: 219))
    arrow.line(to: NSPoint(x: 346, y: 202))
    arrow.lineWidth = 5
    arrow.lineCapStyle = .round
    arrow.lineJoinStyle = .round
    arrow.stroke()
    label("Drag AppDuet to Applications", center: 330, y: 71, size: 20, weight: .semibold, color: ink)
    label("将 AppDuet 拖入「应用程序」文件夹", center: 330, y: 41, size: 15, weight: .regular, color: muted)
    NSGraphicsContext.restoreGraphicsState()
    let name = scale == 1 ? "background.png" : "background@2x.png"
    try bitmap.representation(using: .png, properties: [:])!.write(to: folder.appendingPathComponent(name))
}
