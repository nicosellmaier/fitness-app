import SwiftUI

@main
struct FormApp: App {
    @State private var model = AppModel()
    @State private var store = DataStore()
    @State private var timer = RestTimer()
    @AppStorage("look") private var look = AppLook.light

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(model)
                .environment(store)
                .environment(timer)
                .preferredColorScheme(look.scheme)
                .tint(Theme.accent)
        }
    }
}

private struct SwitchTabKey: EnvironmentKey {
    static let defaultValue: (Int) -> Void = { _ in }
}

extension EnvironmentValues {
    /// Wechselt den Tab der Haupt-Navigation
    var switchTab: (Int) -> Void {
        get { self[SwitchTabKey.self] }
        set { self[SwitchTabKey.self] = newValue }
    }
}

struct RootView: View {
    @Environment(AppModel.self) private var model
    @Environment(DataStore.self) private var store
    @Environment(RestTimer.self) private var timer
    @Environment(\.scenePhase) private var phase
    @State private var tab = UserDefaults.standard.integer(forKey: "startTab")
    @State private var briefing = false
    @State private var findingsTask: Task<Void, Never>?
    private let shot = UserDefaults.standard.string(forKey: "shot") ?? ""

    /// Neue Nutzer (z. B. ein zweites iPhone) füllen beim ersten Start ihr Profil aus
    private var needsProfile: Binding<Bool> {
        Binding(get: { model.loaded && !model.usingDemo && shot.isEmpty && !store.data.profileDone },
                set: { _ in })
    }

