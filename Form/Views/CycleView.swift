import SwiftUI
import Charts

struct CycleView: View {
    @Environment(AppModel.self) private var model
    @State private var logging = false
    @State private var logDay = Date()
    @State private var saved = false
    @State private var error: String?

    private let pink = Theme.load

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                if let c = model.cycle {
                    hero(c)
                    wheel(c)
                    historyCard(c)
                    correctionCard
                } else {
                    empty
                }
                logButton
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 30)
        }
        .screenBackground(pink)
        .navigationTitle("Zyklus")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                InfoButton(title: "Zyklus", text: """
                Erholung und Vitalwerte rechnen den Zykluseffekt auf Temperatur, Ruhepuls und HRV heraus. So gibt es in der Lutealphase keine Fehlalarme.

                In den letzten 3 Tagen vor der Periode und an Tag 1 und 2 entschärft die App harte Läufe, wenn die Erholung nicht sehr gut ist.

                Die Einträge kommen aus Apple Health oder von hier. Sie bleiben auf dem iPhone. Der Coach erfährt nur Zyklustag und Phase, wenn du ihn etwas fragst.
                """)
            }
        }
        .sheet(isPresented: $logging) { logSheet }
    }

    // MARK: Kopf

    private func hero(_ c: CycleState) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            BigValue(value: "Tag \(c.day)", unit: "von \(c.length)", size: 40)
            Verdict(text: c.phase.label + ". " + c.phase.training + ".", color: c.phase.color)
            Text(c.phase.body).font(.subheadline).foregroundStyle(Theme.muted).fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 4)
    }

    // MARK: Zyklusrad

    private struct Seg: Identifiable {
        let phase: CyclePhase
        let from: Int
        let to: Int
        var id: String { phase.rawValue }
        var count: Int { max(0, to - from + 1) }
    }

    private func segments(_ c: CycleState) -> [Seg] {
        let ov = c.length - 14
        return [Seg(phase: .menstrual, from: 1, to: c.periodDays),
                Seg(phase: .follicular, from: c.periodDays + 1, to: ov - 2),
                Seg(phase: .ovulation, from: ov - 1, to: ov + 1),
                Seg(phase: .luteal, from: ov + 2, to: c.length - 4),
                Seg(phase: .lateLuteal, from: c.length - 3, to: c.length)]
    }

    private func wheel(_ c: CycleState) -> some View {
        let segs = segments(c)
        let total = Double(c.length)
        let pos = Double(min(c.day, c.length) - 1)
        return Card {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    StatInline(title: "Nächste Periode", value: c.phase == .late ? "Überfällig" : "In \(c.daysToPeriod) Tagen")
                    StatInline(title: "Eisprung", value: c.ovulation > .now ? "Etwa \(Fmt.shortDay(c.ovulation))" : "Vorbei")
                }
                GeometryReader { geo in
                    let w: CGFloat = geo.size.width
                    ZStack(alignment: .leading) {
                        HStack(spacing: 2) {
                            ForEach(segs) { s in
                                let width: CGFloat = w * CGFloat(s.count) / CGFloat(total) - 2
                                RoundedRectangle(cornerRadius: 4).fill(s.phase.color.opacity(0.75))
                                    .frame(width: max(2, width))
                            }
                        }
                        Capsule().fill(Theme.text).frame(width: 3, height: 26)
                            .offset(x: w * CGFloat(pos / total) + w / CGFloat(total) / 2)
                    }
                }
                .frame(height: 18)
                HStack(spacing: 10) {
                    ForEach(segs) { s in
                        HStack(spacing: 4) {
                            Circle().fill(s.phase.color).frame(width: 7, height: 7)
                            Text(s.phase.short).font(.system(size: 10, weight: .semibold)).foregroundStyle(Theme.soft).lineLimit(1)
                        }
                    }
                }
            }
        }
    }

    // MARK: Korrektur

    @ViewBuilder private var correctionCard: some View {
        Card {
            VStack(alignment: .leading, spacing: 10) {
                Text("Dein Körper in der Lutealphase").font(.subheadline.weight(.semibold))
                if let k = model.cycleCorrection {
                    HStack {
                        StatInline(title: "Temperatur", value: "+" + Fmt.num(k.temp, 2) + " °C")
                        StatInline(title: "Ruhepuls", value: "+" + Fmt.num(k.rhr, 1) + " bpm")
                        StatInline(title: "HRV", value: Fmt.num(k.hrv, 1) + " ms")
                    }
                    Text("Gemessen über \(k.samples) Tage, verglichen mit deiner Follikelphase. Um diese Werte korrigiert die App Erholung und Monitor automatisch.")
                        .font(.caption).foregroundStyle(Theme.muted)
                } else {
                    Text("Nach etwa zwei vollständigen Zyklen mit Watch-Daten weiß die App, wie stark deine Werte in der zweiten Zyklushälfte steigen, und rechnet das heraus.")
                        .font(.footnote).foregroundStyle(Theme.soft)
                }
            }
        }
    }

    // MARK: Verlauf

    private func historyCard(_ c: CycleState) -> some View {
        let recs = Array(c.history.suffix(8).reversed())
        return Card {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("Letzte Zyklen").font(.subheadline.weight(.semibold))
                    Spacer()
                    if let sd = c.regularity {
                        Text(sd <= 2 ? "sehr regelmäßig" : sd <= 4 ? "regelmäßig" : "schwankend")
                            .font(.caption.weight(.semibold)).foregroundStyle(sd <= 4 ? Theme.good : Theme.warn)
                    }
                }
                Chart(recs.filter { $0.length != nil }) { r in
                    BarMark(x: .value("Start", Fmt.shortDay(r.start)), y: .value("Tage", r.length ?? 0))
                        .foregroundStyle(pink.opacity(0.8)).cornerRadius(4)
                        .annotation(position: .top) { Text("\(r.length ?? 0)").font(.system(size: 9, weight: .semibold)).foregroundStyle(Theme.soft) }
                    RuleMark(y: .value("Schnitt", c.length)).foregroundStyle(Theme.soft.opacity(0.5)).lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 4]))
                }
                .chartYScale(domain: 15...45)
                .chartXAxis { AxisMarks { _ in AxisValueLabel().font(.system(size: 9)) } }
                .frame(height: 130)
                ForEach(recs) { r in
                    HStack {
                        Text(Fmt.shortDay(r.start)).font(.subheadline)
                        Spacer()
                        Text("\(r.periodDays) Tage Periode").font(.caption).foregroundStyle(Theme.muted)
                        Text(r.length.map { "\($0) Tage" } ?? "läuft").font(.subheadline.weight(.semibold)).frame(minWidth: 60, alignment: .trailing)
                    }
                }
            }
        }
    }

    private var empty: some View {
        Card {
            VStack(alignment: .leading, spacing: 8) {
                Image(systemName: "circle.dotted.circle").font(.system(size: 30, weight: .semibold)).foregroundStyle(pink)
                Text("Noch keine Zyklusdaten").font(.title3.weight(.semibold))
                Text("Trag deine Periode unten ein oder in der Health-App. Nach dem ersten Eintrag zeigt die App Phase, Prognose und passt Erholung und Plan an.")
                    .font(.footnote).foregroundStyle(Theme.soft)
            }
        }
    }

    // MARK: Eintragen

    private var logButton: some View {
        Button("Periode eintragen") { logging = true }.buttonStyle(.main(pink))
    }

    private var logSheet: some View {
        NavigationStack {
            SwiftUI.Form {
                Section {
                    DatePicker("Erster Tag", selection: $logDay, in: ...Date.now, displayedComponents: .date)
                } footer: {
                    Text("Trägt den Tag als Zyklusbeginn in Apple Health ein. Weitere Blutungstage kannst du in der Health-App ergänzen, für die Phase reicht der erste Tag.")
                }
                if let error { Text(error).foregroundStyle(Theme.bad).font(.footnote) }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.bg.ignoresSafeArea())
            .navigationTitle("Periode eintragen")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Abbrechen") { logging = false } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Speichern") {
                        Task {
                            do {
                                if model.usingDemo {
                                    model.cycleRecords.append(CycleRecord(start: Calendar.current.startOfDay(for: logDay), length: nil, periodDays: 5))
                                } else {
                                    try await model.health.requestCycleWrite()
                                    try await model.health.logPeriod(day: logDay, cycleStart: true)
                                    await model.load()
                                }
                                logging = false
                            } catch { self.error = error.localizedDescription }
                        }
                    }
                }
            }
        }
        .presentationDetents([.medium])
    }
}
