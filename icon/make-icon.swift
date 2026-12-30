// Draws AppIcon.icns. Run from the project folder: swift icon/make-icon.swift
import AppKit

func draw(_ px: Int) -> Data {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8, samplesPerPixel: 4,
                               hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let c = NSGraphicsContext.current!.cgContext
    c.scaleBy(x: CGFloat(px) / 1024, y: CGFloat(px) / 1024)

    // Apple's icon grid: 824 pt body centred on a 1024 pt canvas.
    let body = NSBezierPath(roundedRect: NSRect(x: 100, y: 100, width: 824, height: 824), xRadius: 185, yRadius: 185)
    NSGradient(starting: NSColor(srgbRed: 0.13, green: 0.14, blue: 0.20, alpha: 1),
               ending: NSColor(srgbRed: 0.27, green: 0.30, blue: 0.42, alpha: 1))!.draw(in: body, angle: 90)

    // Selection corners
    let lo: CGFloat = 272, hi: CGFloat = 752, arm: CGFloat = 130, r: CGFloat = 44
    c.setStrokeColor(.white); c.setLineWidth(46); c.setLineCap(.round)
    for (x, dx) in [(lo, CGFloat(1)), (hi, -1)] {
        for (y, dy) in [(lo, CGFloat(1)), (hi, -1)] {
            c.move(to: CGPoint(x: x, y: y + dy * arm))
            c.addArc(tangent1End: CGPoint(x: x, y: y), tangent2End: CGPoint(x: x + dx * arm, y: y), radius: r)
            c.addLine(to: CGPoint(x: x + dx * arm, y: y))
            c.strokePath()
        }
    }
    // Record dot
    let dot = NSBezierPath(ovalIn: NSRect(x: 382, y: 382, width: 260, height: 260))
    NSGradient(starting: NSColor(srgbRed: 0.90, green: 0.16, blue: 0.18, alpha: 1),
               ending: NSColor(srgbRed: 1.0, green: 0.36, blue: 0.34, alpha: 1))!.draw(in: dot, angle: 90)
    NSGraphicsContext.current!.flushGraphics()
    return rep.representation(using: .png, properties: [:])!
}

let set = FileManager.default.temporaryDirectory.appendingPathComponent("AppIcon-\(getpid()).iconset")
try FileManager.default.createDirectory(at: set, withIntermediateDirectories: true)
for s in [16, 32, 128, 256, 512] {
    try draw(s).write(to: set.appendingPathComponent("icon_\(s)x\(s).png"))
    try draw(s * 2).write(to: set.appendingPathComponent("icon_\(s)x\(s)@2x.png"))
}
let p = try Process.run(URL(fileURLWithPath: "/usr/bin/iconutil"), arguments: ["-c", "icns", set.path, "-o", "icon/AppIcon.icns"])
p.waitUntilExit()
try FileManager.default.removeItem(at: set)
exit(p.terminationStatus)
