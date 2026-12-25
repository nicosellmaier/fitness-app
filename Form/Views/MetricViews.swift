import SwiftUI
import Charts

// MARK: Detailseite für einen Messwert

struct MetricDetailView: View {
    @Environment(AppModel.self) private var model
    @Environment(DataStore.self) private var store
    let kind: MetricKind
    @State private var range = 30
    @State private var selected: Date?

    private let ranges = [(7, "W"), (30, "M"), (90, "3 M"), (365, "J")]

    private var all: [Point] { kind == .weight ? store.allWeights(model: model) : model.points(kind) }

    var body: some View {
        let all = all
        let from = Calendar.current.addDays(-(range - 1), to: Calendar.current.startOfDay(for: .now))
        let pts = all.filter { $0.date >= from }
        let shown = range > 90 ? weekly(pts) : pts
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Picker("Zeitraum", selection: $range) {
                    ForEach(ranges, id: \.0) { Text($0.1).tag($0.0) }
                }
                .pickerStyle(.segmented)
                .sensoryFeedback(.selection, trigger: range)
                chartCard(shown, raw: pts)
                if let v = verdict(all) { Verdict(text: v.0, color: v.1).padding(.horizontal, 4) }
                facts(pts)
                if range >= 30, pts.count >= 14, kind.higherIsBetter != nil { weekdayCard(pts) }
                RowGroup {
                    NavigationLink { MetricDaysView(kind: kind, points: all) } label: { ListRow(title: "Alle Tage", value: "\(all.count)") }
                }
                .buttonStyle(.press)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
        }
        .screenBackground()
        .navigationTitle(kind.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                InfoButton(title: kind.title, text: kind.about + "\n\nSo beeinflusst du es:\n\n" + kind.tips.map { "• " + $0 }.joined(separator: "\n\n"))
            }
        }
    }

    // MARK: Einordnung

    /// Letzte 7 Tage gegen die 30 davor. Nur Unterschiede über dem Rauschen werden als Veränderung benannt.
    private func verdict(_ all: [Point]) -> (String, Color)? {
        let cal = Calendar.current
        let today = cal.startOfDay(for: .now)
        let week = all.filter { $0.date >= cal.addDays(-6, to: today) }.map(\.value)
        let before = all.filter { $0.date >= cal.addDays(-36, to: today) && $0.date < cal.addDays(-6, to: today) }.map(\.value)
        guard week.count >= 3, let m = Stats.mean(week), let b = Analytics.meanSD(before) else { return nil }
        let d: Double = m - b.mean
        let noise: Double = 1.96 * b.sd * (1 / Double(week.count) + 1 / Double(before.count)).squareRoot()
        let unit = kind.unit.isEmpty || kind == .sleep ? (kind == .sleep ? " h" : "") : " " + kind.unit
        guard abs(d) > noise else {
            return ("Diese Woche im Schnitt \(kind.format(m))\(unit). Das ist dein üblicher Bereich.", Theme.muted)
        }
        let good = kind.higherIsBetter.map { ($0 && d > 0) || (!$0 && d < 0) }
        let color: Color = good == nil ? Theme.muted : good == true ? Theme.good : Theme.warn
        return ("Diese Woche im Schnitt \(kind.format(m))\(unit), \(kind.format(abs(d)))\(unit) \(d > 0 ? "mehr" : "weniger") als im Monat davor. Das ist mehr als normale Schwankung.", color)
    }

    private var rangeLabel: String { range == 365 ? "1 Jahr" : "\(range) Tage" }

    // MARK: Diagramm

    private func chartCard(_ pts: [Point], raw: [Point]) -> some View {
        let mean = raw.isEmpty ? 0 : raw.map(\.value).reduce(0, +) / Double(raw.count)
        let sel = selected.flatMap { s in pts.min { abs($0.date.timeIntervalSince(s)) < abs($1.date.timeIntervalSince(s)) } }
        return Card {
            VStack(alignment: .leading, spacing: 12) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(sel.map { (range > 90 ? "Woche ab " : "") + Fmt.shortDay($0.date) } ?? "Schnitt, \(rangeLabel)")
                        .font(.footnote).foregroundStyle(Theme.muted)
                    BigValue(value: sel.map { kind.format($0.value) } ?? (raw.isEmpty ? "–" : kind.format(mean)), unit: kind.unit)
                }
                if pts.isEmpty {
                    Text("Für diesen Zeitraum gibt es noch keine Daten.").font(.footnote).foregroundStyle(Theme.muted)
                        .frame(maxWidth: .infinity, minHeight: 160)
                } else {
                    chart(pts, mean: mean, sel: sel).frame(height: 210)
                }
            }
        }
    }

    @ChartContentBuilder
    private func marks(_ pts: [Point], sel: Point?, floor: Double) -> some ChartContent {
        let unit: Calendar.Component = range > 90 ? .weekOfYear : .day
        ForEach(pts) { p in
            if kind.bars {
                BarMark(x: .value("Tag", p.date, unit: unit), y: .value(kind.title, p.value))
                    .foregroundStyle(barColor(p).opacity(sel == nil || sel?.id == p.id ? 1 : 0.35))
                    .cornerRadius(3)
            } else {
                LineMark(x: .value("Tag", p.date), y: .value(kind.title, p.value))
                    .foregroundStyle(kind.color)
                    .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round))
                    .interpolationMethod(.monotone)
            }
        }
    }

    private func chart(_ pts: [Point], mean: Double, sel: Point?) -> some View {
        let lo = pts.map(\.value).min() ?? 0, hi = pts.map(\.value).max() ?? 1
        let pad = max((hi - lo) * 0.15, kind == .temp ? 0.1 : 1)
        let domain: ClosedRange<Double> = kind.bars ? 0...(hi * 1.1 + 0.001) : (lo - pad)...(hi + pad)
        return Chart {
            marks(pts, sel: sel, floor: domain.lowerBound)
            RuleMark(y: .value("Schnitt", mean))
                .foregroundStyle(Theme.soft.opacity(0.6))
                .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 4]))
            if let sel {
                RuleMark(x: .value("Auswahl", sel.date))
                    .foregroundStyle(Theme.text.opacity(0.35))
                if !kind.bars {
                    PointMark(x: .value("Tag", sel.date), y: .value(kind.title, sel.value))
                        .foregroundStyle(kind.color).symbolSize(90)
                }
            }
        }
        .chartYScale(domain: domain)
        .chartPlotStyle { $0.clipped() }
        .chartXSelection(value: $selected)
        .sensoryFeedback(.selection, trigger: sel?.id)
        .chartXAxis {
            AxisMarks(values: .automatic(desiredCount: 5)) { _ in
                AxisGridLine().foregroundStyle(Theme.line)
                AxisValueLabel(format: range > 30 ? .dateTime.day().month(.abbreviated).locale(Fmt.de) : .dateTime.day().month(.defaultDigits).locale(Fmt.de))
            }
        }
        .chartYAxis {
            AxisMarks(position: .trailing, values: .automatic(desiredCount: 3)) { _ in
                AxisGridLine().foregroundStyle(Theme.line)
                AxisValueLabel()
            }
        }
    }

    private func barColor(_ p: Point) -> Color {
        switch kind {
        case .recovery: return p.value >= 67 ? Theme.good : p.value >= 34 ? Theme.warn : Theme.bad
        default: return kind.color
        }
    }

    private func weekly(_ pts: [Point]) -> [Point] {
        let cal = Calendar.current
        let groups = Dictionary(grouping: pts) { cal.dateInterval(of: .weekOfYear, for: $0.date)?.start ?? $0.date }
        return groups.map { Point(date: $0.key, value: $0.value.map(\.value).reduce(0, +) / Double($0.value.count)) }
            .sorted { $0.date < $1.date }
    }

    // MARK: Kennzahlen

    @ViewBuilder private func facts(_ pts: [Point]) -> some View {
        if let hi = pts.max(by: { $0.value < $1.value }), let lo = pts.min(by: { $0.value < $1.value }), pts.count > 1 {
            RowGroup {
                ListRow(title: "Höchster Wert", subtitle: Fmt.shortDay(hi.date), value: kind.format(hi.value), chevron: false)
                ListRow(title: "Tiefster Wert", subtitle: Fmt.shortDay(lo.date), value: kind.format(lo.value), chevron: false)
            }
        }
    }

    // MARK: Wochentage

    private func weekdayCard(_ pts: [Point]) -> some View {
        let cal = Calendar.current
        let order = [2, 3, 4, 5, 6, 7, 1]
        let names = [2: "Mo", 3: "Di", 4: "Mi", 5: "Do", 6: "Fr", 7: "Sa", 1: "So"]
        let groups = Dictionary(grouping: pts) { cal.component(.weekday, from: $0.date) }
        let avg: [(String, Double)] = order.compactMap { wd in
            guard let g = groups[wd], !g.isEmpty else { return nil }
            return (names[wd] ?? "", g.map(\.value).reduce(0, +) / Double(g.count))
        }
        let best = avg.max { a, b in kind.higherIsBetter == false ? a.1 > b.1 : a.1 < b.1 }
        return Card {
            VStack(alignment: .leading, spacing: 10) {
                Text("Nach Wochentag").font(.subheadline.weight(.semibold))
                Chart(avg, id: \.0) { a in
                    BarMark(x: .value("Tag", a.0), y: .value(kind.title, a.1))
                        .foregroundStyle(a.0 == best?.0 ? kind.color : kind.color.opacity(0.4))
                        .cornerRadius(4)
                        .annotation(position: .top) {
                            Text(kind.format(a.1)).font(.system(size: 9, weight: .semibold)).foregroundStyle(Theme.soft)
                        }
                }
                .chartYAxis(.hidden)
                .chartYScale(domain: 0...((avg.map(\.1).max() ?? 1) * 1.2))
                .frame(height: 120)
            }
        }
    }

}

