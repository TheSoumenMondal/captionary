import AppKit

let canvas = NSImage(size: NSSize(width: 1024, height: 1024))
canvas.lockFocus()
func box(_ x: Int, _ y: Int, _ w: Int, _ h: Int, _ radius: Int) -> NSBezierPath {
  NSBezierPath(
    roundedRect: NSRect(x: x, y: y, width: w, height: h), xRadius: CGFloat(radius),
    yRadius: CGFloat(radius))
}
func rgb(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat) -> NSColor {
  NSColor(srgbRed: r, green: g, blue: b, alpha: 1)
}
let tile = box(100, 100, 824, 824, 187)
NSGraphicsContext.saveGraphicsState()
let shadow = NSShadow()
shadow.shadowColor = .black.withAlphaComponent(0.3)
shadow.shadowOffset = NSSize(width: 0, height: -14)
shadow.shadowBlurRadius = 25
shadow.set()
tile.fill()
NSGraphicsContext.restoreGraphicsState()
let ink = rgb(0.16, 0.04, 0.41)
NSGradient(colors: [rgb(0.64, 0.40, 1), rgb(0.37, 0.13, 0.91), rgb(0.18, 0.035, 0.61)])!.draw(
  in: tile, angle: -75)
NSColor.white.withAlphaComponent(0.36).setStroke()
tile.lineWidth = 6
tile.stroke()

// A tilted speech balloon with a curled tail.
let context = NSGraphicsContext.current!.cgContext
context.translateBy(x: 512, y: 512)
context.rotate(by: .pi / 24)
context.translateBy(x: -512, y: -512)
let face = NSBezierPath()
face.move(to: .init(x: 327, y: 359))
func curve(_ x: Int, _ y: Int, _ a: Int, _ b: Int, _ c: Int, _ d: Int) {
  face.curve(
    to: .init(x: x, y: y), controlPoint1: .init(x: a, y: b), controlPoint2: .init(x: c, y: d))
}
curve(196, 551, 238, 398, 196, 472)
curve(509, 799, 196, 714, 326, 799)
curve(828, 552, 708, 799, 828, 703)
curve(542, 304, 828, 388, 708, 305)
curve(321, 219, 476, 240, 374, 212)
curve(303, 249, 299, 221, 292, 234)
curve(327, 359, 330, 289, 336, 329)
face.close()
context.saveGState()
context.setShadow(
  offset: .init(width: 0, height: -19), blur: 29, color: ink.withAlphaComponent(0.55).cgColor)
NSColor.white.setFill()
face.fill()
context.restoreGState()
NSGradient(colors: [rgb(0.79, 0.72, 1), rgb(0.96, 0.95, 1), .white])!.draw(in: face, angle: 90)
NSColor.white.withAlphaComponent(0.76).setStroke()
face.lineWidth = 6
face.stroke()
func arc(_ x: Int, _ y: Int, _ cx: Int, _ cy: Int, _ endX: Int, _ endY: Int, _ width: CGFloat) {
  context.beginPath()
  context.move(to: .init(x: x, y: y))
  context.addQuadCurve(to: .init(x: endX, y: endY), control: .init(x: cx, y: cy))
  context.setLineCap(.round)
  context.setLineWidth(width)
  context.strokePath()
}
ink.set()
box(378, 491, 72, 115, 36).fill()
arc(584, 545, 630, 606, 681, 556, 38)
arc(480, 466, 528, 410, 582, 468, 31)
rgb(0.63, 0.44, 1).setStroke()
arc(307, 627, 338, 691, 420, 708, 29)
canvas.unlockFocus()
let source = canvas.cgImage(forProposedRect: nil, context: nil, hints: nil)!
for size in [16, 32, 128, 256, 512] {
  for scale in [1, 2] {
    let n = size * scale
    let c = CGContext(
      data: nil, width: n, height: n, bitsPerComponent: 8, bytesPerRow: 0,
      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    c.interpolationQuality = .high
    c.draw(source, in: CGRect(x: 0, y: 0, width: n, height: n))
    let png = NSBitmapImageRep(cgImage: c.makeImage()!).representation(
      using: .png, properties: [:])!
    try png.write(
      to: URL(filePath: ".build/AppIcon.iconset/icon_\(size)x\(size)\(scale == 2 ? "@2x" : "").png")
    )
  }
}
