import SeuratEngine
import SwiftUI

/// The Edit colours dialog: a choice of palettes (Better or Web colours, the Palette
/// Generator, Colour harmonies, or UI palette) and the custom colours on the left, the colour
/// wheel, luminance slider and number fields on the right, plus a hex field.
/// OK sets the selected colour slot and adds the colour to the custom colours.
struct EditColorsDialog: View {
    @ObservedObject var paint: PaintState
    let dismiss: () -> Void

    /// The colour being edited. Kept as HSL so hue and saturation survive dragging
    /// the luminance to pure black or white and back.
    @State private var hsl: HSL
    /// Which of the paint colours is being edited. It starts as the one selected in
    /// the toolbar; the Accessible tab, which edits the two as a pair, can switch it.
    @State private var side: PaintState.ColorSlot
    /// The other one of the pair, as the dialog has it.
    @State private var otherColour: Color32
    /// The edited paint colour as it is now, before OK.
    private var original: Color32 { slotColour(side) }
    /// Which palette is showing; remembered between visits.
    @AppStorage("editColoursPalette") private var palette = Palette.better

    /// The tabs, in tab-bar order. The raw values are what's remembered between
    /// visits, so they stay put even when a tab's name changes.
    enum Palette: String, CaseIterable {
        case better = "Better colours"
        case web = "Web colours"
        case generator = "Palette Generator"
        case harmonies = "Colours that go"
        case ui = "UI palette"
        case accessible = "Accessible"

        /// The name on the tab.
        var title: String {
            switch self {
            case .generator: "Palette generator"
            case .harmonies: "Colour harmonies"
            default: rawValue
            }
        }
    }

    /// UI palette: how the accent is chosen (remembered) and the hue shift.
    @AppStorage("uiPaletteAccent") private var uiAccent = UIPalette.Accent.nearComplement
    @State private var uiHueShift = 0.0
    /// Palettes saved on the UI palette tab, kept until Seurat quits.
    @ObservedObject private var savedSets = SavedUIPalettes.shared
    /// The save slot waiting for "Replace?" to be answered.
    @State private var pendingSave: Int?

    /// Whether the number fields show red, green and blue or hue, sat and lum (remembered).
    @AppStorage("editColoursModel") private var model = ColourModel.rgb
    enum ColourModel: String, CaseIterable {
        case rgb = "RGB", hsl = "HSL"
    }

    /// Accessible: the level Fix and the suggestions reach (remembered).
    @AppStorage("accessibleAim") private var aim = Aim.aa
    enum Aim: String, CaseIterable {
        case aa = "AA", aaa = "AAA"

        var ratio: Double { (self == .aa ? AccessibleColours.Level.textAA : .textAAA).minimum }
    }

    /// The harmony whose name was clicked in Colour harmonies, to explain it.
    @State private var explainedHarmony: ColourHarmony?
    static let harmonyMeaningHeight: CGFloat = 32
    /// The width the UI palette and Colour harmonies tabs fill.
    static let wideTabWidth: CGFloat = 230 + 14 + 400

    /// The colour the palettes are built from: the colour the dialog opened with,
    /// then whatever is chosen on the wheel, slider, fields or the Better
    /// colours, but not a colour clicked inside the palettes themselves.
    @State private var reference: Color32
    /// Set when the next colour change comes from clicking inside a palette.
    @State private var keepReference = false

    init(paint: PaintState, dismiss: @escaping () -> Void) {
        self.paint = paint
        self.dismiss = dismiss
        _side = State(initialValue: paint.activeSlot)
        _otherColour = State(initialValue: paint.activeSlot == .one ? paint.settings.background : paint.settings.foreground)
        _hsl = State(initialValue: HSL(paint.activeColor))
        _reference = State(initialValue: paint.activeColor)
    }

    private var color: Color32 { hsl.color }

    private func slotColour(_ slot: PaintState.ColorSlot) -> Color32 {
        slot == .one ? paint.settings.foreground : paint.settings.background
    }

    /// OK: sets the edited colour, and the other one too if the Accessible tab changed it.
    private func save() {
        let changedOther = otherColour != slotColour(side == .one ? .two : .one)
        let new = (one: primary, two: background)
        if paint.settings.foreground != new.one { paint.settings.foreground = new.one }
        if paint.settings.background != new.two { paint.settings.background = new.two }
        if changedOther { paint.addCustomColor(otherColour) }
        paint.addCustomColor(color)
    }

    /// Makes the colour being edited Colour 1 straight away.
    private func setAsColour1() {
        paint.settings.foreground = color
        paint.activeSlot = .one
        if side == .two {
            side = .one
            otherColour = paint.settings.background
        }
    }

    /// With a harmony name clicked on Colour harmonies, the rest of that harmony's
    /// colours, marked on the wheel so you can see the shape they make.
    private var harmonyMarks: [Color32] {
        guard palette == .harmonies, let explainedHarmony else { return [] }
        var seen = Set<Color32>()
        return explainedHarmony.colours(for: reference)
            .filter { $0 != color && seen.insert($0).inserted }
    }