/// Jeder einzelne Tag eines Messwerts
struct MetricDaysView: View {
    let kind: MetricKind
    let points: [Point]

    var body: some View {
        List(points.reversed().prefix(180)) { p in
            NavigationLink { DayDetailView(day: p.date) } label: {
                LabeledContent(Fmt.shortDay(p.date), value: kind.format(p.value) + (kind.unit.isEmpty ? "" : " " + kind.unit))
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle(kind.title)
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: Tagesansicht

struct DayDetailView: View {
    @Environment(AppModel.self) private var model
    @Environment(DataStore.self) private var store
    @State var day: Date

    init(day: Date) { _day = State(initialValue: Calendar.current.startOfDay(for: day)) }

    private var cal: Calendar { Calendar.current }
    private var isToday: Bool { cal.isDateInToday(day) }
    private var index: Int? { model.days.firstIndex { cal.isDate($0.day, inSameDayAs: day) } }
    private var night: SleepNight? { model.nights.last { cal.isDate($0.wakeDay, inSameDayAs: day) } }

    private var recovery: Recovery? {
        guard let i = index else { return nil }
        return i == model.days.count - 1 && isToday ? model.recoveryToday : model.recovery(at: i)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                DayStepper(day: $day, first: model.days.first?.day ?? cal.addDays(-89, to: .now))
                recoverySection
                daySection
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
        }
        .screenBackground()
        .navigationTitle("Erholung")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                InfoButton(title: "Erholung", text: """
                Der Wert startet bei 55. HRV, Ruhepuls und Schlaf schieben ihn nach oben oder unten, je nachdem, wie weit sie von deinem eigenen 30-Tage-Schnitt weg sind. Atemfrequenz und Temperatur zählen nur, wenn sie deutlich erhöht sind.

                Ab 67 ist dein Körper bereit für harte Einheiten. Unter 34 hat Erholung Vorrang.
                """)
            }
        }
    }

    // MARK: Erholung

    @ViewBuilder private var recoverySection: some View {
        if let r = recovery {
            VStack(spacing: 14) {
                ZStack {
                    Ring(progress: Double(r.score) / 100, color: r.color, lineWidth: 16)
                    Text("\(r.score)").font(.system(size: 52, weight: .semibold, design: .rounded)).contentTransition(.numericText())
                }
                .frame(width: 168, height: 168)
                Text(r.label).font(.title3.weight(.semibold))
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
            if !r.parts.isEmpty {
                Card {
                    VStack(alignment: .leading, spacing: 14) {
                        Text("Was den Wert bewegt").font(.subheadline.weight(.semibold))
                        ForEach(r.parts) { p in PartRow(part: p) }
                    }
                }
            }
        } else {
            ContentUnavailableView("Keine Erholung", systemImage: "moon.zzz", description: Text("Für diesen Tag fehlen Schlaf- oder HRV-Daten."))
        }
    }

    // MARK: Was sonst an dem Tag war

    @ViewBuilder private var daySection: some View {
        let ws = model.workouts.filter { cal.isDate($0.start, inSameDayAs: day) }.sorted { $0.start < $1.start }
        let ss = store.data.sessions.filter { cal.isDate($0.start, inSameDayAs: day) }
        let m = Macros.sum(store.entries(on: day))
        SectionHeader(isToday ? "Heute" : "An diesem Tag")
        RowGroup {
            if let n = night {
                NavigationLink { SleepView(day: day) } label: {
                    ListRow(icon: "bed.double.fill", color: Theme.sleep, title: "Schlaf", subtitle: "\(Fmt.time(n.bedTime)) bis \(Fmt.time(n.end))", value: Fmt.hm(n.asleep) + " h")
                }
            }
            NavigationLink { StrainDetailView() } label: {
                ListRow(icon: "flame.fill", color: Theme.load, title: "Belastung", value: Fmt.num(model.strain(on: day).score, 1))
            }
            if let s = model.value(.steps, on: day) {
                NavigationLink { MetricDetailView(kind: .steps) } label: { ListRow(icon: MetricKind.steps.icon, title: "Schritte", value: Fmt.num(s)) }
            }
            ForEach(ws) { w in
                NavigationLink { WorkoutDetailView(item: w) } label: {
                    ListRow(icon: w.icon, color: w.kind.color, title: w.name, value: w.distance.map { Fmt.km($0) } ?? Fmt.clock(w.duration))
                }
            }
            ForEach(ss) { s in
                NavigationLink { SessionDetailView(session: s) } label: {
                    ListRow(icon: "dumbbell.fill", color: Theme.lift, title: s.name, value: "\(s.doneSets) Sätze")
                }
            }
            if m.kcal > 0 {
                ListRow(icon: "fork.knife", color: Theme.food, title: "Gegessen", subtitle: "Eiweiß \(Fmt.num(m.protein)) g", value: Fmt.num(m.kcal) + " kcal", chevron: false)
            }
        }
        .buttonStyle(.press)
    }
}

/// Tag vor und zurück
struct DayStepper: View {
    @Binding var day: Date
    let first: Date

    var body: some View {
        let cal = Calendar.current
        let isToday = cal.isDateInToday(day)
        HStack {
            Button { day = cal.addDays(-1, to: day) } label: { Image(systemName: "chevron.left").frame(width: 44, height: 36) }
                .disabled(day <= first).accessibilityLabel("Tag zurück")
            Spacer()
            Text(isToday ? "Heute" : cal.isDateInYesterday(day) ? "Gestern" : Fmt.shortDay(day)).font(.headline)
            Spacer()
            Button { day = cal.addDays(1, to: day) } label: { Image(systemName: "chevron.right").frame(width: 44, height: 36) }
                .disabled(isToday).accessibilityLabel("Tag vor")
        }
        .font(.body.weight(.semibold))
        .sensoryFeedback(.selection, trigger: day)
    }
}

struct PartRow: View {
    let part: RecoveryPart

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 1) {
                Text(part.name).font(.subheadline)
                Text(part.detail).font(.footnote).foregroundStyle(Theme.muted)
            }
            Spacer(minLength: 4)
            CenterBar(fraction: part.points / 30, color: part.points >= 0 ? Theme.good : Theme.bad).frame(width: 72, height: 6)
            Text((part.points >= 0 ? "+" : "−") + Fmt.num(abs(part.points)))
                .font(.subheadline.weight(.semibold)).monospacedDigit()
                .foregroundStyle(part.points >= 0 ? Theme.good : Theme.bad)
                .frame(width: 34, alignment: .trailing)
        }
    }
}

