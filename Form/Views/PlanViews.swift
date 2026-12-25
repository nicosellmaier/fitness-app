import SwiftUI
import Charts
import WorkoutKit

// MARK: Laufplan-Vorlagen

struct PlanPresetList: View {
    @State private var showSetup = false
    @State private var presetChoice: RunPreset?

    var body: some View {
        empty
            .sheet(isPresented: $showSetup) { PlanSetupView(existing: nil) }
            .sheet(item: $presetChoice) { p in PlanSetupView(existing: nil, preset: p) }
    }

    private var empty: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Wähl eine Vorlage. Der Plan passt sich danach jeden Tag an Erholung, Leistung und verpasste Einheiten an.")
                .font(.subheadline).foregroundStyle(Theme.muted).padding(.horizontal, 4)
            RowGroup {
                ForEach(RunPreset.all) { p in
                    Button { presetChoice = p } label: { ListRow(icon: p.icon, title: p.title, subtitle: p.subtitle) }
                }
            }
            .buttonStyle(.press)
            Button("Eigenes Ziel festlegen") { showSetup = true }.buttonStyle(.soft)
        }
    }
}

// MARK: Planübersicht

struct PlanOverview: View {
    @Environment(DataStore.self) private var store
    @Environment(AppModel.self) private var model
    @State private var showSetup = false
    @State private var sending = false
    @State private var sendResult: String?
    @State private var confirmDelete = false
    @State private var showPause = false

    var body: some View {
        if let plan = store.data.plan {
            content(plan)
                .sheet(isPresented: $showSetup) { PlanSetupView(existing: plan.settings) }
        } else {
            PlanPresetList()
        }
    }

    @ViewBuilder private func content(_ plan: TrainingPlan) -> some View {
        let predicted = VDOT.raceTime(meters: plan.settings.distance.meters, vdot: plan.vdot)
        let today = Calendar.current.startOfDay(for: .now)
        VStack(alignment: .leading, spacing: 16) {
            goal(plan, predicted)
            if let p = store.data.planPausedUntil, p >= today {
                RowGroup {
                    Button { showPause = true } label: {
                        ListRow(icon: "pause.fill", color: Theme.warn, title: "Pausiert bis \(Fmt.shortDay(p))", subtitle: "Antippen zum Beenden")
                    }
                }
                .buttonStyle(.press)
            }
            if let last = plan.log.first(where: { !$0.text.hasPrefix("Plan erstellt") }), Calendar.current.dateComponents([.day], from: last.date, to: .now).day ?? 9 < 3 {
                Verdict(text: "Angepasst: \(last.text)", color: Theme.accent).padding(.horizontal, 4)
            }
            SectionHeader("Diese Woche")
            WeekList(plan: plan, weekStart: PlanGenerator.weekStart(today))
            RowGroup {
                NavigationLink { UpcomingWeeksView() } label: { ListRow(icon: "calendar", title: "Nächste Wochen", value: "\(plan.weeksLeft)") }
                NavigationLink { PacesView() } label: { ListRow(icon: "speedometer", title: "Deine Tempi", value: plan.paces.label(.easy)) }
                NavigationLink { RecordsView() } label: { ListRow(icon: "trophy.fill", color: Theme.food, title: "Bestzeiten") }
                NavigationLink { RaceDayView() } label: { ListRow(icon: "flag.checkered", color: Theme.good, title: "Wettkampftag") }
                NavigationLink { ShoesView() } label: { ListRow(icon: "shoe.fill", color: Color(uiColor: .systemGray), title: "Schuhe", value: shoeNote, valueColor: Theme.warn) }
            }
            .buttonStyle(.press)
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    if WatchExport.isSupported {
                        Button { send(plan) } label: { Label("Nächste 7 Tage auf die Watch", systemImage: "applewatch") }.disabled(sending)
                    }
                    Button { showSetup = true } label: { Label("Plan ändern", systemImage: "slider.horizontal.3") }
                    Button { showPause = true } label: { Label("Plan pausieren", systemImage: "pause") }
                    Button(role: .destructive) { confirmDelete = true } label: { Label("Plan löschen", systemImage: "trash") }
                } label: { Image(systemName: "ellipsis.circle") }
                    .accessibilityLabel("Plan verwalten")
            }
        }
        .sheet(isPresented: $showPause) { PlanPauseSheet() }
        .alert("Apple Watch", isPresented: Binding(get: { sendResult != nil }, set: { if !$0 { sendResult = nil } })) {
            Button("OK") { sendResult = nil }
        } message: { Text(sendResult ?? "") }
        .confirmationDialog("Plan wirklich löschen?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Löschen", role: .destructive) { store.update { $0.plan = nil } }
        }
    }

    private func goal(_ plan: TrainingPlan, _ predicted: Double) -> some View {
        Card {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(plan.settings.raceName.isEmpty ? plan.settings.distance.label : plan.settings.raceName).font(.headline)
                    Text("\(Fmt.day(plan.raceDay)), noch \(plan.weeksLeft) Wochen").font(.subheadline).foregroundStyle(Theme.muted)
                }
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 0) {
                        Text("Prognose").font(.footnote).foregroundStyle(Theme.muted)
                        BigValue(value: Fmt.clock(predicted), size: 30)
                    }
                    Spacer()
                    if let t = plan.settings.targetSeconds {
                        VStack(alignment: .trailing, spacing: 0) {
                            Text("Ziel").font(.footnote).foregroundStyle(Theme.muted)
                            BigValue(value: Fmt.clock(t), size: 30, color: predicted <= t ? Theme.good : Theme.text)
                        }
                    }
                }
                PhaseBar(plan: plan)
            }
        }
    }

    private func send(_ plan: TrainingPlan) {
        sending = true
        Task { @MainActor in
            let n = await WatchExport.scheduleWeek(plan)
            sendResult = n > 0 ? "\(n) Einheiten liegen jetzt in der Trainings-App deiner Watch." : "Das hat nicht geklappt. Erlaube den Zugriff in den iPhone-Einstellungen unter Form."
            sending = false
        }
    }

    private var shoeNote: String? {
        store.data.shoes.first { !$0.retired && store.shoeKm($0, workouts: model.workouts) >= $0.limitKm * 0.85 }.map { "\($0.name) fast durch" }
    }
}

