// Author: Claude Opus 5.6 Low
// Date: 23-December-2026
// PURPOSE: Draws the app icon (a white swan singing green notes on a dark tile) into the .iconset folder given as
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
    func at(_ x: CGFloat, _ y: CGFloat) -> NSPoint { NSPoint(x: x * s, y: y * s) }

    // Neck and head: one thick curve, from the breast up and over to the face.
    NSColor(white: 0.97, alpha: 1).set()
    let neck = NSBezierPath()
    neck.lineWidth = 74 * s; neck.lineCapStyle = .round
    neck.move(to: at(400, 372))
    neck.curve(to: at(392, 640), controlPoint1: at(270, 450), controlPoint2: at(468, 560))
    neck.curve(to: at(452, 742), controlPoint1: at(340, 700), controlPoint2: at(390, 776))
    neck.stroke()
    // Body, with the tail lifted at the right.
    let body = NSBezierPath()
    body.move(to: at(330, 400))
    body.curve(to: at(520, 262), controlPoint1: at(320, 300), controlPoint2: at(400, 262))
    body.curve(to: at(800, 470), controlPoint1: at(690, 262), controlPoint2: at(770, 340))
    body.curve(to: at(600, 452), controlPoint1: at(730, 440), controlPoint2: at(660, 432))
    body.curve(to: at(330, 400), controlPoint1: at(500, 486), controlPoint2: at(420, 470))
    body.close(); body.fill()
    // Open beak, then the notes.
    NSColor(red: 1, green: 0.62, blue: 0.25, alpha: 1).set()
    let beak = NSBezierPath()
    beak.move(to: at(470, 778)); beak.line(to: at(566, 772)); beak.line(to: at(490, 738))
    beak.line(to: at(552, 700)); beak.line(to: at(468, 706)); beak.close(); beak.fill()
    NSColor(red: 0.45, green: 0.93, blue: 0.55, alpha: 1).set()
    for (x, y) in [(630.0, 610.0), (744.0, 646.0)] {
        NSBezierPath(ovalIn: NSRect(x: (x - 40) * s, y: (y - 30) * s, width: 80 * s, height: 60 * s)).fill()
    }
    let stems = NSBezierPath()
    stems.lineWidth = 22 * s; stems.lineJoinStyle = .round
    stems.move(to: at(659, 614)); stems.line(to: at(659, 760)); stems.line(to: at(773, 796)); stems.line(to: at(773, 650))
    stems.stroke()
    NSGraphicsContext.restoreGraphicsState()
    let name = "icon_\(points)x\(points)\(scale == 2 ? "@2x" : "").png"
    try bitmap.representation(using: .png, properties: [:])!.write(to: folder.appending(path: name))
}
