// Draws the iOS app icon: the Bitcoin mark and three candles on a dark,
// gridded background that fills the whole square (iOS rounds the corners
// itself, so nothing is framed or inset).
// usage: swift icon.swift <out.png>
import AppKit

let N: CGFloat = 1024
let sRGB = CGColorSpace(name: CGColorSpace.sRGB)!
let ctx = CGContext(data: nil, width: Int(N), height: Int(N), bitsPerComponent: 8, bytesPerRow: 0,
                    space: sRGB, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
func rgb(_ hex: Int, _ a: CGFloat = 1) -> CGColor {
    CGColor(red: CGFloat((hex >> 16) & 255) / 255, green: CGFloat((hex >> 8) & 255) / 255,
            blue: CGFloat(hex & 255) / 255, alpha: a)
}
// background
let grad = CGGradient(colorsSpace: sRGB, colors: [rgb(0x1B2536), rgb(0x0B0E13)] as CFArray, locations: [0, 1])!
ctx.drawLinearGradient(grad, start: CGPoint(x: 0, y: N), end: CGPoint(x: N, y: 0), options: [])
// grid
ctx.setStrokeColor(rgb(0xFFFFFF, 0.07)); ctx.setLineWidth(5)
for i in 1..<6 {
    let p = N * CGFloat(i) / 6
    ctx.move(to: CGPoint(x: p, y: 0)); ctx.addLine(to: CGPoint(x: p, y: N))
    ctx.move(to: CGPoint(x: 0, y: p)); ctx.addLine(to: CGPoint(x: N, y: p))
}
ctx.strokePath()
// candles: (centre x, low, high, body bottom, body top, colour), y measured from the bottom
let up = rgb(0x2EBD85), down = rgb(0xF6465D)
let candles: [(CGFloat, CGFloat, CGFloat, CGFloat, CGFloat, CGColor)] = [
    (470, 170, 560, 230, 480, up),
    (640, 300, 600, 380, 500, down),
    (810, 380, 860, 450, 780, up),
]
for (x, lo, hi, b0, b1, color) in candles {
    ctx.setFillColor(color)
    ctx.fill(CGRect(x: x - 9, y: lo, width: 18, height: hi - lo))
    ctx.addPath(CGPath(roundedRect: CGRect(x: x - 52, y: b0, width: 104, height: b1 - b0),
                       cornerWidth: 14, cornerHeight: 14, transform: nil))
    ctx.fillPath()
}
// Bitcoin mark
NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: false)
let mark = NSAttributedString(string: "\u{20BF}", attributes: [
    .font: NSFont.systemFont(ofSize: 430, weight: .heavy),
    .foregroundColor: NSColor(red: 0.97, green: 0.58, blue: 0.10, alpha: 1),
])
let size = mark.size()
mark.draw(at: CGPoint(x: 250 - size.width / 2, y: 700 - size.height / 2))

let out = NSBitmapImageRep(cgImage: ctx.makeImage()!)
try! out.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
