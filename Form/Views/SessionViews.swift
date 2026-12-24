import SwiftUI
import UIKit

// MARK: Trainingsmodus: eine Übung, ein Satz, eine Taste

struct SessionView: View {
    @Environment(DataStore.self) private var store
    @Environment(RestTimer.self) private var timer
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    /// Aktuelle Übung
    @State private var page = 0
    /// Zum Ändern angetippter Satz, sonst der erste offene
    @State private var picked: Int?
    @State private var picker: PickerMode?
    @State private var showOverview = false
    @State private var summary: StrengthSession?
    @State private var confirmFinish = false
    @State private var confirmDiscard = false
    @State private var started = false

    enum PickerMode: Identifiable {
        case add
        case replace(Int)
        var id: String {
            switch self {
            case .add: return "add"
            case .replace(let i): return "r\(i)"
            }
        }
    }

    var body: some View {
        Group {
            if let s = store.activeSession, !s.exercises.isEmpty {
                training(s)
            } else {
                ContentUnavailableView {
                    Label("Keine Übungen", systemImage: "dumbbell")
                } actions: {
                    if store.activeSession != nil { Button("Übung hinzufügen") { picker = .add } }
                }
            }
        }
        .background(Theme.bg.ignoresSafeArea())
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { toolbar }
        .sheet(item: $picker) { mode in
            switch mode {
            case .add:
                ExercisePicker(current: nil) { add($0) }
            case .replace(let i):
                ExercisePicker(current: store.activeSession?.exercises[safe: i].flatMap { ExerciseDB.find($0.exerciseId) }) { replace(i, with: $0) }
            }
        }
        .sheet(isPresented: $showOverview) {
            SessionOverview(page: page, onJump: { jump(to: $0) }, onAdd: { showOverview = false; picker = .add },
                            onFinish: { showOverview = false; confirmFinish = true }, onDiscard: { showOverview = false; confirmDiscard = true })
        }
        .sheet(item: $summary, onDismiss: { dismiss() }) { s in SessionSummaryView(session: s) }
        .confirmationDialog("Training beenden?", isPresented: $confirmFinish, titleVisibility: .visible) {
            Button("Beenden und sichern") { finish() }
            Button("Abbrechen", role: .cancel) {}
        } message: {
            Text("Offene Sätze zählen nicht.")
        }
        .confirmationDialog("Einheit verwerfen?", isPresented: $confirmDiscard, titleVisibility: .visible) {
            Button("Verwerfen", role: .destructive) {
                store.activeSession = nil
                store.saveActiveSession()
                timer.stop()
                dismiss()
            }
        }
        .onAppear {
            guard !started, let s = store.activeSession else { return }
            started = true
            page = s.exercises.firstIndex { $0.sets.contains { !$0.done } } ?? 0
        }
        .task(id: timer.endsAt) { await waitForRest() }
        .task { await Notifications.requestPermission() }
    }

