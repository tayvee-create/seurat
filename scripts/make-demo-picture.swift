// Paints the sample picture used in the App Store screenshots: a sunny hillside
// with a cottage, done in flat Paint-style colours with a few pointillist dots.
import AppKit

let width = 1100, height = 680
let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                        space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
context.translateBy(x: 0, y: CGFloat(height)); context.scaleBy(x: 1, y: -1)

func colour(_ hex: UInt32) -> CGColor {
    CGColor(srgbRed: CGFloat(hex >> 16 & 0xFF) / 255, green: CGFloat(hex >> 8 & 0xFF) / 255, blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
}
func fill(_ hex: UInt32, _ path: CGPath) { context.setFillColor(colour(hex)); context.addPath(path); context.fillPath() }
func stroke(_ hex: UInt32, _ lineWidth: CGFloat, _ path: CGPath) {
    context.setStrokeColor(colour(hex)); context.setLineWidth(lineWidth); context.setLineCap(.round); context.setLineJoin(.round)
    context.addPath(path); context.strokePath()
}

// Sky in bands, as if filled by hand.
let bands: [UInt32] = [0x99D9EA, 0xB5E3F0, 0xD3EEF6, 0xFFF2C4, 0xFFDDA1, 0xFFC98C]
for (i, band) in bands.enumerated() {
    fill(band, CGPath(rect: CGRect(x: 0, y: i * 80, width: width, height: 80), transform: nil))
}
// Sun with rays.
fill(0xFFC90E, CGPath(ellipseIn: CGRect(x: 820, y: 70, width: 150, height: 150), transform: nil))
for i in 0..<12 {
    let a = Double(i) / 12 * 2 * .pi, ray = CGMutablePath()
    ray.move(to: CGPoint(x: 895 + cos(a) * 95, y: 145 + sin(a) * 95))
    ray.addLine(to: CGPoint(x: 895 + cos(a) * 130, y: 145 + sin(a) * 130))
    stroke(0xFF7F27, 8, ray)
}
// Clouds.
for (x, y) in [(150.0, 110.0), (470.0, 70.0)] {
    for (dx, dy, r) in [(0.0, 20.0, 40.0), (45, 0, 52), (100, 18, 42), (50, 35, 40)] {
        fill(0xFFFFFF, CGPath(ellipseIn: CGRect(x: x + dx - r, y: y + dy - r, width: r * 2, height: r * 2), transform: nil))
    }
}
// Hills.
let back = CGMutablePath()
back.move(to: CGPoint(x: 0, y: 430)); back.addCurve(to: CGPoint(x: 1100, y: 380), control1: CGPoint(x: 300, y: 300), control2: CGPoint(x: 700, y: 480))
back.addLine(to: CGPoint(x: 1100, y: 680)); back.addLine(to: CGPoint(x: 0, y: 680)); back.closeSubpath()
fill(0x22B14C, back)
let front = CGMutablePath()
front.move(to: CGPoint(x: 0, y: 560)); front.addCurve(to: CGPoint(x: 1100, y: 520), control1: CGPoint(x: 400, y: 450), control2: CGPoint(x: 800, y: 620))
front.addLine(to: CGPoint(x: 1100, y: 680)); front.addLine(to: CGPoint(x: 0, y: 680)); front.closeSubpath()
fill(0xB5E61D, front)
// Cottage.
fill(0xFFFFFF, CGPath(rect: CGRect(x: 600, y: 330, width: 200, height: 140), transform: nil))
stroke(0x000000, 4, CGPath(rect: CGRect(x: 600, y: 330, width: 200, height: 140), transform: nil))
let roof = CGMutablePath()
roof.move(to: CGPoint(x: 580, y: 335)); roof.addLine(to: CGPoint(x: 700, y: 250)); roof.addLine(to: CGPoint(x: 820, y: 335)); roof.closeSubpath()
fill(0xED1C24, roof); stroke(0x000000, 4, roof)
fill(0x880015, CGPath(rect: CGRect(x: 680, y: 395, width: 45, height: 75), transform: nil))
for x in [620.0, 745.0] {
    fill(0x99D9EA, CGPath(rect: CGRect(x: x, y: 360, width: 40, height: 40), transform: nil))
    stroke(0x000000, 3, CGPath(rect: CGRect(x: x, y: 360, width: 40, height: 40), transform: nil))
}
// Tree.
fill(0xB97A57, CGPath(rect: CGRect(x: 240, y: 380, width: 34, height: 130), transform: nil))
for (dx, dy, r) in [(0.0, 0.0, 70.0), (-50, 40, 55), (50, 40, 55), (0, 60, 60)] {
    fill(0x0E7A3A, CGPath(ellipseIn: CGRect(x: 257 + dx - r, y: 340 + dy - r, width: r * 2, height: r * 2), transform: nil))
}
// Apples and pointillist flowers.
var seed: UInt64 = 7
func random() -> Double { seed = seed &* 6364136223846793005 &+ 1442695040888963407; return Double(seed >> 33) / Double(1 << 31) }
for (x, y) in [(230.0, 330.0), (290.0, 380.0), (220.0, 400.0), (300.0, 320.0)] {
    fill(0xED1C24, CGPath(ellipseIn: CGRect(x: x, y: y, width: 18, height: 18), transform: nil))
}
let flowers: [UInt32] = [0xFFAEC9, 0xFFFFFF, 0xFFC90E, 0xA349A4, 0xED1C24]
for _ in 0..<260 {
    let x = random() * 1100, y = 540 + random() * 140, r = 3 + random() * 4
    fill(flowers[Int(random() * 5) % 5], CGPath(ellipseIn: CGRect(x: x, y: y, width: r, height: r), transform: nil))
}
// A wiggly path to the door.
let path = CGMutablePath()
path.move(to: CGPoint(x: 702, y: 470)); path.addCurve(to: CGPoint(x: 560, y: 680), control1: CGPoint(x: 760, y: 560), control2: CGPoint(x: 520, y: 600))
stroke(0xC3C3C3, 26, path)

let image = context.makeImage()!
let rep = NSBitmapImageRep(cgImage: image)
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
