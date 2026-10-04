import Combine
import SwiftUI

/// The tabbed ribbon across the top of the window. File lives in the menu bar on the
/// Mac and in the document title menu on iPad, so the ribbon only has Home and View.
struct Ribbon: View {
    enum Tab: String, CaseIterable {
        case home = "Home", view = "View"
    }

    @ObservedObject var paint: PaintState
    let editor: CanvasEditor
    @Binding var zoom: CGFloat
    @Binding var showsStatusBar: Bool
    @Binding var showsResizeDialog: Bool
    @Binding var importsImage: Bool
    let undoManager: UndoManager?
    @State private var tab = Tab.home

    var body: some View {
        VStack(spacing: 0) {
            tabStrip
            ScrollView(.horizontal, showsIndicators: false) {
                Group {
                    switch tab {
                    case .home:
                        HomeTab(paint: paint, editor: editor, showsResizeDialog: $showsResizeDialog, importsImage: $importsImage)
                    case .view: ViewTab(paint: paint, zoom: $zoom, showsStatusBar: $showsStatusBar)
                    }
                }
                .frame(height: 96)
                .padding(.horizontal, 4)
            }
            .background(RibbonStyle.background)
            Rectangle().fill(RibbonStyle.separator).frame(height: 1)
        }
    }

    private var tabStrip: some View {
        HStack(alignment: .bottom, spacing: 0) {
            ForEach(Tab.allCases, id: \.self) { item in
                Button { tab = item } label: {
                    Text(item.rawValue)
                        .font(.system(size: 13))
                        .padding(.horizontal, 14)
                        .padding(.vertical, 5)
                        .background(tab == item ? RibbonStyle.background : .clear)
                        .overlay(alignment: .top) {
                            if tab == item {
                                // The selected tab joins the ribbon below it.
                                UnevenRoundedRectangle(topLeadingRadius: 2, topTrailingRadius: 2)
                                    .strokeBorder(RibbonStyle.separator)
                                    .padding(.bottom, -2)
                            }
                        }
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            Spacer()
            QuickAccessBar(undoManager: undoManager)
        }
        .padding(.leading, 6)
        .padding(.top, 2)
        .background(RibbonStyle.tabBackground)
    }
}

/// Undo and Redo, always visible beside the tabs. They grey out when there's
/// nothing to undo or redo. ⌘Z still goes through the system's Edit menu.
struct QuickAccessBar: View {
    let undoManager: UndoManager?
    /// Bumped whenever the undo stack changes, since UndoManager isn't observable.
    @State private var revision = 0

    var body: some View {
        HStack(spacing: 2) {
            RibbonSmallButton(title: "Undo", systemImage: "arrow.uturn.backward", showsTitle: false,
                              isEnabled: undoManager?.canUndo == true, tint: .accentColor) { undoManager?.undo() }
            RibbonSmallButton(title: "Redo", systemImage: "arrow.uturn.forward", showsTitle: false,
                              isEnabled: undoManager?.canRedo == true, tint: .accentColor) { undoManager?.redo() }
        }
        .id(revision)
        .padding(.trailing, 8)
        .onReceive(undoChanges) { _ in revision += 1 }
    }

    private var undoChanges: some Publisher<Notification, Never> {
        let center = NotificationCenter.default
        return Publishers.MergeMany([
            Notification.Name.NSUndoManagerDidCloseUndoGroup, .NSUndoManagerDidUndoChange, .NSUndoManagerDidRedoChange,
        ].map { center.publisher(for: $0, object: undoManager) })
    }
}

struct ViewTab: View {
    @ObservedObject var paint: PaintState
    @Binding var zoom: CGFloat
    @Binding var showsStatusBar: Bool

    var body: some View {
        HStack(spacing: 0) {
            RibbonGroup(title: "Zoom") {
                HStack(alignment: .top, spacing: 2) {
                    RibbonLargeButton(title: "Zoom\nin", isEnabled: zoom < Zoom.levels.last!, action: { zoom = Zoom.next(above: zoom) }) {
                        RibbonIcon(kind: .zoomIn)
                    }
                    RibbonLargeButton(title: "Zoom\nout", isEnabled: zoom > Zoom.levels.first!, action: { zoom = Zoom.previous(below: zoom) }) {
                        RibbonIcon(kind: .zoomOut)
                    }
                    RibbonLargeButton(title: "100\n%", action: { zoom = 1 }) {
                        RibbonIcon(kind: .actualSize)
                    }
                }
            }
            RibbonGroup(title: "Show or hide") {
                VStack(alignment: .leading, spacing: 4) {
                    checkbox("Status bar", isOn: $showsStatusBar)
                }
                .frame(maxHeight: .infinity, alignment: .top)
                .padding(.top, 4)
            }
            RibbonGroup(title: "Drawing") {
                VStack(alignment: .leading, spacing: 4) {
                    checkbox("Smooth edges", isOn: $paint.smoothEdges)
                        .help("Anti-aliased brush, lines and shapes. Turn off for a pixel-sharp retro look.")
                }
                .frame(maxHeight: .infinity, alignment: .top)
                .padding(.top, 4)
            }
        }
    }

    private func checkbox(_ title: String, isOn: Binding<Bool>) -> some View {
        Button { isOn.wrappedValue.toggle() } label: {
            HStack(spacing: 5) {
                Image(systemName: isOn.wrappedValue ? "checkmark.square.fill" : "square")
                    .foregroundStyle(isOn.wrappedValue ? Color.accentColor : .secondary)
                Text(title).font(.system(size: 12))
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