    @ToolbarContentBuilder private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .topBarLeading) {
            Button { dismiss() } label: { Image(systemName: "chevron.down") }.accessibilityLabel("Verkleinern")
        }
        ToolbarItem(placement: .principal) {
            if let s = store.activeSession {
                TimelineView(.periodic(from: .now, by: 1)) { ctx in
                    Text(Fmt.clock(ctx.date.timeIntervalSince(s.start))).font(.headline).monospacedDigit()
                }
            }
        }
        ToolbarItem(placement: .topBarTrailing) {
            Button("Beenden") { confirmFinish = true }.disabled(store.activeSession == nil)
        }
        ToolbarItemGroup(placement: .keyboard) {
            Spacer()
            Button("Fertig") { UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil) }
        }
    }

    // MARK: Aufbau

    private func training(_ s: StrengthSession) -> some View {
        let i = min(page, s.exercises.count - 1)
        return VStack(spacing: 0) {
            Button { showOverview = true } label: { SessionProgress(session: s, page: i) }
                .buttonStyle(.press)
                .padding(.horizontal, 20)
                .padding(.top, 8)
            TabView(selection: Binding(get: { i }, set: { jump(to: $0) })) {
                ForEach(Array(s.exercises.enumerated()), id: \.element.id) { k, _ in
                    ExercisePage(ex: binding(k), current: k == i ? picked : nil,
                                 onPick: { picked = $0 },
                                 onDone: { complete(k, $0) },
                                 onNext: { goOn(from: k) },
                                 onReplace: { picker = .replace(k) },
                                 onRemove: { remove(k) },
                                 onFinish: { confirmFinish = true },
                                 allDone: s.exercises.allSatisfy { $0.sets.allSatisfy(\.done) })
                        .tag(k)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
        }
    }

    // MARK: Ablauf

    private func jump(to i: Int) {
        picked = nil
        withAnimation(.snappy) { page = i }
    }

    private func binding(_ i: Int) -> Binding<SessionExercise> {
        Binding(
            get: { store.activeSession?.exercises[safe: i] ?? SessionExercise(exerciseId: "", repMin: 0, repMax: 0, sets: []) },
            set: { new in
                guard store.activeSession?.exercises.indices.contains(i) == true else { return }
                store.activeSession?.exercises[i] = new
                store.saveActiveSession()
            }
        )
    }

    /// Satz abhaken, Pause starten und zur richtigen Übung springen
    private func complete(_ i: Int, _ setIndex: Int) {
        guard var s = store.activeSession, s.exercises.indices.contains(i), s.exercises[i].sets.indices.contains(setIndex) else { return }
        let wasDone = s.exercises[i].sets[setIndex].done
        s.exercises[i].sets[setIndex].done = true
        store.activeSession = s
        store.saveActiveSession()
        picked = nil
        // Nur korrigiert: keine neue Pause
        guard !wasDone else { return }

        let ex = s.exercises[i]
        guard let next = SessionFlow.next(in: s, after: i) else {
            timer.stop()
            return
        }
        let nextEx = s.exercises[next]
        let k = nextEx.sets.firstIndex { !$0.done } ?? 0
        let rest = Strength.rest(base: store.data.profile.restSeconds, exercise: ExerciseDB.find(ex.exerciseId), repMin: ex.repMin, superset: SessionFlow.midRound(in: s, from: i, to: next))
        timer.start(seconds: rest, exercise: ExerciseDB.name(nextEx.exerciseId), nextSet: "Satz \(k + 1) von \(nextEx.sets.count)",
                    target: SetText.full(nextEx.sets[k], exerciseId: nextEx.exerciseId), session: s.name)
        if next != i { jump(to: next) }
    }

    private func goOn(from i: Int) {
        guard let s = store.activeSession, let n = SessionFlow.next(in: s, after: i) else { return }
        jump(to: n)
    }

    /// Meldet sich, wenn die Pause vorbei ist
    private func waitForRest() async {
        guard let end = timer.endsAt else { return }
        let wait = end.timeIntervalSinceNow
        if wait > 0 { try? await Task.sleep(nanoseconds: UInt64(wait * 1_000_000_000)) }
        guard !Task.isCancelled, let e = timer.endsAt, e <= .now.addingTimeInterval(0.3) else { return }
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        withAnimation(.snappy) { timer.stop() }
    }

    private func add(_ e: Exercise) {
        let sug = Strength.suggestion(exerciseId: e.id, repMin: 8, repMax: 12, sessions: store.data.sessions)
        store.activeSession?.exercises.append(SessionExercise(exerciseId: e.id, repMin: 8, repMax: 12,
                                                              sets: (0..<3).map { _ in SetEntry(weight: sug.weight, reps: sug.reps) }))
        store.saveActiveSession()
        jump(to: (store.activeSession?.exercises.count ?? 1) - 1)
    }

    private func replace(_ i: Int, with e: Exercise) {
        guard var ex = store.activeSession?.exercises[safe: i] else { return }
        let sug = Strength.suggestion(exerciseId: e.id, repMin: ex.repMin, repMax: ex.repMax, sessions: store.data.sessions)
        ex.replaced = ex.replaced ?? ex.exerciseId
        ex.exerciseId = e.id
        ex.sets = ex.sets.map { _ in SetEntry(weight: sug.weight, reps: sug.reps, done: false) }
        store.activeSession?.exercises[i] = ex
        store.saveActiveSession()
    }

    private func remove(_ i: Int) {
        guard store.activeSession?.exercises.indices.contains(i) == true else { return }
        store.activeSession?.exercises.remove(at: i)
        store.saveActiveSession()
        picked = nil
        page = max(0, min(page, (store.activeSession?.exercises.count ?? 1) - 1))
    }

    private func finish() {
        guard var s = store.activeSession else { return }
        s.end = .now
        s.exercises = s.exercises.filter { $0.sets.contains(where: \.done) }.map { e in
            var e = e
            e.sets = e.sets.filter(\.done)
            return e
        }
        let session = s
        timer.stop()
        guard session.doneSets > 0 else {
            store.activeSession = nil
            store.saveActiveSession()
            dismiss()
            return
        }
        store.update { $0.sessions.append(session) }
        if store.data.profile.saveStrengthToHealth && !model.usingDemo {
            let hk = model.health.store
            Task { await Strength.save(session, to: hk) }
        }
        summary = session
        store.activeSession = nil
        store.saveActiveSession()
    }
}

/// Reihenfolge im Training, ohne Oberfläche und damit testbar
enum SessionFlow {
    /// Welche Übung nach einem erledigten Satz dran ist. nil = alles geschafft.
    static func next(in s: StrengthSession, after i: Int) -> Int? {
        func open(_ k: Int) -> Bool { s.exercises[k].sets.contains { !$0.done } }
        guard s.exercises.indices.contains(i) else { return s.exercises.indices.first(where: open) }
        // Supersatz: immer die offene Übung der Gruppe mit den wenigsten geschafften Sätzen
        if let g = s.exercises[i].superset {
            let group = s.exercises.indices.filter { s.exercises[$0].superset == g && open($0) }
            if let p = group.min(by: { a, b in
                let x = done(s, a), y = done(s, b)
                return x != y ? x < y : a < b
            }) { return p }
        } else if open(i) {
            return i
        }
        return s.exercises.indices.first { $0 > i && open($0) } ?? s.exercises.indices.first(where: open)
    }
}

extension SessionFlow {
    static func done(_ s: StrengthSession, _ k: Int) -> Int { s.exercises[k].sets.filter(\.done).count }

    /// Mitten im Supersatz: direkt zum Partner, die lange Pause kommt erst nach der Runde
    static func midRound(in s: StrengthSession, from i: Int, to n: Int) -> Bool {
        guard n != i, let g = s.exercises[i].superset, s.exercises[n].superset == g else { return false }
        return done(s, n) < done(s, i)
    }
}

/// Texte für einen Satz
enum SetText {
    /// Halteübungen zählen Sekunden statt Wiederholungen
    static let timed: Set<String> = ["plank", "side_plank", "copenhagen", "wall_sit"]

    static func unit(_ id: String) -> String { timed.contains(id) ? "Sekunden" : "Wiederholungen" }

    static func short(_ s: SetEntry, exerciseId id: String) -> String {
        let r = "\(s.reps)" + (timed.contains(id) ? " s" : "")
        return s.weight > 0 ? "\(Fmt.kg(s.weight)) × \(r)" : r
    }

    static func full(_ s: SetEntry, exerciseId id: String) -> String {
        let r = "\(s.reps)" + (timed.contains(id) ? " s" : "")
        return s.weight > 0 ? "\(Fmt.kg(s.weight)) kg × \(r)" : timed.contains(id) ? r : "\(r) Wdh."
    }
}

/// Ein Balken pro Übung, gefüllt nach geschafften Sätzen
struct SessionProgress: View {
    let session: StrengthSession
    let page: Int

    var body: some View {
        VStack(spacing: 10) {
            HStack(spacing: 4) {
                ForEach(Array(session.exercises.enumerated()), id: \.element.id) { i, e in
                    let f: Double = e.sets.isEmpty ? 0 : Double(e.sets.filter(\.done).count) / Double(e.sets.count)
                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Capsule().fill(Theme.track)
                            Capsule().fill(f >= 1 ? Theme.good : Theme.accent).frame(width: geo.size.width * f)
                        }
                    }
                    .frame(height: i == page ? 6 : 4)
                }
            }
            .frame(height: 6)
            HStack(spacing: 4) {
                Text("Übung \(page + 1) von \(session.exercises.count)")
                Image(systemName: "chevron.right").font(.caption2.weight(.semibold))
            }
            .font(.footnote).foregroundStyle(Theme.muted)
        }
        .contentShape(Rectangle())
    }
}

