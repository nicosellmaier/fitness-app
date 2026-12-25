import SwiftUI
import Charts
import MapKit
import WorkoutKit

enum TrainingDest: Hashable { case running, strength }

/// Training: die Woche oben, darunter nur die Einheiten des gewählten Tages
struct TrainingView: View {
    @Environment(AppModel.self) private var model
    @Environment(DataStore.self) private var store
    /// Von außen gesetzt: 1 öffnet Laufen, 2 öffnet Kraft, 3 öffnet die laufende Einheit
    @AppStorage("trainingSeg") private var openSection = 0
    @State private var path: [TrainingDest] = []
    @State private var openSession = false
    @State private var day = Calendar.current.startOfDay(for: .now)

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if model.usingDemo { DemoBanner() }
                    if store.activeSession != nil { ActiveSessionRow { openSession = true } }
                    WeekStrip(day: $day)
                    DayUnits(day: day, openStrength: { path = [.strength] })
                    if store.data.plan != nil { weekTotal }
                    sections
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 24)
            }
            .screenBackground()
            .refreshable { await model.load() }
            .shotScroll()
            .navigationTitle("Training")
            .navigationDestination(for: TrainingDest.self) { d in
                switch d {
                case .running: RunningHomeView()
                case .strength: StrengthPageView()
                }
            }
            .onAppear { openRequested() }
            .onChange(of: openSection) { _, _ in openRequested() }
        }
        .fullScreenCover(isPresented: $openSession) { NavigationStack { SessionView() } }
    }

    private func openRequested() {
        guard openSection != 0 else { return }
        if openSection == 3 { path = []; openSession = store.activeSession != nil } else { path = [openSection == 2 ? .strength : .running] }
        openSection = 0
    }

    // MARK: Wochensumme

    private var weekTotal: some View {
        let cal = Calendar.current
        let ws = PlanGenerator.weekStart(.now), we = cal.addDays(7, to: ws)
        let runs = store.data.plan?.runs.filter { $0.date >= ws && $0.date < we } ?? []
        let paces = store.data.plan?.paces
        let planned: Double = runs.reduce(0) { $0 + (paces?.totalMeters($1.structure) ?? 0) / 1000 }
        let done: Double = model.workouts.filter { $0.start >= ws && $0.activity == .running }.compactMap(\.distance).reduce(0, +) / 1000
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Diese Woche gelaufen").font(.subheadline).foregroundStyle(Theme.muted)
                Spacer()
                Text("\(Fmt.num(done)) von \(Fmt.num(planned)) km").font(.subheadline.weight(.semibold)).monospacedDigit()
            }
            Bar(fraction: planned > 0 ? done / planned : 0, color: Theme.accent)
        }
        .padding(16)
        .background(CardBackground())
    }

    // MARK: Bereiche

    private var sections: some View {
        let plan = store.data.plan
        return RowGroup {
            Button { path = [.running] } label: {
                ListRow(icon: "figure.run", title: "Laufplan",
                        subtitle: plan.map { $0.settings.raceName.isEmpty ? $0.settings.distance.label : $0.settings.raceName } ?? "Vorlagen für 5 km bis Ultra",
                        value: plan.map { "\($0.weeksLeft) Wo." })
            }
            Button { path = [.strength] } label: {
                ListRow(icon: "dumbbell.fill", color: Theme.lift, title: "Kraft",
                        subtitle: store.data.routines.isEmpty ? "Programm wählen" : store.data.routines.prefix(3).map(\.name).joined(separator: ", "))
            }
            NavigationLink { MobilityListView() } label: {
                ListRow(icon: "figure.cooldown", color: Theme.good, title: "Mobility", subtitle: "Routinen mit Timer, 5 bis 10 Minuten")
            }
            NavigationLink { HistoryView() } label: {
                ListRow(icon: "clock.fill", color: Color(uiColor: .systemGray), title: "Verlauf", value: "\(model.workouts.count)")
            }
        }
        .buttonStyle(.press)
        .padding(.top, 8)
    }
}

/// Montag bis Sonntag: Symbol = was ansteht, grüner Haken = erledigt
struct WeekStrip: View {
    @Environment(AppModel.self) private var model
    @Environment(DataStore.self) private var store
    @Binding var day: Date