    var body: some View {
        Group {
            if model.needsAccess {
                OnboardingView()
            } else if shot == "sleep" {
                NavigationStack { SleepView() }
            } else if shot == "workout", let w = model.workouts.first(where: { $0.distance != nil }) {
                NavigationStack { WorkoutDetailView(item: w) }
            } else if shot == "injury" {
                NavigationStack { InjuryView() }
            } else if shot == "run", let r = store.data.plan?.runs.first(where: { $0.type == .intervals && $0.status == .planned }) {
                NavigationStack { RunDetailView(runId: r.id) }
            } else if shot == "session" || shot == "rest", store.activeSession != nil {
                NavigationStack { SessionView() }
                    .task {
                        guard shot == "rest", !timer.running else { return }
                        timer.start(seconds: 105, exercise: "Bankdrücken", nextSet: "Satz 3 von 3", target: "77,5 kg × 10", session: "Oberkörper")
                    }
            } else if shot == "healthspan" {
                NavigationStack { HealthspanView() }
            } else if shot == "stress" {
                NavigationStack { StressView() }
            } else if shot == "journal" {
                NavigationStack { JournalView(day: Calendar.current.addDays(-1, to: Calendar.current.startOfDay(for: .now))) }
            } else if shot == "coach" {
                CoachView()
            } else if shot == "sleepplan" {
                NavigationStack { SleepPlanView() }
            } else if shot == "strain" {
                NavigationStack { StrainDetailView() }
            } else if shot == "programs" {
                NavigationStack { ProgramLibraryView() }
            } else if shot == "program", let p = Presets.programs.first(where: { $0.id == "lower_focus" }) {
                NavigationStack { ProgramDetailView(program: p) }
            } else if shot == "c25k" {
                PlanSetupView(existing: nil, preset: RunPreset.all[0])
            } else if shot == "planpresets" {
                NavigationStack { ScrollView { PlanPresetList().padding(.horizontal, 16) }.screenBackground().navigationTitle("Laufplan") }
            } else if shot == "profile" {
                ProfileSetupView()
            } else if shot.hasPrefix("metric-"), let k = MetricKind(rawValue: String(shot.dropFirst(7))) {
                NavigationStack { MetricDetailView(kind: k) }
            } else if shot == "day" {
                NavigationStack { DayDetailView(day: .now) }
            } else if shot == "report" {
                NavigationStack { WeeklyReportView() }
            } else if shot == "records" {
                NavigationStack { RecordsView() }
            } else if shot == "raceday" {
                NavigationStack { RaceDayView() }
            } else if shot == "cycle" {
                NavigationStack { CycleView() }
            } else if shot == "mobility" {
                NavigationStack { MobilityListView() }
            } else if shot == "vitals" {
                NavigationStack { VitalsView() }
            } else if shot == "export" {
                NavigationStack { ExportView() }
            } else if shot == "me" {
                ProfileView()
            } else if shot == "findings" {
                NavigationStack { FindingsView() }
            } else if shot.hasPrefix("finding-"), let f = model.findings.first(where: { $0.id.hasPrefix(String(shot.dropFirst(8))) }) {
                NavigationStack { FindingDetailView(finding: f) }
            } else if shot == "willkommen" {
                OnboardingView()
            } else if shot == "routine", let r = store.data.routines.first {
                NavigationStack { RoutineView(routineId: r.id) }
            } else if shot == "meal" {
                NavigationStack { MealView(meal: .breakfast, day: .now) }
            } else if shot == "metrics" {
                NavigationStack { AllMetricsView() }
            } else if shot == "target" {
                NavigationStack { TargetView(targets: store.nutritionTargets(model: model, day: .now)) }
            } else if shot == "weeks" {
                NavigationStack { UpcomingWeeksView() }
            } else if shot == "muscles" {
                NavigationStack { MuscleVolumeView() }
            } else if shot == "running" {
                NavigationStack { RunningHomeView() }
            } else if shot == "strength" {
                NavigationStack { StrengthPageView() }
            } else if shot == "history" {
                NavigationStack { HistoryView() }
            } else if shot == "summary", let s = store.data.sessions.last {
                NavigationStack { SessionDetailView(session: s) }
            } else if shot == "widgets" || shot == "widgets2" {
                NavigationStack { WidgetGallery(page: shot == "widgets" ? 0 : 1) }
            } else {
                TabView(selection: $tab) {
                    TodayView().tabItem { Label("Heute", systemImage: "sun.max.fill") }.tag(0)
                    TrainingView().tabItem { Label("Training", systemImage: "figure.run") }.tag(1)
                    NutritionView().tabItem { Label("Ernährung", systemImage: "fork.knife") }.tag(2)
                    HealthView().tabItem { Label("Körper", systemImage: "heart.fill") }.tag(3)
                }
                .sensoryFeedback(.selection, trigger: tab)
                .environment(\.switchTab, { tab = $0 })
                .sheet(isPresented: needsProfile) { ProfileSetupView() }
                .sheet(isPresented: $briefing) { CoachView(initialPrompt: "Gib mir mein Tagesbriefing") }
            }
        }
        .task { await refresh() }
        .onChange(of: phase) { _, newPhase in
            if newPhase == .active {
                store.reloadIfChanged()
                handlePending()
                if model.loaded { Task { await refresh() } }
            }
        }
        .onChange(of: store.data.injuries) { _, _ in afterChange() }
        .onChange(of: store.data.illness) { _, _ in afterChange() }
        .onChange(of: store.data.sessions.count) { _, _ in syncModel(); findingsSoon() }
        .onChange(of: store.data.profile) { _, _ in syncModel(); findingsSoon() }
        .onChange(of: store.data.entries.count) { _, _ in findingsSoon() }
        .onChange(of: store.data.weightLog) { _, _ in findingsSoon() }
        .onChange(of: store.data.journal) { _, _ in findingsSoon() }
        .onChange(of: store.data.sleepPrefs) { _, _ in afterChange() }
        .onChange(of: store.data.profile.bedtimeReminder) { _, _ in afterChange() }
        .onChange(of: store.data.reminders) { _, _ in afterChange() }
        .onChange(of: store.data.planPausedUntil) { _, _ in afterChange() }
    }