// MARK: Eine Übung

struct ExercisePage: View {
    @Binding var ex: SessionExercise
    @Environment(DataStore.self) private var store
    @Environment(RestTimer.self) private var timer
    let current: Int?
    let onPick: (Int) -> Void
    let onDone: (Int) -> Void
    let onNext: () -> Void
    let onReplace: () -> Void
    let onRemove: () -> Void
    let onFinish: () -> Void
    let allDone: Bool

    private var index: Int? {
        if let c = current, ex.sets.indices.contains(c) { return c }
        return ex.sets.firstIndex { !$0.done }
    }

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    header
                    sets
                    if timer.running && current == nil {
                        RestPanel()
                    } else if let i = index {
                        steppers(i)
                    } else {
                        finished
                    }
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 16)
            }
            .scrollDismissesKeyboard(.interactively)
            button.padding(.horizontal, 20).padding(.bottom, 12)
        }
    }

    // MARK: Kopf

    private var header: some View {
        let last = Strength.last(ex.exerciseId, in: store.data.sessions)
        let sug = Strength.suggestion(exerciseId: ex.exerciseId, repMin: ex.repMin, repMax: ex.repMax, sessions: store.data.sessions)
        return VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                Text(ExerciseDB.name(ex.exerciseId)).font(.title.weight(.semibold)).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 8)
                menu
            }
            Text(last.map { "Letztes Mal " + Strength.lastSummary($0) } ?? "Erstes Mal. Wähle ein Gewicht für \(ex.repMin) bis \(ex.repMax) saubere Wiederholungen.")
                .font(.subheadline).foregroundStyle(Theme.muted).fixedSize(horizontal: false, vertical: true)
            if sug.increase {
                Label(sug.weight > 0 ? "Heute steigern auf \(Fmt.kg(sug.weight)) kg" : "Bereit für Zusatzgewicht", systemImage: "arrow.up.right")
                    .font(.subheadline.weight(.semibold)).foregroundStyle(Theme.good)
            }
            if let r = ex.replaced {
                Label("Ersatz für \(ExerciseDB.name(r))", systemImage: "bandage").font(.subheadline).foregroundStyle(Theme.muted)
            }
            if ex.superset != nil {
                Label("Supersatz: im Wechsel mit der Partnerübung", systemImage: "arrow.left.arrow.right").font(.subheadline).foregroundStyle(Theme.muted)
            }
            if !ex.note.isEmpty {
                Label(ex.note, systemImage: "note.text").font(.subheadline).foregroundStyle(Theme.muted).fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var menu: some View {
        Menu {
            Button { onReplace() } label: { Label("Übung ersetzen", systemImage: "arrow.triangle.2.circlepath") }
            Button { ex.sets.append(SetEntry(weight: ex.sets.last?.weight ?? 0, reps: ex.sets.last?.reps ?? ex.repMin)) } label: { Label("Satz hinzufügen", systemImage: "plus") }
            if ex.sets.count > 1 {
                Button { ex.sets.removeLast() } label: { Label("Letzten Satz löschen", systemImage: "minus") }
            }
            Button(role: .destructive) { onRemove() } label: { Label("Übung entfernen", systemImage: "trash") }
        } label: {
            Image(systemName: "ellipsis.circle").font(.title3).frame(width: 36, height: 36)
        }
        .accessibilityLabel("Optionen für diese Übung")
    }

    // MARK: Sätze

    private var sets: some View {
        HStack(spacing: 8) {
            ForEach(Array(ex.sets.enumerated()), id: \.element.id) { i, s in
                let on = i == index && !(timer.running && current == nil)
                Button { withAnimation(.snappy) { onPick(i) } } label: {
                    VStack(spacing: 4) {
                        Group {
                            if s.done { Image(systemName: "checkmark").foregroundStyle(Theme.good) } else { Text("\(i + 1)").foregroundStyle(on ? Theme.accent : Theme.muted) }
                        }
                        .font(.footnote.weight(.semibold))
                        .frame(height: 16)
                        Text(SetText.short(s, exerciseId: ex.exerciseId)).font(.footnote.weight(.medium)).monospacedDigit()
                            .foregroundStyle(s.done || on ? Theme.text : Theme.muted).lineLimit(1).minimumScaleFactor(0.65)
                    }
                    .padding(.vertical, 10)
                    .padding(.horizontal, 4)
                    .frame(maxWidth: .infinity)
                    .background(Theme.card, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(on ? Theme.accent : .clear, lineWidth: 2))
                }
                .buttonStyle(.press)
                .accessibilityLabel("Satz \(i + 1), \(SetText.full(s, exerciseId: ex.exerciseId))\(s.done ? ", geschafft" : "")")
            }
        }
    }

    // MARK: Gewicht und Wiederholungen

    private func steppers(_ i: Int) -> some View {
        let info = ExerciseDB.find(ex.exerciseId)
        return VStack(spacing: 12) {
            ValueStepper(title: info?.bodyweight == true ? "Zusatzgewicht in kg" : "Gewicht in kg", value: weight(i), step: info?.increment ?? 2.5, range: 0...500)
            ValueStepper(title: SetText.unit(ex.exerciseId), value: reps(i), step: SetText.timed.contains(ex.exerciseId) ? 5 : 1, range: 0...300)
            Text("Ziel \(ex.repMin) bis \(ex.repMax)").font(.footnote).foregroundStyle(Theme.muted)
        }
    }

    /// Ein neues Gewicht gilt auch für die folgenden offenen Sätze, die noch das alte hatten
    private func weight(_ i: Int) -> Binding<Double> {
        Binding(get: { ex.sets[safe: i]?.weight ?? 0 }, set: { v in
            guard ex.sets.indices.contains(i) else { return }
            let old = ex.sets[i].weight
            var s = ex.sets
            s[i].weight = v
            for k in s.indices where k > i && !s[k].done && s[k].weight == old { s[k].weight = v }
            ex.sets = s
        })
    }

    private func reps(_ i: Int) -> Binding<Double> {
        Binding(get: { Double(ex.sets[safe: i]?.reps ?? 0) }, set: { v in
            guard ex.sets.indices.contains(i) else { return }
            ex.sets[i].reps = Int(v.rounded())
        })
    }

    // MARK: Fertig

    private var finished: some View {
        VStack(spacing: 10) {
            Image(systemName: "checkmark.circle.fill").font(.system(size: 56)).foregroundStyle(Theme.good)
            Text(allDone ? "Alle Sätze geschafft" : "Übung geschafft").font(.title3.weight(.semibold))
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 36)
    }

    @ViewBuilder private var button: some View {
        if timer.running && current == nil {
            HStack(spacing: 12) {
                Button("+30 s") { timer.add(30) }.buttonStyle(.soft)
                Button("Weiter") { withAnimation(.snappy) { timer.stop() } }.buttonStyle(.main)
            }
        } else if let i = index {
            let done = ex.sets[safe: i]?.done ?? false
            Button(done ? "Änderung sichern" : "Satz \(i + 1) geschafft") { withAnimation(.snappy) { onDone(i) } }
                .buttonStyle(.main)
                .sensoryFeedback(.success, trigger: ex.sets.filter(\.done).count)
        } else if allDone {
            Button("Training beenden", action: onFinish).buttonStyle(.main(Theme.good))
        } else {
            Button("Nächste Übung", action: onNext).buttonStyle(.main)
        }
    }
}