    var body: some View {
        let cal = Calendar.current
        let ws = PlanGenerator.weekStart(.now)
        HStack(spacing: 0) {
            ForEach(0..<7, id: \.self) { i in
                let d = cal.addDays(i, to: ws)
                let on = cal.isDate(d, inSameDayAs: day)
                Button { withAnimation(.snappy) { day = d } } label: {
                    VStack(spacing: 8) {
                        Text(d.formatted(Date.FormatStyle().weekday(.abbreviated).locale(Fmt.de)).replacingOccurrences(of: ".", with: ""))
                            .font(.footnote.weight(cal.isDateInToday(d) ? .semibold : .regular))
                            .foregroundStyle(cal.isDateInToday(d) ? Theme.accent : Theme.muted)
                        symbol(d)
                    }
                    .padding(.vertical, 10)
                    .frame(maxWidth: .infinity)
                    .background(on ? Theme.accent.opacity(0.1) : .clear, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                .buttonStyle(.press)
                .accessibilityLabel(Fmt.day(d))
            }
        }
        .padding(6)
        .background(CardBackground())
        .sensoryFeedback(.selection, trigger: day)
    }

    @ViewBuilder private func symbol(_ d: Date) -> some View {
        let u = DayPlan.make(d, store: store, model: model)
        ZStack {
            if u.done {
                Circle().fill(Theme.good)
                Image(systemName: "checkmark").font(.footnote.weight(.bold)).foregroundStyle(.white)
            } else if u.missed {
                Circle().strokeBorder(Theme.line, lineWidth: 1.5)
                Image(systemName: "minus").font(.footnote.weight(.semibold)).foregroundStyle(Theme.muted)
            } else if let icon = u.icon {
                Circle().fill(Theme.accent.opacity(0.14))
                Image(systemName: icon).font(.footnote.weight(.semibold)).foregroundStyle(Theme.accent)
            } else {
                Circle().fill(Theme.muted.opacity(0.35)).frame(width: 6, height: 6)
            }
        }
        .frame(width: 32, height: 32)
    }
}

/// Was an einem Tag geplant ist und was davon geschafft wurde
struct DayPlan {
    var run: PlannedRun?
    var strength = false
    var strengthDone: StrengthSession?
    var extra: [WorkoutItem] = []
    var past = false

    var done: Bool {
        let runOK = run == nil || run?.type == .rest || run?.status == .done
        let liftOK = !strength || strengthDone != nil
        let any = run?.status == .done || strengthDone != nil || (run == nil && !strength && !extra.isEmpty)
        return any && runOK && liftOK
    }
    var missed: Bool { past && !done && (strength || (run != nil && run?.type != .rest)) }
    var icon: String? {
        if let r = run, r.type != .rest, r.status != .done { return r.type.icon }
        return strength && strengthDone == nil ? "dumbbell.fill" : nil
    }

    static func make(_ d: Date, store: DataStore, model: AppModel) -> DayPlan {
        let cal = Calendar.current
        var u = DayPlan()
        u.past = d < cal.startOfDay(for: .now)
        u.run = store.data.plan?.run(on: d)
        u.strength = store.data.plan?.settings.strengthDays.contains(cal.component(.weekday, from: d)) ?? false
        u.strengthDone = store.data.sessions.last { cal.isDate($0.start, inSameDayAs: d) }
        u.extra = model.workouts.filter { cal.isDate($0.start, inSameDayAs: d) && $0.id != u.run?.workoutId }
        if u.strengthDone != nil { u.extra.removeAll { $0.kind == .strength } }
        return u
    }
}

/// Einheiten eines Tages mit genau einer Haupttaste
struct DayUnits: View {
    @Environment(AppModel.self) private var model
    @Environment(DataStore.self) private var store
    let day: Date
    let openStrength: () -> Void
    @State private var showWatch = false
    @State private var showSetup = false

    var body: some View {
        let u = DayPlan.make(day, store: store, model: model)
        VStack(alignment: .leading, spacing: 12) {
            Text(Calendar.current.isDateInToday(day) ? "Heute" : Fmt.day(day)).font(.title3.weight(.semibold)).padding(.horizontal, 4)
            if let r = u.run, r.type != .rest, let plan = store.data.plan { runCard(r, plan) }
            if let s = u.strengthDone {
                RowGroup {
                    NavigationLink { SessionDetailView(session: s) } label: {
                        ListRow(icon: "dumbbell.fill", color: Theme.lift, title: s.name, subtitle: "\(s.doneSets) Sätze, \(Fmt.num(s.volume / 1000, 1)) t", value: "✓", valueColor: Theme.good)
                    }
                }
                .buttonStyle(.press)
            } else if u.strength && !u.past {
                RowGroup {
                    Button(action: openStrength) { ListRow(icon: "dumbbell.fill", color: Theme.lift, title: "Krafttraining", subtitle: u.run == nil ? "Routine wählen und starten" : "Nach dem Lauf") }
                }
                .buttonStyle(.press)
            }
            if !u.extra.isEmpty {
                RowGroup { ForEach(u.extra) { w in NavigationLink { WorkoutDetailView(item: w) } label: { WorkoutRow(item: w) } } }.buttonStyle(.press)
            }
            if u.run == nil || u.run?.type == .rest, !u.strength, u.strengthDone == nil, u.extra.isEmpty {
                if store.data.plan == nil && !u.past {
                    RowGroup {
                        Button { showSetup = true } label: { ListRow(icon: "flag.checkered", title: "Laufplan erstellen", subtitle: "Ziel und Datum reichen") }
                    }
                    .buttonStyle(.press)
                } else {
                    RowGroup { ListRow(icon: "leaf.fill", color: Theme.good, title: u.past ? "Kein Training" : "Ruhetag", subtitle: u.past ? nil : "Erholung ist Teil des Plans", chevron: false) }
                }
            }
        }
        .sheet(isPresented: $showSetup) { PlanSetupView(existing: nil) }
    }

    private func runCard(_ r: PlannedRun, _ plan: TrainingPlan) -> some View {
        let today = Calendar.current.isDateInToday(day)
        return VStack(alignment: .leading, spacing: 14) {
            NavigationLink { RunDetailView(runId: r.id) } label: {
                HStack(spacing: 12) {
                    IconTile(icon: r.type.icon, color: r.type.color, size: 36)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(r.title).font(.headline).foregroundStyle(Theme.text).multilineTextAlignment(.leading)
                        Text(plan.brief(r)).font(.subheadline).foregroundStyle(Theme.muted)
                    }
                    Spacer(minLength: 4)
                    if r.status == .done { Image(systemName: "checkmark.circle.fill").foregroundStyle(Theme.good) }
                    Chevron()
                }
            }
            .buttonStyle(.press)
            if r.type.isQuality, !r.structure.isEmpty { StructureBar(structure: r.structure, paces: plan.paces, compact: true) }
            if let a = r.adjusted { Text("Angepasst: \(a)").font(.footnote).foregroundStyle(Theme.muted) }
            if today && r.status == .planned && !r.structure.isEmpty && WatchExport.isSupported {
                Button { showWatch = true } label: { Label("An Apple Watch senden", systemImage: "applewatch") }
                    .buttonStyle(.main)
                    .workoutPreview(WatchExport.workoutPlan(for: r, paces: plan.paces), isPresented: $showWatch)
            }
        }
        .padding(16)
        .background(CardBackground())
    }
}

/// Alle Einheiten aus Apple Health
struct HistoryView: View {
    @Environment(AppModel.self) private var model
    @State private var filter = 0

