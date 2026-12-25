import SwiftUI
import UIKit
import Charts

// MARK: Kraft: Routinen und Auswertung

struct StrengthPageView: View {
    @Environment(DataStore.self) private var store
    @State private var editing: Routine?
    @State private var openSession = false

    /// Am längsten nicht gemachte Routine zuerst
    private var routines: [Routine] {
        store.data.routines.enumerated().sorted { a, b in
            let x = lastDone(a.element) ?? .distantPast, y = lastDone(b.element) ?? .distantPast
            return x != y ? x < y : a.offset < b.offset
        }.map(\.element)
    }

    private func lastDone(_ r: Routine) -> Date? { store.data.sessions.filter { $0.routineId == r.id }.map(\.start).max() }

    var body: some View {
        let r = store.restrictions
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if store.activeSession != nil { ActiveSessionRow { openSession = true } }
                if !r.strengthAllowed || !r.blockedRegions.isEmpty {
                    RowGroup {
                        NavigationLink { InjuryView() } label: {
                            ListRow(icon: "bandage.fill", color: Theme.bad, title: r.strengthAllowed ? "Übungen werden ersetzt" : "Kraft ist pausiert",
                                    subtitle: r.allReasons.joined(separator: ", "))
                        }
                    }
                    .buttonStyle(.press)
                }
                if store.data.routines.isEmpty {
                    ContentUnavailableView("Noch keine Routine", systemImage: "dumbbell", description: Text("Starte mit einem fertigen Programm oder leg eine eigene an."))
                } else {
                    RowGroup {
                        ForEach(Array(routines.enumerated()), id: \.element.id) { i, routine in
                            NavigationLink { RoutineView(routineId: routine.id) } label: {
                                ListRow(icon: "dumbbell.fill", color: Theme.lift, title: routine.name, subtitle: subtitle(routine, first: i == 0))
                            }
                        }
                    }
                    .buttonStyle(.press)
                }
                RowGroup {
                    NavigationLink { ProgramLibraryView() } label: { ListRow(icon: "square.stack.fill", color: Theme.accent, title: "Fertige Programme", value: "\(Presets.programs.count)") }
                    if !store.data.sessions.isEmpty {
                        NavigationLink { ProgressListView() } label: { ListRow(icon: "chart.line.uptrend.xyaxis", color: Theme.good, title: "Fortschritt") }
                        NavigationLink { MuscleVolumeView() } label: { ListRow(icon: "figure.arms.open", color: Theme.load, title: "Sätze pro Muskel") }
                        NavigationLink { SessionListView() } label: { ListRow(icon: "clock.fill", color: Color(uiColor: .systemGray), title: "Vergangene Einheiten", value: "\(store.data.sessions.count)") }
                    }
                }
                .buttonStyle(.press)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
        }
        .screenBackground()
        .navigationTitle("Kraft")
        .navigationBarTitleDisplayMode(.large)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { editing = Routine(name: "", items: []) } label: { Image(systemName: "plus") }.accessibilityLabel("Neue Routine")
            }
        }
        .sheet(item: $editing) { r in RoutineEditor(routine: r) }
        .fullScreenCover(isPresented: $openSession) { NavigationStack { SessionView() } }
    }

    private func subtitle(_ r: Routine, first: Bool) -> String {
        let when = lastDone(r).map { d -> String in
            let n = Calendar.current.dateComponents([.day], from: Calendar.current.startOfDay(for: d), to: Calendar.current.startOfDay(for: .now)).day ?? 0
            return n == 0 ? "heute gemacht" : n == 1 ? "gestern gemacht" : "vor \(n) Tagen"
        } ?? "noch nie gemacht"
        return first && store.data.sessions.count > 0 ? "Als Nächstes dran, \(when)" : when.capitalizedFirst
    }
}

/// Laufende Einheit, überall gleich
struct ActiveSessionRow: View {
    @Environment(DataStore.self) private var store
    let open: () -> Void

    var body: some View {
        if let s = store.activeSession {
            RowGroup {
                Button(action: open) {
                    ListRow(icon: "timer", color: Theme.good, title: "\(s.name) läuft", subtitle: "\(s.doneSets) von \(s.exercises.reduce(0) { $0 + $1.sets.count }) Sätzen")
                }
                .buttonStyle(.press)
            }
        }
    }
}

