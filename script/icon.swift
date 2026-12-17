import AppKit

let dst = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
try FileManager.default.createDirectory(at: dst, withIntermediateDirectories: true)
for side in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let n = side * scale
        let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: n, pixelsHigh: n, bitsPerSample: 8, samplesPerPixel: 4,
            hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        let ctx = NSGraphicsContext(bitmapImageRep: rep)!
        NSGraphicsContext.current = ctx
        ctx.cgContext.scaleBy(x: CGFloat(n) / 1024, y: CGFloat(n) / 1024)
        let sky = NSBezierPath(
            roundedRect: NSRect(x: 76, y: 76, width: 872, height: 872), xRadius: 197, yRadius: 197)
        sky.addClip()
        func rgb(_ h: Int) -> NSColor {
            NSColor(
                srgbRed: CGFloat(h >> 16) / 255, green: CGFloat((h >> 8) & 255) / 255, blue: CGFloat(h & 255) / 255,
                alpha: 1)
        }
        NSGradient(starting: rgb(0x94b4fa), ending: rgb(0x272855))!.draw(in: sky, angle: 90)
        rgb(0xffedbe).setFill()
        NSBezierPath(ovalIn: NSRect(x: 490, y: 500, width: 260, height: 260)).fill()
        for (pts, color) in [
            ([(50, 350), (359, 649), (610, 410), (790, 526), (985, 350)], 0xb2d5ff),
            ([(40, 480), (395, 282), (701, 494), (980, 364)], 0x5170ae),
            ([(36, 185), (275, 337), (497, 235), (1030, 425)], 0x243057),
        ] {
            let p = NSBezierPath()
            p.move(to: .zero)
            for (x, y) in pts { p.line(to: NSPoint(x: x, y: y)) }
            p.line(to: NSPoint(x: 1024, y: 0))
            p.close()
            rgb(color).setFill()
            p.fill()
        }
        ctx.flushGraphics()
        NSGraphicsContext.current = nil
        try rep.representation(using: .png, properties: [:])!.write(
            to: dst.appendingPathComponent("icon_\(side)x\(side)\(scale == 2 ? "@2x" : "").png"))
    }
}