    var body: some View {
        let cal = Calendar.current
        let items = model.workouts.filter { filter == 0 || (filter == 1 ? $0.kind == .endurance : $0.kind == .strength) }
        let groups = Dictionary(grouping: items) { cal.dateInterval(of: .month, for: $0.start)?.start ?? $0.start }.sorted { $0.key > $1.key }
        List {
            Picker("Filter", selection: $filter) {
                Text("Alle").tag(0)
                Text("Ausdauer").tag(1)
                Text("Kraft").tag(2)
            }
            .pickerStyle(.segmented)
            .listRowBackground(Color.clear)
            .listRowInsets(EdgeInsets())
            ForEach(groups, id: \.key) { g in
                Section(g.key.formatted(Date.FormatStyle().month(.wide).year().locale(Fmt.de))) {
                    ForEach(g.value) { w in
                        NavigationLink { WorkoutDetailView(item: w) } label: {
                            HStack(spacing: 12) {
                                IconTile(icon: w.icon, color: w.kind.color)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(w.name)
                                    Text([Fmt.shortDay(w.start), w.distance.flatMap { $0 > 200 ? Fmt.km($0) : nil }, Fmt.clock(w.duration)].compactMap { $0 }.joined(separator: ", "))
                                        .font(.footnote).foregroundStyle(Theme.muted)
                                }
                            }
                        }
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
        .contentMargins(.top, 8, for: .scrollContent)
        .navigationTitle("Verlauf")
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// Laufen: Plan oder Vorlagen, als eigene Seite
struct RunningHomeView: View {
    @Environment(DataStore.self) private var store

    var body: some View {
        ScrollView {
            PlanOverview()
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
        }
        .screenBackground()
        .navigationTitle("Laufplan")
        .navigationBarTitleDisplayMode(.large)
    }
}

struct WorkoutDetailView: View {
    @Environment(AppModel.self) private var model
    let item: WorkoutItem
    @State private var detail: WorkoutDetail?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text(Fmt.day(item.start) + ", " + Fmt.time(item.start)).font(.subheadline).foregroundStyle(Theme.muted).padding(.horizontal, 4)
                if let d = detail, d.route.count > 1 { RouteMap(route: d.route) }
                stats
                comparison
                WorkoutNoteCard(item: item)
                if let d = detail {
                    if d.profile.count > 3 { profileCard(d) }
                    if !d.hr.isEmpty { hrCard(d) }
                    if d.zones.reduce(0, +) > 0 { zonesCard(d) }
                    if !d.splits.isEmpty { splitsCard(d) }
                    if d.power != nil || d.cadence != nil || d.groundContact != nil { dynamicsCard(d) }
                } else {
                    ProgressView().frame(maxWidth: .infinity).padding(30)
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 30)
        }
        .screenBackground()
        .navigationTitle(item.name)
        .navigationBarTitleDisplayMode(.inline)
        .task { detail = await model.health.detail(for: item, maxHR: model.maxHR) }
    }

    private var stats: some View {
        var tiles: [(String, String)] = []
        if let d = item.distance, d > 200 { tiles.append(("Distanz", Fmt.km(d))) }
        tiles.append(("Zeit", Fmt.clock(item.duration)))
        if let p = item.pace, item.kind == .endurance { tiles.append(("Tempo", Fmt.pace(p) + " /km")) }
        if let hr = item.avgHR { tiles.append(("Puls", "\(Int(hr)) bpm")) }
        if let mx = item.maxHR { tiles.append(("Höchster Puls", "\(Int(mx)) bpm")) }
        if let e = item.elevation, e > 1 { tiles.append(("Höhenmeter", "↑ \(Int(e)) m")) }
        if let k = item.energy { tiles.append(("Kalorien", "\(Int(k)) kcal")) }
        tiles.append(("Belastung", Fmt.num(Strain.workout(item, rhr: model.restingHR, maxHR: model.maxHR, female: model.female), 1)))
        return Card {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), alignment: .leading, spacing: 18) {
                ForEach(tiles, id: \.0) { t in StatInline(title: t.0, value: t.1) }
            }
        }
    }

    private func profileCard(_ d: WorkoutDetail) -> some View {
        let minAlt = (d.profile.map(\.altitude).min() ?? 0) - 3
        let maxAlt = (d.profile.map(\.altitude).max() ?? 0) + 3
        return Card {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("Höhenprofil").font(.subheadline.weight(.semibold))
                    Spacer()
                    Text("\(Int(minAlt + 3))–\(Int(maxAlt - 3)) m").font(.caption).foregroundStyle(Theme.muted)
                }
                Chart(d.profile) { p in
                    AreaMark(x: .value("km", p.distance / 1000), yStart: .value("min", minAlt), yEnd: .value("Höhe", p.altitude))
                        .foregroundStyle(Theme.accent.opacity(0.25))
                    LineMark(x: .value("km", p.distance / 1000), y: .value("Höhe", p.altitude))
                        .foregroundStyle(Theme.accent)
                }
                .chartYScale(domain: minAlt...maxAlt)
                .chartYAxis(.hidden)
                .frame(height: 100)
            }
        }
    }

