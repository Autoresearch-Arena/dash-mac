// Author: Claude Opus 5.6 (Low, later High)
// Date: 23-December-2026
// PURPOSE: Draws the app icon into the .iconset folder given as the first argument; build-app.sh turns that into
//          AppIcon.icns. The icon is a white swan drawn as a musical note, on a dark tile: the body is the note's
//          head, the neck is its stem and the orange beak is its flag.
// SRP/DRY check: Pass - icon drawing only.
import AppKit

/// Draws the whole icon on Apple's 1024 grid. Small pictures get a thicker neck and beak, and lose the eye, or they blur away.
func drawIcon(small: Bool) {
    func at(_ x: CGFloat, _ y: CGFloat) -> NSPoint { NSPoint(x: x, y: y) }

    // An 824-point tile centred in 1024.
    let tile = NSBezierPath(roundedRect: NSRect(x: 100, y: 100, width: 824, height: 824), xRadius: 185, yRadius: 185)
    NSGradient(starting: NSColor(srgbRed: 0.13, green: 0.16, blue: 0.18, alpha: 1),
               ending: NSColor(srgbRed: 0.04, green: 0.06, blue: 0.07, alpha: 1))!.draw(in: tile, angle: -90)

    // The body lifts at the front, like a note's head.
    NSColor(white: 0.97, alpha: 1).set()
    let body = NSBezierPath(ovalIn: NSRect(x: -205, y: -140, width: 410, height: 280))
    var place = AffineTransform(translationByX: 402, byY: 336)
    place.rotate(byDegrees: 18)
    body.transform(using: place); body.fill()

    // Neck and head: one line up from the breast, nearly straight like a stem, then over to the face.
    let neck = NSBezierPath()
    neck.lineWidth = small ? 146 : 120; neck.lineCapStyle = .round
    neck.move(to: at(541, 369))
    neck.curve(to: at(512, 660), controlPoint1: at(541, 480), controlPoint2: at(508, 550))
    neck.curve(to: at(606, 772), controlPoint1: at(515, 736), controlPoint2: at(556, 772))
    neck.curve(to: at(668, 742), controlPoint1: at(632, 772), controlPoint2: at(652, 760))
    neck.stroke()

    // The beak droops and tapers the way a note's flag does.
    NSColor(srgbRed: 1, green: 0.55, blue: 0.16, alpha: 1).set()
    let beak = NSBezierPath()
    beak.lineWidth = small ? 44 : 14; beak.lineJoinStyle = .round
    beak.move(to: at(692, 785))
    beak.curve(to: at(812, 606), controlPoint1: at(742, 758), controlPoint2: at(796, 712))
    beak.curve(to: at(678, 704), controlPoint1: at(780, 650), controlPoint2: at(730, 684))
    beak.close(); beak.fill(); beak.stroke()

    if !small {
        // The eye, and the thin black mark a swan has from there to its beak.
        NSColor(srgbRed: 0.07, green: 0.09, blue: 0.1, alpha: 1).set()
        NSBezierPath(ovalIn: NSRect(x: 611, y: 747, width: 36, height: 36)).fill()
        let mark = NSBezierPath()
        mark.lineWidth = 12; mark.lineJoinStyle = .round
        mark.move(to: at(632, 764)); mark.line(to: at(685, 787))
        mark.curve(to: at(673, 707), controlPoint1: at(694, 762), controlPoint2: at(690, 732))
        mark.close(); mark.fill(); mark.stroke()
    }
}

let folder = URL(fileURLWithPath: CommandLine.arguments[1])
try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
for (points, scale) in [16, 32, 128, 256, 512].flatMap({ [($0, 1), ($0, 2)] }) {
    let side = points * scale
    let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: side, pixelsHigh: side, bitsPerSample: 8,
                                  samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                  colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    let context = NSGraphicsContext(bitmapImageRep: bitmap)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = context
    context.cgContext.scaleBy(x: CGFloat(side) / 1024, y: CGFloat(side) / 1024)
    drawIcon(small: side <= 32)
    NSGraphicsContext.restoreGraphicsState()
    let name = "icon_\(points)x\(points)\(scale == 2 ? "@2x" : "").png"
    try bitmap.representation(using: .png, properties: [:])!.write(to: folder.appending(path: name))
}
