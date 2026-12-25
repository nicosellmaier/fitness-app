import SwiftUI
import Charts

/// Körper: jede Karte zeigt einen Bereich mit Zahl und Bild. Alles Weitere steckt dahinter.
struct HealthView: View {
    @Environment(AppModel.self) private var model
    @Environment(DataStore.self) private var store

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    if model.usingDemo { DemoBanner() }
                    sleep
                    vitals
                    strain
                    stress
                    weight
                    age
                    more
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 24)
            }
            .screenBackground()
            .refreshable { await model.load() }
            .shotScroll()
            .navigationTitle("Körper")
        }
    }

    // MARK: Karten

    private var sleep: some View {
        let nights = Array(model.nights.suffix(7))
        let avg = Stats.mean(nights.map(\.asleep))
        let need: Double = model.sleepBaseHours
        return NavigationLink { SleepView() } label: {
            AreaCard(icon: "bed.double.fill", title: "Schlaf", color: Theme.sleep,
                     value: model.lastNight.map { Fmt.hm($0.asleep) } ?? "–", unit: "h", note: avg.map { "Schnitt \(Fmt.hm($0)) h" } ?? "Keine Nächte") {
                Chart(nights) { n in
                    BarMark(x: .value("Tag", n.wakeDay, unit: .day), y: .value("Stunden", n.asleep / 3600), width: .ratio(0.6))
                        .foregroundStyle(n.asleep / 3600 >= need - 0.5 ? Theme.sleep : Theme.sleep.opacity(0.35))
                        .cornerRadius(3)
                }
                .miniChart()
            }
        }
        .buttonStyle(.press)
    }

    private var vitals: some View {
        let v = model.vitals
        let out = v.filter(\.outside).count
        return NavigationLink { VitalsView() } label: {
            AreaCard(icon: "waveform.path.ecg", title: "Vitalwerte", color: Theme.heart,
                     value: v.isEmpty ? "–" : out == 0 ? "Typisch" : "\(out) auffällig", unit: "",
                     note: v.isEmpty ? "Keine Daten" : out == 0 ? "Alle \(v.count) im Bereich" : "\(v.count) Werte letzte Nacht") {
                VitalDots(vitals: v, compact: true)
            }
        }
        .buttonStyle(.press)
    }

    private var strain: some View {
        let pts = Array(model.points(.strain).suffix(7))
        let t = Analytics.strainTarget(model.recoveryToday)
        return NavigationLink { StrainDetailView() } label: {
            AreaCard(icon: "flame.fill", title: "Belastung", color: Theme.load, value: Fmt.num(model.strainToday, 1), unit: "/21",
                     note: "Ziel heute \(Int(t.lowerBound)) bis \(Int(t.upperBound))") {
                Chart(pts) { p in
                    BarMark(x: .value("Tag", p.date, unit: .day), y: .value("Belastung", p.value), width: .ratio(0.6))
                        .foregroundStyle(Calendar.current.isDateInToday(p.date) ? Theme.load : Theme.load.opacity(0.35))
                        .cornerRadius(3)
                }
                .miniChart()
            }
        }
        .buttonStyle(.press)
    }

    @ViewBuilder private var stress: some View {
        if let s = model.stressToday {
            let v = s.current ?? s.average ?? 0
            NavigationLink { StressView() } label: {
                AreaCard(icon: "brain.head.profile", title: "Stress", color: Theme.lift, value: StressDay.label(v), unit: "",
                         note: s.highMinutes >= 5 ? "\(Fmt.num(s.highMinutes)) min hoch" : "Heute kaum hoch") {
                    Chart(s.points) { p in
                        LineMark(x: .value("Zeit", p.date), y: .value("Stress", p.level))
                            .interpolationMethod(.monotone).foregroundStyle(Theme.lift)
                            .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round))
                    }
                    .chartYScale(domain: 0...3)
                    .miniChart()
                }
            }
            .buttonStyle(.press)
        }
    }

    @ViewBuilder private var weight: some View {
        let all = store.allWeights(model: model)
        let w = all.filter { $0.date >= Calendar.current.addDays(-60, to: .now) }
        if let last = all.last {
            NavigationLink { MetricDetailView(kind: .weight) } label: {
                AreaCard(icon: "scalemass.fill", title: "Gewicht", color: Theme.body, value: Fmt.num(last.value, 1), unit: "kg", note: weightNote(w)) {
                    Chart(w) { p in
                        LineMark(x: .value("Tag", p.date), y: .value("kg", p.value))
                            .interpolationMethod(.monotone).foregroundStyle(Theme.body)
                            .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round))
                    }
                    .chartYScale(domain: .automatic(includesZero: false))
                    .miniChart()
                }
            }
            .buttonStyle(.press)
        }
    }

    private func weightNote(_ w: [Point]) -> String {
        guard w.count >= 6, let a = w.first, let l = Stats.line(w.map { $0.date.timeIntervalSince(a.date) / 86400 }, w.map(\.value)) else { return "Verlauf" }
        let month: Double = l.slope * 30
        if abs(month) < 0.3 { return "Stabil" }
        return (month > 0 ? "+" : "−") + Fmt.num(abs(month), 1) + " kg im Monat"
    }

    @ViewBuilder private var age: some View {
        if let h = model.healthspan {
            NavigationLink { HealthspanView() } label: {
                AreaCard(icon: "hourglass", title: "Form-Alter", color: Theme.good, value: Fmt.num(h.formAge, 1), unit: "Jahre",
                         note: abs(h.delta) < 0.3 ? "Wie dein Alter" : "\(Fmt.num(abs(h.delta), 1)) Jahre \(h.delta < 0 ? "jünger" : "älter")") {
                    AgeScale(age: h.chronological, form: h.formAge)
                }
            }
            .buttonStyle(.press)
        }
    }

    // MARK: Weitere Seiten

    private var more: some View {
        let today = Calendar.current.startOfDay(for: .now)
        let r = store.restrictions
        return VStack(alignment: .leading, spacing: 10) {
            SectionHeader("Mehr")
            RowGroup {
                NavigationLink { FindingsView() } label: {
                    ListRow(icon: "lightbulb.fill", color: Theme.food, title: "Erkenntnisse", value: "\(model.findings.count)")
                }
                NavigationLink { AllMetricsView() } label: { ListRow(icon: "list.bullet", color: Theme.accent, title: "Alle Messwerte") }
                NavigationLink { JournalView(day: Calendar.current.addDays(-1, to: today)) } label: {
                    ListRow(icon: "square.and.pencil", color: Color(uiColor: .systemGray), title: "Journal")
                }
                if model.female {
                    NavigationLink { CycleView() } label: {
                        ListRow(icon: "circle.dotted.circle", color: Theme.load, title: "Zyklus", value: model.cycle.map { "Tag \($0.day)" })
                    }
                }
                NavigationLink { InjuryView() } label: {
                    ListRow(icon: "bandage.fill", color: Theme.heart, title: "Verletzung und Krankheit", value: r.isEmpty ? nil : "\(r.allReasons.count) aktiv", valueColor: Theme.bad)
                }
                NavigationLink { WeeklyReportView() } label: { ListRow(icon: "chart.bar.fill", color: Theme.accent, title: "Wochenbericht") }
            }
            .buttonStyle(.press)
        }
    }
}

