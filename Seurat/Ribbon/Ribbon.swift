import SeuratEngine
import Combine
import SwiftUI

/// The tabbed ribbon across the top of the window. File lives in the menu bar on the
/// Mac and in the document title menu on iPad, so the ribbon only has Home and View.
struct Ribbon: View {
    enum Tab: String, CaseIterable {
        case home = "Home", view = "View", text = "Text"
    }

    /// Text only appears while the Text tool is in use, as in Paint.
    private var tabs: [Tab] {
        paint.tool == .text ? [.home, .view, .text] : [.home, .view]
    }

    @ObservedObject var paint: PaintState
    let editor: CanvasEditor
    @Binding var zoom: CGFloat
    let view: ViewOptions
    @Binding var showsResizeDialog: Bool
    @Binding var importsImage: Bool
    let undoManager: UndoManager?
    let picture: SharedPicture
    let actions: PictureActions
    @State private var tab = Tab.home

    var body: some View {
        VStack(spacing: 0) {
            tabStrip
            ScrollView(.horizontal, showsIndicators: false) {
                Group {
                    switch tab {
                    case .home:
                        HomeTab(paint: paint, editor: editor, showsResizeDialog: $showsResizeDialog, importsImage: $importsImage)
                    case .view: ViewTab(paint: paint, zoom: $zoom, options: view)
                    case .text: TextTab(paint: paint)
                    }
                }
                .frame(height: 96)
                .padding(.horizontal, 4)
            }
            .background(RibbonStyle.background)
            Rectangle().fill(RibbonStyle.separator).frame(height: 1)
        }
        // Picking the Text tool brings up its tab; leaving it goes back to Home.
        .onChange(of: paint.tool) { _, tool in
            if tool == .text { tab = .text } else if tab == .text { tab = .home }
        }
    }