struct UpcomingWeeksView: View {
    @Environment(DataStore.self) private var store

    var body: some View {
        ScrollView {
            if let plan = store.data.plan {
                VStack(alignment: .leading, spacing: 12) {
                    WeekVolume(plan: plan)
                    UpcomingWeeks(plan: plan)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
            }
        }
        .screenBackground()
        .navigationTitle("Nächste Wochen")
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// Kilometer pro Woche über den ganzen Plan
struct WeekVolume: View {
    let plan: TrainingPlan

    var body: some View {
        let cal = Calendar.current
        let paces = plan.paces
        let this = PlanGenerator.weekStart(.now)
        let groups = Dictionary(grouping: plan.runs) { PlanGenerator.weekStart($0.date) }
        let weeks: [Point] = groups.map { Point(date: $0.key, value: $0.value.reduce(0.0) { $0 + paces.totalMeters($1.structure) / 1000 }) }.sorted { $0.date < $1.date }
        Card {
            VStack(alignment: .leading, spacing: 12) {
                Text("Kilometer pro Woche").font(.subheadline.weight(.semibold))
                Chart(weeks) { w in
                    BarMark(x: .value("Woche", w.date, unit: .weekOfYear), y: .value("km", w.value), width: .ratio(0.65))
                        .foregroundStyle(cal.isDate(w.date, inSameDayAs: this) ? Theme.accent : Theme.accent.opacity(0.35))
                        .cornerRadius(3)
                }
                .chartYAxis { AxisMarks(position: .trailing, values: .automatic(desiredCount: 3)) }
                .chartXAxis { AxisMarks(values: .stride(by: .month)) { _ in AxisValueLabel(format: .dateTime.month(.abbreviated).locale(Fmt.de), centered: false) } }
                .frame(height: 140)
            }
        }
    }
}

struct PacesView: View {
    @Environment(DataStore.self) private var store

    var body: some View {
        List {
            if let plan = store.data.plan {
                Section {
                    ForEach([PaceZone.easy, .long, .marathon, .half, .tenK, .threshold, .interval, .race], id: \.self) { z in
                        LabeledContent(z.label, value: plan.paces.label(z)).monospacedDigit()
                    }
                } footer: {
                    Text("Berechnet aus deinem Form-Wert (VDOT \(Fmt.num(plan.vdot, 1))). Läufst du schneller oder langsamer als geplant, passt die App die Tempi an.")
                }
                if !plan.log.isEmpty {
                    Section("Anpassungen") {
                        ForEach(plan.log.prefix(12)) { e in
                            VStack(alignment: .leading, spacing: 2) {
                                Text(e.text)
                                Text(Fmt.shortDay(e.date)).font(.footnote).foregroundStyle(Theme.muted)
                            }
                        }
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle("Deine Tempi")
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct PhaseBar: View {
    let plan: TrainingPlan

    var body: some View {
        let total = max(1, plan.phases.reduce(0.0) { $0 + $1.end.timeIntervalSince($1.start) + 86400 })
        let now = Date.now
        VStack(alignment: .leading, spacing: 6) {
            GeometryReader { geo in
                HStack(spacing: 3) {
                    ForEach(plan.phases) { ph in
                        let len = ph.end.timeIntervalSince(ph.start) + 86400
                        let w = max(4, geo.size.width * len / total - 3)
                        let progress = min(1, max(0, now.timeIntervalSince(ph.start) / len))
                        ZStack(alignment: .leading) {
                            Capsule().fill(Theme.track)
                            Capsule().fill(Theme.accent).frame(width: w * progress)
                        }
                        .frame(width: w)
                    }
                }
            }
            .frame(height: 6)
            HStack(spacing: 3) {
                ForEach(plan.phases) { ph in
                    let isNow = now >= ph.start && now < Calendar.current.addDays(1, to: ph.end)
                    Text(ph.name).font(.caption.weight(isNow ? .semibold : .regular)).foregroundStyle(isNow ? Theme.text : Theme.muted)
                        .frame(maxWidth: .infinity, alignment: .leading).lineLimit(1).minimumScaleFactor(0.7)
                }
            }
        }
    }
}

struct WeekList: View {
    @Environment(DataStore.self) private var store
    let plan: TrainingPlan
    let weekStart: Date

    var body: some View {
        let cal = Calendar.current
        RowGroup {
            ForEach(0..<7, id: \.self) { i in
                let day = cal.addDays(i, to: weekStart)
                let strength = plan.settings.strengthDays.contains(cal.component(.weekday, from: day))
                if let run = plan.run(on: day) {
                    NavigationLink { RunDetailView(runId: run.id) } label: {
                        DayRow(day: day, title: run.title, subtitle: (run.status == .missed ? "Ausgelassen" : plan.brief(run)) + (strength ? ", danach Kraft" : ""),
                               status: run.status, active: run.type != .rest)
                    }
                } else {
                    DayRow(day: day, title: strength ? "Krafttraining" : "Ruhetag", subtitle: nil, status: nil, active: strength)
                }
            }
        }
        .buttonStyle(.press)
    }
}

struct DayRow: View {
    let day: Date
    let title: String
    let subtitle: String?
    let status: RunStatus?
    let active: Bool

    var body: some View {
        let today = Calendar.current.isDateInToday(day)
        let past = day < Calendar.current.startOfDay(for: .now)
        HStack(spacing: 14) {
            Text(day.formatted(Date.FormatStyle().weekday(.abbreviated).locale(Fmt.de)).replacingOccurrences(of: ".", with: ""))
                .font(.body.weight(today ? .semibold : .regular)).foregroundStyle(today ? Theme.accent : Theme.muted).frame(width: 30, alignment: .leading)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.body).foregroundStyle(active ? Theme.text : Theme.muted).multilineTextAlignment(.leading)
                if let subtitle { Text(subtitle).font(.footnote).foregroundStyle(Theme.muted).lineLimit(1) }
            }
            Spacer(minLength: 4)
            if status == .done { Image(systemName: "checkmark.circle.fill").foregroundStyle(Theme.good) }
            if status != nil { Chevron() }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .frame(minHeight: 48)
        .rowLine(inset: 60)
        .opacity(past && status != .done ? 0.55 : 1)
        .contentShape(Rectangle())
    }
}

struct UpcomingWeeks: View {
    let plan: TrainingPlan

    var body: some View {
        let cal = Calendar.current
        let paces = plan.paces
        let thisWeek = PlanGenerator.weekStart(.now)
        let weeks: [Date] = (1...max(1, min(plan.weeksLeft, 30))).map { cal.addDays(7 * $0, to: thisWeek) }.filter { $0 <= plan.raceDay }
        VStack(spacing: 8) {
            ForEach(weeks, id: \.self) { ws in
                let runs = plan.runs.filter { $0.date >= ws && $0.date < cal.addDays(7, to: ws) }
                let km = runs.reduce(0.0) { $0 + paces.totalMeters($1.structure) / 1000 }
                DisclosureGroup {
                    VStack(alignment: .leading, spacing: 6) {
                        ForEach(runs) { r in
                            NavigationLink { RunDetailView(runId: r.id) } label: {
                                HStack {
                                    Text(r.date.formatted(Date.FormatStyle().weekday(.abbreviated).locale(Fmt.de)))
                                        .font(.caption.weight(.semibold)).foregroundStyle(Theme.muted).frame(width: 30, alignment: .leading)
                                    Circle().fill(r.type.color).frame(width: 7, height: 7)
                                    Text(r.title).font(.footnote)
                                    Spacer()
                                    Image(systemName: "chevron.right").font(.caption2).foregroundStyle(Theme.muted)
                                }
                            }
                            .buttonStyle(.press)
                        }
                    }
                    .padding(.top, 8)
                } label: {
                    HStack {
                        Text("Woche ab \(Fmt.shortDay(ws))").font(.subheadline.weight(.semibold)).foregroundStyle(Theme.text)
                        Spacer()
                        Text(plan.phase(on: ws)?.name ?? "").font(.caption).foregroundStyle(Theme.muted)
                        Text("\(Fmt.num(km)) km").font(.subheadline.weight(.semibold)).foregroundStyle(Theme.text)
                    }
                }
                .padding(14)
                .background(CardBackground(radius: 18))
            }
        }
    }
}

// MARK: Einzelne Einheit

struct RunDetailView: View {
    @Environment(DataStore.self) private var store
    let runId: UUID
    @State private var showPreview = false
    @State private var authorized = false
    @State private var strides = false
    @AppStorage("treadmill") private var treadmill = false

    var body: some View {
        if let plan = store.data.plan, let run = plan.runs.first(where: { $0.id == runId }) {
            detail(plan, run)
        } else {
            Text("Einheit nicht gefunden").foregroundStyle(Theme.soft)
        }
    }

    private func detail(_ plan: TrainingPlan, _ run: PlannedRun) -> some View {
        let p = plan.paces
        let km = p.totalMeters(run.structure) / 1000
        let structure = strides ? run.structure.withStrides() : run.structure
        let nextQuality = plan.runs.first { $0.date > run.date && $0.date <= Calendar.current.addDays(2, to: run.date) && $0.type.isQuality }
        let canSend = run.status == .planned && !run.structure.isEmpty && run.type != .rest && WatchExport.isSupported
        return ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(Fmt.day(run.date)).font(.subheadline).foregroundStyle(Theme.muted)
                    Text(run.purpose).font(.body).fixedSize(horizontal: false, vertical: true)
                }
                .padding(.horizontal, 4)
                if let a = run.adjusted {
                    Verdict(text: a + (run.original.map { ". Geplant war: \($0.title)" } ?? ""), color: Theme.accent).padding(.horizontal, 4)
                }
                if run.status == .done { doneCard(run, p) }
                if !run.structure.isEmpty {
                    Card {
                        VStack(alignment: .leading, spacing: 16) {
                            HStack {
                                StatInline(title: "Distanz", value: Fmt.num(km, 1) + " km")
                                StatInline(title: "Dauer", value: Fmt.clock(p.totalSeconds(run.structure)))
                                StatInline(title: "Schnitt", value: km > 0 ? Fmt.pace(p.totalSeconds(run.structure) / km) + " /km" : "–")
                            }
                            StructureBar(structure: structure, paces: p)
                            StepList(structure: structure, paces: p)
                        }
                    }
                }
                if run.status == .planned && run.type != .rest && run.type != .cross { options(run, structure, p, nextQuality) }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
        }
        .screenBackground()
        .safeAreaInset(edge: .bottom) {
            if canSend {
                Button { showPreview = true } label: { Label("An Apple Watch senden", systemImage: "applewatch") }
                    .buttonStyle(.main).bottomBar()
            }
        }
        .navigationTitle(run.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if run.status != .done && run.type != .race {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Button {
                            store.update { d in
                                guard let i = d.plan?.runs.firstIndex(where: { $0.id == runId }) else { return }
                                d.plan?.runs[i].status = run.status == .missed ? .planned : .missed
                            }
                        } label: {
                            Label(run.status == .missed ? "Wieder einplanen" : "Auslassen", systemImage: run.status == .missed ? "arrow.uturn.backward" : "xmark")
                        }
                    } label: { Image(systemName: "ellipsis.circle") }
                }
            }
        }
        .workoutPreview(WatchExport.workoutPlan(for: strides ? stridesRun(run) : run, paces: p), isPresented: $showPreview)
    }

    private func options(_ run: PlannedRun, _ structure: RunStructure, _ p: Paces, _ nextQuality: PlannedRun?) -> some View {
        let zones = Array(Set(structure.blocks.map(\.work.zone) + [structure.warmup?.zone, structure.cooldown?.zone].compactMap { $0 })).sorted { $0.rawValue < $1.rawValue }
        return RowGroup {
            if run.type == .easy {
                toggle("Mit Steigerungen", nextQuality != nil ? "5 × 20 s flott, macht die Beine für morgen wach" : "5 × 20 s flott am Ende", $strides.animation(.snappy))
            }
            toggle("Auf dem Laufband", "Zeigt km/h, Steigung auf 1 % stellen", $treadmill.animation(.snappy))
            if treadmill {
                ForEach(zones, id: \.self) { z in
                    ListRow(title: z.label, value: Fmt.num(Treadmill.kmh(p.sec(z)), 1) + " km/h", valueColor: Theme.text, chevron: false)
                }
            }
        }
    }

    private func toggle(_ title: String, _ sub: String, _ on: Binding<Bool>) -> some View {
        Toggle(isOn: on) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                Text(sub).font(.footnote).foregroundStyle(Theme.muted)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .rowLine()
    }

    private func stridesRun(_ r: PlannedRun) -> PlannedRun {
        var x = r
        x.structure = r.structure.withStrides()
        x.title = r.title + " + Steigerungen"
        return x
    }

    private func doneCard(_ run: PlannedRun, _ p: Paces) -> some View {
        let m = run.actualMeters ?? 0, s = run.actualSeconds ?? 0
        let planPace = p.totalSeconds(run.structure) / max(0.1, p.totalMeters(run.structure) / 1000)
        let actPace = m > 0 ? s / (m / 1000) : 0
        return Card {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("Erledigt").font(.headline)
                    Spacer()
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(Theme.good)
                }
                HStack {
                    StatInline(title: "Distanz", value: Fmt.km(m))
                    StatInline(title: "Zeit", value: Fmt.clock(s))
                    StatInline(title: "Pace", value: Fmt.pace(actPace) + "/km")
                }
                if actPace > 0 {
                    let diff = actPace - planPace
                    Text(abs(diff) < 4 ? "Genau im Plan." : diff < 0 ? "\(Int(-diff)) s/km schneller als geplant." : "\(Int(diff)) s/km langsamer als geplant.")
                        .font(.footnote).foregroundStyle(Theme.soft)
                }
            }
        }
    }
}

struct StructureBar: View {
    let structure: RunStructure
    let paces: Paces
    var compact = false

    private struct Piece: Identifiable {
        let id = UUID()
        let seconds: Double
        let zone: PaceZone
    }

    var body: some View {
        var pieces: [Piece] = []
        if let w = structure.warmup { pieces.append(Piece(seconds: paces.seconds(w), zone: w.zone)) }
        for b in structure.blocks {
            for i in 0..<max(1, b.repeats) {
                pieces.append(Piece(seconds: paces.seconds(b.work), zone: b.work.zone))
                if let r = b.recovery, i < b.repeats - 1 { pieces.append(Piece(seconds: paces.seconds(r), zone: r.zone)) }
            }
        }
        if let c = structure.cooldown { pieces.append(Piece(seconds: paces.seconds(c), zone: c.zone)) }
        let total = max(1, pieces.reduce(0) { $0 + $1.seconds })
        let height: CGFloat = compact ? 34 : 56
        return GeometryReader { geo in
            HStack(alignment: .bottom, spacing: 2) {
                ForEach(pieces) { pc in
                    RoundedRectangle(cornerRadius: 4)
                        .fill(pc.zone.color)
                        .frame(width: max(2, geo.size.width * pc.seconds / total - 2), height: pc.zone.isQuality ? height : height * 0.36)
                }
            }
            .frame(maxHeight: .infinity, alignment: .bottom)
        }
        .frame(height: height)
    }
}

struct StepList: View {
    let structure: RunStructure
    let paces: Paces

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let w = structure.warmup { row("Einlaufen " + amount(w), w, repeats: nil) }
            ForEach(Array(structure.blocks.enumerated()), id: \.offset) { _, b in
                if b.repeats > 1 {
                    row(amount(b.work) + " " + b.work.zone.label, b.work, repeats: b.repeats)
                    if let r = b.recovery { row("Pause: " + amount(r) + " traben", r, repeats: nil, isRecovery: true) }
                } else {
                    row(b.work.zone == .race || b.work.zone == .marathon ? "Tempoblock " + amount(b.work) : amount(b.work) + " " + b.work.zone.label, b.work, repeats: nil)
                }
            }
            if let c = structure.cooldown { row("Auslaufen " + amount(c), c, repeats: nil) }
        }
    }