/// Karte eines Bereichs: links Zahl und Einordnung, rechts ein kleines Bild
struct AreaCard<Picture: View>: View {
    let icon: String
    let title: String
    let color: Color
    let value: String
    let unit: String
    let note: String
    @ViewBuilder let picture: () -> Picture

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: icon).font(.footnote.weight(.semibold))
                Text(title).font(.subheadline.weight(.semibold))
                Spacer()
                Chevron()
            }
            .foregroundStyle(color)
            HStack(alignment: .bottom, spacing: 16) {
                VStack(alignment: .leading, spacing: 1) {
                    BigValue(value: value, unit: unit, size: 28)
                    Text(note).font(.footnote).foregroundStyle(Theme.muted).lineLimit(1).minimumScaleFactor(0.85)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                picture().frame(width: 132, height: 48)
            }
        }
        .padding(16)
        .background(CardBackground())
        .accessibilityElement(children: .combine)
    }
}

extension View {
    /// Diagramm ohne Achsen für kleine Karten
    func miniChart() -> some View { chartXAxis(.hidden).chartYAxis(.hidden).chartLegend(.hidden) }
}

/// Nachtwerte wie in Apples Vitalzeichen-App: graues Band = dein üblicher Bereich, Punkt = letzte Nacht
struct VitalDots: View {
    let vitals: [VitalStatus]
    var compact = false