    private func hrCard(_ d: WorkoutDetail) -> some View {
        Card {
            VStack(alignment: .leading, spacing: 10) {
                Text("Herzfrequenz").font(.subheadline.weight(.semibold))
                Chart(d.hr) { p in
                    LineMark(x: .value("Zeit", p.date), y: .value("Puls", p.bpm))
                        .foregroundStyle(Theme.heart)
                        .interpolationMethod(.monotone)
                }
                .chartYScale(domain: .automatic(includesZero: false))
                .chartXAxis(.hidden)
                .frame(height: 110)
            }
        }
    }

    private func zonesCard(_ d: WorkoutDetail) -> some View {
        let total = max(1, d.zones.reduce(0, +))
        let colors = [Theme.water, Theme.accent, Theme.good, Theme.food, Theme.heart]
        return Card {
            VStack(alignment: .leading, spacing: 9) {
                Text("Herzfrequenz-Zonen").font(.subheadline.weight(.semibold))
                ForEach(0..<5, id: \.self) { i in
                    HStack(spacing: 10) {
                        Text("Z\(i + 1)").font(.footnote.weight(.semibold)).foregroundStyle(Theme.muted).frame(width: 26, alignment: .leading)
                        Bar(fraction: d.zones[i] / total, color: colors[i], height: 10)
                        Text(Fmt.clock(d.zones[i])).font(.footnote.weight(.semibold)).frame(width: 52, alignment: .trailing)
                    }
                }
            }
        }
    }