    var body: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 16) {
                Text("Edit colours")
                    .font(.system(size: 20, weight: .semibold))
                    .onChange(of: hsl) { _, _ in
                        if keepReference { keepReference = false } else { reference = color }
                    }
                Picker("Palette", selection: $palette) {
                    ForEach(Palette.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .fixedSize()
                HStack(alignment: .top, spacing: 28) {
                    VStack(alignment: .leading, spacing: 8) {
                        // The Better grid always sets the size, and the other palettes sit
                        // on top of it as an overlay (which can't change the size), so
                        // switching palettes never makes the dialog jump.
                        betterGrid
                            .opacity(palette == .better ? 1 : 0)
                            .allowsHitTesting(palette == .better)
                            .accessibilityHidden(palette != .better)
                            // Room under every palette (so the dialog stays one size) for
                            // Colour harmonies' explanation of the harmony names.
                            .padding(.bottom, Self.harmonyMeaningHeight)
                            .overlay(alignment: .topLeading) {
                                switch palette {
                                case .better: EmptyView()
                                case .generator: generatorGrid
                                case .harmonies: harmonyGrid
                                case .ui: uiPaletteGrid
                                case .accessible: accessibleGrid
                                case .web: webGrid
                                }
                            }
                        customColours
                    }
                    // As wide as the widest palette, so the dialog fits an iPad popover.
                    .frame(width: Self.wideTabWidth, alignment: .leading)
                    pickerColumn
                }
            }
            .padding(22)
            Divider()
            HStack(spacing: 10) {
                Spacer()
                Button("Cancel", role: .cancel, action: dismiss)
                    .keyboardShortcut(.cancelAction)
                    .frame(minWidth: 90)
                Button {
                    save()
                    dismiss()
                } label: {
                    Text("OK").frame(minWidth: 70)
                }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.defaultAction)
            }
            .controlSize(.large)
            .padding(.horizontal, 22)
            .padding(.vertical, 14)
            .background(Color.primary.opacity(0.03))
        }
        .font(.system(size: 12))
        .fixedSize()
    }

    /// The custom colours, with a button to add the colour being edited.
    private var customColours: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text("Custom colours").font(.system(size: 13))
                Button { paint.addCustomColor(color) } label: {
                    Image(systemName: "plus").font(.system(size: 11, weight: .semibold))
                }
                .controlSize(.small)
                .help("Add \(color.hexString) to the custom colours")
                .accessibilityLabel("Add to custom colours")
            }
            .padding(.top, 8)
            swatchGrid(paint.customColors, slots: PaintState.customColorLimit)
        }
    }

    /// The wheel and brightness slider, with the preview, hex code and number
    /// fields underneath.
    private var pickerColumn: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(alignment: .top, spacing: 16) {
                ColorWheel(hsl: $hsl, marks: harmonyMarks)
                    .frame(width: 210, height: 210)
                LuminanceSlider(hsl: $hsl)
                    .frame(width: 20, height: 210)
            }
            HStack(alignment: .top, spacing: 16) {
                preview
                VStack(alignment: .leading, spacing: 8) {
                    HexField(color: color) { hsl = HSL($0) }
                    Picker("Colour model", selection: $model) {
                        ForEach(ColourModel.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .frame(width: 120)
                    numberFields
                }
            }
        }
    }

    /// Better colours: one column per hue, with gaps setting off the top row and the
    /// Strongest and Standard rows, as in PowerPoint's palette, and then the Basic
    /// colours: the ribbon's own two rows of ten.
    private var betterGrid: some View {
        VStack(alignment: .leading, spacing: 5) {
            ForEach(0..<BetterColours.rowCount, id: \.self) { row in
                HStack(spacing: 5) {
                    Text(row == BetterColours.rowCount - 2 ? "Strongest" : row == BetterColours.rowCount - 1 ? "Standard" : "")
                        .foregroundStyle(.secondary)
                        .frame(width: 56, alignment: .trailing)
                    ForEach(BetterColours.columns, id: \.name) { column in
                        swatchButton(column.swatches[row], name: column.name)
                    }
                }
                .padding(.bottom, row == 0 || row == BetterColours.rowCount - 3 || row == BetterColours.rowCount - 1 ? 6 : 0)
            }
            ForEach(ColorsGroup.palette.indices, id: \.self) { row in
                HStack(spacing: 5) {
                    Text(row == 0 ? "Basic" : "")
                        .foregroundStyle(.secondary)
                        .frame(width: 56, alignment: .trailing)
                    ForEach(ColorsGroup.palette[row].indices, id: \.self) { column in
                        swatchButton(ColorsGroup.palette[row][column])
                    }
                }
            }
        }
    }

    /// Web colours: the web's named colours, a row per family, with the colour's
    /// name underneath (if it has one), ready to select and copy into CSS.
    private var webGrid: some View {
        VStack(alignment: .leading, spacing: 4) {
            ForEach(WebColours.families, id: \.name) { family in
                HStack(spacing: 4) {
                    Text(family.name)
                        .foregroundStyle(.secondary)
                        .frame(width: 52, alignment: .trailing)
                    ForEach(family.colours, id: \.name) { entry in
                        swatchButton(entry.colour, name: WebColours.label(for: entry.name))
                    }
                }
            }
            HStack(spacing: 8) {
                if let name = WebColours.name(of: color) {
                    Text(WebColours.label(for: name))
                        .font(.system(size: 12, design: .monospaced))
                        .textSelection(.enabled)
                    Text(color.hexString).foregroundStyle(.secondary)
                } else {
                    Text("\(color.hexString) has no web name. Pick a colour above to see its name.")
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.leading, 56)
            .padding(.top, 6)
        }
    }

    /// Palette Generator: twelve colours round the wheel with the reference's own
    /// saturation and luminance along the top, lighter and darker shades of each
    /// below, laid out like Better colours. The picked colour's hex code goes underneath.
    private var generatorGrid: some View {
        let palette = PaletteGenerator.palette(for: reference)
        let sat = Int((palette.hsl.saturation * 240).rounded())
        let lum = Int((palette.hsl.luminance * 240).rounded())
        return VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 5) {
                Text("Reference")
                    .foregroundStyle(.secondary)
                    // A touch wider than the other labels; lets it overhang to the left.
                    .fixedSize()
                    .frame(width: 56, alignment: .trailing)
                swatchButton(reference, fromPalette: true, name: "Reference")
                VStack(alignment: .leading, spacing: 1) {
                    Text("\(reference.hexString)  Sat \(sat), Lum \(lum)")
                        .lineLimit(1)
                    Text(palette.isGrey ? "Greys have no hue, so pick a colour to see a range."
                                        : "\(palette.analysis.aesthetic.rawValue), \(palette.analysis.temperature.rawValue.lowercased()). The top row all share this Sat and Lum.")
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                        // Wraps rather than widening the dialog.
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.leading, 3)
                .layoutPriority(-1)
                Spacer(minLength: 8)
                useNewColourButton
                Button { Self.copyToClipboard(palette.text) } label: { Image(systemName: "doc.on.doc") }
                    .help("Copy the palette as text")
                    .accessibilityLabel("Copy palette")
            }
            .padding(.bottom, 6)
            // Row -1 is the matched colours; 0… are the shades, lightest first.
            ForEach(-1..<PaletteGenerator.shadeNames.count, id: \.self) { row in
                HStack(spacing: 5) {
                    Text(row == -1 ? "Matched" : row == 0 ? "Lightest" : row == PaletteGenerator.shadeNames.count - 1 ? "Darkest" : "")
                        .foregroundStyle(.secondary)
                        .frame(width: 56, alignment: .trailing)
                    ForEach(palette.columns, id: \.name) { column in
                        swatchButton(row == -1 ? column.matched : column.shades[row], fromPalette: true,
                                     name: row == -1 ? column.name : "\(column.name), \(PaletteGenerator.shadeNames[row].lowercased())")
                    }
                }
                .padding(.bottom, row == -1 ? 6 : 0)
            }
            selectedHex(in: palette)
                .padding(.top, 8)
        }
    }

    /// Colour harmonies: five colour-theory harmonies of the reference colour, each a
    /// dark card of stacked pills in the style of the UI palette, with the picked
    /// colour's hex code and the clicked harmony's meaning underneath.
    private var harmonyGrid: some View {
        let lch = OKLCH(reference)
        let rows = ColourHarmony.allCases.map { ($0, $0.colours(for: reference)) }
        let picked = color == reference ? "Reference"
            : rows.first { $0.1.contains(color) }?.0.rawValue
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                swatchButton(reference, fromPalette: true, name: "Reference")
                VStack(alignment: .leading, spacing: 1) {
                    Text(reference.hexString).lineLimit(1)
                    Text(ColourHarmony.hasHue(reference)
                         ? "OKLCH: lightness \(Int((lch.lightness * 100).rounded()))%, chroma \(String(format: "%.2f", lch.chroma)), hue \(Int(lch.hue.rounded()))°. Each harmony keeps this lightness."
                         : "Greys have no hue, so pick a colour to see what goes.")
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.leading, 3)
                .layoutPriority(-1)
                Spacer(minLength: 8)
                useNewColourButton
            }
            // One dark box holding all five harmonies side by side.
            HStack(alignment: .top, spacing: 10) {
                ForEach(rows, id: \.0) { harmony, colours in
                    harmonyCard(harmony, colours: colours)
                }
            }
            .padding(12)
            .background(RoundedRectangle(cornerRadius: 12).fill(Color(red: 0.04, green: 0.05, blue: 0.06)))
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 6) {
                Text("Hex:").foregroundStyle(.secondary)
                if let picked {
                    Text(color.hexString)
                        .font(.system(size: 13).monospaced())
                        .textSelection(.enabled)
                    Text(picked).foregroundStyle(.secondary)
                    Button { Self.copyToClipboard(color.hexString) } label: { Image(systemName: "doc.on.doc") }
                        .help("Copy \(color.hexString)")
                        .accessibilityLabel("Copy hex code")
                    Button("Set as Colour 1") {
                        setAsColour1()
                        reference = color
                    }
                    .help("Make this the primary colour and see the colours that go with it")
                } else {
                    Text("Click a colour to see its hex code").foregroundStyle(.secondary)
                }
            }
            // The meaning of the harmony whose name was clicked.
            Group {
                if let explainedHarmony {
                    Text(explainedHarmony.meaning)
                } else {
                    Text("Click a harmony's name, such as Triadic, to see what it means.")
                        .foregroundStyle(.secondary)
                }
            }
            .font(.system(size: 11))
            .lineLimit(3)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .topLeading)
        }
        // As wide as the UI palette tab (its card, gap and controls).
        .frame(width: Self.wideTabWidth, alignment: .leading)
    }

    /// One harmony: its name (click for its meaning and to mark it on the wheel)
    /// over its colours as stacked pills, in the shared dark box.
    private func harmonyCard(_ harmony: ColourHarmony, colours: [Color32]) -> some View {
        let chosen = explainedHarmony == harmony
        return VStack(spacing: 6) {
            Button { explainedHarmony = chosen ? nil : harmony } label: {
                Text(harmony.rawValue)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(chosen ? Color(red: 0.5, green: 0.7, blue: 1) : Color(white: 0.8))
                    .underline(chosen)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .frame(maxWidth: .infinity)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("What does \(harmony.rawValue.lowercased()) mean?")
            VStack(spacing: -15) {
                ForEach(colours.indices, id: \.self) { index in
                    harmonyPill(colours[index], name: harmony.rawValue)
                        .zIndex(Double(index))
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .top)
    }

    /// A small pill for the harmony cards, outlined in white when it's the colour
    /// being edited.
    private func harmonyPill(_ swatch: Color32, name: String) -> some View {
        let pale = OKLCH(swatch).lightness > 0.62
        return Button { pick(swatch, fromPalette: true) } label: {
            RoundedRectangle(cornerRadius: 10)
                .fill(Color(cgColor: swatch.cgColor))
                .overlay(alignment: .topLeading) {
                    Text(swatch.hexString)
                        .font(.system(size: 11.5, weight: .medium).monospaced())
                        .foregroundStyle(pale ? Color.black.opacity(0.6) : Color.white.opacity(0.78))
                        .lineLimit(1)
                        .padding(.leading, 15)
                        .padding(.top, 9)
                }
                .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(swatch == color ? Color.white : Color.white.opacity(0.06),
                                                                         lineWidth: swatch == color ? 2 : 1))
                .shadow(color: .black.opacity(0.45), radius: 3, y: -2)
                .frame(height: 48)
                .contentShape(RoundedRectangle(cornerRadius: 10))
        }
        .buttonStyle(.plain)
        .help("\(name)  \(swatch.hexString)")
        .accessibilityLabel("\(name) \(swatch.hexString)")
    }

    /// UI palette: six colours for an app or web page built from the reference, shown
    /// as overlapping pills on a dark card, with the accent choice and hue shift.
    private var uiPaletteGrid: some View {
        let colours = UIPalette.colours(for: reference, accent: uiAccent, hueShift: uiHueShift)
        let picked = uiPicked(colours)
        return HStack(alignment: .top, spacing: 14) {
            VStack(spacing: -16) {
                ForEach(colours.indices, id: \.self) { index in
                    paletteCapsule(colours[index], role: UIPalette.Role.allCases[index])
                        .zIndex(Double(index))
                }
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 16)
            .frame(width: 230)
            .background(Color(red: 0.04, green: 0.05, blue: 0.06), in: RoundedRectangle(cornerRadius: 12))
            VStack(alignment: .leading, spacing: 7) {
                HStack(spacing: 6) {
                    swatchButton(reference, fromPalette: true, name: "Reference")
                    Text(reference.hexString).lineLimit(1)
                    Text("follows your colour")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                    Spacer(minLength: 4)
                    useNewColourButton
                }
                HStack(spacing: 8) {
                    Picker("Accent:", selection: $uiAccent) {
                        ForEach(UIPalette.Accent.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                    }
                    .fixedSize()
                    Text("Hue shift:")
                    Slider(value: $uiHueShift, in: -30...30, step: 1)
                        .controlSize(.small)
                        .help("Turn the hue a little more at each lighter step, as painters do")
                    Text("\(Int(uiHueShift))°")
                        .monospacedDigit()
                        .frame(width: 30, alignment: .trailing)
                }
                Text(uiAccent.explanation)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                Divider()
                if let picked {
                    HStack(spacing: 6) {
                        Text(color.hexString)
                            .font(.system(size: 13).monospaced())
                            .textSelection(.enabled)
                        Text(picked.where).foregroundStyle(.secondary).lineLimit(1)
                        Button { Self.copyToClipboard(color.hexString) } label: { Image(systemName: "doc.on.doc") }
                            .help("Copy \(color.hexString)")
                            .accessibilityLabel("Copy hex code")
                        Spacer(minLength: 4)
                        Button("Set as Colour 1") {
                            setAsColour1()
                        }
                        .help("Make this the primary colour")
                    }
                    Text(picked.role.use)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                } else {
                    Text("Click a colour to see its hex code and what it's for")
                        .foregroundStyle(.secondary)
                    Text(" ").font(.system(size: 11))
                }
                Divider()
                HStack(spacing: 6) {
                    Text("Save as:")
                    ForEach(0..<UIPalette.slotCount, id: \.self) { slot in
                        Button("Set \(slot + 1)") { save(to: slot) }
                            .help(savedSets.sets[slot] == nil ? "Keep this palette in Set \(slot + 1)"
                                  : "Replace Set \(slot + 1) with this palette")
                    }
                    Spacer(minLength: 4)
                    Button { Self.copyToClipboard(UIPalette.text(colours)) } label: {
                        Label("Copy palette", systemImage: "doc.on.doc")
                    }
                    .help("Copy all six hex codes as text")
                }
                ForEach(0..<UIPalette.slotCount, id: \.self) { slot in
                    savedRow(slot)
                }
            }
            .frame(width: 400)
        }
        .alert("Replace Set \((pendingSave ?? 0) + 1)?", isPresented: Binding(
            get: { pendingSave != nil }, set: { if !$0 { pendingSave = nil } })) {
            Button("Replace") {
                if let slot = pendingSave { savedSets.sets[slot] = currentSaved }
                pendingSave = nil
            }
            Button("Cancel", role: .cancel) { pendingSave = nil }
        } message: {
            Text("Set \((pendingSave ?? 0) + 1) already holds a palette. Replace it with the one showing now?")
        }
    }

    // MARK: Accessible

    // MARK: Accessible

    /// The pair on the Accessible tab: Colour 1 and Colour 2 as the dialog has them.
    private var primary: Color32 { side == .one ? color : otherColour }
    private var background: Color32 { side == .two ? color : otherColour }

    /// Puts the wheel, slider and fields onto the other colour of the pair.
    private func edit(_ slot: PaintState.ColorSlot) {
        guard slot != side else { return }
        let next = otherColour
        otherColour = color
        side = slot
        hsl = HSL(next)
        reference = next
    }

    private func swapPair() {
        let next = otherColour
        otherColour = color
        hsl = HSL(next)
        reference = next
    }

    /// Accessible colours: a primary colour and a background, either of which can be
    /// clicked and changed; how clearly one reads on the other (WCAG contrast), also
    /// with colour blindness; a fix for each; and suggestions for the one being edited.
    private var accessibleGrid: some View {
        VStack(alignment: .leading, spacing: 11) {
            HStack(spacing: 10) {
                pairWell("Primary", slot: .one, colour: primary)
                Button(action: swapPair) { Image(systemName: "arrow.left.arrow.right") }
                    .help("Swap the primary and background colours")
                    .accessibilityLabel("Swap colours")
                pairWell("Background", slot: .two, colour: background)
            }
            HStack(alignment: .top, spacing: 16) {
                accessibleSample
                    .frame(width: 210, height: 104)
                contrastChecks
                    .frame(width: 214, alignment: .leading)
                colourBlindnessChecks
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            accessibleFixes
            accessibleSuggestions
        }
        .frame(width: Self.wideTabWidth, alignment: .leading)
    }

    /// One colour of the pair: click it, then change it with the wheel.
    private func pairWell(_ name: String, slot: PaintState.ColorSlot, colour: Color32) -> some View {
        let isEdited = side == slot
        return Button { edit(slot) } label: {
            HStack(spacing: 10) {
                RoundedRectangle(cornerRadius: 6)
                    .fill(Color(cgColor: colour.cgColor))
                    .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(RibbonStyle.swatchBorder))
                    .frame(width: 58, height: 40)
                VStack(alignment: .leading, spacing: 1) {
                    HStack(spacing: 6) {
                        Text(name).font(.system(size: 13, weight: .semibold))
                        Text(colour.hexString).font(.system(size: 12).monospaced())
                    }
                    Text(isEdited ? "Change it with the colour wheel" : "Click to change")
                        .font(.system(size: 11))
                        .foregroundStyle(isEdited ? Color.accentColor : .secondary)
                }
                Spacer(minLength: 0)
            }
            .lineLimit(1)
            .padding(7)
            .background(isEdited ? Color.accentColor.opacity(0.08) : .clear, in: RoundedRectangle(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10)
                .strokeBorder(isEdited ? Color.accentColor : Color.secondary.opacity(0.35), lineWidth: isEdited ? 2 : 1))
            .contentShape(RoundedRectangle(cornerRadius: 10))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(name), \(colour.hexString)")
        .accessibilityAddTraits(isEdited ? .isSelected : [])
    }

    /// The primary colour as a heading, text, a button and icons on the background.
    private var accessibleSample: some View {
        let ink = Color(cgColor: primary.cgColor)
        return VStack(alignment: .leading, spacing: 4) {
            Text("Heading").font(.system(size: 21, weight: .bold))
            Text("Ordinary text reads like this, at a normal size.")
                .font(.system(size: 11))
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 8) {
                Text("Button")
                    .font(.system(size: 11, weight: .semibold))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 3)
                    .overlay(Capsule().strokeBorder(ink, lineWidth: 1.5))
                Image(systemName: "star.fill")
                Image(systemName: "heart.fill")
            }
        }
        .foregroundStyle(ink)
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Color(cgColor: background.cgColor), in: RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Color.secondary.opacity(0.4)))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Sample of \(primary.hexString) on \(background.hexString)")
    }

    /// What a contrast ratio means, in words.
    private static func verdict(_ ratio: Double) -> (text: String, short: String, symbol: String, tint: Color) {
        if ratio >= AccessibleColours.Level.textAA.minimum {
            return (ratio >= AccessibleColours.Level.textAAA.minimum ? "Very easy to read" : "Easy to read",
                    "Easy to read", "checkmark.circle.fill", .green)
        }
        if ratio >= AccessibleColours.Level.largeTextAA.minimum {
            return ("Large text and icons only", "Large text only", "exclamationmark.triangle.fill", .orange)
        }
        return ("Too hard to read", "Hard to read", "xmark.circle.fill", .red)
    }

    /// Rounded down, so a near miss never looks like a pass.
    private static func ratioText(_ ratio: Double) -> String {
        String(format: "%.2f", (ratio * 100).rounded(.down) / 100)
    }

    /// The answer in words, the ratio, then each WCAG level.
    private var contrastChecks: some View {
        let ratio = AccessibleColours.contrast(primary, background), verdict = Self.verdict(ratio)
        return VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 5) {
                Image(systemName: verdict.symbol).foregroundStyle(verdict.tint)
                Text(verdict.text)
            }
            .font(.system(size: 14, weight: .semibold))
            Text("Contrast \(Self.ratioText(ratio)) : 1")
                .foregroundStyle(.secondary)
                .help("From 1:1 (no difference) to 21:1 (black on white)")
            Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 4) {
                GridRow {
                    Text("Text")
                    levelMark(.textAA, "AA", ratio)
                    levelMark(.textAAA, "AAA", ratio)
                }
                GridRow {
                    Text("Large text")
                    levelMark(.largeTextAA, "AA", ratio)
                    levelMark(.largeTextAAA, "AAA", ratio)
                }
                GridRow {
                    Text("Buttons, icons")
                    levelMark(.graphics, "AA", ratio)
                }
            }
            .font(.system(size: 11))
            .padding(.top, 2)
        }
    }

    /// Pass or fail for a level, as a tick or cross so it isn't told by colour alone.
    private func levelMark(_ level: AccessibleColours.Level, _ name: String, _ ratio: Double) -> some View {
        let passes = ratio >= level.minimum
        return HStack(spacing: 3) {
            Image(systemName: passes ? "checkmark" : "xmark")
                .font(.system(size: 9, weight: .bold))
                .foregroundStyle(passes ? Color.green : Color.red)
                .frame(width: 10)
            Text(name).foregroundStyle(passes ? .primary : .secondary)
        }
        .help(level.explanation)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(level.rawValue): \(passes ? "pass" : "fail")")
    }

    /// The pair as people with each kind of colour blindness see it, judged the same
    /// way as the main result.
    private var colourBlindnessChecks: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text("With colour blindness")
                .font(.system(size: 12, weight: .semibold))
            ForEach(AccessibleColours.Vision.allCases, id: \.self) { vision in
                let ink = AccessibleColours.simulate(primary, as: vision)
                let paper = AccessibleColours.simulate(background, as: vision)
                let verdict = Self.verdict(AccessibleColours.contrast(ink, paper))
                HStack(spacing: 7) {
                    Text("Aa")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(Color(cgColor: ink.cgColor))
                        .frame(width: 40, height: 23)
                        .background(Color(cgColor: paper.cgColor), in: RoundedRectangle(cornerRadius: 4))
                        .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(Color.secondary.opacity(0.4)))
                    VStack(alignment: .leading, spacing: 0) {
                        Text(vision.rawValue).font(.system(size: 11))
                        Text(verdict.short)
                            .font(.system(size: 10))
                            .foregroundStyle(verdict.tint == .red ? Color.red : .secondary)
                    }
                }
                .help("\(vision.rawValue): \(vision.description)")
            }
        }
    }

    /// A button for each colour that moves it to the nearest readable shade, showing
    /// that shade first, and the level to reach.
    private var accessibleFixes: some View {
        HStack(spacing: 8) {
            fixButton("Fix primary", slot: .one)
            fixButton("Fix background", slot: .two)
            if AccessibleColours.contrast(primary, background) >= aim.ratio {
                Label("Nothing to fix", systemImage: "checkmark").foregroundStyle(.secondary)
            }
            Spacer(minLength: 8)
            Text("Aim for").foregroundStyle(.secondary)
            Picker("Aim for", selection: $aim) {
                ForEach(Aim.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .fixedSize()
            .help("AA (4.5:1) is what most websites and apps aim for. AAA (7:1) suits the widest range of eyesight.")
        }
    }

    private func fixButton(_ title: String, slot: PaintState.ColorSlot) -> some View {
        let from = slot == .one ? primary : background, against = slot == .one ? background : primary
        let fixed = AccessibleColours.nearest(to: from, against: against, ratio: aim.ratio)
        let isFixable = fixed != nil && fixed != from
        return Button {
            guard let fixed else { return }
            if slot == side { pick(fixed, fromPalette: true) } else { otherColour = fixed }
        } label: {
            HStack(spacing: 6) {
                if let fixed, isFixable { Swatch(color: fixed).frame(width: 18, height: 13) }
                Text(title)
            }
        }
        .disabled(!isFixable)
        .help(isFixable ? "Change it to \(fixed!.hexString), the nearest shade that reaches \(aim.rawValue)"
              : fixed == nil ? "No shade of this colour reaches \(aim.rawValue) against the other one. Try fixing the other colour."
              : "These colours already reach \(aim.rawValue)")
    }

    /// Colours for the one being edited that go with the other and read clearly
    /// against it, each shown in place. Click one to use it.
    private var accessibleSuggestions: some View {
        let name = side == .one ? "primary" : "background"
        let partners = AccessibleColours.partners(for: otherColour, inspiredBy: reference, ratio: aim.ratio)
        return VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 6) {
                Text("Suggestions for \(name)").fontWeight(.semibold)
                Text("all reach \(aim.rawValue) with \(side == .one ? "the background" : "primary")").foregroundStyle(.secondary)
                Spacer(minLength: 4)
                Button { Self.copyToClipboard("\(primary.hexString)\n\(background.hexString)") } label: {
                    Image(systemName: "doc.on.doc")
                }
                .help("Copy the primary and background colours as hex codes")
                .accessibilityLabel("Copy both colours")
            }
            if partners.isEmpty {
                Text("Nothing reaches \(aim.rawValue) with \(otherColour.hexString). Try AA, or change the other colour.")
                    .foregroundStyle(.secondary)
            }
            HStack(alignment: .top, spacing: 8) {
                ForEach(partners, id: \.colour) { partner in
                    suggestion(partner)
                }
            }
        }
    }

    private func suggestion(_ partner: AccessibleColours.Partner) -> some View {
        let ink = side == .one ? partner.colour : primary, paper = side == .one ? background : partner.colour
        let isPicked = partner.colour == color
        return Button { pick(partner.colour, fromPalette: true) } label: {
            VStack(spacing: 2) {
                Text("Aa")
                    .font(.system(size: 17, weight: .bold))
                    .foregroundStyle(Color(cgColor: ink.cgColor))
                    .frame(width: 76, height: 34)
                    .background(Color(cgColor: paper.cgColor), in: RoundedRectangle(cornerRadius: 6))
                    .overlay(RoundedRectangle(cornerRadius: 6)
                        .strokeBorder(isPicked ? Color.accentColor : Color.secondary.opacity(0.4), lineWidth: isPicked ? 2 : 1))
                Text(partner.name).font(.system(size: 10)).lineLimit(1)
                Text(partner.colour.hexString)
                    .font(.system(size: 9.5).monospaced())
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            .frame(width: 78)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help("\(partner.name) \(partner.colour.hexString): \(Self.ratioText(partner.contrast)):1. Click to use it.")
        .accessibilityLabel("\(partner.name) \(partner.colour.hexString)")
    }

    /// The palette showing now, ready to keep in a save slot.
    private var currentSaved: UIPalette.Saved {
        UIPalette.Saved(reference: reference, accent: uiAccent, hueShift: uiHueShift)
    }

    /// The colour being edited, if it's in the palette showing now or a saved set:
    /// its role and where it came from.
    private func uiPicked(_ colours: [Color32]) -> (role: UIPalette.Role, where: String)? {
        let roles = UIPalette.Role.allCases
        if let index = colours.firstIndex(of: color) { return (roles[index], roles[index].rawValue) }
        for (slot, saved) in savedSets.sets.enumerated() {
            if let index = saved?.colours.firstIndex(of: color) {
                return (roles[index], "\(roles[index].rawValue), Set \(slot + 1)")
            }
        }
        return nil
    }

    /// Keeps the palette showing in a slot, asking first if the slot is already used.
    private func save(to slot: Int) {
        if let existing = savedSets.sets[slot] {
            if existing != currentSaved { pendingSave = slot }
        } else {
            savedSets.sets[slot] = currentSaved
        }
    }

    /// One save slot: its six colours (empty boxes until something is saved), with
    /// Restore to bring back the settings that made it and a button to clear it.
    private func savedRow(_ slot: Int) -> some View {
        let saved = savedSets.sets[slot]
        let showing = saved?.matches(reference: reference, accent: uiAccent, hueShift: uiHueShift) ?? false
        return HStack(spacing: 5) {
            Text("Set \(slot + 1)")
                .foregroundStyle(showing ? Color.accentColor : .secondary)
                .frame(width: 40, alignment: .leading)
            if let saved {
                ForEach(saved.colours.indices, id: \.self) { index in
                    swatchButton(saved.colours[index], fromPalette: true,
                                 name: "Set \(slot + 1) \(UIPalette.Role.allCases[index].rawValue.lowercased())")
                }
                Button("Restore") {
                    reference = saved.reference
                    uiAccent = saved.accent
                    uiHueShift = saved.hueShift
                }
                .disabled(showing)
                .help(showing ? "Set \(slot + 1) is showing now"
                      : "Bring back Set \(slot + 1): \(saved.reference.hexString), \(saved.accent.rawValue.lowercased()), hue shift \(Int(saved.hueShift))°")
                Button { savedSets.sets[slot] = nil } label: { Image(systemName: "xmark") }
                    .buttonStyle(.borderless)
                    .help("Clear Set \(slot + 1)")
                    .accessibilityLabel("Clear Set \(slot + 1)")
            } else {
                ForEach(0..<UIPalette.Role.allCases.count, id: \.self) { _ in
                    RoundedRectangle(cornerRadius: 3)
                        .strokeBorder(RibbonStyle.swatchBorder, style: StrokeStyle(lineWidth: 1, dash: [2, 2]))
                        .frame(width: 22, height: 17)
                        .padding(2)
                }
                Text("Empty").font(.system(size: 11)).foregroundStyle(.tertiary)
            }
        }
        .frame(height: 22)
    }

    /// One colour of the UI palette: a pill with its hex code, outlined in white
    /// when it's the colour being edited.
    private func paletteCapsule(_ swatch: Color32, role: UIPalette.Role) -> some View {
        let pale = OKLCH(swatch).lightness > 0.6
        return Button { pick(swatch, fromPalette: true) } label: {
            RoundedRectangle(cornerRadius: 12)
                .fill(Color(cgColor: swatch.cgColor))
                .overlay(alignment: .topLeading) {
                    Text(swatch.hexString)
                        .font(.system(size: 10, weight: .medium).monospaced())
                        .foregroundStyle(pale ? Color.black.opacity(0.6) : Color.white.opacity(0.75))
                        .padding(.leading, 20)
                        .padding(.top, 10)
                }
                .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(swatch == color ? Color.white : Color.white.opacity(0.06),
                                                                         lineWidth: swatch == color ? 2 : 1))
                .shadow(color: .black.opacity(0.45), radius: 4, y: -2)
                .frame(height: 56)
                .contentShape(RoundedRectangle(cornerRadius: 12))
        }
        .buttonStyle(.plain)
        .help("\(role.rawValue): \(role.use.lowercased())  \(swatch.hexString)")
        .accessibilityLabel("\(role.rawValue) \(swatch.hexString)")
    }

    /// Underneath the palette: the hex code of the colour picked from it.
    private func selectedHex(in palette: PaletteGenerator.Palette) -> some View {
        let picked: String? = color == reference ? "Reference"
            : palette.columns.lazy.compactMap { column -> String? in
                if column.matched == color { return column.name }
                return column.shades.firstIndex(of: color).map { "\(column.name), \(PaletteGenerator.shadeNames[$0].lowercased())" }
            }.first
        return HStack(spacing: 6) {
            Text("Hex:")
                .foregroundStyle(.secondary)
                .frame(width: 56, alignment: .trailing)
            if let picked {
                Text(color.hexString)
                    .font(.system(size: 13).monospaced())
                    .textSelection(.enabled)
                Text(picked).foregroundStyle(.secondary)
            } else {
                Text("Click a colour to see its hex code").foregroundStyle(.secondary)
            }
        }
    }

    private static func percent(_ value: Double) -> String {
        "\(Int((value * 100).rounded()))%"
    }

    private static func copyToClipboard(_ text: String) {
        #if os(macOS)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        #else
        UIPasteboard.general.string = text
        #endif
    }

    private func swatchButton(_ swatch: Color32, fromPalette: Bool = false, name: String? = nil) -> some View {
        Button { pick(swatch, fromPalette: fromPalette) } label: {
            RoundedSwatch(color: swatch)
                .frame(width: 22, height: 17)
                .padding(2)
                .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(swatch == color ? Color.accentColor : .clear, lineWidth: 1.5))
        }
        .buttonStyle(.plain)
        .help(name.map { "\($0)  \(swatch.hexString)" } ?? swatch.hexString)
        .accessibilityLabel("\(name ?? "Colour") \(swatch.hexString)")
    }

    /// Rebuilds the palette from the colour being edited, for after picking a colour
    /// inside the palette (which leaves the palette as it was).
    private var useNewColourButton: some View {
        Button("Use new colour") { reference = color }
            .disabled(reference == color)
            .help(reference == color ? "The palette is already built from this colour"
                                     : "Rebuild the palette from \(color.hexString)")
    }

    /// Makes a swatch the colour being edited. A colour picked from inside a palette
    /// built from the reference leaves the reference alone, so the palette doesn't
    /// rebuild itself around the colour just clicked.
    private func pick(_ swatch: Color32, fromPalette: Bool) {
        let new = HSL(swatch)
        guard new != hsl else { return }
        keepReference = fromPalette
        hsl = new
    }

    private func swatchGrid(_ colors: [Color32], slots: Int) -> some View {
        LazyVGrid(columns: Array(repeating: GridItem(.fixed(22), spacing: 5), count: 8), spacing: 5) {
            ForEach(0..<slots, id: \.self) { index in
                if index < colors.count {
                    swatchButton(colors[index])
                } else {
                    RoundedRectangle(cornerRadius: 3)
                        .strokeBorder(RibbonStyle.swatchBorder, style: StrokeStyle(lineWidth: 1, dash: [2, 2]))
                        .frame(width: 22, height: 17)
                        .padding(2)
                }
            }
        }
        .frame(width: 8 * 22 + 7 * 5 + 16)
    }

    /// The new colour over the current one. Click the current colour to go back to it.
    private var preview: some View {
        VStack(spacing: 4) {
            Text("New").font(.system(size: 10)).foregroundStyle(.secondary)
            VStack(spacing: 0) {
                Color(cgColor: color.cgColor)
                Button { hsl = HSL(original) } label: {
                    Color(cgColor: original.cgColor)
                }
                .buttonStyle(.plain)
                .help("Go back to the current colour, \(original.hexString)")
            }
            .frame(width: 56, height: 118)
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(RibbonStyle.swatchBorder))
            Text("Current").font(.system(size: 10)).foregroundStyle(.secondary)
        }
    }

    private var numberFields: some View {
        Grid(alignment: .leading, horizontalSpacing: 8, verticalSpacing: 6) {
            switch model {
            case .rgb:
                GridRow { field(channel(\.red)); Text("Red") }
                GridRow { field(channel(\.green)); Text("Green") }
                GridRow { field(channel(\.blue)); Text("Blue") }
            case .hsl:
                GridRow { field(hsl240(\.hue, max: 239)); Text("Hue") }
                GridRow { field(hsl240(\.saturation, max: 240)); Text("Saturation") }
                GridRow { field(hsl240(\.luminance, max: 240)); Text("Luminance") }
            }
        }
    }

    private func field(_ value: Binding<Int>) -> some View {
        NumberField(value: value)
    }

    /// An HSL component on the 0–240 scale.
    private func hsl240(_ keyPath: WritableKeyPath<HSL, Double>, max: Int) -> Binding<Int> {
        Binding {
            min(Int((hsl[keyPath: keyPath] * 240).rounded()), max)
        } set: { newValue in
            hsl[keyPath: keyPath] = Double(min(Swift.max(newValue, 0), max)) / 240
        }
    }

    private func channel(_ keyPath: KeyPath<Color32, UInt8>) -> Binding<Int> {
        Binding {
            Int(color[keyPath: keyPath])
        } set: { newValue in
            let value = UInt8(min(max(newValue, 0), 255))
            var r = color.red, g = color.green, b = color.blue
            switch keyPath {
            case \Color32.red: r = value
            case \Color32.green: g = value
            default: b = value
            }
            hsl = HSL(Color32(red: r, green: g, blue: b))
        }
    }
}

