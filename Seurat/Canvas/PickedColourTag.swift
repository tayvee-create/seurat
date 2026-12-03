#if os(macOS)
import AppKit
import SeuratEngine
import SwiftUI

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