/// Große Zahl mit Minus und Plus. Antippen der Zahl öffnet die Tastatur.
struct ValueStepper: View {
    let title: String
    @Binding var value: Double
    let step: Double
    let range: ClosedRange<Double>
    @FocusState private var focused: Bool

    var body: some View {
        VStack(spacing: 4) {
            Text(title).font(.footnote).foregroundStyle(Theme.muted)
            HStack {
                key("minus") { value = max(range.lowerBound, value - step) }.accessibilityLabel("\(title) weniger")
                TextField("0", value: $value, format: .number.precision(.fractionLength(0...2)).locale(Fmt.de))
                    .keyboardType(.decimalPad)
                    .multilineTextAlignment(.center)
                    .font(.system(size: 52, weight: .semibold, design: .rounded))
                    .minimumScaleFactor(0.6)
                    .focused($focused)
                    .accessibilityLabel(title)
                key("plus") { value = min(range.upperBound, value + step) }.accessibilityLabel("\(title) mehr")
            }
        }
        .padding(.vertical, 14)
        .padding(.horizontal, 16)
        .background(CardBackground())
        .sensoryFeedback(.selection, trigger: value)
    }

    private func key(_ icon: String, _ action: @escaping () -> Void) -> some View {
        Button { focused = false; action() } label: {
            Image(systemName: icon).font(.title2.weight(.semibold)).foregroundStyle(Theme.accent)
                .frame(width: 60, height: 60)
                .background(Theme.accent.opacity(0.12), in: Circle())
        }
        .buttonStyle(.press)
        .buttonRepeatBehavior(.enabled)
    }
}