    private var tabStrip: some View {
        HStack(alignment: .bottom, spacing: 0) {
            ForEach(tabs, id: \.self) { item in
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
            QuickAccessBar(undoManager: undoManager, picture: picture, actions: actions)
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
    let picture: SharedPicture
    let actions: PictureActions
    /// Undo and Redo above the others (the side panel's top bar) instead of one row.
    var stacked = false
    /// Bumped whenever the undo stack changes, since UndoManager isn't observable.
    @State private var revision = 0

    var body: some View {
        Group {
            if stacked {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 2) { undoRedo }
                    HStack(spacing: 2) { pictureButtons }
                }
            } else {
                HStack(spacing: 2) {
                    undoRedo
                    Divider().frame(height: 16).padding(.horizontal, 4)
                    pictureButtons
                }
            }
        }
        .id(revision)
        .padding(.trailing, stacked ? 0 : 8)
        .onReceive(undoChanges) { _ in revision += 1 }
    }

    @ViewBuilder private var undoRedo: some View {
        RibbonSmallButton(title: "Undo", systemImage: "arrow.uturn.backward", showsTitle: false,
                          isEnabled: undoManager?.canUndo == true, tint: .accentColor) { undoManager?.undo() }
        RibbonSmallButton(title: "Redo", systemImage: "arrow.uturn.forward", showsTitle: false,
                          isEnabled: undoManager?.canRedo == true, tint: .accentColor) { undoManager?.redo() }
    }

    @ViewBuilder private var pictureButtons: some View {
        RibbonSmallButton(title: "Image Properties", systemImage: "info.circle", showsTitle: false, tint: .accentColor,
                          action: actions.showProperties)
        RibbonSmallButton(title: "Print", systemImage: "printer", showsTitle: false, tint: .accentColor,
                          action: actions.print)
        ShareLink(item: picture, preview: SharePreview(picture.name)) {
            Image(systemName: "square.and.arrow.up")
                .font(.system(size: 14))
                .foregroundStyle(Color.accentColor)
                .frame(width: 24, height: 22)
                .ribbonHighlight()
        }
        .buttonStyle(.plain)
        .help("Share")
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
    let options: ViewOptions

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
                    checkbox("Rulers", isOn: options.$rulers)
                    checkbox("Gridlines", isOn: options.$gridlines)
                    checkbox("Status bar", isOn: options.$statusBar)
                }
                .frame(maxHeight: .infinity, alignment: .top)
                .padding(.top, 4)
            }
            RibbonGroup(title: "Display") {
                RibbonLargeButton(title: "Full\nscreen", action: { options.fullScreen = true }) {
                    Image(systemName: "arrow.up.left.and.arrow.down.right")
                        .font(.system(size: 22))
                        .foregroundStyle(Color.accentColor)
                }
                .help("Show just the picture. Press Esc to come back.")
            }
            RibbonGroup(title: "Drawing") {
                VStack(alignment: .leading, spacing: 4) {
                    checkbox("Smooth edges", isOn: $paint.smoothEdges)
                        .help("Anti-aliased brush, lines and shapes. Turn off for a pixel-sharp retro look.")
                    #if os(iOS)
                    checkbox("Pencil pressure", isOn: $paint.settings.pressureSensitive)
                        .help("Press lightly with Apple Pencil for thinner brush strokes.")
                    #endif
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

/// The Text tab: font, size and style for the Text tool, and whether its box is
/// filled with Colour 2.
struct TextTab: View {
    @ObservedObject var paint: PaintState

    var body: some View {
        HStack(spacing: 0) {
            RibbonGroup(title: "Font") {
                TextFontControls(paint: paint, fontWidth: 170, sideBySide: true)
                    .frame(maxHeight: .infinity, alignment: .top)
                    .padding(.top, 4)
            }
            RibbonGroup(title: "Background") {
                VStack(alignment: .leading, spacing: 2) {
                    TextBackgroundButtons(paint: paint)
                }
                .frame(maxHeight: .infinity, alignment: .top)
                .padding(.top, 4)
            }
        }
    }
}

/// The Text tool's font, size and style, shared by the Text tab and the side panel.
struct TextFontControls: View {
    @ObservedObject var paint: PaintState
    let fontWidth: CGFloat
    /// Font and size on one line (the ribbon) or the size under the font (the panel).
    let sideBySide: Bool

    private static let families: [String] = {
        #if os(macOS)
        NSFontManager.shared.availableFontFamilies
        #else
        UIFont.familyNames.sorted()
        #endif
    }()

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if sideBySide {
                HStack(spacing: 6) { fontPicker; sizePicker }
            } else {
                fontPicker
                sizePicker
            }
            HStack(spacing: 2) {
                styleToggle("Bold", systemImage: "bold", isOn: $paint.settings.textStyle.bold)
                styleToggle("Italic", systemImage: "italic", isOn: $paint.settings.textStyle.italic)
                styleToggle("Underline", systemImage: "underline", isOn: $paint.settings.textStyle.underline)
                styleToggle("Strikethrough", systemImage: "strikethrough", isOn: $paint.settings.textStyle.strikethrough)
            }
        }
    }

    private var fontPicker: some View {
        Picker("Font", selection: $paint.settings.textStyle.fontFamily) {
            ForEach(Self.families, id: \.self) { Text($0).tag($0) }
        }
        .labelsHidden()
        .pickerStyle(.menu)
        .frame(width: fontWidth)
    }

    private var sizePicker: some View {
        Picker("Size", selection: $paint.settings.textStyle.size) {
            ForEach(TextStyle.sizes, id: \.self) { Text("\(Int($0))").tag($0) }
        }
        .labelsHidden()
        .pickerStyle(.menu)
        .frame(width: 70)
    }

    private func styleToggle(_ title: String, systemImage: String, isOn: Binding<Bool>) -> some View {
        RibbonSmallButton(title: title, systemImage: systemImage, showsTitle: false, isSelected: isOn.wrappedValue) {
            isOn.wrappedValue.toggle()
        }
    }
}

/// Opaque or transparent text box.
struct TextBackgroundButtons: View {
    @ObservedObject var paint: PaintState

    var body: some View {
        RibbonSmallButton(title: "Opaque", systemImage: "square.fill", isSelected: paint.settings.textOpaque) {
            paint.settings.textOpaque = true
        }
        RibbonSmallButton(title: "Transparent", systemImage: "square.dashed", isSelected: !paint.settings.textOpaque) {
            paint.settings.textOpaque = false
        }
    }
}
