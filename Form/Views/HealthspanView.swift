import SwiftUI

struct HealthspanView: View {
    @Environment(AppModel.self) private var model
    @Environment(DataStore.self) private var store

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if let h = model.healthspan {
                    header(h)
                    SectionHeader("Was dein Alter bewegt")
                    RowGroup { ForEach(h.metrics.sorted { abs($0.years) > abs($1.years) }) { MetricYearsRow(metric: $0) } }
                    SectionHeader("Diese Woche")
                    WeeklyGoals()
                } else {
                    ContentUnavailableView("Noch kein Form-Alter", systemImage: "hourglass", description: Text("Dafür braucht die App mindestens 21 Tage Daten."))
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
        }
        .screenBackground()
        .navigationTitle("Form-Alter")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                InfoButton(title: "Form-Alter", text: """
                Jeder Faktor wird mit Daten aus großen Studien zur Sterblichkeit in ein Risiko übersetzt. Beispiel: 3,5 ml/kg/min mehr VO2max gehen mit 13 % weniger Risiko einher (Kodama 2009).

                Weil sich die Faktoren überlappen, wird die Summe um 40 % gekürzt. Das Sterberisiko von Erwachsenen verdoppelt sich etwa alle 8 Jahre, damit lässt sich das Risiko in Jahre umrechnen.

                Das Ergebnis ist eine Orientierung für dein Verhalten, keine medizinische Diagnose.
                """)
            }
        }
    }

    private func header(_ h: Healthspan) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            BigValue(value: Fmt.num(h.formAge, 1), unit: "Jahre", size: 48)
            Verdict(text: abs(h.delta) < 0.3 ? "Das entspricht deinem echten Alter." : "\(Fmt.num(abs(h.delta), 1)) Jahre \(h.delta < 0 ? "jünger" : "älter") als du bist.",
                    color: h.delta <= 0.3 ? Theme.good : Theme.warn)
            if let p = h.pace { Text(paceText(p)).font(.subheadline).foregroundStyle(Theme.muted).fixedSize(horizontal: false, vertical: true) }
            Card { AgeScale(age: h.chronological, form: h.formAge).frame(height: 44) }.padding(.top, 6)
        }
        .padding(.horizontal, 4)
    }

    private func paceText(_ p: Double) -> String {
        if p < 0.5 { return "Deine letzten 30 Tage sind deutlich besser als dein Halbjahresschnitt. Bleibst du so, wird dein Form-Alter jünger." }
        if p < 0.95 { return "Du alterst gerade langsamer als der Kalender. Die letzten 30 Tage ziehen dein Form-Alter nach unten." }
        if p <= 1.05 { return "Du alterst im Takt des Kalenders. Deine letzten 30 Tage entsprechen deinem Halbjahresschnitt." }
        return "Die letzten 30 Tage waren schwächer als dein Halbjahresschnitt. Schau unten, welcher Faktor gerade Jahre kostet."
    }

}

struct MetricYearsRow: View {
    let metric: HealthspanMetric
    @State private var open = false

    var body: some View {
        Button { withAnimation(.snappy) { open.toggle() } } label: {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(metric.name).font(.body).foregroundStyle(Theme.text)
                    Text(metric.value).font(.footnote).foregroundStyle(Theme.muted)
                    if open {
                        Text("Ziel \(metric.target). \(metric.tip)").font(.footnote).foregroundStyle(Theme.muted).multilineTextAlignment(.leading)
                            .fixedSize(horizontal: false, vertical: true).padding(.top, 2)
                    }
                }
                Spacer(minLength: 8)
                CenterBar(fraction: metric.years / 3, color: color).frame(width: 72, height: 6).padding(.top, 9)
                Text(yearsText).font(.subheadline.weight(.semibold)).foregroundStyle(color).monospacedDigit().frame(width: 52, alignment: .trailing).padding(.top, 2)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 11)
            .rowLine()
        }
        .buttonStyle(.press)
    }

    private var yearsText: String {
        abs(metric.years) < 0.05 ? "±0" : (metric.years < 0 ? "−" : "+") + Fmt.num(abs(metric.years), 1) + " J"
    }

    private var color: Color { metric.years < -0.05 ? Theme.good : metric.years > 0.05 ? Theme.warn : Theme.muted }
}

struct WeeklyGoals: View {
    @Environment(AppModel.self) private var model
    @Environment(DataStore.self) private var store

    var body: some View {
        let cal = Calendar.current
        let ws = PlanGenerator.weekStart(.now)
        let days = (0..<7).map { cal.addDays($0, to: ws) }.filter { $0 <= .now }
        let steps = days.compactMap { model.stepsByDay[$0] }
        let avgSteps: Double = steps.isEmpty ? 0 : steps.reduce(0, +) / Double(steps.count)
        let ex = days.compactMap { model.exerciseByDay[$0] }.reduce(0, +)
        let weekWorkouts = model.workouts.filter { $0.start >= ws }
        let vig = weekWorkouts.filter { $0.kind != .strength && ($0.avgHR ?? 0) >= 0.77 * model.maxHR }.reduce(0.0) { $0 + $1.duration / 60 }
        var strength = weekWorkouts.filter { $0.kind == .strength }.reduce(0.0) { $0 + $1.duration / 60 }
        let sDays = Set(weekWorkouts.filter { $0.kind == .strength }.map { cal.startOfDay(for: $0.start) })
        strength += store.data.sessions.filter { $0.start >= ws && !sDays.contains(cal.startOfDay(for: $0.start)) }
            .reduce(0.0) { $0 + (($1.end ?? $1.start).timeIntervalSince($1.start) / 60) }
        let nights = model.nights.filter { $0.wakeDay >= ws }
        let sleepH: Double = nights.isEmpty ? 0 : nights.map(\.asleep).reduce(0, +) / Double(nights.count) / 3600
        return RowGroup {
            GoalRow(icon: "figure.run", title: "Aktive Minuten", detail: "Intensive zählen doppelt", value: ex + vig, goal: 300, unit: "min")
            GoalRow(icon: "dumbbell.fill", title: "Krafttraining", detail: "30–60 min bringen am meisten", value: strength, goal: 60, unit: "min")
            GoalRow(icon: "figure.walk", title: "Schritte pro Tag", detail: "Durchschnitt dieser Woche", value: avgSteps, goal: 8000, unit: "")
            GoalRow(icon: "bed.double.fill", title: "Schlaf pro Nacht", detail: "Durchschnitt dieser Woche", value: sleepH, goal: 7.5, unit: "h", digits: 1)
        }
    }
}

struct GoalRow: View {
    let icon: String
    let title: String
    let detail: String
    let value: Double
    let goal: Double
    let unit: String
    var digits = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(title).font(.body)
                Spacer()
                Text("\(Fmt.num(value, digits)) von \(Fmt.num(goal, digits)) \(unit)").font(.subheadline).foregroundStyle(Theme.muted).monospacedDigit()
            }
            Bar(fraction: value / goal, color: value >= goal ? Theme.good : Theme.accent)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 13)
        .rowLine()
    }
}
