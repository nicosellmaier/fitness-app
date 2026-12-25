import SwiftUI
import UIKit

extension Color {
    init(hex: UInt32, alpha: Double = 1) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255,
                  opacity: alpha)
    }
}

/// Farben nach Apples Systempalette. Alle passen sich an helles und dunkles Erscheinungsbild an.
enum Theme {
    // Flächen
    static let bg = Color(uiColor: .systemGroupedBackground)
    static let card = Color(uiColor: .secondarySystemGroupedBackground)
    static let card2 = Color(uiColor: .tertiarySystemFill)
    static let track = Color(uiColor: .tertiarySystemFill)
    static let line = Color(uiColor: .separator)
    // Text
    static let text = Color(uiColor: .label)
    static let muted = Color(uiColor: .secondaryLabel)
    static let soft = Color(uiColor: .secondaryLabel)
    // Eine Akzentfarbe für alles, was man antippen kann
    static let accent = Color(uiColor: .systemBlue)
    static let onAccent = Color.white
    // Status: gut, aufpassen, schlecht. Im Hellen etwas dunkler als Apples Standard, damit Text lesbar bleibt.
    static let good = dynamic(light: 0x1FA045, dark: 0x30D158)
    static let warn = dynamic(light: 0xE8780A, dark: 0xFF9F0A)
    static let bad = dynamic(light: 0xE0342B, dark: 0xFF453A)
    // Themen, je eine Farbe wie die Kategorien in Apple Health
    static let load = Color(uiColor: .systemPink)
    static let food = dynamic(light: 0xFF8A00, dark: 0xFF9F0A)
    static let heart = Color(uiColor: .systemRed)
    static let lift = Color(uiColor: .systemTeal)
    static let water = Color(uiColor: .systemCyan)
    static let body = Color(uiColor: .systemPurple)
    // Schlafphasen wie in Apple Health
    static let sleep = dynamic(light: 0x5856D6, dark: 0x8583FF)
    static let rem = Color(uiColor: .systemCyan)
    static let core = Color(uiColor: .systemBlue)
    static let deep = dynamic(light: 0x3634A3, dark: 0x5E5CE6)

    static func dynamic(light: UInt32, dark: UInt32) -> Color {
        Color(uiColor: UIColor { $0.userInterfaceStyle == .dark ? UIColor(Color(hex: dark)) : UIColor(Color(hex: light)) })
    }
}

enum Fmt {
    static let de = Locale(identifier: "de_DE")

    static func hm(_ t: TimeInterval) -> String {
        let m = Int((max(0, t) / 60).rounded())
        return "\(m / 60):" + String(format: "%02d", m % 60)
    }

    static func num(_ v: Double, _ digits: Int = 0) -> String {
        v.formatted(.number.precision(.fractionLength(digits)).locale(de))
    }

    static func time(_ d: Date) -> String {
        d.formatted(Date.FormatStyle(date: .omitted, time: .shortened).locale(de))
    }

    /// Volle Stunde für Diagrammachsen
    static func hour(_ d: Date?) -> String { d.map { "\(Calendar.current.component(.hour, from: $0))" } ?? "" }

    static func day(_ d: Date) -> String {
        d.formatted(Date.FormatStyle().weekday(.wide).day().month(.wide).locale(de))
    }

    static func shortDay(_ d: Date) -> String {
        d.formatted(Date.FormatStyle().weekday(.abbreviated).day().month(.abbreviated).locale(de))
    }

    static func kg(_ w: Double) -> String {
        num(w, w.truncatingRemainder(dividingBy: 1) == 0 ? 0 : (w * 10).truncatingRemainder(dividingBy: 1) == 0 ? 1 : 2)
    }

    static func km(_ meters: Double) -> String {
        num(meters / 1000, meters >= 100_000 ? 1 : 2) + " km"
    }

    static func pace(_ secPerKm: Double) -> String {
        guard secPerKm.isFinite, secPerKm > 0 else { return "–" }
        let s = Int(secPerKm.rounded())
        return "\(s / 60):" + String(format: "%02d", s % 60)
    }

    static func clock(_ t: TimeInterval) -> String {
        let s = Int(t.rounded())
        if s >= 3600 { return "\(s / 3600):" + String(format: "%02d:%02d", (s % 3600) / 60, s % 60) }
        return "\(s / 60):" + String(format: "%02d", s % 60)
    }
}

extension String {
    var capitalizedFirst: String { prefix(1).uppercased() + dropFirst() }
}

extension Calendar {
    func dayStart(_ d: Date) -> Date { startOfDay(for: d) }
    func addDays(_ n: Int, to d: Date) -> Date { date(byAdding: .day, value: n, to: d) ?? d }
}
