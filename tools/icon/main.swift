// Renders the public edition's app icon (1024px, iOS: full-bleed square, the system rounds it).
// Same family as Timebox Clock and Project Timeline: light tile, grey ink, round caps,
// one red accent. Motif: a route from where you are (red ring) to your other place (dot),
// with the next vehicle on it, and a faint second route for the one after.
// Usage: swift tools/icon/main.swift <light|dark> <out.png> [personal]
// "personal": the author's own edition (bus 22): "22" on the vehicle instead of windows,
// so the two apps can be told apart on one home screen.
import AppKit

let style = CommandLine.arguments[1]
let out = CommandLine.arguments[2]
let S: CGFloat = 1024
let dark = style == "dark"
let personal = CommandLine.arguments.count > 3 && CommandLine.arguments[3] == "personal"

let cs = CGColorSpace(name: CGColorSpace.sRGB)!
let ctx = CGContext(data: nil, width: Int(S), height: Int(S), bitsPerComponent: 8, bytesPerRow: 0,
                    space: cs, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
func rgb(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> CGColor {
    CGColor(colorSpace: cs, components: [r, g, b, a])!
}

let base = dark ? rgb(0.09, 0.09, 0.09) : rgb(0.96, 0.955, 0.945)
ctx.setFillColor(base); ctx.fill(CGRect(x: 0, y: 0, width: S, height: S))
let grad = CGGradient(colorsSpace: cs, colors: (dark
    ? [rgb(1, 1, 1, 0.07), rgb(1, 1, 1, 0)]
    : [rgb(1, 1, 1, 0.6), rgb(0.88, 0.875, 0.865, 0.6)]) as CFArray, locations: [0, 1])!
ctx.drawLinearGradient(grad, start: CGPoint(x: S / 2, y: S), end: CGPoint(x: S / 2, y: 0), options: [])

let ink = dark ? rgb(0.93, 0.93, 0.93) : rgb(0.33, 0.33, 0.33)
let faint = dark ? rgb(1, 1, 1, 0.3) : rgb(0.33, 0.33, 0.33, 0.3)
let red = dark ? rgb(1.0, 0.27, 0.23) : rgb(0.91, 0.36, 0.33)

/// From (ring) -> To (dot), joined by a line.
func route(y: CGFloat, ring: CGColor, line: CGColor, dot: CGColor, width w: CGFloat, r: CGFloat) {
    let x0: CGFloat = 250, x1: CGFloat = 774
    ctx.setLineCap(.round)
    ctx.setStrokeColor(ring); ctx.setLineWidth(w)
    ctx.strokeEllipse(in: CGRect(x: x0 - r, y: y - r, width: 2 * r, height: 2 * r))
    ctx.setStrokeColor(line)
    ctx.move(to: CGPoint(x: x0 + r + w / 2 + 22, y: y)); ctx.addLine(to: CGPoint(x: x1 - r - 22, y: y)); ctx.strokePath()
    ctx.setFillColor(dot)
    ctx.fillEllipse(in: CGRect(x: x1 - r, y: y - r, width: 2 * r, height: 2 * r))
}

// Next departure.
let y1: CGFloat = 500
route(y: y1, ring: red, line: ink, dot: ink, width: 26, r: 56)

// The vehicle riding on it: a rounded body with two windows.
let body = CGRect(x: 362, y: y1 + 48, width: 300, height: 128)
ctx.addPath(CGPath(roundedRect: body, cornerWidth: 46, cornerHeight: 46, transform: nil))
ctx.setFillColor(ink); ctx.fillPath()
if personal {
    let font = NSFont.systemFont(ofSize: 104, weight: .bold)
    let text = NSAttributedString(string: "22", attributes: [.font: font, .foregroundColor: NSColor(cgColor: base)!])
    let line = CTLineCreateWithAttributedString(text)
    let b = CTLineGetBoundsWithOptions(line, .useOpticalBounds)
    ctx.textPosition = CGPoint(x: body.midX - b.width / 2 - b.minX, y: body.midY - b.height / 2 - b.minY)
    CTLineDraw(line, ctx)
}
let pad: CGFloat = 30, gap: CGFloat = 18
let winW = (body.width - 2 * pad - 2 * gap) / 3
for i in 0..<(personal ? 0 : 3) {
    let win = CGRect(x: body.minX + pad + CGFloat(i) * (winW + gap), y: body.minY + 54, width: winW, height: 46)
    ctx.addPath(CGPath(roundedRect: win, cornerWidth: 15, cornerHeight: 15, transform: nil))
    ctx.setFillColor(base); ctx.fillPath()
}

// The one after, faint.
route(y: 320, ring: faint, line: faint, dot: faint, width: 18, r: 40)

let img = ctx.makeImage()!
let rep = NSBitmapImageRep(cgImage: img)
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: out))
