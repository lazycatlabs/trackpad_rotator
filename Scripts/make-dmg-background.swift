// Renders the DMG window background (660×460 pt) with AppKit.
// Usage: swift Scripts/make-dmg-background.swift <icon.png> <output.png> <scale>
// Icon positions must match make-dmg.sh: app at (180, 250), Applications at (480, 250).
import AppKit

let args = CommandLine.arguments
let icon = NSImage(contentsOfFile: args[1])!
let out = args[2]
let scale = CGFloat(Double(args[3]) ?? 1)
let size = NSSize(width: 660, height: 460)

let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size.width * scale), pixelsHigh: Int(size.height * scale),
                           bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                           colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
rep.size = size
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)

// Flip so +y is down, like Finder's icon positions.
let ctx = NSGraphicsContext.current!.cgContext
ctx.translateBy(x: 0, y: size.height)
ctx.scaleBy(x: 1, y: -1)
NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: true)

func color(_ hex: UInt32, _ a: CGFloat = 1) -> NSColor {
    NSColor(srgbRed: CGFloat((hex >> 16) & 0xff) / 255, green: CGFloat((hex >> 8) & 0xff) / 255,
            blue: CGFloat(hex & 0xff) / 255, alpha: a)
}

let ink = color(0x15131A)
let indigo = color(0x4F46E5)

color(0xEFEAE2).setFill()
NSRect(origin: .zero, size: size).fill()

// Brand row: icon, wordmark, tagline.
icon.draw(in: NSRect(x: 34, y: 22, width: 30, height: 30))
let wordmark = NSAttributedString(string: "Trackpad Rotator", attributes: [
    .font: NSFont.systemFont(ofSize: 16, weight: .heavy), .foregroundColor: ink,
])
wordmark.draw(at: NSPoint(x: 68, y: 27))
NSAttributedString(string: "FOR ROTATED MAGIC TRACKPADS", attributes: [
    .font: NSFont.monospacedSystemFont(ofSize: 9.5, weight: .medium), .foregroundColor: ink.withAlphaComponent(0.7),
    .kern: 1.2,
]).draw(at: NSPoint(x: 68 + wordmark.size().width + 16, y: 31))

// Headline, with an indigo full stop.
let headlineFont = NSFont.systemFont(ofSize: 96, weight: .black, width: .compressed)
let headline = NSMutableAttributedString(string: "TURN IT AROUND.", attributes: [
    .font: headlineFont, .foregroundColor: ink, .kern: -1,
])
headline.addAttribute(.foregroundColor, value: indigo, range: NSRange(location: headline.length - 1, length: 1))
headline.draw(at: NSPoint(x: 31, y: 46))

// Arrow between the two icons.
let arrow = NSBezierPath()
arrow.move(to: NSPoint(x: 268, y: 250))
arrow.line(to: NSPoint(x: 390, y: 250))
arrow.move(to: NSPoint(x: 374, y: 236))
arrow.line(to: NSPoint(x: 392, y: 250))
arrow.line(to: NSPoint(x: 374, y: 264))
arrow.lineWidth = 4
arrow.lineCapStyle = .round
arrow.lineJoinStyle = .round
ink.setStroke()
arrow.stroke()

// Install steps along the bottom, under a hairline.
ink.withAlphaComponent(0.15).setFill()
NSRect(x: 34, y: 346, width: 592, height: 1).fill()
let steps = [
    "Drag Trackpad Rotator into Applications",
    "Open it from Applications or Launchpad",
    "Allow Accessibility and Input Monitoring",
]
let column = 592 / CGFloat(steps.count)
for (i, step) in steps.enumerated() {
    let x = 34 + CGFloat(i) * column
    NSAttributedString(string: "0\(i + 1)", attributes: [
        .font: NSFont.monospacedSystemFont(ofSize: 11, weight: .bold), .foregroundColor: indigo,
    ]).draw(at: NSPoint(x: x, y: 372))
    NSAttributedString(string: step, attributes: [
        .font: NSFont.systemFont(ofSize: 12, weight: .medium), .foregroundColor: ink.withAlphaComponent(0.8),
    ]).draw(in: NSRect(x: x + 24, y: 370, width: column - 40, height: 40))
}

NSGraphicsContext.current = nil
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: out))