/// A 0–255 or 0–240 box. Applies as you type, so OK always uses what you see.
struct NumberField: View {
    @Binding var value: Int
    @State private var text = ""
    @FocusState private var isFocused: Bool

    var body: some View {
        TextField("", text: $text)
            .textFieldStyle(.roundedBorder)
            .multilineTextAlignment(.trailing)
            .frame(width: 60)
            .focused($isFocused)
            .selectsAllOnFocus($isFocused)
            #if os(iOS)
            .keyboardType(.numberPad)
            #endif
            .onAppear { text = String(value) }
            .onChange(of: text) { _, newText in
                guard let number = Int(newText.trimmingCharacters(in: .whitespaces)) else { return }
                if number != value { value = number }
                // The binding may clamp the number (e.g. to 0–255); show what it kept.
                if value != number { text = String(value) }
            }
            // Picks up clamping and changes made elsewhere in the dialog.
            .onChange(of: value) { _, newValue in
                if Int(text) != newValue { text = String(newValue) }
            }
            .onSubmit { text = String(value) }
    }
}

/// The hex code box. Applies as soon as it holds six hex digits, so OK always uses
/// what you see, then tidies itself to "#RRGGBB". Typing or pasting over an existing
/// code uses the last six digits, and short "#RGB" codes apply on Return.
private struct HexField: View {
    let color: Color32
    let apply: (Color32) -> Void
    @State private var text = ""
    @FocusState private var isFocused: Bool

