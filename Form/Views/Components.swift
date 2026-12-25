import SwiftUI

// MARK: Flächen

/// Weiße Karte auf grauem Grund, wie in Apple Health
struct Card<Content: View>: View {
    let padding: CGFloat
    let content: Content

    init(padding: CGFloat = 16, @ViewBuilder content: () -> Content) {
        self.padding = padding
        self.content = content()
    }

    var body: some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(CardBackground())
    }
}

struct CardBackground: View {
    var radius: CGFloat = 20
    var tint: Color? = nil

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        shape.fill(Theme.card).overlay { if let tint { shape.fill(tint.opacity(0.1)) } }
    }
}

/// Mehrere Zeilen in einer Karte, getrennt durch feine Linien. Entspricht einer gruppierten Liste.
/// Jede Zeile zeichnet ihre Linie selbst, die letzte wird am Rand abgeschnitten.
struct RowGroup<Content: View>: View {
    let content: Content
    init(@ViewBuilder content: () -> Content) { self.content = content() }

    var body: some View {
        VStack(spacing: 0) { content }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.bottom, -1)
            .background(Theme.card)
            .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
    }
}

extension View {
    /// Trennlinie am unteren Rand einer Zeile in einer RowGroup
    func rowLine(inset: CGFloat = 16) -> some View {
        overlay(alignment: .bottom) { Theme.line.frame(height: 0.5).padding(.leading, inset).padding(.bottom, 0.25) }
    }
}

/// Eine Zeile: Symbol, Titel, Unterzeile, Wert
struct ListRow: View {
    var icon: String? = nil
    var color: Color = Theme.accent
    let title: String
    var subtitle: String? = nil
    var value: String? = nil
    var valueColor: Color = Theme.muted
    var chevron = true

    var body: some View {
        HStack(spacing: 12) {
            if let icon { IconTile(icon: icon, color: color) }
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.body).foregroundStyle(Theme.text)
                if let subtitle {
                    Text(subtitle).font(.footnote).foregroundStyle(Theme.muted).lineLimit(2).multilineTextAlignment(.leading)
                }
            }
            Spacer(minLength: 8)
            if let value { Text(value).font(.body).foregroundStyle(valueColor).lineLimit(1).layoutPriority(1) }
            if chevron { Chevron() }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 11)
        .frame(minHeight: 52)
        .rowLine(inset: icon == nil ? 16 : 56)
        .contentShape(Rectangle())
    }
}

/// Farbiges Quadrat mit weißem Symbol, wie in den iOS-Einstellungen
struct IconTile: View {
    let icon: String
    var color: Color = Theme.accent
    var size: CGFloat = 28

    var body: some View {
        Image(systemName: icon)
            .font(.system(size: size * 0.5, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(color, in: RoundedRectangle(cornerRadius: size * 0.25, style: .continuous))
    }
}

// MARK: Tasten

/// Gedrückt: kurz blasser, wie bei Systemlisten
struct PressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .contentShape(Rectangle())
            .opacity(configuration.isPressed ? 0.55 : 1)
            .animation(.easeOut(duration: 0.15), value: configuration.isPressed)
    }
}

extension ButtonStyle where Self == PressStyle {
    static var press: PressStyle { PressStyle() }
}

/// Die eine Haupttaste eines Bildschirms
struct MainButtonStyle: ButtonStyle {
    var color: Color = Theme.accent
    @Environment(\.isEnabled) private var enabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundStyle(enabled ? Theme.onAccent : Theme.muted)
            .frame(maxWidth: .infinity, minHeight: 50)
            .background(enabled ? color : Theme.card2, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .opacity(configuration.isPressed ? 0.8 : 1)
    }
}

struct SoftButtonStyle: ButtonStyle {
    var color: Color = Theme.accent

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundStyle(color)
            .frame(maxWidth: .infinity, minHeight: 50)
            .background(color.opacity(0.12), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .opacity(configuration.isPressed ? 0.7 : 1)
    }
}

extension ButtonStyle where Self == MainButtonStyle {
    static var main: MainButtonStyle { MainButtonStyle() }
    static func main(_ c: Color) -> MainButtonStyle { MainButtonStyle(color: c) }
}

extension ButtonStyle where Self == SoftButtonStyle {
    static var soft: SoftButtonStyle { SoftButtonStyle() }
    static func soft(_ c: Color) -> SoftButtonStyle { SoftButtonStyle(color: c) }
}

// MARK: Anzeigen

/// true bei Screenshot-Läufen: Animationen überspringen
let isShot = UserDefaults.standard.string(forKey: "shot") != nil

struct Ring: View {
    var progress: Double
    var color: Color
    var lineWidth: CGFloat = 14
    @State private var shown: Double = isShot ? -1 : 0

