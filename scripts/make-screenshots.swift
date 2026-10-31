// Frames raw window captures as 2880×1800 Mac App Store screenshots: a soft
// background, a caption at the top and the window, with a shadow, beneath it.
// Usage: make-screenshots.swift <raw.png> "<caption>" <out.png>
import AppKit

let args = CommandLine.arguments
let window = NSImage(contentsOfFile: args[1])!
let caption = args[2]
let width: CGFloat = 2880, height: CGFloat = 1800

// Opaque, because App Store Connect turns down screenshots with an alpha channel.
let context = CGContext(data: nil, width: Int(width), height: Int(height), bitsPerComponent: 8, bytesPerRow: 0,
                        space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)

NSGradient(starting: NSColor(srgbRed: 0xE4 / 255, green: 0xEC / 255, blue: 0xF7 / 255, alpha: 1),
           ending: NSColor(srgbRed: 0xC2 / 255, green: 0xD0 / 255, blue: 0xE6 / 255, alpha: 1))!
    .draw(in: NSRect(x: 0, y: 0, width: width, height: height), angle: -90)

let paragraph = NSMutableParagraphStyle()
paragraph.alignment = .center
let attributes: [NSAttributedString.Key: Any] = [
    .font: NSFont.systemFont(ofSize: 96, weight: .bold),
    .foregroundColor: NSColor(srgbRed: 0x1E / 255, green: 0x2A / 255, blue: 0x4A / 255, alpha: 1),
    .paragraphStyle: paragraph,
]
caption.draw(in: NSRect(x: 100, y: height - 250, width: width - 200, height: 140), withAttributes: attributes)

// The window, as large as fits under the caption.
let pixels = NSSize(width: window.representations[0].pixelsWide, height: window.representations[0].pixelsHigh)
let scale = min((width - 240) / pixels.width, (height - 380) / pixels.height)
let size = NSSize(width: pixels.width * scale, height: pixels.height * scale)
let shadow = NSShadow()
shadow.shadowBlurRadius = 60
shadow.shadowOffset = NSSize(width: 0, height: -20)
shadow.shadowColor = NSColor(white: 0, alpha: 0.35)
shadow.set()
window.draw(in: NSRect(x: (width - size.width) / 2, y: 70, width: size.width, height: size.height))

let rep = NSBitmapImageRep(cgImage: context.makeImage()!)
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: args[3]))