    var body: some View {
        HStack(spacing: 8) {
            TextField("#RRGGBB", text: $text)
                .textFieldStyle(.roundedBorder)
                .font(.system(size: 13).monospaced())
                .frame(width: 120)
                .help("Hex code: type or paste one, such as #FF7F27")
                .accessibilityLabel("Hex code")
                .focused($isFocused)
                .selectsAllOnFocus($isFocused)
                .autocorrectionDisabled()
                #if os(iOS)
                .textInputAutocapitalization(.characters)
                #endif
                .onChange(of: text) { _, newText in
                    if let typed = Self.lastSixDigits(of: newText), typed != color { apply(typed) }
                }
                .onSubmit {
                    if let typed = Color32(hex: text) ?? Self.lastSixDigits(of: text) { apply(typed) }
                    text = color.hexString
                }
        }
        .onAppear { text = color.hexString }
        .onChange(of: color) { _, newColor in text = newColor.hexString }
    }

    /// The colour spelt by the last six hex digits, if the text is nothing but hex
    /// digits (plus "#" and spaces) and has at least six of them.
    static func lastSixDigits(of text: String) -> Color32? {
        let digits = text.filter { $0 != "#" && !$0.isWhitespace }
        guard digits.count >= 6, digits.allSatisfy(\.isHexDigit) else { return nil }
        return Color32(hex: String(digits.suffix(6)))
    }
}

