import SwiftUI
import Charts

// Schlüsse der App: Karte für Heute, Liste, Detailseite

struct FindingChartView: View {
    let chart: FindingChart
    let color: Color
    var height: CGFloat = 120

    var body: some View {
        switch chart {
        case .bars(let b): bars(b)
        case .dots(let b): dots(b)
        case .line(let p, let band): line(p, band)
        }
    }

    private func bars(_ b: [FindingBar]) -> some View {
        let top: Double = max(0.001, b.map(\.value).max() ?? 1)
        return VStack(spacing: 10) {
            ForEach(b) { x in
                HStack(spacing: 10) {
                    Text(x.label).font(.footnote).foregroundStyle(Theme.muted).frame(width: 104, alignment: .leading).lineLimit(1).minimumScaleFactor(0.8)
                    GeometryReader { geo in
                        Capsule().fill(x.highlight ? color : color.opacity(0.28))
                            .frame(width: max(6, geo.size.width * max(0, x.value) / top))
                    }
                    .frame(height: 10)
                    Text(x.text).font(.footnote.weight(.semibold)).monospacedDigit().frame(minWidth: 52, alignment: .trailing)
                }
            }
        }
    }

    private func dots(_ b: [FindingBar]) -> some View {
        let v = b.map(\.value)
        let lo: Double = v.min() ?? 0, hi: Double = v.max() ?? 1
        let pad: Double = max(0.5, (hi - lo) * 0.6)
        return Chart {
            ForEach(b) { x in
                LineMark(x: .value("Gruppe", x.label), y: .value("Wert", x.value)).foregroundStyle(color.opacity(0.35))
                PointMark(x: .value("Gruppe", x.label), y: .value("Wert", x.value))
                    .foregroundStyle(x.highlight ? color : color.opacity(0.45))
                    .symbolSize(x.highlight ? 140 : 80)
                    .annotation(position: .top, spacing: 6) {
                        Text(x.text).font(.footnote.weight(x.highlight ? .semibold : .regular)).foregroundStyle(x.highlight ? Theme.text : Theme.muted)
                    }
            }
        }
        .chartYScale(domain: (lo - pad * 0.5)...(hi + pad))
        .chartYAxis(.hidden)
        .chartXAxis { AxisMarks { _ in AxisValueLabel().font(.caption).foregroundStyle(Theme.muted) } }
        .frame(height: height)
    }

    private func line(_ p: [Point], _ band: ClosedRange<Double>?) -> some View {
        let v = p.map(\.value)
        let lo: Double = min(v.min() ?? 0, band?.lowerBound ?? .infinity)
        let hi: Double = max(v.max() ?? 1, band?.upperBound ?? -.infinity)
        let pad: Double = max(0.2, (hi - lo) * 0.12)
        return Chart {
            if let band, let a = p.first?.date, let b = p.last?.date {
                RectangleMark(xStart: .value("Von", a), xEnd: .value("Bis", b),
                              yStart: .value("Unten", band.lowerBound), yEnd: .value("Oben", band.upperBound))
                    .foregroundStyle(Theme.good.opacity(0.12))
            }
            ForEach(p) { x in
                LineMark(x: .value("Tag", x.date), y: .value("Wert", x.value))
                    .interpolationMethod(.monotone).foregroundStyle(color)
                    .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round))
            }
            if let l = p.last {
                PointMark(x: .value("Tag", l.date), y: .value("Wert", l.value)).foregroundStyle(color).symbolSize(50)
            }
        }
        .chartYScale(domain: (lo - pad)...(hi + pad))
        .chartYAxis { AxisMarks(position: .trailing, values: .automatic(desiredCount: 3)) { _ in AxisGridLine(); AxisValueLabel() } }
        .chartXAxis { AxisMarks(values: .automatic(desiredCount: 4)) { _ in AxisValueLabel(format: .dateTime.day().month(.abbreviated).locale(Fmt.de)) } }
        .frame(height: height)
    }
}

/// Eine Erkenntnis als Karte mit Bild
struct FindingCard: View {
    let finding: Finding

