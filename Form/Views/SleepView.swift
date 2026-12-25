import SwiftUI
import Charts
import HealthKit

/// Eine Nacht: Schluss, Phasen, Regelmäßigkeit
struct SleepView: View {
    @Environment(AppModel.self) private var model
    @State private var index: Int? = nil
    @State private var heart: [HRPoint] = []
    /// Startet auf der Nacht vor diesem Tag, ohne Angabe auf der letzten
    var day: Date? = nil

    private var nights: [SleepNight] { model.nights }
    private var current: Int {
        index ?? day.flatMap { d in nights.lastIndex { Calendar.current.isDate($0.wakeDay, inSameDayAs: d) } } ?? max(0, nights.count - 1)
    }
    private var night: SleepNight? { nights.indices.contains(current) ? nights[current] : nil }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if let n = night {
                    header(n)
                    summary(n)
                    stages(n)
                    if !heart.isEmpty { heartCard }
                    regularity
                    RowGroup {
                        NavigationLink { SleepPlanView() } label: {
                            ListRow(icon: "alarm.fill", color: Theme.sleep, title: "Plan für heute Nacht", value: model.sleepPlan.map { Fmt.time($0.bedtime) })
                        }
                        NavigationLink { MetricDetailView(kind: .sleep) } label: { ListRow(icon: "chart.bar.fill", color: Theme.sleep, title: "Verlauf") }
                        NavigationLink { VitalsView() } label: { ListRow(icon: "waveform.path.ecg", color: Theme.heart, title: "Vitalwerte der Nacht") }
                    }
                    .buttonStyle(.press)
                } else {
                    ContentUnavailableView("Keine Schlafdaten", systemImage: "bed.double", description: Text("Trag die Watch eine Nacht lang."))
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
        }
        .screenBackground()
        .navigationTitle("Schlaf")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                InfoButton(title: "Schlaf", text: """
                Dein Bedarf besteht aus dem Grundbedarf, einem Zuschlag für die Belastung des Tages und einem Teil der Schlafschuld.

                Tiefschlaf liegt bei Erwachsenen meist zwischen 13 und 25 %, REM zwischen 18 und 28 %. Die Watch schätzt die Phasen aus Bewegung und Puls. Einzelne Nächte sind ungenau, der Wochenschnitt ist brauchbar.

                Regelmäßigkeit (Sleep Regularity Index) sagt, wie oft du zur selben Uhrzeit im selben Zustand bist wie am Tag davor. 100 ist perfekt.
                """)
            }
        }
        .task(id: night?.id) { await loadHeart() }
    }

    private func header(_ n: SleepNight) -> some View {
        HStack {
            Button { index = max(0, current - 1) } label: { Image(systemName: "chevron.left").frame(width: 44, height: 36) }
                .disabled(current == 0).accessibilityLabel("Vorherige Nacht")
            Spacer()
            Text(Calendar.current.isDateInToday(n.wakeDay) ? "Letzte Nacht" : "Nacht auf " + Fmt.shortDay(n.wakeDay)).font(.headline)
            Spacer()
            Button { index = min(nights.count - 1, current + 1) } label: { Image(systemName: "chevron.right").frame(width: 44, height: 36) }
                .disabled(current >= nights.count - 1).accessibilityLabel("Nächste Nacht")
        }
        .font(.body.weight(.semibold))
    }

    private func summary(_ n: SleepNight) -> some View {
        let need: Double = Calendar.current.isDateInToday(n.wakeDay) ? model.needForLastNight : model.sleepBaseHours * 3600
        let diff: Double = n.asleep - need
        return VStack(alignment: .leading, spacing: 10) {
            BigValue(value: Fmt.hm(n.asleep), unit: "h", size: 48)
            Verdict(text: diff >= -600 ? "Dein Bedarf von \(Fmt.hm(need)) h ist gedeckt."
                        : diff >= -1800 ? "Dein Bedarf von \(Fmt.hm(need)) h ist fast gedeckt."
                        : "\(diff > -3600 ? "\(Int(-diff / 60)) min" : Fmt.hm(-diff) + " h") weniger als dein Bedarf von \(Fmt.hm(need)) h.",
                    color: diff >= -1800 ? Theme.good : diff > -5400 ? Theme.warn : Theme.bad)
        }
        .padding(.horizontal, 4)
    }

    private func stages(_ n: SleepNight) -> some View {
        Card {
            VStack(alignment: .leading, spacing: 14) {
                Text("\(Fmt.time(n.bedTime)) bis \(Fmt.time(n.end))").font(.subheadline.weight(.semibold))
                Chart(n.segments) { s in
                    RectangleMark(xStart: .value("Start", s.start), xEnd: .value("Ende", s.end), y: .value("Phase", s.stage.label))
                        .foregroundStyle(s.stage.color)
                        .cornerRadius(3)
                }
                .chartYScale(domain: ["Wach", "REM", "Kern", "Tief"])
                .chartXAxis {
                    AxisMarks(values: .stride(by: .hour, count: 2)) { _ in
                        AxisGridLine()
                        AxisValueLabel(format: .dateTime.hour(.twoDigits(amPM: .omitted)).locale(Fmt.de))
                    }
                }
                .frame(height: 150)
                if n.hasStages {
                    HStack(spacing: 0) {
                        ForEach([SleepStage.deep, .core, .rem, .awake]) { st in
                            VStack(alignment: .leading, spacing: 2) {
                                HStack(spacing: 5) {
                                    Circle().fill(st.color).frame(width: 8, height: 8)
                                    Text(st.label).font(.footnote).foregroundStyle(Theme.muted)
                                }
                                Text(Fmt.hm(n.time(st))).font(.subheadline.weight(.semibold)).monospacedDigit()
                                Text(st == .awake ? "\(n.awakenings.count)×" : "\(Int((n.time(st) / max(1, n.asleep) * 100).rounded())) %").font(.footnote).foregroundStyle(Theme.muted)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                } else {
                    Text("Diese Nacht wurde ohne Schlafphasen aufgezeichnet.").font(.footnote).foregroundStyle(Theme.muted)
                }
            }
        }
    }

    private var heartCard: some View {
        let v = heart.map(\.bpm)
        return Card {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("Puls im Schlaf").font(.subheadline.weight(.semibold))
                    Spacer()
                    Text("Tiefster \(Int(v.min() ?? 0)), Schnitt \(Int(Stats.mean(v) ?? 0)) bpm").font(.footnote).foregroundStyle(Theme.muted)
                }
                Chart(heart) { p in
                    LineMark(x: .value("Zeit", p.date), y: .value("Puls", p.bpm))
                        .interpolationMethod(.monotone).foregroundStyle(Theme.heart).lineStyle(StrokeStyle(lineWidth: 1.5))
                }
                .chartYScale(domain: .automatic(includesZero: false))
                .miniChart()
                .frame(height: 70)
            }
        }
    }

    private var regularity: some View {
        let recent = Array(model.nights.suffix(14))
        let sri = SleepRegularity.sri(model.nights)
        return Card {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .firstTextBaseline) {
                    Text("Regelmäßigkeit").font(.subheadline.weight(.semibold))
                    Spacer()
                    if let s = sri { Text("\(Fmt.num(s)) von 100").font(.subheadline.weight(.semibold)) }
                }
                Chart(recent) { n in
                    BarMark(x: .value("Nacht", n.wakeDay, unit: .day),
                            yStart: .value("Bett", Analytics.noonMinutes(n.bedTime)),
                            yEnd: .value("Auf", Analytics.noonMinutes(n.end)), width: .ratio(0.5))
                        .foregroundStyle(isWeekend(n.wakeDay) ? Theme.sleep.opacity(0.4) : Theme.sleep)
                        .cornerRadius(4)
                }
                .chartYScale(domain: .automatic(includesZero: false, reversed: true))
                .chartYAxis {
                    AxisMarks(position: .trailing, values: [660, 840, 1020, 1200]) { v in
                        AxisGridLine()
                        AxisValueLabel { Text(clockLabel(v.as(Double.self) ?? 0)) }
                    }
                }
                .chartXAxis(.hidden)
                .frame(height: 140)
                Text("14 Nächte, Wochenenden heller").font(.footnote).foregroundStyle(Theme.muted)
            }
        }
    }

    private func isWeekend(_ d: Date) -> Bool {
        let wd = Calendar.current.component(.weekday, from: Calendar.current.addDays(-1, to: d))
        return wd == 6 || wd == 7
    }

    private func clockLabel(_ noonMin: Double) -> String {
        let m = (Int(noonMin) + 12 * 60) % 1440
        return String(format: "%02d:%02d", m / 60, m % 60)
    }

    private func loadHeart() async {
        guard let n = night else { heart = []; return }
        if model.usingDemo { heart = DemoData.sleepHR(for: n); return }
        let samples = (try? await model.health.quantity(.heartRate, from: n.start, to: n.end)) ?? []
        heart = samples.map { HRPoint(date: $0.startDate, bpm: $0.quantity.doubleValue(for: HealthService.bpm)) }
    }
}

struct StatInline: View {
    let title: String
    let value: String

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(title).font(.footnote).foregroundStyle(Theme.muted).lineLimit(1).minimumScaleFactor(0.8)
            Text(value).font(.system(.title3, design: .rounded).weight(.semibold)).lineLimit(1).minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