    /// Mehrere Eingaben hintereinander lösen nur eine Auswertung aus
    private func findingsSoon() {
        findingsTask?.cancel()
        findingsTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 800_000_000)
            if !Task.isCancelled { model.updateFindings(store: store) }
        }
    }

    /// Von Siri oder Kurzbefehlen angestoßen
    @MainActor
    private func handlePending() {
        let ud = UserDefaults.standard
        if ud.object(forKey: "pendingTab") != nil { tab = min(3, ud.integer(forKey: "pendingTab")); ud.removeObject(forKey: "pendingTab") }
        if let name = ud.string(forKey: "pendingRoutine") {
            ud.removeObject(forKey: "pendingRoutine")
            if store.activeSession == nil {
                let r = store.data.routines.first { $0.name.lowercased().contains(name.lowercased()) && !name.isEmpty } ?? store.data.routines.first
                if let r { store.activeSession = Strength.makeSession(from: r, sessions: store.data.sessions, restrictions: store.restrictions); store.saveActiveSession() }
            }
            tab = 1
        }
        if ud.bool(forKey: "pendingBriefing") { ud.removeObject(forKey: "pendingBriefing"); tab = 0; briefing = true }
    }

    /// Health-Daten laden, Plan live anpassen, Widgets und Erinnerungen aktualisieren
    @MainActor
    private func syncModel() {
        model.sessions = store.data.sessions
        model.sleepPrefs = store.data.sleepPrefs
        let wakeDay = SleepPlanner.nextWakeDay()
        if let r = store.data.plan?.run(on: wakeDay), r.status == .planned, r.type.isQuality || r.type == .long {
            model.hardTomorrow = r.title
        } else {
            model.hardTomorrow = nil
        }
        if !model.usingDemo {
            model.tomorrowEvent = store.data.sleepPrefs.useCalendar
                ? CalendarService.firstEvent(on: wakeDay, calendarIDs: store.data.sleepPrefs.calendarIDs) : nil
        }
        model.female = store.data.profile.sex == .female
        model.birthYear = store.data.profile.birthYear
    }

    @MainActor
    private func refresh() async {
        syncModel()
        await model.load()
        guard model.loaded, !model.needsAccess else { return }
        if UserDefaults.standard.bool(forKey: "seedDemo") { DemoSeed.seed(store: store, model: model, shot: shot) }
        afterChange()
    }

    @MainActor
    private func afterChange() {
        syncModel()
        if var plan = store.data.plan {
            let before = plan.log.count
            let snapshot = try? JSONEncoder().encode(plan.runs)
            PlanAdapter.adapt(&plan, workouts: model.workouts, recovery: model.recoveryToday, restrictions: store.restrictions,
                              hrvLow: model.hrvTrend?.state == .below, easeReason: model.cycleEaseReason,
                              pausedUntil: store.data.planPausedUntil)
            if plan.log.count != before || (try? JSONEncoder().encode(plan.runs)) != snapshot || plan.vdot != store.data.plan?.vdot {
                let p = plan
                store.update { $0.plan = p }
            }
        }
        model.updateFindings(store: store)
        WidgetBridge.update(model: model, store: store)
        Reminders.update(prefs: store.data.reminders, store: store)
        let plan = model.sleepPlan
        PlanReminders.update(plan: plan, prefs: store.data.sleepPrefs, bedtimeReminder: store.data.profile.bedtimeReminder,
                             need: model.needTonight.total)
        // Wecker automatisch auf den Plan stellen
        if store.data.sleepPrefs.autoAlarm, let p = plan, p.wake > .now, !model.usingDemo {
            if WakeAlarm.scheduledFor.map({ abs($0.timeIntervalSince(p.wake)) >= 60 }) ?? true {
                Task { @MainActor in _ = await WakeAlarm.set(p.wake) }
            }
        }
    }
}

struct OnboardingView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(spacing: 0) {
            Spacer()
            Text("Willkommen\nbei Form").font(.largeTitle.weight(.bold)).multilineTextAlignment(.center)
            VStack(alignment: .leading, spacing: 26) {
                point("bolt.heart.fill", Theme.good, "Zeigt, wie es dir geht", "Erholung, Schlaf und Belastung aus deiner Apple Watch.")
                point("lightbulb.fill", Theme.food, "Zieht eigene Schlüsse", "Findet Muster in deinen Daten und sagt dir, was sie bedeuten.")
                point("lock.fill", Theme.accent, "Bleibt bei dir", "Deine Daten liegen auf deinem iPhone.")
            }
            .padding(.top, 44)
            Spacer()
            Spacer()
            if let e = model.errorText { Text(e).font(.footnote).foregroundStyle(Theme.bad).padding(.bottom, 10) }
            Button("Mit Apple Health verbinden") { Task { await model.requestAccess() } }.buttonStyle(.main)
        }
        .padding(28)
        .background(Color(uiColor: .systemBackground).ignoresSafeArea())
    }

    private func point(_ icon: String, _ color: Color, _ title: String, _ text: String) -> some View {
        HStack(spacing: 16) {
            Image(systemName: icon).font(.system(size: 28)).foregroundStyle(color).frame(width: 40)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.headline)
                Text(text).font(.subheadline).foregroundStyle(Theme.muted).fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}