    var body: some View {
        NavigationLink { FindingDetailView(finding: finding) } label: {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 6) {
                    Image(systemName: finding.area.icon).font(.footnote.weight(.semibold))
                    Text(finding.area.rawValue).font(.footnote.weight(.semibold))
                    Spacer()
                    Chevron()
                }
                .foregroundStyle(finding.area.color)
                Text(finding.title).font(.headline).foregroundStyle(Theme.text).multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                if let c = finding.chart {
                    FindingChartView(chart: c, color: finding.area.color, height: 110)
                }
                if let a = finding.action {
                    Text(a).font(.subheadline).foregroundStyle(Theme.muted).multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(CardBackground())
        }
        .buttonStyle(.press)
    }
}

struct FindingsView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let all = model.findings
        List {
            section("Jetzt wichtig", all.filter { $0.tone == .alarm || $0.tone == .act })
            section("Deine Muster", all.filter { $0.tone == .pattern })
            section("Läuft gut", all.filter { $0.tone == .good })
            if all.isEmpty {
                ContentUnavailableView("Noch keine Erkenntnisse", systemImage: "lightbulb",
                                       description: Text("Die App braucht ein bis zwei Wochen Daten, für persönliche Muster etwa vier."))
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle("Erkenntnisse")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                InfoButton(title: "So entstehen Erkenntnisse", text: """
                Die App prüft jeden Tag feste Regeln aus Studien, zum Beispiel wie stark ein langer Lauf wachsen darf.

                Dazu sucht sie Muster in deinen eigenen Daten, etwa ob späte Nächte deine HRV drücken. Ein Muster erscheint nur, wenn es nach Abzug von Trends und nach Korrektur für die Zahl der Vergleiche übrig bleibt.

                Muster zeigen Zusammenhänge. Ob das eine das andere verursacht, kannst nur du testen: eine Woche ändern, dann vergleichen.
                """)
            }
        }
    }

    @ViewBuilder private func section(_ title: String, _ items: [Finding]) -> some View {
        if !items.isEmpty {
            Section(title) {
                ForEach(items) { f in
                    NavigationLink { FindingDetailView(finding: f) } label: {
                        HStack(spacing: 12) {
                            IconTile(icon: f.area.icon, color: f.area.color)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(f.title).font(.body)
                                Text(f.area.rawValue).font(.footnote).foregroundStyle(Theme.muted)
                            }
                        }
                        .padding(.vertical, 2)
                    }
                }
            }
        }
    }
}

struct FindingDetailView: View {
    let finding: Finding

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 8) {
                    Text(finding.title).font(.title2.weight(.semibold)).fixedSize(horizontal: false, vertical: true)
                    Text(finding.text).font(.body).foregroundStyle(Theme.muted).fixedSize(horizontal: false, vertical: true)
                }
                .padding(.horizontal, 4)
                if let c = finding.chart {
                    Card {
                        VStack(alignment: .leading, spacing: 14) {
                            Text(finding.chartTitle).font(.footnote).foregroundStyle(Theme.muted)
                            FindingChartView(chart: c, color: finding.area.color, height: 180)
                        }
                    }
                }
                if let a = finding.action {
                    Card {
                        HStack(alignment: .firstTextBaseline, spacing: 12) {
                            Image(systemName: "arrow.right.circle.fill").foregroundStyle(Theme.accent)
                            VStack(alignment: .leading, spacing: 4) {
                                Text("Was du tun kannst").font(.headline)
                                Text(a).font(.body).foregroundStyle(Theme.text).fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }
                }
                VStack(alignment: .leading, spacing: 10) {
                    fact("Sicherheit", finding.certainty.rawValue)
                    fact("Berechnung", finding.basis)
                    if let s = finding.source { fact("Grundlage", s) }
                }
                .padding(.horizontal, 4)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
        }
        .screenBackground()
        .navigationTitle(finding.area.rawValue)
        .navigationBarTitleDisplayMode(.inline)
    }

    private func fact(_ title: String, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(title).font(.footnote.weight(.semibold))
            Text(text).font(.footnote).foregroundStyle(Theme.muted).fixedSize(horizontal: false, vertical: true)
        }
    }
}
