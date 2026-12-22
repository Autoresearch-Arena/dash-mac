// Author: Claude Opus 5.6 Low
// Date: 22-December-2026
// PURPOSE: Draws the app icon (a green dash and prompt mark on a dark tile) into the .iconset folder given as
//          the first argument; build-app.sh turns that into AppIcon.icns.
// SRP/DRY check: Pass - icon drawing only.
import AppKit

let folder = URL(fileURLWithPath: CommandLine.arguments[1])
try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
for (points, scale) in [16, 32, 128, 256, 512].flatMap({ [($0, 1), ($0, 2)] }) {
    let side = points * scale
    let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: side, pixelsHigh: side, bitsPerSample: 8,
                                  samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                  colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
    let s = CGFloat(side) / 1024
    // Apple's icon grid: an 824-point tile centred in 1024.
    let tile = NSBezierPath(roundedRect: NSRect(x: 100 * s, y: 100 * s, width: 824 * s, height: 824 * s),
                            xRadius: 185 * s, yRadius: 185 * s)
    NSGradient(starting: NSColor(red: 0.13, green: 0.16, blue: 0.18, alpha: 1),
               ending: NSColor(red: 0.04, green: 0.06, blue: 0.07, alpha: 1))!.draw(in: tile, angle: -90)
    NSColor(red: 0.45, green: 0.93, blue: 0.55, alpha: 1).set()
    let mark = NSBezierPath()
    mark.lineWidth = 84 * s; mark.lineCapStyle = .round; mark.lineJoinStyle = .round
    mark.move(to: NSPoint(x: 290 * s, y: 670 * s))
    mark.line(to: NSPoint(x: 450 * s, y: 512 * s))
    mark.line(to: NSPoint(x: 290 * s, y: 354 * s))
    mark.move(to: NSPoint(x: 540 * s, y: 354 * s))
    mark.line(to: NSPoint(x: 740 * s, y: 354 * s))
    mark.stroke()
    NSGraphicsContext.restoreGraphicsState()
    let name = "icon_\(points)x\(points)\(scale == 2 ? "@2x" : "").png"
    try bitmap.representation(using: .png, properties: [:])!.write(to: folder.appending(path: name))
}
