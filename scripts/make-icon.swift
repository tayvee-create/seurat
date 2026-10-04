// Renders Seurat's app icon: a pointillist sunset (sky, sun, hills) painted in dots
// on a cream canvas. Writes the iPad icon (full-bleed square, opaque) and the Mac
// icon sizes (rounded square on the standard grid, with a soft shadow).
//
//   swift scripts/make-icon.swift Seurat/Assets.xcassets/AppIcon.appiconset
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

struct RGB { var r, g, b: Double }

func mix(_ a: RGB, _ b: RGB, _ t: Double) -> RGB {
    let t = min(max(t, 0), 1)
    return RGB(r: a.r + (b.r - a.r) * t, g: a.g + (b.g - a.g) * t, b: a.b + (b.b - a.b) * t)
}

func hex(_ v: UInt32) -> RGB {
    RGB(r: Double(v >> 16 & 0xFF) / 255, g: Double(v >> 8 & 0xFF) / 255, b: Double(v & 0xFF) / 255)
}

/// Repeatable randomness so the icon is identical every time it's built.
struct Random {
    var state: UInt64
    mutating func next() -> Double {
        state = state &* 6364136223846793005 &+ 1442695040888963407
        return Double(state >> 11) / Double(1 << 53)
    }
}

/// The scene's colour at a point in a 1024-unit square (y down).
func sceneColour(_ x: Double, _ y: Double) -> RGB {
    let sun = (x: 640.0, y: 420.0, r: 175.0)
    let farHill = 650 + 55 * sin((x - 100) / 170)
    let nearHill = 780 - 70 * sin((x + 140) / 230)
    if y > nearHill { return mix(hex(0x3E9A3A), hex(0x24662A), (y - nearHill) / 220) }
    if y > farHill { return mix(hex(0x7CC46A), hex(0x4FA64A), (y - farHill) / 160) }
    let d = hypot(x - sun.x, y - sun.y)
    if d < sun.r { return mix(hex(0xFFE45C), hex(0xFFA53A), d / sun.r) }
    // Sky: blue at the top, through lilac to peach at the horizon, glowing near the sun.
    let t = y / 660
    var sky = t < 0.55 ? mix(hex(0x2F5FD0), hex(0x9C8AD8), t / 0.55) : mix(hex(0x9C8AD8), hex(0xFFB27A), (t - 0.55) / 0.45)
    sky = mix(sky, hex(0xFFD58A), max(0, 1 - (d - sun.r) / 150) * 0.6)
    return sky
}

/// Paints the scene as dots into `rect` of `context` (context in y-up coordinates).
func paintScene(in context: CGContext, rect: CGRect) {
    let scale = rect.width / 1024
    context.saveGState()
    context.translateBy(x: rect.minX, y: rect.maxY)
    context.scaleBy(x: scale, y: -scale)           // now 1024 units, y down
    context.setFillColor(CGColor(red: 0.96, green: 0.92, blue: 0.85, alpha: 1))   // cream canvas
    context.fill(CGRect(x: 0, y: 0, width: 1024, height: 1024))
    var random = Random(state: 1884)                 // the year Seurat began La Grande Jatte
    let spacing = 26.0
    var row = 0
    var y = -spacing
    while y < 1024 + spacing {
        let offset = row % 2 == 0 ? 0 : spacing / 2
        var x = -spacing + offset
        while x < 1024 + spacing {
            let jx = x + (random.next() - 0.5) * 10, jy = y + (random.next() - 0.5) * 10
            var c = sceneColour(jx, jy)
            // Each dot a slightly different shade, as in pointillism.
            let shade = (random.next() - 0.5) * 0.16
            c = RGB(r: c.r + shade + (random.next() - 0.5) * 0.06, g: c.g + shade, b: c.b + shade + (random.next() - 0.5) * 0.06)
            let radius = 11.5 + random.next() * 3.5
            context.setFillColor(CGColor(red: c.r, green: c.g, blue: c.b, alpha: 1))
            context.fillEllipse(in: CGRect(x: jx - radius, y: jy - radius, width: radius * 2, height: radius * 2))
            x += spacing
        }
        y += spacing * 0.87
        row += 1
    }
    context.restoreGState()
}

func makeContext(_ size: Int) -> CGContext {
    CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0,
              space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
}

func write(_ image: CGImage, to path: String) {
    let destination = CGImageDestinationCreateWithURL(URL(fileURLWithPath: path) as CFURL, UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(destination, image, nil)
    CGImageDestinationFinalize(destination)
}

/// Downscales with high-quality interpolation.
func resized(_ image: CGImage, to size: Int) -> CGImage {
    let context = makeContext(size)
    context.interpolationQuality = .high
    context.draw(image, in: CGRect(x: 0, y: 0, width: size, height: size))
    return context.makeImage()!
}

let output = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "."

// iPad: opaque, full bleed; the system rounds the corners.
let ipad = makeContext(1024)
paintScene(in: ipad, rect: CGRect(x: 0, y: 0, width: 1024, height: 1024))
write(ipad.makeImage()!, to: "\(output)/icon-ios-1024.png")

// Mac: the artwork in a rounded square on the standard 1024 grid (824 wide, 100
// margin), with a soft drop shadow, on transparency.
let mac = makeContext(1024)
let body = CGRect(x: 100, y: 100, width: 824, height: 824)
let shape = CGPath(roundedRect: body, cornerWidth: 185, cornerHeight: 185, transform: nil)
mac.saveGState()
mac.setShadow(offset: CGSize(width: 0, height: -10), blur: 28, color: CGColor(gray: 0, alpha: 0.35))
mac.addPath(shape)
mac.setFillColor(CGColor(gray: 1, alpha: 1))
mac.fillPath()
mac.restoreGState()
mac.saveGState()
mac.addPath(shape)
mac.clip()
paintScene(in: mac, rect: body)
mac.restoreGState()
let macImage = mac.makeImage()!
for size in [16, 32, 64, 128, 256, 512, 1024] {
    write(resized(macImage, to: size), to: "\(output)/icon-mac-\(size).png")
}
print("Wrote icons to \(output)")