extension View {
    /// Selects a text field's whole contents when it gains focus, so typing replaces
    /// the value rather than adding to it.
    func selectsAllOnFocus(_ isFocused: FocusState<Bool>.Binding) -> some View {
        #if os(macOS)
        onChange(of: isFocused.wrappedValue) { _, focused in
            guard focused else { return }
            // After the click has placed the insertion point.
            DispatchQueue.main.async { NSApp.sendAction(#selector(NSText.selectAll(_:)), to: nil, from: nil) }
        }
        #else
        // Focus changes aren't reported inside an iPad popover, so watch UIKit directly.
        onReceive(NotificationCenter.default.publisher(for: UITextField.textDidBeginEditingNotification)) { note in
            guard let field = note.object as? UITextField else { return }
            // After the keyboard has appeared: the number pad resets the selection
            // as it comes up, so selecting straight away doesn't stick.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                field.selectedTextRange = field.textRange(from: field.beginningOfDocument, to: field.endOfDocument)
            }
        }
        #endif
    }
}

/// A colour wheel at medium luminance: hue runs clockwise round the circle from red
/// at the top, and saturation from grey at the centre to full colour at the rim.
/// Click or drag to choose.
private struct ColorWheel: View {
    @Binding var hsl: HSL
    /// Other colours to show as hollow markers, filled with their own colour.
    var marks: [Color32] = []