    private func amount(_ s: Segment) -> String {
        if let m = s.meters { return PlanGenerator.distText(m) }
        if let t = s.seconds { return t < 60 ? "\(Int(t)) s" : "\(Fmt.num(t / 60)) min" }
        return ""
    }

    private func row(_ title: String, _ s: Segment, repeats: Int?, isRecovery: Bool = false) -> some View {
        HStack(spacing: 10) {
            RoundedRectangle(cornerRadius: 3).fill(s.zone.color).frame(width: 10, height: 10)
            VStack(alignment: .leading, spacing: 1) {
                Text(title.capitalizedFirst).font(.subheadline.weight(isRecovery ? .regular : .semibold))
                Text(paces.label(s.zone) + (s.meters != nil && s.zone.isQuality ? " · " + Fmt.clock(paces.seconds(s)) + " pro Wdh." : ""))
                    .font(.caption).foregroundStyle(Theme.muted)
            }
            Spacer()
            if let r = repeats { Text("\(r)×").font(.subheadline.weight(.semibold)).foregroundStyle(Theme.accent) }
        }
        .padding(.vertical, 9)
    }
}

// MARK: Plan erstellen

struct PlanSetupView: View {
    @Environment(DataStore.self) private var store
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let existing: PlanSettings?
    var preset: RunPreset? = nil
    @State private var s = PlanSettings()
    @State private var vdot: Double = 45
    @State private var useTarget = false
    @State private var targetH = 1
    @State private var targetM = 45
    @State private var recentDistance: RaceDistance = .tenK
    @State private var recentMin = 50
    @State private var recentSec = 0
    @State private var loaded = false