    private func splitsCard(_ d: WorkoutDetail) -> some View {
        let paces = d.splits.map(\.pace)
        let fastest = paces.min() ?? 1, slowest = paces.max() ?? 1
        return Card {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("km").frame(width: 34, alignment: .leading)
                    Text("Pace")
                    Spacer()
                    Text("Puls").frame(width: 44, alignment: .trailing)
                    Text("Höhe").frame(width: 36, alignment: .trailing)
                }
                .font(.caption2.weight(.semibold)).foregroundStyle(Theme.muted)
                ForEach(d.splits) { s in
                    HStack(spacing: 8) {
                        Text(s.distance < 990 ? Fmt.num(Double(s.id - 1) + s.distance / 1000, 1) : "\(s.id)")
                            .font(.footnote.weight(.semibold)).frame(width: 34, alignment: .leading)
                        let f = slowest > fastest ? 1 - (s.pace - fastest) / (slowest - fastest) : 1
                        Bar(fraction: 0.45 + 0.55 * f, color: s.pace == fastest ? Theme.accent : Theme.accent.opacity(0.45), height: 8)
                        Text(Fmt.pace(s.pace)).font(.footnote.weight(.semibold)).frame(width: 40, alignment: .trailing)
                        Text(s.avgHR.map { "\(Int($0))" } ?? "–").font(.footnote).frame(width: 44, alignment: .trailing)
                        Text("+\(Int(s.gain))").font(.footnote).foregroundStyle(Theme.muted).frame(width: 36, alignment: .trailing)
                    }
                }
            }
        }
    }

    private func dynamicsCard(_ d: WorkoutDetail) -> some View {
        var tiles: [(String, String)] = []
        if let c = d.cadence { tiles.append(("Kadenz", "\(Int(c)) spm")) }
        if let p = d.power { tiles.append(("Laufleistung", "\(Int(p)) W")) }
        if let g = d.groundContact { tiles.append(("Bodenkontaktzeit", "\(Int(g)) ms")) }
        if let v = d.verticalOsc { tiles.append(("Vertikale Bewegung", Fmt.num(v, 1) + " cm")) }
        if let s = d.stride { tiles.append(("Schrittlänge", Fmt.num(s, 2) + " m")) }
        return Card {
            VStack(alignment: .leading, spacing: 12) {
                Text("Laufdynamik").font(.subheadline.weight(.semibold))
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], alignment: .leading, spacing: 12) {
                    ForEach(tiles, id: \.0) { t in StatInline(title: t.0, value: t.1) }
                }
            }
        }
    }

    @ViewBuilder private var comparison: some View {
        if item.activity == .running, let d = item.distance, let p = item.pace {
            let similar = model.workouts.filter {
                $0.id != item.id && $0.activity == .running && $0.start < item.start &&
                abs(($0.distance ?? 0) - d) < d * 0.08
            }
            if similar.count >= 2 {
                let avgPace = similar.compactMap(\.pace).reduce(0, +) / Double(similar.count)
                let diff = avgPace - p
                Verdict(text: abs(diff) < 4 ? "So schnell wie dein Schnitt aus \(similar.count) ähnlich langen Läufen."
                            : "\(Fmt.num(abs(diff))) s/km \(diff >= 0 ? "schneller" : "langsamer") als dein Schnitt aus \(similar.count) ähnlich langen Läufen.",
                        color: abs(diff) < 4 ? Theme.muted : diff >= 0 ? Theme.good : Theme.warn)
                    .padding(.horizontal, 4)
            }
        }
    }
}

struct RouteMap: View {
    let route: [CLLocation]

    var body: some View {
        let coords = route.map(\.coordinate)
        Map(initialPosition: .automatic, interactionModes: [.zoom, .pan]) {
            MapPolyline(coordinates: coords).stroke(Theme.accent, lineWidth: 4)
            Annotation("Start", coordinate: coords[0]) {
                Circle().fill(Theme.good).frame(width: 14, height: 14).overlay(Circle().stroke(Color.white, lineWidth: 3))
            }
            Annotation("Ziel", coordinate: coords[coords.count - 1]) {
                Circle().fill(Theme.bad).frame(width: 12, height: 12).overlay(Circle().stroke(Color.white, lineWidth: 3))
            }
        }
        .mapStyle(.standard(elevation: .flat, pointsOfInterest: .excludingAll))
        .frame(height: 280)
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
    }
}