/// Satzpause: Ring, Restzeit, nächster Satz
struct RestPanel: View {
    @Environment(RestTimer.self) private var timer

    var body: some View {
        TimelineView(.animation(minimumInterval: 0.1)) { ctx in
            let left: Double = max(0, (timer.endsAt ?? ctx.date).timeIntervalSince(ctx.date))
            let f: Double = timer.total > 0 ? left / timer.total : 0
            VStack(spacing: 20) {
                ZStack {
                    Circle().stroke(Theme.accent.opacity(0.15), lineWidth: 14)
                    Circle().trim(from: 0, to: max(0.001, min(1, f)))
                        .stroke(Theme.accent, style: StrokeStyle(lineWidth: 14, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                    VStack(spacing: 0) {
                        Text(Fmt.clock(left.rounded(.up))).font(.system(size: 60, weight: .semibold, design: .rounded)).monospacedDigit()
                        Text("Pause").font(.subheadline).foregroundStyle(Theme.muted)
                    }
                }
                .frame(width: 228, height: 228)
                VStack(spacing: 2) {
                    Text("Als Nächstes").font(.footnote).foregroundStyle(Theme.muted)
                    Text(timer.exercise).font(.headline)
                    Text(timer.nextSet + (timer.target.isEmpty ? "" : ", " + timer.target)).font(.subheadline).foregroundStyle(Theme.muted)
                }
                .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity)
            .padding(.top, 8)
        }
    }
}

// MARK: Alle Übungen der Einheit

struct SessionOverview: View {
    @Environment(DataStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    let page: Int
    let onJump: (Int) -> Void
    let onAdd: () -> Void
    let onFinish: () -> Void
    let onDiscard: () -> Void

    var body: some View {
        let list = store.activeSession?.exercises ?? []
        NavigationStack {
            List {
                Section {
                    ForEach(Array(list.enumerated()), id: \.element.id) { i, e in
                        let done = e.sets.filter(\.done).count
                        Button { onJump(i); dismiss() } label: {
                            HStack(spacing: 12) {
                                Image(systemName: done == e.sets.count ? "checkmark.circle.fill" : i == page ? "circle.inset.filled" : "circle")
                                    .foregroundStyle(done == e.sets.count ? Theme.good : i == page ? Theme.accent : Theme.muted)
                                Text(ExerciseDB.name(e.exerciseId)).foregroundStyle(Theme.text)
                                Spacer()
                                Text("\(done) von \(e.sets.count)").foregroundStyle(Theme.muted).monospacedDigit()
                            }
                        }
                    }
                    .onMove { a, b in
                        store.activeSession?.exercises.move(fromOffsets: a, toOffset: b)
                        store.saveActiveSession()
                    }
                    Button { onAdd() } label: { Label("Übung hinzufügen", systemImage: "plus") }
                }
                Section {
                    Button("Training beenden", action: onFinish)
                    Button("Einheit verwerfen", role: .destructive, action: onDiscard)
                }
            }
            .navigationTitle(store.activeSession?.name ?? "Übungen")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { EditButton() }
                ToolbarItem(placement: .confirmationAction) { Button("Fertig") { dismiss() } }
            }
        }
        .presentationDetents([.medium, .large])
    }
}

// MARK: Zusammenfassung

struct SessionSummaryView: View {
    @Environment(DataStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    let session: StrengthSession

    private var rpeBinding: Binding<Int?> {
        Binding(get: { store.data.sessions.first { $0.id == session.id }?.rpe ?? session.rpe },
                set: { v in store.update { d in if let i = d.sessions.firstIndex(where: { $0.id == session.id }) { d.sessions[i].rpe = v } } })
    }

    var body: some View {
        let records = Strength.records(in: session, history: store.data.sessions)
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    VStack(spacing: 8) {
                        Image(systemName: "checkmark.circle.fill").font(.system(size: 60)).foregroundStyle(Theme.good)
                        Text("Geschafft").font(.title.weight(.semibold))
                    }
                    .frame(maxWidth: .infinity)
                    Card {
                        HStack {
                            StatInline(title: "Dauer", value: Fmt.clock((session.end ?? .now).timeIntervalSince(session.start)))
                            StatInline(title: "Sätze", value: "\(session.doneSets)")
                            StatInline(title: "Bewegt", value: Fmt.num(session.volume / 1000, 1) + " t")
                        }
                    }
                    if !records.isEmpty {
                        SectionHeader("Neue Bestwerte")
                        RowGroup {
                            ForEach(records, id: \.exerciseId) { r in
                                ListRow(icon: "trophy.fill", color: Theme.food, title: ExerciseDB.name(r.exerciseId),
                                        subtitle: "Rechnerisches Maximum, vorher \(Fmt.num(r.previous)) kg", value: "\(Fmt.num(r.oneRM)) kg", valueColor: Theme.good, chevron: false)
                            }
                        }
                    }
                    Card { RPEPicker(value: rpeBinding) }
                }
                .padding(16)
            }
            .screenBackground()
            .safeAreaInset(edge: .bottom) {
                Button("Fertig") { dismiss() }.buttonStyle(.main).padding(.horizontal, 20).padding(.vertical, 10)
            }
        }
        .interactiveDismissDisabled(false)
    }
}
