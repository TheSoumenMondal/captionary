import AppKit
import Foundation

let output = CommandLine.arguments.dropFirst().first ?? "Resources/InstallerBackground.png"
let width = 660
let height = 420
let image = NSBitmapImageRep(
  bitmapDataPlanes: nil,
  pixelsWide: width,
  pixelsHigh: height,
  bitsPerSample: 8,
  samplesPerPixel: 4,
  hasAlpha: true,
  isPlanar: false,
  colorSpaceName: .deviceRGB,
  bytesPerRow: 0,
  bitsPerPixel: 0
)!
let graphics = NSGraphicsContext(bitmapImageRep: image)!
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = graphics
let context = graphics.cgContext

let bounds = NSRect(x: 0, y: 0, width: width, height: height)
let base = NSGradient(colors: [
  NSColor(calibratedRed: 0.035, green: 0.055, blue: 0.15, alpha: 1),
  NSColor(calibratedRed: 0.105, green: 0.105, blue: 0.31, alpha: 1),
  NSColor(calibratedRed: 0.075, green: 0.075, blue: 0.22, alpha: 1),
])!
base.draw(in: bounds, angle: 28)

let glow = NSGradient(colors: [
  NSColor(calibratedRed: 0.42, green: 0.30, blue: 0.98, alpha: 0.31),
  NSColor(calibratedRed: 0.36, green: 0.25, blue: 0.90, alpha: 0.13),
  NSColor(calibratedRed: 0.30, green: 0.22, blue: 0.85, alpha: 0.0),
])!
glow.draw(
  in: NSBezierPath(ovalIn: NSRect(x: -160, y: -140, width: 980, height: 700)),
  relativeCenterPosition: NSPoint(x: 0.5, y: 0.5)
)

// Soft glass-like light trails and tiny highlights add depth without competing with Finder icons.
for index in 0..<4 {
  let path = NSBezierPath()
  let offset = CGFloat(index) * 17
  path.move(to: NSPoint(x: -35, y: 85 + offset))
  path.curve(
    to: NSPoint(x: 695, y: 115 + offset),
    controlPoint1: NSPoint(x: 170, y: 160 + offset),
    controlPoint2: NSPoint(x: 445, y: 38 + offset)
  )
  path.lineWidth = index == 0 ? 1.2 : 0.7
  NSColor(calibratedRed: 0.68, green: 0.69, blue: 1, alpha: 0.055 - Double(index) * 0.008)
    .setStroke()
  path.stroke()
}

for index in 0..<46 {
  let x = CGFloat((index * 97 + 31) % 660)
  let y = CGFloat((index * 53 + 19) % 420)
  let diameter: CGFloat = index % 7 == 0 ? 2.2 : 1.1
  NSColor.white.withAlphaComponent(index % 7 == 0 ? 0.30 : 0.12).setFill()
  NSBezierPath(ovalIn: NSRect(x: x, y: y, width: diameter, height: diameter)).fill()
}

// A dotted transfer arrow sits in the gap between the app and Applications icons.
let arrowY: CGFloat = 206
for index in 0..<7 {
  let x = CGFloat(277 + index * 13)
  NSColor(calibratedRed: 0.78, green: 0.80, blue: 1, alpha: 0.72).setFill()
  NSBezierPath(ovalIn: NSRect(x: x, y: arrowY, width: 3, height: 3)).fill()
}
let arrow = NSBezierPath()
arrow.move(to: NSPoint(x: 361, y: arrowY + 1.5))
arrow.line(to: NSPoint(x: 371, y: arrowY + 1.5))
arrow.line(to: NSPoint(x: 366, y: arrowY + 7))
arrow.move(to: NSPoint(x: 371, y: arrowY + 1.5))
arrow.line(to: NSPoint(x: 366, y: arrowY - 4))
arrow.lineWidth = 1.7
arrow.lineCapStyle = .round
arrow.lineJoinStyle = .round
NSColor(calibratedRed: 0.88, green: 0.87, blue: 1, alpha: 0.88).setStroke()
arrow.stroke()

let title = NSAttributedString(
  string: "DRAG TO INSTALL",
  attributes: [
    .font: NSFont.systemFont(ofSize: 12, weight: .semibold),
    .foregroundColor: NSColor(calibratedWhite: 1, alpha: 0.83),
    .kern: 2.2,
  ]
)
title.draw(at: NSPoint(x: 259, y: 352))
let subtitle = NSAttributedString(
  string: "Your screenshots and settings stay on this Mac",
  attributes: [
    .font: NSFont.systemFont(ofSize: 10, weight: .regular),
    .foregroundColor: NSColor(calibratedWhite: 1, alpha: 0.53),
  ]
)
subtitle.draw(at: NSPoint(x: 220, y: 331))

NSGraphicsContext.restoreGraphicsState()
let png = image.representation(using: .png, properties: [:])!
try png.write(to: URL(fileURLWithPath: output))