    var body: some View {
        let h: CGFloat = compact ? 48 : 190
        HStack(spacing: 0) {
            ForEach(vitals) { v in
                VStack(spacing: 10) {
                    GeometryReader { geo in
                        let z: Double = max(-3.2, min(3.2, v.z ?? 0))
                        let y: CGFloat = geo.size.height * CGFloat(0.5 - z / 7)
                        let d: CGFloat = compact ? 9 : 16
                        ZStack(alignment: .topLeading) {
                            Capsule().fill(Theme.track).frame(width: compact ? 3 : 4, height: geo.size.height)
                                .position(x: geo.size.width / 2, y: geo.size.height / 2)
                            if v.z != nil {
                                Circle().fill(v.outside ? Theme.warn : Theme.accent).frame(width: d, height: d)
                                    .position(x: geo.size.width / 2, y: y)
                            }
                        }
                    }
                    if !compact {
                        Image(systemName: v.icon).font(.subheadline).foregroundStyle(v.outside ? Theme.warn : Theme.muted)
                    }
                }
                .frame(maxWidth: .infinity)
            }
        }
        .frame(height: h)
        .background(alignment: .top) {
            // Band: ± 2 Standardabweichungen
            GeometryReader { geo in
                let plot: CGFloat = compact ? geo.size.height : geo.size.height - 28
                RoundedRectangle(cornerRadius: compact ? 6 : 12, style: .continuous).fill(Theme.accent.opacity(0.08))
                    .frame(height: plot * 4 / 7).offset(y: plot * 1.5 / 7)
            }
        }
    }
}

/// Kalenderalter gegen Form-Alter auf einer Linie
struct AgeScale: View {
    let age: Double
    let form: Double

    var body: some View {
        GeometryReader { geo in
            let lo: Double = min(age, form) - 2, hi: Double = max(age, form) + 2
            let w: Double = Double(geo.size.width)
            let xa: Double = (age - lo) / (hi - lo) * w
            let xf: Double = (form - lo) / (hi - lo) * w
            let y: CGFloat = geo.size.height * 0.6
            let color: Color = form <= age ? Theme.good : Theme.warn
            ZStack {
                Capsule().fill(Theme.track).frame(height: 5).position(x: geo.size.width / 2, y: y)
                Capsule().fill(color).frame(width: max(2, abs(xa - xf)), height: 5).position(x: (xa + xf) / 2, y: y)
                Circle().fill(Color(uiColor: .systemGray3)).frame(width: 11, height: 11).position(x: xa, y: y)
                Circle().fill(color).frame(width: 15, height: 15).position(x: xf, y: y)
                Text("\(Int(age))").font(.caption2).foregroundStyle(Theme.muted).position(x: xa, y: y - 16)
            }
        }
    }
}

struct AllMetricsView: View {
    var body: some View {
        ScrollView {
            AllMetricsCard().padding(.horizontal, 16).padding(.vertical, 8)
        }
        .screenBackground()
        .navigationTitle("Alle Messwerte")
        .navigationBarTitleDisplayMode(.inline)
    }
}