/// Balken ab der Mitte: links negativ, rechts positiv
struct CenterBar: View {
    let fraction: Double
    let color: Color

    var body: some View {
        GeometryReader { geo in
            let half: CGFloat = geo.size.width / 2
            let w: CGFloat = max(2, half * CGFloat(min(1, abs(fraction))))
            ZStack(alignment: .leading) {
                Capsule().fill(Theme.track)
                Capsule().fill(color).frame(width: w).offset(x: fraction < 0 ? half - w : half)
            }
        }
    }
}

// MARK: Alle Messwerte

struct AllMetricsCard: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        RowGroup {
            ForEach(MetricKind.allCases.filter { !model.points($0).isEmpty }) { k in
                NavigationLink { MetricDetailView(kind: k) } label: { MetricListRow(kind: k, points: model.points(k)) }
            }
        }
        .buttonStyle(.press)
    }
}

struct MetricListRow: View {
    let kind: MetricKind
    let points: [Point]

    var body: some View {
        let recent = Array(points.suffix(30))
        HStack(spacing: 12) {
            IconTile(icon: kind.icon, color: kind.color)
            Text(kind.title).font(.body).foregroundStyle(Theme.text).lineLimit(1)
            Spacer(minLength: 6)
            if recent.count > 2 {
                Chart(recent) { p in
                    LineMark(x: .value("Tag", p.date), y: .value(kind.title, p.value))
                        .interpolationMethod(.monotone)
                        .foregroundStyle(kind.color)
                }
                .chartYScale(domain: .automatic(includesZero: false))
                .miniChart()
                .frame(width: 60, height: 24)
            }
            Text(points.last.map { kind.format($0.value) } ?? "–").foregroundStyle(Theme.muted).monospacedDigit()
                .frame(minWidth: 52, alignment: .trailing)
            Chevron()
        }
        .padding(.horizontal, 16)
        .frame(minHeight: 52)
        .rowLine(inset: 56)
        .contentShape(Rectangle())
    }
}
