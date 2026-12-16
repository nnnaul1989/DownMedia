import AppKit
import CoreGraphics

let output = CommandLine.arguments[1]
let side = 1024
let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: side, pixelsHigh: side, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
let c = NSGraphicsContext.current!.cgContext
c.setAllowsAntialiasing(true)
c.setShouldAntialias(true)
let rect = CGRect(x: 0, y: 0, width: side, height: side)

func color(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> CGColor { CGColor(red: r, green: g, blue: b, alpha: a) }
func fill(_ path: CGPath, _ color: CGColor) { c.addPath(path); c.setFillColor(color); c.fillPath() }
func stroke(_ path: CGPath, _ color: CGColor, _ width: CGFloat) { c.addPath(path); c.setStrokeColor(color); c.setLineWidth(width); c.setLineCap(.round); c.setLineJoin(.round); c.strokePath() }

// Soft rice-paper ground and a restrained ink-wash palette.
c.setFillColor(color(0.94, 0.92, 0.86)); c.fill(rect)
c.saveGState()
let bg = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [color(0.98,0.96,0.91), color(0.88,0.88,0.82)] as CFArray, locations: [0,1])!
c.drawLinearGradient(bg, start: CGPoint(x: 120, y: 900), end: CGPoint(x: 900, y: 100), options: [])
c.restoreGState()

// Quiet sun, softened like diluted cinnabar ink.
c.setShadow(offset: .zero, blur: 22, color: color(0.62,0.24,0.18,0.12))
c.setFillColor(color(0.70,0.31,0.23,0.82)); c.fillEllipse(in: CGRect(x: 650, y: 650, width: 192, height: 192))
c.setShadow(offset: .zero, blur: 0, color: nil)

// Distant misty peaks.
let far = CGMutablePath(); far.move(to: CGPoint(x: -40,y: 380)); far.addCurve(to: CGPoint(x: 360,y: 630), control1: CGPoint(x: 110,y: 390), control2: CGPoint(x: 235,y: 675)); far.addCurve(to: CGPoint(x: 700,y: 410), control1: CGPoint(x: 500,y: 620), control2: CGPoint(x: 574,y: 380)); far.addCurve(to: CGPoint(x: 1060,y: 520), control1: CGPoint(x: 830,y: 428), control2: CGPoint(x: 950,y: 520)); far.addLine(to: CGPoint(x:1060,y:0)); far.addLine(to: CGPoint(x:-40,y:0)); far.closeSubpath()
fill(far, color(0.48,0.56,0.51,0.20))

// Broad foreground brush strokes form mountain ridges.
let backRidge = CGMutablePath(); backRidge.move(to: CGPoint(x:-40,y:255)); backRidge.addCurve(to: CGPoint(x:480,y:610), control1: CGPoint(x:105,y:335), control2: CGPoint(x:290,y:700)); backRidge.addCurve(to: CGPoint(x:835,y:360), control1: CGPoint(x:628,y:590), control2: CGPoint(x:727,y:330)); backRidge.addCurve(to: CGPoint(x:1060,y:455), control1: CGPoint(x:917,y:390), control2: CGPoint(x:1000,y:480)); backRidge.addLine(to: CGPoint(x:1060,y:0)); backRidge.addLine(to: CGPoint(x:-40,y:0)); backRidge.closeSubpath()
fill(backRidge, color(0.34,0.42,0.37,0.55))
let front = CGMutablePath(); front.move(to: CGPoint(x:-40,y:170)); front.addCurve(to: CGPoint(x:370,y:450), control1: CGPoint(x:90,y:205), control2: CGPoint(x:230,y:515)); front.addCurve(to: CGPoint(x:680,y:300), control1: CGPoint(x:490,y:410), control2: CGPoint(x:555,y:255)); front.addCurve(to: CGPoint(x:1060,y:390), control1: CGPoint(x:825,y:350), control2: CGPoint(x:928,y:415)); front.addLine(to: CGPoint(x:1060,y:0)); front.addLine(to: CGPoint(x:-40,y:0)); front.closeSubpath()
fill(front, color(0.16,0.23,0.19,0.88))

// A pale stream cuts through the ink like a saved trace.
let stream = CGMutablePath(); stream.move(to: CGPoint(x:690,y:375)); stream.addCurve(to: CGPoint(x:594,y:103), control1: CGPoint(x:640,y:305), control2: CGPoint(x:630,y:180))
stroke(stream, color(0.91,0.91,0.83,0.86), 27)
stroke(stream, color(0.99,0.97,0.90,0.62), 8)

// Seal: a simple download mark stamped in vermilion.
c.setFillColor(color(0.64,0.25,0.19,0.96)); c.fill(CGRect(x: 744, y: 94, width: 164, height: 164))
c.setStrokeColor(color(0.96,0.89,0.77,0.96)); c.setLineWidth(15); c.setLineCap(.round); c.setLineJoin(.round)
c.move(to: CGPoint(x:826,y:207)); c.addLine(to: CGPoint(x:826,y:136)); c.move(to: CGPoint(x:795,y:164)); c.addLine(to: CGPoint(x:826,y:133)); c.addLine(to: CGPoint(x:857,y:164)); c.move(to: CGPoint(x:789,y:111)); c.addLine(to: CGPoint(x:863,y:111)); c.strokePath()

// Fine paper border, kept inset for Windows and Android launchers.
c.setStrokeColor(color(0.31,0.37,0.32,0.22)); c.setLineWidth(5); c.stroke(CGRect(x: 20, y: 20, width: 984, height: 984))

let png = rep.representation(using: .png, properties: [:])!
try png.write(to: URL(fileURLWithPath: output))
NSGraphicsContext.restoreGraphicsState()