    private static let hues: [Color] = [.init(red: 1, green: 0, blue: 0), .init(red: 1, green: 1, blue: 0),
                                        .init(red: 0, green: 1, blue: 0), .init(red: 0, green: 1, blue: 1),
                                        .init(red: 0, green: 0, blue: 1), .init(red: 1, green: 0, blue: 1),
                                        .init(red: 1, green: 0, blue: 0)]

    var body: some View {
        GeometryReader { geometry in
            let size = geometry.size
            let radius = min(size.width, size.height) / 2
            let centre = CGPoint(x: size.width / 2, y: size.height / 2)
            // Screen angles run clockwise; -90° is straight up.
            let angle = (hsl.hue * 360 - 90) * .pi / 180
            // Markers are placed inside the wheel's own square, so measure from its centre.
            let middle = CGPoint(x: radius, y: radius)
            ZStack {
                Circle()
                    .fill(AngularGradient(colors: Self.hues, center: .center,
                                          startAngle: .degrees(-90), endAngle: .degrees(270)))
                Circle()
                    .fill(RadialGradient(colors: [Color(white: 0.5), Color(white: 0.5).opacity(0)],
                                         center: .center, startRadius: 0, endRadius: radius))
                Circle().strokeBorder(RibbonStyle.swatchBorder)
                ForEach(marks.indices, id: \.self) { index in
                    let mark = HSL(marks[index])
                    let markAngle = (mark.hue * 360 - 90) * .pi / 180
                    HarmonyMark(color: marks[index])
                        .position(x: middle.x + cos(markAngle) * mark.saturation * radius,
                                  y: middle.y + sin(markAngle) * mark.saturation * radius)
                }
                Crosshair()
                    .position(x: middle.x + cos(angle) * hsl.saturation * radius,
                              y: middle.y + sin(angle) * hsl.saturation * radius)
            }
            .frame(width: radius * 2, height: radius * 2)
            .position(centre)
            .contentShape(Circle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { drag in
                let dx = drag.location.x - centre.x, dy = drag.location.y - centre.y
                var degrees = atan2(dy, dx) * 180 / .pi + 90
                if degrees < 0 { degrees += 360 }
                hsl.hue = min((degrees / 360).truncatingRemainder(dividingBy: 1), 239 / 240)
                hsl.saturation = min(hypot(dx, dy) / radius, 1)
                // From pure black or white every hue looks the same, so bring the
                // luminance to the middle where the chosen colour actually shows.
                if hsl.luminance <= 0 || hsl.luminance >= 1 { hsl.luminance = 0.5 }
            })
        }
        .accessibilityLabel("Colour wheel: hue and saturation")
    }
}

/// A white ring with a faint dark edge, marking the chosen point.
private struct Crosshair: View {
    var body: some View {
        Circle()
            .strokeBorder(Color.white, lineWidth: 2.5)
            .overlay(Circle().strokeBorder(Color.black.opacity(0.45), lineWidth: 1).padding(-1))
            .frame(width: 16, height: 16)
            .shadow(color: .black.opacity(0.25), radius: 1.5)
            .allowsHitTesting(false)
    }
}

/// A harmony colour on the wheel: white crosshair bars round a dot of that colour.
private struct HarmonyMark: View {
    let color: Color32

