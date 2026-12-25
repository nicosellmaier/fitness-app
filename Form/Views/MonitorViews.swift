import SwiftUI
import Charts

// MARK: HRV-Trend

struct HRVTrendCard: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        if let t = model.hrvTrend {
            NavigationLink { MetricDetailView(kind: .hrv) } label: { card(t) }
                .buttonStyle(.press)
        }
    }

    private func card(_ t: HRVTrend) -> some View {
            Card {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(alignment: .firstTextBaseline) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("HRV-Trend, 7 Tage").font(.subheadline.weight(.semibold)).foregroundStyle(Theme.heart)
                            BigValue(value: Fmt.num(t.rolling7), unit: "ms", size: 28)
                        }
                        Spacer()
                        Chevron()
                    }
                    Chart {
                        RectangleMark(xStart: .value("von", t.series.first?.date ?? .now), xEnd: .value("bis", t.series.last?.date ?? .now),
                                      yStart: .value("unten", t.lower), yEnd: .value("oben", t.upper))
                            .foregroundStyle(Theme.good.opacity(0.12))
                        ForEach(t.series, id: \.date) { p in
                            PointMark(x: .value("Tag", p.date), y: .value("HRV", p.value))
                                .foregroundStyle(Theme.muted.opacity(0.6)).symbolSize(14)
                        }
                        ForEach(t.series.filter { $0.rolling != nil }, id: \.date) { p in
                            LineMark(x: .value("Tag", p.date), y: .value("Schnitt", p.rolling ?? 0))
                                .foregroundStyle(Theme.heart).lineStyle(StrokeStyle(lineWidth: 2)).interpolationMethod(.monotone)
                        }
                    }
                    .chartYScale(domain: .automatic(includesZero: false))
                    .frame(height: 130)
                    Text(explanation(t)).font(.footnote).foregroundStyle(Theme.muted).fixedSize(horizontal: false, vertical: true)
                        .multilineTextAlignment(.leading)
                }
            }
    }

    private func explanation(_ t: HRVTrend) -> String {
        switch t.state {
        case .below: return "Unter deinem Normalbereich (grün). Bis er zurück ist, plant die App nichts Hartes."
        case .within: return "Im Normalbereich (grün). Harte Einheiten sind in Ordnung."
        case .above: return "Über deinem Normalbereich (grün). Meist ein gutes Zeichen."
        }
    }
}

// MARK: Belastung im Detail

struct StrainDetailView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let today = model.strainBreakdownToday
        let target = Analytics.strainTarget(model.recoveryToday)
        let cal = Calendar.current
        let days: [Point] = (0..<14).reversed().map { i in
            let d = cal.addDays(-i, to: cal.startOfDay(for: .now))
            return Point(date: d, value: model.strain(on: d).score)
        }
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                VStack(spacing: 14) {
                    ZStack {
                        Ring(progress: today.score / 21, color: Theme.load, lineWidth: 16)
                        VStack(spacing: 0) {
                            Text(Fmt.num(today.score, 1)).font(.system(size: 46, weight: .semibold, design: .rounded))
                            Text("von 21").font(.footnote).foregroundStyle(Theme.muted)
                        }
                    }
                    .frame(width: 168, height: 168)
                    Text("Ziel heute \(Int(target.lowerBound)) bis \(Int(target.upperBound))").font(.title3.weight(.semibold))
                    Text(advice(today.score, target)).font(.subheadline).foregroundStyle(Theme.muted).multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
                if today.total > 0 {
                    Card {
                        VStack(alignment: .leading, spacing: 14) {
                            Text("Woher sie kommt").font(.subheadline.weight(.semibold))
                            share("Herz-Kreislauf", today.cardio, today.total)
                            share("Muskeln", today.muscular, today.total)
                        }
                    }
                }
                Card {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Letzte 14 Tage").font(.subheadline.weight(.semibold))
                        Chart(days) { p in
                            BarMark(x: .value("Tag", p.date, unit: .day), y: .value("Belastung", p.value), width: .ratio(0.6))
                                .foregroundStyle(cal.isDateInToday(p.date) ? Theme.load : Theme.load.opacity(0.4))
                                .cornerRadius(3)
                        }
                        .chartYScale(domain: 0...21)
                        .chartYAxis { AxisMarks(position: .trailing, values: [0, 7, 14, 21]) }
                        .chartXAxis { AxisMarks(values: .stride(by: .day, count: 3)) { _ in AxisValueLabel(format: .dateTime.day().month(.defaultDigits).locale(Fmt.de)) } }
                        .frame(height: 160)
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
        }
        .screenBackground()
        .navigationTitle("Belastung")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                InfoButton(title: "Belastung", text: """
                Jede Minute mit einem Puls über 30 % deiner Herzfrequenzreserve zählt. Harte Minuten zählen exponentiell stärker als lockere (Banister-TRIMP).

                Krafttraining kommt aus deinem Satz-Log dazu. Eine für dich typische Einheit zählt 40 Punkte, mehr Volumen entsprechend mehr.

                Die Summe landet auf einer Skala von 0 bis 21, die nach oben immer schwerer zu füllen ist.
                """)
            }
        }
    }

    private func share(_ title: String, _ v: Double, _ total: Double) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(title).font(.subheadline)
                Spacer()
                Text(total > 0 ? "\(Fmt.num(v / total * 100)) %" : "–").font(.subheadline.weight(.semibold)).monospacedDigit()
            }
            Bar(fraction: total > 0 ? v / total : 0, color: Theme.load)
        }
    }

    private func advice(_ s: Double, _ t: ClosedRange<Double>) -> String {
        if s < t.lowerBound { return "Noch \(Fmt.num(t.lowerBound - s, 1)) bis zum Ziel. Deine Erholung lässt das zu." }
        if s <= t.upperBound { return "Im Zielbereich. Mehr bringt heute wenig, kostet aber Erholung." }
        return "Über dem Ziel. Plane heute Nacht mehr Schlaf ein."
    }
}