    var body: some View {
        let p = shown < 0 ? progress : shown
        ZStack {
            Circle().stroke(color.opacity(0.18), lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: max(0.001, min(1, p)))
                .stroke(color, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
        }
        .padding(lineWidth / 2)
        .onAppear {
            guard shown >= 0 else { return }
            withAnimation(.spring(response: 0.9, dampingFraction: 0.9)) { shown = progress }
        }
        .onChange(of: progress) { _, v in
            guard shown >= 0 else { return }
            withAnimation(.spring(response: 0.6, dampingFraction: 0.9)) { shown = v }
        }
    }
}

struct Bar: View {
    var fraction: Double
    var color: Color
    var height: CGFloat = 6

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(color.opacity(0.18))
                Capsule().fill(color).frame(width: max(0, min(1, fraction)) * geo.size.width)
            }
        }
        .frame(height: height)
        .animation(.snappy, value: fraction)
    }
}

/// Große Zahl mit kleiner Einheit
struct BigValue: View {
    let value: String
    var unit: String = ""
    var size: CGFloat = 34
    var color: Color = Theme.text

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 3) {
            Text(value).font(.system(size: size, weight: .semibold, design: .rounded)).foregroundStyle(color)
                .contentTransition(.numericText())
            if !unit.isEmpty { Text(unit).font(.system(size: max(13, size * 0.45), weight: .medium, design: .rounded)).foregroundStyle(Theme.muted) }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.6)
    }
}

struct StatTile: View {
    let title: String
    let value: String
    var unit: String = ""
    var note: String? = nil
    var noteColor: Color = Theme.muted

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.footnote).foregroundStyle(Theme.muted).lineLimit(1)
            BigValue(value: value, unit: unit, size: 22)
            if let note { Text(note).font(.caption).foregroundStyle(noteColor).lineLimit(1).minimumScaleFactor(0.8) }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(CardBackground(radius: 16))
    }
}

struct SectionHeader: View {
    let title: String
    var trailing: String? = nil

    init(_ title: String, trailing: String? = nil) {
        self.title = title
        self.trailing = trailing
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title).font(.title3.weight(.semibold))
            Spacer()
            if let trailing { Text(trailing).font(.subheadline).foregroundStyle(Theme.muted) }
        }
        .padding(.horizontal, 4)
        .padding(.top, 18)
    }
}

struct Hint: View {
    let icon: String
    let title: String
    let text: String
    var color: Color = Theme.accent

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon).foregroundStyle(color).font(.body.weight(.semibold)).frame(width: 24)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.subheadline.weight(.semibold))
                Text(text).font(.footnote).foregroundStyle(Theme.soft).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(14)
        .background(CardBackground(radius: 16))
    }
}

struct Badge: View {
    let text: String
    let color: Color

    var body: some View {
        Text(text.prefix(1).uppercased() + text.dropFirst().lowercased())
            .font(.caption.weight(.medium))
            .foregroundStyle(color)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(color.opacity(0.12), in: Capsule())
    }
}

struct MetricRow: View {
    let title: String
    var subtitle: String? = nil
    let value: String
    var badge: (String, Color)? = nil

    var body: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.body)
                if let subtitle { Text(subtitle).font(.footnote).foregroundStyle(Theme.muted) }
            }
            Spacer()
            Text(value).foregroundStyle(Theme.muted)
            if let badge { Badge(text: badge.0, color: badge.1) }
        }
        .padding(.vertical, 11)
    }
}

struct DemoBanner: View {
    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "info.circle")
            Text("Beispieldaten. Noch keine Werte aus Apple Health.")
        }
        .font(.footnote)
        .foregroundStyle(Theme.muted)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 4)
    }
}

/// Kleiner Pfeil für klickbare Zeilen
struct Chevron: View {
    var body: some View {
        Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(Color(uiColor: .tertiaryLabel))
    }
}

/// Erklärung hinter einem kleinen i: Der Bildschirm bleibt leer, das Wissen ist einen Tipp entfernt.
struct InfoButton: View {
    let title: String
    let text: String
    @State private var open = false

    var body: some View {
        Button { open = true } label: { Image(systemName: "info.circle") }
            .accessibilityLabel("Erklärung")
            .sheet(isPresented: $open) {
                NavigationStack {
                    ScrollView {
                        Text(text).font(.body).frame(maxWidth: .infinity, alignment: .leading).padding(20)
                    }
                    .background(Theme.bg)
                    .navigationTitle(title)
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Fertig") { open = false } } }
                }
                .presentationDetents([.medium, .large])
            }
    }
}

/// Ein Satz Einordnung unter einem Wert
struct Verdict: View {
    let text: String
    var color: Color = Theme.muted

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Circle().fill(color).frame(width: 8, height: 8)
            Text(text).font(.subheadline).foregroundStyle(Theme.text).fixedSize(horizontal: false, vertical: true)
        }
    }
}

extension View {
    /// Nur für Screenshot-Läufe: Seite von unten zeigen
    @ViewBuilder func shotScroll() -> some View {
        if UserDefaults.standard.string(forKey: "shot") == "bottom" { defaultScrollAnchor(.bottom) } else { self }
    }

    /// Haupttaste am unteren Rand, Inhalt scrollt darunter durch
    func bottomBar() -> some View {
        padding(.horizontal, 20).padding(.vertical, 10).frame(maxWidth: .infinity).background(Theme.bg)
    }

    func screenBackground(_ glow: Color = Theme.accent) -> some View {
        self.scrollContentBackground(.hidden).background(Theme.bg.ignoresSafeArea())
    }
}
