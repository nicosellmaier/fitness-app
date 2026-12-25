import SwiftUI
import Charts

struct WeeklyReportView: View {
    @Environment(AppModel.self) private var model
    @Environment(DataStore.self) private var store
    @State private var span = 7
    @State private var back = 0

    private var report: PeriodReport {
        let end = Calendar.current.addDays(-back * span, to: .now)
        return Reports.make(model: model, store: store, days: span, endingAt: end)
    }

    var body: some View {
        let r = report
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Picker("Zeitraum", selection: $span) {
                    Text("Woche").tag(7)
                    Text("Monat").tag(30)
                    Text("Jahr").tag(365)
                }
                .pickerStyle(.segmented)
                .sensoryFeedback(.selection, trigger: span)
                .onChange(of: span) { _, _ in back = 0 }
                rangeRow(r)
                summaryCard(r)
                recoveryCard(r)
                scatterCard(r)
                sleepCard(r)
                trainingCard(r)
                if r.nutritionDays > 0 { nutritionCard(r) }
                if span == 365 { yearCard(r) }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 30)
            .animation(.snappy, value: span)
            .animation(.snappy, value: back)
        }
        .screenBackground(Theme.good)
        .navigationTitle(span == 7 ? "Wochenbericht" : span == 30 ? "Monatsbericht" : "Jahresrückblick")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .topBarTrailing) { ShareLink(item: shareText(r)) } }
    }

    private func rangeRow(_ r: PeriodReport) -> some View {
        HStack {
            Button { back += 1 } label: { Image(systemName: "chevron.left").frame(width: 44, height: 36) }.accessibilityLabel("Zurück")
            Spacer()
            Text("\(Fmt.shortDay(r.from)) bis \(Fmt.shortDay(r.to))").font(.headline)
            Spacer()
            Button { back = max(0, back - 1) } label: { Image(systemName: "chevron.right").frame(width: 44, height: 36) }.disabled(back == 0).accessibilityLabel("Vor")
        }
        .font(.body.weight(.semibold))
    }

    // MARK: Zusammenfassung

    private func summaryCard(_ r: PeriodReport) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            if r.highlights.isEmpty {
                Text("Für diesen Zeitraum gibt es noch zu wenig Daten.").font(.subheadline).foregroundStyle(Theme.muted)
            }
            ForEach(r.highlights.prefix(4), id: \.self) { h in Verdict(text: h, color: Theme.accent) }
        }
        .padding(.horizontal, 4)
    }

    private func title(_ t: String, _ value: String?, _ change: String? = nil, _ color: Color = Theme.muted) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(t).font(.subheadline.weight(.semibold))
            Spacer()
            if let change { Text(change).font(.subheadline).foregroundStyle(color) }
            if let value { Text(value).font(.system(.title3, design: .rounded).weight(.semibold)) }
        }
    }

    private func signed(_ d: Double, _ digits: Int = 0) -> String { (d >= 0 ? "+" : "−") + Fmt.num(abs(d), digits) }

    // MARK: Erholung

    private func recoveryCard(_ r: PeriodReport) -> some View {
        let d = r.recoveryAvg.flatMap { a in r.recoveryPrev.map { a - $0 } }
        return Card {
            VStack(alignment: .leading, spacing: 12) {
                title("Erholung", r.recoveryAvg.map { Fmt.num($0) }, d.flatMap { abs($0) < 1 ? nil : signed($0) }, (d ?? 0) >= 0 ? Theme.good : Theme.warn)
                if !r.strainDays.isEmpty {
                    Chart(r.strainDays, id: \.0) { d in
                        if let s = d.2 {
                            BarMark(x: .value("Tag", d.0, unit: span > 60 ? .weekOfYear : .day), y: .value("Erholung", s), width: .ratio(0.6))
                                .foregroundStyle(s >= 67 ? Theme.good : s >= 34 ? Theme.warn : Theme.bad).cornerRadius(3)
                        }
                    }
                    .chartYScale(domain: 0...100)
                    .chartYAxis { AxisMarks(position: .trailing, values: [0, 50, 100]) }
                    .chartXAxis { AxisMarks(values: .automatic(desiredCount: 5)) { _ in AxisValueLabel(format: .dateTime.day().month(.defaultDigits).locale(Fmt.de)) } }
                    .frame(height: 120)
                }
            }
        }
    }

    // MARK: Belastung gegen Erholung

    private func scatterCard(_ r: PeriodReport) -> some View {
        let pts = r.strainDays.compactMap { d -> (Date, Double, Int)? in d.2.map { (d.0, d.1, $0) } }
        let over = pts.filter { $0.2 < 34 && $0.1 > 14 }.count
        let under = pts.filter { $0.2 >= 67 && $0.1 < 8 }.count
        return Card {
            VStack(alignment: .leading, spacing: 10) {
                Text("Hart trainiert, wenn du erholt warst?").font(.subheadline.weight(.semibold))
                if pts.count < 3 {
                    Text("Nach ein paar Tagen zeigt sich hier, ob du an guten Tagen hart und an schlechten locker trainierst.").font(.footnote).foregroundStyle(Theme.soft)
                } else {
                    Chart {
                        ForEach(pts, id: \.0) { p in
                            PointMark(x: .value("Erholung", p.2), y: .value("Belastung", p.1))
                                .foregroundStyle(p.2 >= 67 ? Theme.good : p.2 >= 34 ? Theme.warn : Theme.bad)
                                .symbolSize(70)
                        }
                    }
                    .chartXScale(domain: 0...100)
                    .chartYScale(domain: 0...21)
                    .chartXAxis { AxisMarks(values: [0, 34, 67, 100]) }
                    .chartYAxis { AxisMarks(position: .trailing, values: [0, 7, 14, 21]) }
                    .chartXAxisLabel("Erholung", alignment: .center)
                    .chartYAxisLabel("Belastung")
                    .frame(height: 180)
                    Text(over > 0 ? "An \(over) Tagen hart trainiert, obwohl die Erholung niedrig war. Solche Tage lieber locker halten."
                         : under > 1 ? "\(under) gut erholte Tage kaum genutzt. An solchen Tagen darf es hart sein."
                         : "Passt: hart an guten Tagen, locker an schwachen.")
                        .font(.footnote).foregroundStyle(Theme.muted)
                }
            }
        }
    }

    // MARK: Schlaf

    private func sleepCard(_ r: PeriodReport) -> some View {
        let d = r.sleepAvg.flatMap { a in r.sleepPrev.map { (a - $0) / 60 } }
        return Card {
            VStack(alignment: .leading, spacing: 12) {
                title("Schlaf", r.sleepAvg.map { Fmt.hm($0) + " h" }, d.flatMap { abs($0) < 5 ? nil : signed($0) + " min" }, (d ?? 0) >= 0 ? Theme.good : Theme.warn)
                if let s = r.sleepAvg {
                    Bar(fraction: s / max(1, r.sleepNeed), color: Theme.sleep)
                    Text("\(Int(s / max(1, r.sleepNeed) * 100)) % deines Bedarfs" + (r.sleepConsistency.map { ", Zeiten schwanken um ±\(Int($0)) min" } ?? ""))
                        .font(.footnote).foregroundStyle(Theme.muted)
                }
            }
        }
    }

    // MARK: Training und Ernährung

    private func trainingCard(_ r: PeriodReport) -> some View {
        Card {
            VStack(alignment: .leading, spacing: 12) {
                title("Training", nil, r.planDone + r.planMissed > 0 ? "\(r.planDone) von \(r.planDone + r.planMissed) geplant" : nil)
                HStack {
                    StatInline(title: "Gelaufen", value: Fmt.num(r.runKm, 1) + " km")
                    StatInline(title: "Kraft", value: "\(r.strengthSessions.count)×")
                    StatInline(title: "Belastung", value: Fmt.num(r.strainAvg, 1))
                }
            }
        }
    }

    private func nutritionCard(_ r: PeriodReport) -> some View {
        Card {
            VStack(alignment: .leading, spacing: 12) {
                title("Ernährung", nil, "\(r.nutritionDays) Tage eingetragen")
                HStack {
                    StatInline(title: "Schnitt am Tag", value: Fmt.num(r.kcalAvg ?? 0) + " kcal")
                    StatInline(title: "Eiweiß", value: Fmt.num(r.proteinAvg ?? 0) + " g")
                }
            }
        }
    }

    private func yearCard(_ r: PeriodReport) -> some View {
        let hours = r.workouts.reduce(0) { $0 + $1.duration } / 3600
        let longest = r.workouts.filter { $0.activity == .running }.max { ($0.distance ?? 0) < ($1.distance ?? 0) }
        return Card {
            VStack(alignment: .leading, spacing: 16) {
                title("Dein Jahr", nil)
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], alignment: .leading, spacing: 16) {
                    StatInline(title: "Kilometer", value: Fmt.num(r.runKm))
                    StatInline(title: "Stunden aktiv", value: Fmt.num(hours))
                    StatInline(title: "Bewegtes Gewicht", value: Fmt.num(r.strengthVolume / 1000) + " t")
                    StatInline(title: "Längster Lauf", value: longest.map { Fmt.km($0.distance ?? 0) } ?? "–")
                    StatInline(title: "Gut erholte Tage", value: "\(r.greenDays)")
                    StatInline(title: "Workouts", value: "\(r.workouts.count)")
                }
            }
        }
    }

    private func shareText(_ r: PeriodReport) -> String {
        var s = "Form, \(r.label) \(Fmt.shortDay(r.from)) bis \(Fmt.shortDay(r.to))\n\n"
        s += r.highlights.map { "• " + $0 }.joined(separator: "\n")
        return s
    }
}
