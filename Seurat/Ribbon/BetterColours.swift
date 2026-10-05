import SeuratEngine

/// The "Better colours" palette in Edit Colours: twelve colour-wheel hues, pink and a
/// white-to-black column. Each column has its colour-wheel shade on top, three
/// lighter and three darker shades of it, then its purest version (Strongest) and
/// an Office-style version (Standard).
enum BetterColours {
    struct Column {
        let name: String
        let swatches: [Color32]
    }

    /// Rows in each column: top, 6 shades, Strongest, Standard.
    static let rowCount = 9
    static let lighter: [Double] = [0.8, 0.6, 0.4]
    static let darker: [Double] = [0.2, 0.35, 0.5]

    static let columns: [Column] = {
        let hues: [(String, UInt32, UInt32, UInt32)] = [
            ("Red", 0xE53935, 0xFF0000, 0xC00000),
            ("Red/orange", 0xF2582A, 0xFF4000, 0xE8452C),
            ("Orange", 0xF7931E, 0xFF8000, 0xED7D31),
            ("Orange/yellow", 0xFBB12E, 0xFFBF00, 0xFFC000),
            ("Yellow", 0xFDD835, 0xFFFF00, 0xFFFF00),
            ("Yellow/green", 0x8CC63F, 0x80FF00, 0x92D050),
            ("Green", 0x2EB65A, 0x00FF00, 0x00B050),
            ("Green/blue", 0x1FB5AD, 0x00FFFF, 0x00B0F0),
            ("Blue", 0x2E6FC4, 0x0000FF, 0x0070C0),
            ("Blue/purple", 0x5050B0, 0x4000FF, 0x002060),
            ("Purple", 0x8E3FAF, 0x8000FF, 0x7030A0),
            ("Red/purple", 0xE0338F, 0xFF00FF, 0xB4246E),
            // Chosen so its 60% lighter shade is the ribbon's pink, #FFAEC9.
            ("Pink", 0xFF3578, 0xFF0080, 0xE8508F),
        ]
        var columns = hues.map { name, top, strongest, standard in
            let base = color(top)
            return Column(name: name,
                          swatches: [base]
                              + lighter.map { mix(base, toward: .white, by: $0) }
                              + darker.map { mix(base, toward: .black, by: $0) }
                              + [color(strongest), color(standard)])
        }
        // White at the top, even greys, black as the strongest, mid grey as standard.
        let steps = lighter.count + darker.count + 1
        let greys = (1..<steps).map { step -> Color32 in
            let value = UInt8((255 * (1 - Double(step) / Double(steps))).rounded())
            return Color32(red: value, green: value, blue: value)
        }
        columns.append(Column(name: "White to black", swatches: [.white] + greys + [.black, color(0x7F7F7F)]))
        return columns
    }()

    private static func color(_ rgb: UInt32) -> Color32 {
        Color32(argb: 0xFF00_0000 | rgb)
    }

    private static func mix(_ color: Color32, toward target: Color32, by amount: Double) -> Color32 {
        func channel(_ a: UInt8, _ b: UInt8) -> UInt8 {
            UInt8((Double(a) + (Double(b) - Double(a)) * amount).rounded())
        }
        return Color32(red: channel(color.red, target.red), green: channel(color.green, target.green),
                       blue: channel(color.blue, target.blue))
    }
}
