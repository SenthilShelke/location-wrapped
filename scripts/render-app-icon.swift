import Foundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

// Original vector artwork; no third-party images or SF Symbols.
let root = URL(fileURLWithPath: CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : FileManager.default.currentDirectoryPath)
let png = root.appendingPathComponent("LocationRecap/Resources/Assets.xcassets/AppIcon.appiconset/AppIcon.png")
let svg = root.appendingPathComponent("Design/AppIcon.svg")
let artwork = """
<svg xmlns="http://www.w3.org/2000/svg" width="1024" height="1024" viewBox="0 0 1024 1024">
  <rect width="1024" height="1024" fill="#071a1e"/>
  <path d="M512 844 C435 746 260 566 260 400 C260 252 369 144 512 144 C655 144 764 252 764 400 C764 566 589 746 512 844 Z" fill="#11d5cd"/>
  <circle cx="512" cy="400" r="150" fill="#071a1e"/>
  <circle cx="512" cy="400" r="122" fill="none" stroke="#ffffff" stroke-width="20"/>
  <path d="M512 305 V400 L585 443" fill="none" stroke="#ffffff" stroke-width="22" stroke-linecap="round" stroke-linejoin="round"/>
</svg>
"""
try artwork.write(to: svg, atomically: true, encoding: .utf8)
let space = CGColorSpace(name: CGColorSpace.sRGB)!
let ctx = CGContext(data: nil, width: 1024, height: 1024, bitsPerComponent: 8, bytesPerRow: 0,
                    space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
ctx.translateBy(x: 0, y: 1024); ctx.scaleBy(x: 1, y: -1)
func color(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat) -> CGColor { CGColor(colorSpace: space, components: [r / 255, g / 255, b / 255, 1])! }
let dark = color(7, 26, 30), teal = color(17, 213, 205)
ctx.setFillColor(dark); ctx.fill(CGRect(x: 0, y: 0, width: 1024, height: 1024))
let pin = CGMutablePath(); pin.move(to: CGPoint(x: 512, y: 844))
pin.addCurve(to: CGPoint(x: 260, y: 400), control1: CGPoint(x: 435, y: 746), control2: CGPoint(x: 260, y: 566))
pin.addCurve(to: CGPoint(x: 512, y: 144), control1: CGPoint(x: 260, y: 252), control2: CGPoint(x: 369, y: 144))
pin.addCurve(to: CGPoint(x: 764, y: 400), control1: CGPoint(x: 655, y: 144), control2: CGPoint(x: 764, y: 252))
pin.addCurve(to: CGPoint(x: 512, y: 844), control1: CGPoint(x: 764, y: 566), control2: CGPoint(x: 589, y: 746)); pin.closeSubpath()
ctx.setFillColor(teal); ctx.addPath(pin); ctx.fillPath()
ctx.setFillColor(dark); ctx.fillEllipse(in: CGRect(x: 362, y: 250, width: 300, height: 300))
ctx.setStrokeColor(CGColor(gray: 1, alpha: 1)); ctx.setLineWidth(20)
ctx.strokeEllipse(in: CGRect(x: 390, y: 278, width: 244, height: 244))
ctx.setLineWidth(22); ctx.setLineCap(.round); ctx.setLineJoin(.round)
ctx.move(to: CGPoint(x: 512, y: 305)); ctx.addLine(to: CGPoint(x: 512, y: 400)); ctx.addLine(to: CGPoint(x: 585, y: 443)); ctx.strokePath()
let destination = CGImageDestinationCreateWithURL(png as CFURL, UTType.png.identifier as CFString, 1, nil)!
CGImageDestinationAddImage(destination, ctx.makeImage()!, nil)
guard CGImageDestinationFinalize(destination) else { fatalError("Could not write app icon") }
print("Rendered opaque 1024 × 1024 app icon")
