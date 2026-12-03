#if os(macOS)
import AppKit
import SeuratEngine
import SwiftUI

/// Seurat's own magnifier for the Colour picker: a circle of enlarged pixels
/// centred on the pointer, with the middle pixel's hex code underneath. It floats
/// above the window and lets clicks through to the picture.
final class ColourLoupe {
    /// Pixels across the circle (odd, so one sits in the middle).
    static let span = 15
    static let cell: CGFloat = 8
    private static let circle = CGFloat(span) * cell
    private static let size = CGSize(width: circle + 10, height: circle + 40)

    private lazy var panel: NSPanel = {
        let panel = FloatingPanel(size: Self.size)
        panel.contentView = NSHostingView(rootView: LoupeView(pixels: [], hex: ""))
        return panel
    }()
    private var host: NSHostingView<LoupeView>? { panel.contentView as? NSHostingView<LoupeView> }

    /// Shows the pixels around `point` of `bitmap`, centred on `screenPoint`.
    func show(around point: PixelPoint, of bitmap: Bitmap, at screenPoint: CGPoint, above window: NSWindow?) {
        guard let colour = bitmap[point] else { return hide() }
        let half = Self.span / 2
        var pixels: [Color32?] = []
        pixels.reserveCapacity(Self.span * Self.span)
        for y in point.y - half ... point.y + half {
            for x in point.x - half ... point.x + half {
                pixels.append(bitmap[PixelPoint(x: x, y: y)])
            }
        }
        host?.rootView = LoupeView(pixels: pixels, hex: colour.hexString)
        // The circle's centre on the pointer; the hex code hangs below it.
        let centreFromTop = 5 + Self.circle / 2
        panel.setFrameOrigin(NSPoint(x: screenPoint.x - Self.size.width / 2,
                                     y: screenPoint.y - (Self.size.height - centreFromTop)))
        if !panel.isVisible {
            if let window { window.addChildWindow(panel, ordered: .above) } else { panel.orderFront(nil) }
        }
    }

    func hide() {
        guard panel.isVisible else { return }
        panel.parent?.removeChildWindow(panel)
        panel.orderOut(nil)
    }
}

private struct LoupeView: View {
    let pixels: [Color32?]
    let hex: String

    var body: some View {
        let span = ColourLoupe.span, cell = ColourLoupe.cell
        VStack(spacing: 4) {
            Canvas { context, _ in
                for row in 0..<span {
                    for column in 0..<span {
                        let rect = CGRect(x: CGFloat(column) * cell, y: CGFloat(row) * cell, width: cell, height: cell)
                        let index = row * span + column
                        guard index < pixels.count, let pixel = pixels[index] else {
                            // Off the picture: plain grey.
                            context.fill(Path(rect), with: .color(Color(white: 0.55)))
                            continue
                        }
                        if pixel.argb >> 24 < 0xFF {
                            // A tiny checkerboard under see-through pixels.
                            context.fill(Path(rect), with: .color(.white))
                            context.fill(Path(CGRect(x: rect.minX, y: rect.minY, width: cell / 2, height: cell / 2)), with: .color(Color(white: 0.8)))
                            context.fill(Path(CGRect(x: rect.midX, y: rect.midY, width: cell / 2, height: cell / 2)), with: .color(Color(white: 0.8)))
                        }
                        context.fill(Path(rect), with: .color(Color(cgColor: pixel.cgColor)))
                    }
                }
                // Faint pixel grid, and the picked pixel outlined.
                var grid = Path()
                for i in 1..<span {
                    let p = CGFloat(i) * cell
                    grid.move(to: CGPoint(x: p, y: 0)); grid.addLine(to: CGPoint(x: p, y: CGFloat(span) * cell))
                    grid.move(to: CGPoint(x: 0, y: p)); grid.addLine(to: CGPoint(x: CGFloat(span) * cell, y: p))
                }
                context.stroke(grid, with: .color(.black.opacity(0.12)), lineWidth: 0.5)
                let middle = CGRect(x: CGFloat(span / 2) * cell, y: CGFloat(span / 2) * cell, width: cell, height: cell)
                context.stroke(Path(middle.insetBy(dx: -0.5, dy: -0.5)), with: .color(.black), lineWidth: 1)
                context.stroke(Path(middle.insetBy(dx: -1.5, dy: -1.5)), with: .color(.white), lineWidth: 1)
            }
            .frame(width: CGFloat(span) * cell, height: CGFloat(span) * cell)
            .clipShape(Circle())
            .overlay(Circle().strokeBorder(.white, lineWidth: 3))
            .overlay(Circle().strokeBorder(.black.opacity(0.35), lineWidth: 1))
            .shadow(color: .black.opacity(0.3), radius: 4, y: 1)

            HexTag(text: hex)
        }
        .padding(.top, 5)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }
}

/// A dark rounded label, like the system's own magnifier readouts.
private struct HexTag: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.system(size: 12, weight: .semibold).monospacedDigit())
            .foregroundStyle(.white)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(Capsule().fill(.black.opacity(0.75)))
            .fixedSize()
    }
}

/// After a pick with the macOS magnifier, a tag by the pointer saying what was
/// picked and where it went, for a moment.
enum PickedColourTag {
    private static var panel: NSPanel?
    private static var hideWork: DispatchWorkItem?

    static func show(_ colour: Color32, slot: String, at screenPoint: CGPoint) {
        let size = CGSize(width: 220, height: 30)
        let panel = panel ?? FloatingPanel(size: size)
        Self.panel = panel
        panel.contentView = NSHostingView(rootView:
            HStack(spacing: 6) {
                RoundedRectangle(cornerRadius: 3)
                    .fill(Color(cgColor: colour.cgColor))
                    .overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(.white.opacity(0.8)))
                    .frame(width: 14, height: 14)
                Text("\(colour.hexString)  →  \(slot)")
                    .font(.system(size: 12, weight: .semibold).monospacedDigit())
                    .foregroundStyle(.white)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(Capsule().fill(.black.opacity(0.75)))
            .fixedSize()
            .frame(width: size.width, height: size.height, alignment: .leading)
        )
        panel.setFrameOrigin(NSPoint(x: screenPoint.x + 14, y: screenPoint.y - size.height - 10))
        panel.orderFrontRegardless()
        hideWork?.cancel()
        let work = DispatchWorkItem { panel.orderOut(nil) }
        hideWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 2, execute: work)
    }
}

/// A see-through, click-through panel that floats above everything.
private final class FloatingPanel: NSPanel {
    init(size: CGSize) {
        super.init(contentRect: NSRect(origin: .zero, size: size),
                   styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        ignoresMouseEvents = true
        level = .floating
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        isReleasedWhenClosed = false
    }

    override var canBecomeKey: Bool { false }
}
#endif
