import SwiftUI
import Charts

struct StressView: View {
    @Environment(AppModel.self) private var model
    @State private var breathing: BreathMode?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if let s = model.stressToday {
                    let v = s.current ?? s.average ?? 0
                    VStack(alignment: .leading, spacing: 8) {
                        BigValue(value: StressDay.label(v), size: 40)
                        Verdict(text: s.highMinutes >= 5 ? "Heute \(Fmt.num(s.highMinutes)) Minuten mit hohem Puls ohne Bewegung." : "Heute kaum Phasen mit hohem Puls in Ruhe.",
                                color: StressDay.color(v))
                    }
                    .padding(.horizontal, 4)
                    Card {
                        VStack(alignment: .leading, spacing: 12) {
                            Text(s.points.count < 3 ? "Heute noch keine Werte" : "Verlauf heute").font(.subheadline.weight(.semibold))
                            Chart(s.points) { p in
                                LineMark(x: .value("Zeit", p.date), y: .value("Stress", p.level))
                                    .foregroundStyle(Theme.lift).lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round)).interpolationMethod(.monotone)
                            }
                            .chartYScale(domain: 0...3)
                            .chartYAxis {
                                AxisMarks(position: .trailing, values: [0.5, 1.5, 2.5]) { x in
                                    AxisValueLabel { Text(["Ruhig", "Mittel", "Hoch"][min(2, Int(x.as(Double.self) ?? 0))]) }
                                }
                                AxisMarks(values: [1, 2]) { _ in AxisGridLine() }
                            }
                            .chartXAxis { AxisMarks(values: .stride(by: .hour, count: 4)) { _ in AxisValueLabel(format: .dateTime.hour(.twoDigits(amPM: .omitted)).locale(Fmt.de)) } }
                            .frame(height: 170)
                        }
                    }
                } else {
                    ContentUnavailableView("Noch zu wenig Pulsdaten", systemImage: "brain.head.profile", description: Text("Nach ein paar Tagen mit der Watch gibt es hier deinen Verlauf."))
                }
                SectionHeader("Runterkommen")
                RowGroup {
                    ForEach(BreathMode.allCases) { m in
                        Button { breathing = m } label: { ListRow(icon: m.icon, color: m.color, title: m.title, subtitle: m.subtitle) }
                    }
                }
                .buttonStyle(.press)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
        }
        .screenBackground()
        .navigationTitle("Stress")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                InfoButton(title: "Stress", text: """
                Die App vergleicht deinen Puls in Ruhe mit deinen letzten 14 Tagen. Null ist so ruhig wie in deinen entspanntesten Momenten\(model.stressToday.map { " (\(Fmt.num($0.calmHR)) bpm)" } ?? ""), drei so hoch wie in deinen angespanntesten\(model.stressToday.map { " (\(Fmt.num($0.highHR)) bpm)" } ?? "").

                Workouts, Schlaf und Phasen mit Schritten zählen nicht. Kaffee, Hitze und eine volle Mahlzeit heben den Puls auch ohne Stress.
                """)
            }
        }
        .fullScreenCover(item: $breathing) { m in BreathingView(mode: m) }
    }
}

// MARK: Atemübungen

enum BreathMode: String, CaseIterable, Identifiable {
    case sigh, resonance, box

    var id: String { rawValue }

    var title: String {
        switch self {
        case .sigh: return "Zyklisches Seufzen"
        case .resonance: return "Resonanzatmung"
        case .box: return "Box-Atmung"
        }
    }

    var subtitle: String {
        switch self {
        case .sigh: return "Doppelt ein, lang aus. Zum Beruhigen"
        case .resonance: return "6 Atemzüge pro Minute. Hebt die HRV"
        case .box: return "4 Sekunden je Phase. Zum Fokussieren"
        }
    }

    var icon: String {
        switch self {
        case .sigh: return "wind"
        case .resonance: return "waveform.path.ecg"
        case .box: return "square"
        }
    }

    var color: Color {
        switch self {
        case .sigh: return Theme.sleep
        case .resonance: return Theme.accent
        case .box: return Theme.lift
        }
    }