/// Eine Routine ansehen und starten
struct RoutineView: View {
    @Environment(DataStore.self) private var store
    let routineId: UUID
    @State private var editing: Routine?
    @State private var openSession = false

    var body: some View {
        if let routine = store.data.routines.first(where: { $0.id == routineId }) {
            let plan = Strength.resolve(routine, restrictions: store.restrictions)
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text("\(routine.items.count) Übungen, \(routine.items.reduce(0) { $0 + $1.sets }) Sätze, etwa \(minutes(routine)) Minuten")
                        .font(.subheadline).foregroundStyle(Theme.muted).padding(.horizontal, 4)
                    RowGroup {
                        ForEach(plan, id: \.0.id) { r in
                            if let e = r.chosen {
                                NavigationLink { ExerciseHistoryView(exerciseId: e.id) } label: {
                                    ListRow(title: e.name, subtitle: e.id == r.original.id ? target(r.item, e) : "Ersatz für \(r.original.name)",
                                            value: "\(r.item.sets) × \(r.item.repMin)–\(r.item.repMax)")
                                }
                            } else {
                                ListRow(title: r.original.name, subtitle: "Entfällt wegen Verletzung", chevron: false).opacity(0.5)
                            }
                        }
                    }
                    .buttonStyle(.press)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
            }
            .screenBackground()
            .safeAreaInset(edge: .bottom) {
                Button(store.activeSession == nil ? "Training starten" : "Laufende Einheit öffnen") { start(routine) }
                    .buttonStyle(.main)
                    .disabled(!store.restrictions.strengthAllowed)
                    .padding(.horizontal, 20).padding(.vertical, 10)
            }
            .navigationTitle(routine.name)
            .navigationBarTitleDisplayMode(.large)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Bearbeiten") { editing = routine } } }
            .sheet(item: $editing) { r in RoutineEditor(routine: r) }
            .fullScreenCover(isPresented: $openSession) { NavigationStack { SessionView() } }
        } else {
            ContentUnavailableView("Routine gelöscht", systemImage: "dumbbell")
        }
    }

    private func target(_ item: RoutineItem, _ e: Exercise) -> String? {
        let s = Strength.suggestion(exerciseId: e.id, repMin: item.repMin, repMax: item.repMax, sessions: store.data.sessions)
        guard Strength.last(e.id, in: store.data.sessions) != nil else { return nil }
        return "Heute " + SetText.full(SetEntry(weight: s.weight, reps: s.reps), exerciseId: e.id) + (s.increase ? " ↑" : "")
    }

    /// Je Satz 40 Sekunden Arbeit plus Pause
    private func minutes(_ r: Routine) -> Int {
        let sec = r.items.reduce(0.0) { acc, i in
            acc + Double(i.sets) * (40 + Strength.rest(base: store.data.profile.restSeconds, exercise: ExerciseDB.find(i.exerciseId), repMin: i.repMin, superset: false))
        }
        return Int((sec / 300).rounded()) * 5
    }

    private func start(_ routine: Routine) {
        Task { await Notifications.requestPermission() }
        if store.activeSession == nil {
            store.activeSession = Strength.makeSession(from: routine, sessions: store.data.sessions, restrictions: store.restrictions)
            store.saveActiveSession()
        }
        openSession = true
    }
}

struct SessionListView: View {
    @Environment(DataStore.self) private var store