    private let weekdayNames = [(2, "Mo"), (3, "Di"), (4, "Mi"), (5, "Do"), (6, "Fr"), (7, "Sa"), (1, "So")]

    var body: some View {
        NavigationStack {
            SwiftUI.Form {
                if existing == nil {
                    Section {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                ForEach(RunPreset.all) { p in
                                    Button { withAnimation(.snappy) { apply(p) } } label: {
                                        Label(p.title, systemImage: p.icon).font(.footnote.weight(.semibold))
                                            .padding(.horizontal, 12).padding(.vertical, 9)
                                            .background(isActive(p) ? Theme.accent : Theme.card2, in: Capsule())
                                            .foregroundStyle(isActive(p) ? Theme.onAccent : Theme.text)
                                    }
                                    .buttonStyle(.press)
                                }
                            }
                            .padding(.vertical, 2)
                        }
                        .listRowInsets(EdgeInsets(top: 8, leading: 12, bottom: 8, trailing: 12))
                    } header: {
                        Text("Vorlage")
                    }
                }
                if s.beginner {
                    Section {
                        Label("8 Wochen mit drei Läufen pro Woche. Laufen und Gehen im Wechsel, die Laufabschnitte werden jede Woche länger. Am Ende stehen 5 km am Stück.", systemImage: "figure.walk.motion")
                            .font(.footnote)
                        Toggle("Einsteigerplan", isOn: $s.beginner)
                    } header: {
                        Text("Einsteiger")
                    }
                }
                Section("Ziel") {
                    Picker("Distanz", selection: $s.distance) {
                        ForEach(RaceDistance.allCases) { Text($0.label).tag($0) }
                    }
                    DatePicker("Datum", selection: $s.raceDate, in: Date.now..., displayedComponents: .date)
                        .environment(\.locale, Fmt.de)
                    TextField("Name des Wettkampfs (optional)", text: $s.raceName)
                    Toggle("Zielzeit festlegen", isOn: $useTarget)
                    if useTarget {
                        HStack {
                            Picker("Std", selection: $targetH) { ForEach(0..<8, id: \.self) { Text("\($0) h").tag($0) } }
                            Picker("Min", selection: $targetM) { ForEach(0..<60, id: \.self) { Text("\($0) min").tag($0) } }
                        }
                        .pickerStyle(.wheel)
                        .frame(height: 110)
                    }
                    let weeks = weeksUntil
                    if weeks < s.distance.minWeeks {
                        Label("Nur \(weeks) Wochen. Für \(s.distance.label) sind mindestens \(s.distance.minWeeks) ideal. Der Plan wird kompakter.", systemImage: "exclamationmark.triangle")
                            .font(.footnote).foregroundStyle(Theme.warn)
                    }
                }

                Section {
                    dayChips(selection: $s.runDays)
                    Picker("Langer Lauf am", selection: $s.longRunDay) {
                        ForEach(weekdayNames.filter { s.runDays.contains($0.0) }, id: \.0) { Text(longName($0.0)).tag($0.0) }
                    }
                } header: {
                    Text("Lauftage")
                } footer: {
                    Text("Mindestens 3 Lauftage. Bei 4 oder mehr kommt eine zweite Qualitätseinheit dazu.")
                }

                Section("Krafttage") {
                    dayChips(selection: $s.strengthDays)
                }

                Section {
                    Stepper("Aktuell \(Int(s.startWeeklyKm)) km pro Woche", value: $s.startWeeklyKm, in: 0...160, step: 1)
                    Stepper("Form-Wert \(Fmt.num(vdot, 1))", value: $vdot, in: 25...85, step: 0.5)
                    Text("Entspricht etwa 10 km in \(Fmt.clock(VDOT.raceTime(meters: 10000, vdot: vdot))) und Halbmarathon in \(Fmt.clock(VDOT.raceTime(meters: 21097.5, vdot: vdot))).")
                        .font(.footnote).foregroundStyle(Theme.soft)
                } header: {
                    Text("Deine Form")
                } footer: {
                    Text("Geschätzt aus deinen Läufen der letzten 8 Wochen und deiner VO2max. Wenn du einen aktuellen Wettkampf hast, trag ihn unten ein, das ist genauer.")
                }

                Section("Aktuelle Bestzeit (optional)") {
                    Picker("Distanz", selection: $recentDistance) {
                        ForEach([RaceDistance.fiveK, .tenK, .half, .marathon]) { Text($0.label).tag($0) }
                    }
                    HStack {
                        Picker("Min", selection: $recentMin) { ForEach(10..<300, id: \.self) { Text("\($0) min").tag($0) } }
                        Picker("Sek", selection: $recentSec) { ForEach(0..<60, id: \.self) { Text("\($0) s").tag($0) } }
                    }
                    .pickerStyle(.wheel)
                    .frame(height: 110)
                    Button("Form-Wert aus dieser Zeit übernehmen") {
                        vdot = (VDOT.from(meters: recentDistance.meters, seconds: Double(recentMin * 60 + recentSec)) * 2).rounded() / 2
                    }
                }
            }
            .navigationTitle(existing == nil ? "Plan erstellen" : "Plan ändern")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Abbrechen") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Erstellen") { create() }.disabled(s.runDays.count < 2)
                }
            }
            .onAppear(perform: setup)
        }
    }

    private func isActive(_ p: RunPreset) -> Bool {
        p.beginner ? s.beginner : (!s.beginner && s.distance == p.distance && s.runDays.sorted() == p.runDays.sorted())
    }

    private var weeksUntil: Int {
        max(0, Int((Calendar.current.startOfDay(for: s.raceDate).timeIntervalSince(Calendar.current.startOfDay(for: .now)) / 86400 / 7).rounded(.down)))
    }

    private func longName(_ wd: Int) -> String {
        ["", "Sonntag", "Montag", "Dienstag", "Mittwoch", "Donnerstag", "Freitag", "Samstag"][wd]
    }

    private func dayChips(selection: Binding<[Int]>) -> some View {
        HStack(spacing: 6) {
            ForEach(weekdayNames, id: \.0) { item in
                let wd = item.0
                let name = item.1
                let on = selection.wrappedValue.contains(wd)
                Button {
                    if on { selection.wrappedValue.removeAll { $0 == wd } } else { selection.wrappedValue.append(wd) }
                    if !s.runDays.contains(s.longRunDay), let last = PlanGenerator.mondayFirst.last(where: { s.runDays.contains($0) }) { s.longRunDay = last }
                } label: {
                    Text(name).font(.footnote.weight(.semibold)).frame(maxWidth: .infinity).padding(.vertical, 9)
                        .background(on ? Theme.accent : Theme.card2, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .foregroundStyle(on ? Theme.onAccent : Theme.text)
                }
                .buttonStyle(.press)
            }
        }
    }

    private func setup() {
        guard !loaded else { return }
        loaded = true
        if let e = existing {
            s = e
            vdot = store.data.plan?.vdot ?? e.startVDOT
            if let t = e.targetSeconds {
                useTarget = true
                targetH = Int(t) / 3600
                targetM = (Int(t) % 3600) / 60
            }
        } else {
            vdot = PlanGenerator.estimateVDOT(workouts: model.workouts, vo2max: model.vo2.last?.value)
            s.startWeeklyKm = max(10, PlanGenerator.recentWeeklyKm(workouts: model.workouts))
            s.startVDOT = vdot
            if let p = preset { apply(p) }
        }
    }

    private func apply(_ p: RunPreset) {
        let recent = PlanGenerator.recentWeeklyKm(workouts: model.workouts)
        s = p.settings()
        s.startWeeklyKm = p.beginner ? 0 : max(p.startKm, recent)
        if p.beginner { vdot = min(vdot, 32) }
        s.startVDOT = vdot
        useTarget = false
    }

    private func create() {
        var settings = s
        settings.targetSeconds = useTarget ? Double(targetH * 3600 + targetM * 60) : nil
        settings.startVDOT = vdot
        if !settings.runDays.contains(settings.longRunDay) { settings.longRunDay = PlanGenerator.mondayFirst.last { settings.runDays.contains($0) } ?? 1 }
        var plan = PlanGenerator.generate(settings: settings, vdot: vdot)
        PlanAdapter.adapt(&plan, workouts: model.workouts, recovery: model.recoveryToday, restrictions: store.restrictions)
        store.update { $0.plan = plan }
        WidgetBridge.update(model: model, store: store)
        dismiss()
    }
}