    /// Phasen: Name, Dauer in Sekunden, Zielgröße des Kreises
    var phases: [(String, Double, CGFloat)] {
        switch self {
        case .sigh: return [("Einatmen", 2.5, 0.85), ("Nochmal kurz ein", 1.0, 1.0), ("Lang ausatmen", 6.0, 0.35)]
        case .resonance: return [("Einatmen", 4.0, 1.0), ("Ausatmen", 6.0, 0.35)]
        case .box: return [("Einatmen", 4.0, 1.0), ("Halten", 4.0, 1.0), ("Ausatmen", 4.0, 0.35), ("Halten", 4.0, 0.35)]
        }
    }
}

struct BreathingView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(AppModel.self) private var model
    let mode: BreathMode
    @State private var minutes = 3
    @State private var running = false
    @State private var phase = ""
    @State private var scale: CGFloat = 0.35
    @State private var startedAt: Date?
    @State private var finished = false

    var body: some View {
        ZStack {
            Theme.bg.ignoresSafeArea()
            VStack(spacing: 24) {
                HStack {
                    Spacer()
                    Button { dismiss() } label: {
                        Image(systemName: "xmark").font(.headline).padding(12).background(Theme.card, in: Circle())
                    }
                    .foregroundStyle(Theme.text)
                }
                Text(mode.title).font(.title2.weight(.semibold))
                Spacer()
                ZStack {
                    Circle().fill(mode.color.opacity(0.12)).frame(width: 290, height: 290)
                    Circle().fill(mode.color.opacity(0.85)).frame(width: 290, height: 290).scaleEffect(scale)
                    Text(finished ? "Fertig" : running ? phase : "Bereit").font(.title3.weight(.semibold)).foregroundStyle(scale > 0.6 ? Theme.onAccent : Theme.text)
                }
                if running, let s = startedAt {
                    TimelineView(.periodic(from: .now, by: 1)) { ctx in
                        let left = max(0, Double(minutes * 60) - ctx.date.timeIntervalSince(s))
                        Text(Fmt.clock(left)).font(.title3.weight(.semibold)).monospacedDigit().foregroundStyle(Theme.soft)
                    }
                }
                Spacer()
                if !running {
                    if finished {
                        Text("Gespeichert als Achtsamkeitsminuten in Apple Health. Zwei bis drei Durchgänge pro Tag reichen.")
                            .font(.footnote).foregroundStyle(Theme.soft).multilineTextAlignment(.center)
                    }
                    Picker("Dauer", selection: $minutes) {
                        Text("1 min").tag(1)
                        Text("3 min").tag(3)
                        Text("5 min").tag(5)
                    }
                    .pickerStyle(.segmented)
                    Button(finished ? "Nochmal" : "Starten") { start() }.buttonStyle(.main(mode.color))
                    Text("Durch die Nase einatmen, durch den Mund ausatmen. Wird dir schwindelig, normal weiteratmen.")
                        .font(.caption).foregroundStyle(Theme.muted).multilineTextAlignment(.center)
                } else {
                    Button("Beenden") { running = false }.font(.headline).foregroundStyle(Theme.soft)
                }
            }
            .padding(24)
        }
    }

    private func start() {
        finished = false
        running = true
        let begin = Date.now
        startedAt = begin
        UIApplication.shared.isIdleTimerDisabled = true
        Task { @MainActor in
            let end = begin.addingTimeInterval(Double(minutes * 60))
            outer: while running && Date.now < end {
                for p in mode.phases {
                    guard running else { break outer }
                    phase = p.0
                    UIImpactFeedbackGenerator(style: p.2 > scale ? .soft : .light).impactOccurred()
                    withAnimation(.easeInOut(duration: p.1)) { scale = p.2 }
                    try? await Task.sleep(nanoseconds: UInt64(p.1 * 1_000_000_000))
                }
            }
            let completed = Date.now
            running = false
            UIApplication.shared.isIdleTimerDisabled = false
            withAnimation(.easeInOut(duration: 1)) { scale = 0.35 }
            if completed.timeIntervalSince(begin) >= 50 {
                finished = true
                UINotificationFeedbackGenerator().notificationOccurred(.success)
                if !model.usingDemo { await model.health.saveMindful(start: begin, end: completed) }
            }
        }
    }
}