    var body: some View {
        List(store.data.sessions.sorted { $0.start > $1.start }) { s in
            NavigationLink { SessionDetailView(session: s) } label: {
                VStack(alignment: .leading, spacing: 2) {
                    Text(s.name)
                    Text("\(Fmt.shortDay(s.start)), \(s.doneSets) Sätze, \(Fmt.num(s.volume / 1000, 1)) t").font(.footnote).foregroundStyle(Theme.muted)
                }
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle("Einheiten")
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct ProgressListView: View {
    @Environment(DataStore.self) private var store

    var body: some View {
        let ids = Array(Set(store.data.sessions.flatMap { $0.exercises.filter { $0.sets.contains(where: \.done) }.map(\.exerciseId) }))
            .sorted { ExerciseDB.name($0) < ExerciseDB.name($1) }
        List(ids, id: \.self) { id in
            let pts = Strength.progress(id, sessions: store.data.sessions)
            NavigationLink { ExerciseHistoryView(exerciseId: id) } label: {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(ExerciseDB.name(id))
                        if let l = pts.last, let f = pts.first, pts.count > 1 {
                            let d = l.value - f.value
                            Text((d >= 0 ? "+" : "−") + Fmt.num(abs(d), 1) + " kg seit \(f.date.formatted(Date.FormatStyle().day().month(.abbreviated).locale(Fmt.de)))")
                                .font(.footnote).foregroundStyle(d >= 0 ? Theme.good : Theme.warn)
                        }
                    }
                    Spacer()
                    if let l = pts.last { Text("\(Fmt.num(l.value)) kg").foregroundStyle(Theme.muted).monospacedDigit() }
                }
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle("Fortschritt")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                InfoButton(title: "Rechnerisches Maximum", text: "Gewicht, das du einmal schaffen würdest, berechnet nach Epley aus Gewicht und Wiederholungen deines besten Satzes. So lassen sich 80 kg × 6 und 75 kg × 9 vergleichen. Über 12 Wiederholungen wird die Formel ungenau.")
            }
        }
    }
}

/// Wochensätze je Muskel im Schnitt der letzten 4 Wochen, dazu die laufende Woche
struct MuscleVolumeView: View {
    @Environment(DataStore.self) private var store

    var body: some View {
        let cal = Calendar.current
        let from = cal.addDays(-28, to: .now)
        let recent = store.data.sessions.filter { $0.start >= from }
        let weeks: Double = max(1, min(4, Date.now.timeIntervalSince(recent.map(\.start).min() ?? .now) / 604_800))
        let sum = Strength.setsPerMuscle(recent, from: from)
        let rows: [(MuscleGroup, Double)] = MuscleGroup.allCases.compactMap { g in (sum[g] ?? 0) > 0 ? (g, Double(sum[g] ?? 0) / weeks) : nil }.sorted { $0.1 > $1.1 }
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("Schnitt pro Woche, letzte 4 Wochen").font(.subheadline).foregroundStyle(Theme.muted).padding(.horizontal, 4)
                Card {
                    VStack(spacing: 16) {
                        ForEach(rows, id: \.0) { g, n in
                            VStack(alignment: .leading, spacing: 6) {
                                HStack {
                                    Text(g.label).font(.body)
                                    Spacer()
                                    Text(Fmt.num(n, 1)).font(.body.weight(.semibold)).monospacedDigit()
                                }
                                Bar(fraction: n / 20, color: n < 5 ? Theme.warn : Theme.lift)
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
        }
        .screenBackground()
        .navigationTitle("Sätze pro Muskel")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                InfoButton(title: "Sätze pro Muskel", text: """
                Mehr Sätze pro Woche bringen mehr Muskelaufbau, aber jeder weitere Satz bringt weniger als der davor. Unter 5 Sätzen ist noch viel zu holen, 10 und mehr sind ein guter Bereich für Fokus-Muskeln.

                Gezählt wird nur der Hauptmuskel. Arme und Gesäß arbeiten bei Zug-, Druck- und Beinübungen mit, ihr wahrer Wert liegt höher.
                """)
            }
        }
    }
}

struct SessionDetailView: View {
    @Environment(DataStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    let session: StrengthSession
    @State private var confirmDelete = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text(Fmt.day(session.start) + ", " + Fmt.time(session.start)).font(.subheadline).foregroundStyle(Theme.muted).padding(.horizontal, 4)
                Card {
                    HStack {
                        StatInline(title: "Dauer", value: Fmt.clock((session.end ?? session.start).timeIntervalSince(session.start)))
                        StatInline(title: "Sätze", value: "\(session.doneSets)")
                        StatInline(title: "Bewegt", value: Fmt.num(session.volume / 1000, 1) + " t")
                    }
                }
                Card { RPEPicker(value: Binding(get: { store.data.sessions.first { $0.id == session.id }?.rpe },
                                                set: { v in store.update { d in if let i = d.sessions.firstIndex(where: { $0.id == session.id }) { d.sessions[i].rpe = v } } })) }
                RowGroup {
                    ForEach(session.exercises) { e in
                        NavigationLink { ExerciseHistoryView(exerciseId: e.exerciseId) } label: {
                            ListRow(title: ExerciseDB.name(e.exerciseId), subtitle: e.sets.map { SetText.short($0, exerciseId: e.exerciseId) }.joined(separator: "   "))
                        }
                    }
                }
                .buttonStyle(.press)
                Button("Einheit löschen", role: .destructive) { confirmDelete = true }
                    .frame(maxWidth: .infinity).padding(.top, 8)
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
        }
        .screenBackground()
        .navigationTitle(session.name)
        .confirmationDialog("Einheit löschen?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Löschen", role: .destructive) {
                store.update { d in d.sessions.removeAll { $0.id == session.id } }
                dismiss()
            }
        }
    }
}

struct ExerciseHistoryView: View {
    @Environment(DataStore.self) private var store
    let exerciseId: String

