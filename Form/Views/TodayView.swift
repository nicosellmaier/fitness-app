import SwiftUI

/// Heute beantwortet drei Fragen: Wie geht es mir? Was steht an? Was sollte ich wissen?
struct TodayView: View {
    @Environment(AppModel.self) private var model
    @Environment(DataStore.self) private var store
    @Environment(\.switchTab) private var switchTab
    @AppStorage("trainingSeg") private var trainingSeg = 0
    @State private var showProfile = false
    @State private var showPlanSetup = false
    @State private var coachPrompt: CoachPrompt?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if model.usingDemo { DemoBanner() }
                    verdict
                    rings
                    dayList
                    insight
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 24)
            }
            .screenBackground()
            .refreshable { await model.load() }
            .shotScroll()
            .navigationTitle("Heute")
            .toolbar {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button { coachPrompt = CoachPrompt(text: nil) } label: { Image(systemName: "sparkles") }
                        .accessibilityLabel("Coach")
                    Button { showProfile = true } label: { Image(systemName: "person.crop.circle") }
                        .accessibilityLabel("Profil und Einstellungen")
                }
            }
            .sheet(item: $coachPrompt) { p in CoachView(initialPrompt: p.text) }
            .sheet(isPresented: $showProfile) { ProfileView() }
            .sheet(isPresented: $showPlanSetup) { PlanSetupView(existing: nil) }
        }
    }

    // MARK: Schluss des Tages

    @ViewBuilder private var verdict: some View {
        if let v = model.verdict {
            VStack(alignment: .leading, spacing: 6) {
                Text(Fmt.day(.now)).font(.subheadline).foregroundStyle(Theme.muted)
                Text(v.title).font(.title2.weight(.semibold)).fixedSize(horizontal: false, vertical: true)
                Text(v.reason).font(.subheadline).foregroundStyle(Theme.muted).fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 4)
        }
    }

    // MARK: Drei Ringe

    private var rings: some View {
        let r = model.recoveryToday
        let n = model.lastNight
        let need = model.needForLastNight
        let target = Analytics.strainTarget(r)
        let strain = model.strainToday
        return HStack(alignment: .top, spacing: 8) {
            NavigationLink { DayDetailView(day: .now) } label: {
                ring("Erholung", r.map { "\($0.score)" } ?? "–", r.map { $0.score >= 67 ? "Hoch" : $0.score >= 34 ? "Mittel" : "Niedrig" } ?? "Keine Nacht",
                     Double(r?.score ?? 0) / 100, r?.color ?? Theme.muted)
            }
            .buttonStyle(.press)
            NavigationLink { SleepView() } label: {
                ring("Schlaf", n.map { Fmt.hm($0.asleep) } ?? "–", "von \(Fmt.hm(need)) h",
                     (n?.asleep ?? 0) / max(1, need), Theme.sleep)
            }
            .buttonStyle(.press)
            NavigationLink { StrainDetailView() } label: {
                ring("Belastung", Fmt.num(strain, 1), "Ziel \(Int(target.lowerBound))–\(Int(target.upperBound))",
                     strain / max(1, target.upperBound), Theme.load)
            }
            .buttonStyle(.press)
        }
        .padding(.vertical, 18)
        .padding(.horizontal, 12)
        .background(CardBackground())
    }

    private func ring(_ title: String, _ value: String, _ note: String, _ p: Double, _ color: Color) -> some View {
        VStack(spacing: 8) {
            ZStack {
                Ring(progress: p, color: color, lineWidth: 9)
                Text(value).font(.system(size: 22, weight: .semibold, design: .rounded)).contentTransition(.numericText())
                    .lineLimit(1).minimumScaleFactor(0.7).padding(.horizontal, 14)
            }
            .frame(width: 88, height: 88)
            VStack(spacing: 1) {
                Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.text)
                Text(note).font(.footnote).foregroundStyle(Theme.muted)
            }
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }

    // MARK: Dein Tag

    @ViewBuilder private var dayList: some View {
        let today = Calendar.current.startOfDay(for: .now)
        let yesterday = Calendar.current.addDays(-1, to: today)
        SectionHeader("Dein Tag")
        RowGroup {
            restrictionRow
            sessionRow
            trainingRows(today)
            foodRow(today)
            if let p = model.sleepPlan {
                NavigationLink { SleepPlanView() } label: {
                    ListRow(icon: "bed.double.fill", color: Theme.sleep, title: "Ins Bett um \(Fmt.time(p.bedtime))", subtitle: "Wecker \(Fmt.time(p.wake))")
                }
                .buttonStyle(.press)
            }
            if store.data.journal[JournalBehavior.key(yesterday)] == nil {
                NavigationLink { JournalView(day: yesterday) } label: {
                    ListRow(icon: "square.and.pencil", color: Color(uiColor: .systemGray), title: "Journal für gestern", subtitle: "30 Sekunden")
                }
                .buttonStyle(.press)
            }
            if let c = model.cycle {
                NavigationLink { CycleView() } label: {
                    ListRow(icon: "circle.dotted.circle", color: c.phase.color, title: "Zyklustag \(c.day)", subtitle: c.phase.label)
                }
                .buttonStyle(.press)
            }
        }
    }

    @ViewBuilder private var restrictionRow: some View {
        let r = store.restrictions
        if !r.isEmpty {
            NavigationLink { InjuryView() } label: {
                ListRow(icon: r.trainingPaused ? "cross.case.fill" : "bandage.fill", color: Theme.bad,
                        title: r.allReasons.joined(separator: ", "), subtitle: r.trainingPaused ? "Training pausiert" : "Plan ist angepasst")
            }
            .buttonStyle(.press)
        }
    }

    @ViewBuilder private var sessionRow: some View {
        if let s = store.activeSession {
            Button { trainingSeg = 3; switchTab(1) } label: {
                ListRow(icon: "timer", color: Theme.good, title: "\(s.name) läuft", subtitle: "\(s.doneSets) Sätze geschafft")
            }
            .buttonStyle(.press)
        }
    }

    @ViewBuilder private func trainingRows(_ today: Date) -> some View {
        if let plan = store.data.plan {
            let run = plan.run(on: today)
            let strengthDay = plan.settings.strengthDays.contains(Calendar.current.component(.weekday, from: today)) && store.restrictions.strengthAllowed
            if let run {
                NavigationLink { RunDetailView(runId: run.id) } label: {
                    ListRow(icon: run.type.icon, title: run.title, subtitle: plan.brief(run), value: run.status == .done ? "✓" : nil, valueColor: Theme.good)
                }
                .buttonStyle(.press)
            }
            if strengthDay && store.activeSession == nil {
                let done = store.data.sessions.contains { Calendar.current.isDateInToday($0.start) }
                Button { trainingSeg = 2; switchTab(1) } label: {
                    ListRow(icon: "dumbbell.fill", color: Theme.lift, title: "Krafttraining", subtitle: done ? "Erledigt" : run == nil ? "Routine wählen" : "Nach dem Lauf",
                            value: done ? "✓" : nil, valueColor: Theme.good)
                }
                .buttonStyle(.press)
            }
            if run == nil && !strengthDay {
                ListRow(icon: "leaf.fill", color: Theme.good, title: "Ruhetag", subtitle: "Erholung ist Teil des Plans", chevron: false)
            }
        } else {
            Button { showPlanSetup = true } label: {
                ListRow(icon: "flag.checkered", title: "Laufplan erstellen", subtitle: "Ziel und Datum reichen")
            }
            .buttonStyle(.press)
        }
    }

    private func foodRow(_ today: Date) -> some View {
        let m = Macros.sum(store.entries(on: today))
        let t = store.nutritionTargets(model: model, day: today)
        let left: Double = t.kcal - m.kcal
        return Button { switchTab(2) } label: {
            ListRow(icon: "fork.knife", color: Theme.food,
                    title: m.kcal > 0 ? (left >= 0 ? "Noch \(Fmt.num(left)) kcal" : "\(Fmt.num(-left)) kcal über dem Ziel") : "Ziel \(Fmt.num(t.kcal)) kcal",
                    subtitle: "Eiweiß \(Fmt.num(m.protein)) von \(Fmt.num(t.protein)) g")
        }
        .buttonStyle(.press)
    }

    // MARK: Erkenntnis

    @ViewBuilder private var insight: some View {
        if let f = model.findings.first {
            HStack(alignment: .firstTextBaseline) {
                Text("Erkenntnis").font(.title3.weight(.semibold))
                Spacer()
                if model.findings.count > 1 {
                    NavigationLink("Alle \(model.findings.count)") { FindingsView() }.font(.subheadline)
                }
            }
            .padding(.horizontal, 4)
            .padding(.top, 18)
            FindingCard(finding: f)
        }
    }
}