    var body: some View {
        ZStack {
            Path { path in
                for (dx, dy) in [(-1.0, 0.0), (1, 0), (0, -1), (0, 1)] {
                    path.move(to: CGPoint(x: 9 + dx * 5, y: 9 + dy * 5))
                    path.addLine(to: CGPoint(x: 9 + dx * 9, y: 9 + dy * 9))
                }
            }
            .stroke(Color.white, lineWidth: 2)
            .shadow(color: .black.opacity(0.8), radius: 0.5)
            Circle()
                .fill(Color(cgColor: color.cgColor))
                .overlay(Circle().strokeBorder(Color.white, lineWidth: 1.5))
                .shadow(color: .black.opacity(0.6), radius: 1)
                .frame(width: 9, height: 9)
        }
        .frame(width: 18, height: 18)
        .allowsHitTesting(false)
    }
}

/// White at the top, the chosen hue in the middle, black at the bottom, with a
/// round handle at the current luminance.
private struct LuminanceSlider: View {
    @Binding var hsl: HSL

    var body: some View {
        GeometryReader { geometry in
            let size = geometry.size
            let knob: CGFloat = 18
            let middle = HSL(hue: hsl.hue, saturation: hsl.saturation, luminance: 0.5).color
            ZStack {
                Capsule()
                    .fill(LinearGradient(colors: [.white, Color(cgColor: middle.cgColor), .black],
                                         startPoint: .top, endPoint: .bottom))
                    .overlay(Capsule().strokeBorder(RibbonStyle.swatchBorder))
                    .frame(width: 12)
                    .padding(.vertical, knob / 2 - 6)
                Circle()
                    .fill(Color(cgColor: hsl.color.cgColor))
                    .overlay(Circle().strokeBorder(Color.white, lineWidth: 3))
                    .overlay(Circle().strokeBorder(Color.black.opacity(0.3), lineWidth: 0.5))
                    .shadow(color: .black.opacity(0.3), radius: 1.5, y: 0.5)
                    .frame(width: knob, height: knob)
                    .position(x: size.width / 2, y: knob / 2 + (1 - hsl.luminance) * (size.height - knob))
            }
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { drag in
                hsl.luminance = min(max(1 - (drag.location.y - knob / 2) / (size.height - knob), 0), 1)
            })
        }
        .accessibilityLabel("Luminance")
    }
}

/// A colour square with softly rounded corners and a faint edge.
struct RoundedSwatch: View {
    let color: Color32
    var cornerRadius: CGFloat = 3

    var body: some View {
        RoundedRectangle(cornerRadius: cornerRadius)
            .fill(Color(cgColor: color.cgColor))
            .overlay(RoundedRectangle(cornerRadius: cornerRadius).strokeBorder(RibbonStyle.swatchBorder, lineWidth: 1))
    }
}

/// The UI palette tab's save slots. Shared by every window and kept only until
/// Seurat quits: a scratchpad for comparing palettes while playing around.
@MainActor
final class SavedUIPalettes: ObservableObject {
    static let shared = SavedUIPalettes()
    @Published var sets: [UIPalette.Saved?] = Array(repeating: nil, count: UIPalette.slotCount)
}