    var body: some View {
        let pts = Strength.progress(exerciseId, sessions: store.data.sessions)
        let rows = store.data.sessions.sorted { $0.start > $1.start }.compactMap { s -> (Date, SessionExercise)? in
            s.exercises.first { $0.exerciseId == exerciseId }.map { (s.start, $0) }
        }
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Card {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Rechnerisches Maximum in kg").font(.subheadline.weight(.semibold))
                        if pts.count > 1 {
                            Chart(pts) { p in
                                LineMark(x: .value("Datum", p.date), y: .value("kg", p.value)).foregroundStyle(Theme.lift)
                                PointMark(x: .value("Datum", p.date), y: .value("kg", p.value)).foregroundStyle(Theme.lift)
                            }
                            .chartYScale(domain: .automatic(includesZero: false))
                            .frame(height: 160)
                        } else {
                            Text("Ab zwei Einheiten siehst du hier deinen Verlauf.").font(.footnote).foregroundStyle(Theme.soft)
                        }
                    }
                }
                if !rows.isEmpty {
                    RowGroup {
                        ForEach(rows, id: \.0) { row in
                            ListRow(title: Strength.lastSummary(row.1), subtitle: Fmt.shortDay(row.0), chevron: false)
                        }
                    }
                }
            }
            .padding(16)
        }
        .screenBackground()
        .navigationTitle(ExerciseDB.name(exerciseId))
    }
}

// MARK: Übungsauswahl

struct ExercisePicker: View {
    @Environment(DataStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    let current: Exercise?
    let onPick: (Exercise) -> Void
    @State private var query = ""
    @State private var showCustom = false

    var body: some View {
        let blocked = store.restrictions.blockedRegions
        NavigationStack {
            List {
                if let c = current {
                    let alts = ExerciseDB.alternatives(for: c, avoiding: blocked)
                    if !alts.isEmpty {
                        Section("Passender Ersatz für \(c.name)") {
                            ForEach(alts.prefix(6)) { e in row(e, blocked: blocked) }
                        }
                    }
                }
                ForEach(ExerciseDB.grouped, id: \.0) { group in
                    let list = group.1.filter { query.isEmpty || $0.name.localizedCaseInsensitiveContains(query) }
                    if !list.isEmpty {
                        Section(group.0.label) {
                            ForEach(list) { e in row(e, blocked: blocked) }
                        }
                    }
                }
                Section {
                    Button { showCustom = true } label: { Label("Eigene Übung anlegen", systemImage: "plus") }
                }
            }
            .searchable(text: $query, prompt: "Übung suchen")
            .navigationTitle(current == nil ? "Übung hinzufügen" : "Übung ersetzen")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Abbrechen") { dismiss() } } }
            .sheet(isPresented: $showCustom) { CustomExerciseView() }
        }
    }

    private func row(_ e: Exercise, blocked: Set<BodyRegion>) -> some View {
        let isBlocked = ExerciseDB.isBlocked(e, by: blocked)
        return Button {
            onPick(e)
            dismiss()
        } label: {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(e.name).foregroundStyle(isBlocked ? Theme.muted : Theme.text)
                    Text(e.equipment + (e.stress.isEmpty ? "" : " · belastet " + e.stress.map(\.label).joined(separator: ", ")))
                        .font(.caption).foregroundStyle(Theme.muted).lineLimit(1)
                }
                Spacer()
                if isBlocked { Image(systemName: "bandage").foregroundStyle(Theme.bad) }
            }
        }
    }
}