extension TrainingPlan {
    /// Eine Zeile zu einem geplanten oder erledigten Lauf
    func brief(_ r: PlannedRun) -> String {
        if r.status == .done, let m = r.actualMeters, let s = r.actualSeconds { return "\(Fmt.km(m)) in \(Fmt.clock(s))" }
        if r.type == .rest { return "Erholung" }
        if r.type == .cross { return "Rad, Schwimmen oder Crosstrainer" }
        let km: Double = paces.totalMeters(r.structure) / 1000
        guard km > 0 else { return r.type.label }
        // Steht die Distanz schon im Titel, nicht wiederholen
        var parts = r.title.contains("km") && !r.type.isQuality ? [] : [Fmt.num(km, 1) + " km"]
        parts.append("etwa \(Int((paces.totalSeconds(r.structure) / 60).rounded())) min")
        if let z = r.structure.blocks.first?.work.zone, !r.type.isQuality, z == .easy || z == .long { parts.append(paces.label(z)) }
        return parts.joined(separator: ", ").capitalizedFirst
    }
}

struct StageBar: View {
    let night: SleepNight

    var body: some View {
        GeometryReader { geo in
            let total = max(1, night.end.timeIntervalSince(night.start))
            HStack(spacing: 1) {
                ForEach(night.segments) { s in
                    Rectangle().fill(s.stage.color)
                        .frame(width: max(0.5, geo.size.width * s.duration / total - 1))
                }
            }
            .clipShape(Capsule())
        }
    }
}

struct WorkoutRow: View {
    let item: WorkoutItem

    var body: some View {
        HStack(spacing: 12) {
            IconTile(icon: item.icon, color: item.kind.color)
            VStack(alignment: .leading, spacing: 2) {
                Text(item.name).font(.body).foregroundStyle(Theme.text)
                Text(subtitle).font(.footnote).foregroundStyle(Theme.muted).lineLimit(1)
            }
            Spacer(minLength: 4)
            Chevron()
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 11)
        .rowLine(inset: 56)
        .contentShape(Rectangle())
    }

    private var subtitle: String {
        var parts = [Fmt.shortDay(item.start)]
        if let d = item.distance, d > 200 { parts.append(Fmt.km(d)) }
        parts.append(Fmt.clock(item.duration))
        if let p = item.pace, item.kind == .endurance { parts.append(Fmt.pace(p) + "/km") }
        return parts.joined(separator: " · ")
    }
}

struct CoachPrompt: Identifiable {
    let id = UUID()
    let text: String?
}
