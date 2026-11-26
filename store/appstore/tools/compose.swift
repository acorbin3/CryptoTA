// Composes a store screenshot: headline, sub-headline and a device capture in
// a rounded frame on a dark gradient. Output has the same pixel size as the
// capture (what App Store Connect expects) unless a canvas size is given:
// Google Play rejects images taller than 2:1, so Android uses 1080 x 2160.
// usage: swift compose.swift <capture.png> <out.png> "<headline>" "<subhead>" [<width> <height>]
import AppKit

let a = CommandLine.arguments
guard a.count == 5 || a.count == 7, let src = NSImage(contentsOfFile: a[1]),
      let rep = src.representations.first else { fatalError("usage") }
let srcW = CGFloat(rep.pixelsWide), srcH = CGFloat(rep.pixelsHigh)
let W = a.count == 7 ? CGFloat(Double(a[5])!) : srcW, H = a.count == 7 ? CGFloat(Double(a[6])!) : srcH
let ctx = CGContext(data: nil, width: Int(W), height: Int(H), bitsPerComponent: 8, bytesPerRow: 0,
                    space: CGColorSpace(name: CGColorSpace.sRGB)!,
                    bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
// background
let colors = [CGColor(red: 0.07, green: 0.11, blue: 0.30, alpha: 1), CGColor(red: 0.02, green: 0.03, blue: 0.10, alpha: 1)] as CFArray
let grad = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB)!, colors: colors, locations: [0, 1])!
ctx.drawLinearGradient(grad, start: CGPoint(x: 0, y: H), end: CGPoint(x: W, y: 0), options: [])
ctx.setStrokeColor(CGColor(red: 0.35, green: 0.45, blue: 0.95, alpha: 0.10)); ctx.setLineWidth(W * 0.006)
for r in [0.55, 0.8, 1.05] { ctx.strokeEllipse(in: CGRect(x: W/2 - W*r, y: H*0.30 - W*r, width: 2*W*r, height: 2*W*r)) }

NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: false)
let u = min(W, H * 0.6) // layout unit, so iPad text is not oversized
func draw(_ s: String, size: CGFloat, weight: NSFont.Weight, color: NSColor, top: CGFloat) -> CGFloat {
    let p = NSMutableParagraphStyle(); p.alignment = .center; p.lineBreakMode = .byWordWrapping
    let attr: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: size, weight: weight), .foregroundColor: color, .paragraphStyle: p]
    let box = NSString(string: s).boundingRect(with: CGSize(width: W * 0.88, height: H), options: [.usesLineFragmentOrigin], attributes: attr)
    NSString(string: s).draw(with: CGRect(x: W * 0.06, y: H - top - box.height, width: W * 0.88, height: box.height), options: [.usesLineFragmentOrigin], attributes: attr)
    return top + box.height
}
var y = draw(a[3], size: u * 0.082, weight: .heavy, color: NSColor(red: 0.80, green: 0.85, blue: 1, alpha: 1), top: H * 0.045)
y = draw(a[4], size: u * 0.040, weight: .regular, color: NSColor(red: 0.62, green: 0.69, blue: 0.95, alpha: 1), top: y + u * 0.015)

// capture in a frame
let top = y + u * 0.05
let availH = H - top - H * 0.035
let scale = min(availH / srcH, (W * 0.86) / srcW)
let sw = srcW * scale, sh = srcH * scale
let frame = CGRect(x: (W - sw) / 2, y: H - top - sh, width: sw, height: sh)
// tablets have squarer corners; a phone-sized radius would clip the status bar
let bezel = u * 0.014, radius = srcW / srcH > 0.6 ? u * 0.028 : u * 0.065
ctx.setShadow(offset: .zero, blur: u * 0.06, color: CGColor(red: 0.2, green: 0.3, blue: 1, alpha: 0.55))
ctx.setFillColor(CGColor(red: 0.16, green: 0.17, blue: 0.20, alpha: 1))
ctx.addPath(CGPath(roundedRect: frame.insetBy(dx: -bezel, dy: -bezel), cornerWidth: radius + bezel, cornerHeight: radius + bezel, transform: nil)); ctx.fillPath()
ctx.setShadow(offset: .zero, blur: 0, color: nil)
ctx.saveGState()
ctx.addPath(CGPath(roundedRect: frame, cornerWidth: radius, cornerHeight: radius, transform: nil)); ctx.clip()
ctx.interpolationQuality = .high
ctx.draw(src.cgImage(forProposedRect: nil, context: nil, hints: nil)!, in: frame)
ctx.restoreGState()

let out = NSBitmapImageRep(cgImage: ctx.makeImage()!)
try! out.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: a[2]))