struct CustomExerciseView: View {
    @Environment(DataStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var muscle: MuscleGroup = .chest
    @State private var stress: Set<BodyRegion> = []
    @State private var increment: Double = 2.5

    var body: some View {
        NavigationStack {
            SwiftUI.Form {
                TextField("Name", text: $name)
                Picker("Muskel", selection: $muscle) {
                    ForEach(MuscleGroup.allCases) { Text($0.label).tag($0) }
                }
                Stepper("Steigerung: \(Fmt.num(increment, 1)) kg", value: $increment, in: 0.5...10, step: 0.5)
                Section("Belastet (für den Verletzungsmodus)") {
                    ForEach(BodyRegion.allCases) { r in
                        Toggle(r.label, isOn: Binding(get: { stress.contains(r) }, set: { on in if on { stress.insert(r) } else { stress.remove(r) } }))
                    }
                }
            }
            .navigationTitle("Eigene Übung")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Abbrechen") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Sichern") {
                        let e = Exercise(id: "c_" + UUID().uuidString.prefix(8), name: name, primary: muscle, stress: Array(stress),
                                         equipment: "Eigene", compound: false, increment: increment)
                        store.update { $0.customExercises.append(e) }
                        dismiss()
                    }
                    .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
    }
}

// MARK: Routine bearbeiten

struct RoutineEditor: View {
    @Environment(DataStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State var routine: Routine
    @State private var showPicker = false
    @State private var confirmDelete = false

    var body: some View {
        NavigationStack {
            SwiftUI.Form {
                TextField("Name der Routine", text: $routine.name)
                Section {
                    ForEach($routine.items) { $item in
                        VStack(alignment: .leading, spacing: 6) {
                            Text(ExerciseDB.name(item.exerciseId)).font(.subheadline.weight(.semibold))
                            Stepper("\(item.sets) Sätze", value: $item.sets, in: 1...8)
                            Stepper("Wdh. von \(item.repMin)", value: $item.repMin, in: 1...item.repMax)
                            Stepper("bis \(item.repMax)", value: $item.repMax, in: item.repMin...60)
                            TextField("Notiz, z. B. Griff eng, Pause 3 min", text: $item.note)
                                .font(.caption)
                            if let idx = routine.items.firstIndex(where: { $0.id == item.id }), idx + 1 < routine.items.count {
                                let paired = item.superset != nil && item.superset == routine.items[idx + 1].superset
                                Button {
                                    if paired {
                                        routine.items[idx].superset = nil
                                        routine.items[idx + 1].superset = nil
                                    } else {
                                        let g = (routine.items.compactMap(\.superset).max() ?? 0) + 1
                                        routine.items[idx].superset = g
                                        routine.items[idx + 1].superset = g
                                    }
                                } label: {
                                    Label(paired ? "Supersatz mit \(ExerciseDB.name(routine.items[idx + 1].exerciseId)) lösen" : "Supersatz mit \(ExerciseDB.name(routine.items[idx + 1].exerciseId))",
                                          systemImage: paired ? "link.badge.plus" : "link")
                                        .font(.caption.weight(.semibold)).foregroundStyle(paired ? Theme.warn : Theme.accent)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .font(.subheadline)
                    }
                    .onDelete { routine.items.remove(atOffsets: $0) }
                    .onMove { routine.items.move(fromOffsets: $0, toOffset: $1) }
                    Button { showPicker = true } label: { Label("Übung hinzufügen", systemImage: "plus") }
                } header: {
                    Text("Übungen")
                } footer: {
                    Text("Doppelte Progression: Erst die Wiederholungen bis zum oberen Wert steigern, dann gibt es mehr Gewicht.")
                }
                if store.data.routines.contains(where: { $0.id == routine.id }) {
                    Button("Routine löschen", role: .destructive) { confirmDelete = true }
                }
            }
            .environment(\.editMode, .constant(.active))
            .navigationTitle(routine.name.isEmpty ? "Neue Routine" : routine.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Abbrechen") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Sichern") {
                        let r = routine
                        store.update { d in
                            if let i = d.routines.firstIndex(where: { $0.id == r.id }) { d.routines[i] = r } else { d.routines.append(r) }
                        }
                        dismiss()
                    }
                    .disabled(routine.name.trimmingCharacters(in: .whitespaces).isEmpty || routine.items.isEmpty)
                }
            }
            .sheet(isPresented: $showPicker) {
                ExercisePicker(current: nil) { e in routine.items.append(RoutineItem(exerciseId: e.id)) }
            }
            .confirmationDialog("Routine löschen?", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Löschen", role: .destructive) {
                    let id = routine.id
                    store.update { d in d.routines.removeAll { $0.id == id } }
                    dismiss()
                }
            }
        }
    }
}

extension Array {
    subscript(safe i: Int) -> Element? { indices.contains(i) ? self[i] : nil }
}
