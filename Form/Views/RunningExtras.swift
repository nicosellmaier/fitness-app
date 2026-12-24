import SwiftUI
import Charts

// MARK: RPE

struct RPEPicker: View {
    @Binding var value: Int?
    var title = "Wie anstrengend war es?"

    private let labels = ["", "sehr leicht", "leicht", "leicht", "moderat", "moderat", "anstrengend", "anstrengend", "hart", "sehr hart", "maximal"]

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(title).font(.subheadline.weight(.semibold))
                Spacer()
                if let v = value { Text(labels[v].capitalizedFirst).font(.subheadline).foregroundStyle(color(v)) }
            }
            HStack(spacing: 5) {
                ForEach(1...10, id: \.self) { i in
                    Button { withAnimation(.snappy) { value = value == i ? nil : i } } label: {
                        Text("\(i)").font(.caption.weight(.semibold))
                            .frame(maxWidth: .infinity).frame(height: 36)
                            .background(value == i ? color(i) : Theme.card2, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                            .foregroundStyle(value == i ? Theme.onAccent : Theme.text)
                    }
                    .buttonStyle(.press)
                }
            }
            .sensoryFeedback(.selection, trigger: value)
        }
    }

    private func color(_ i: Int) -> Color { i <= 4 ? Theme.good : i <= 7 ? Theme.warn : Theme.bad }
}

/// RPE, Schuh und Notiz zu einem Workout aus Apple Health
struct WorkoutNoteCard: View {
    @Environment(DataStore.self) private var store
    let item: WorkoutItem
    @State private var note = WorkoutNote()
    @State private var text = ""

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: 14) {
                RPEPicker(value: Binding(get: { note.rpe }, set: { note.rpe = $0; save() }))
                if item.activity == .running {
                    let shoes = store.data.shoes.filter { !$0.retired }
                    if !shoes.isEmpty {
                        Divider().overlay(Theme.line)
                        HStack {
                            Label("Schuh", systemImage: "shoe.fill").font(.subheadline.weight(.semibold))
                            Spacer()
                            Picker("Schuh", selection: Binding(get: { note.shoeId }, set: { note.shoeId = $0; save() })) {
                                Text("Standard").tag(UUID?.none)
                                ForEach(shoes) { s in Text(s.name).tag(UUID?.some(s.id)) }
                            }
                            .tint(Theme.accent)
                        }
                    }
                    if item.indoor {
                        Toggle(isOn: Binding(get: { note.treadmill }, set: { note.treadmill = $0; save() })) {
                            Label("Laufband", systemImage: "figure.run.treadmill")
                        }
                        .tint(Theme.accent)
                    }
                }
                Divider().overlay(Theme.line)
                TextField("Notiz: Strecke, Wetter, wie es sich angefühlt hat", text: $text, axis: .vertical)
                    .lineLimit(1...4)
                    .onSubmit { note.text = text; save() }
                    .onChange(of: text) { _, v in note.text = v; save() }
            }
        }
        .onAppear { note = store.note(for: item); text = note.text }
    }

    private func save() { store.setNote(note, for: item) }
}

// MARK: Bestzeiten

struct RecordsView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let bests = Records.bests(model.workouts)
        let longest = Records.longest(model.workouts)
        let week = Records.biggestWeek(model.workouts)
        let streak = Records.streakWeeks(model.workouts)
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                if bests.isEmpty {
                    ContentUnavailableView("Noch keine Bestzeiten", systemImage: "trophy", description: Text("Sie entstehen aus deinen Läufen in Apple Health."))
                } else {
                    RowGroup {
                        ForEach(bests) { b in
                            NavigationLink { WorkoutDetailView(item: b.workout) } label: {
                                ListRow(title: b.label, subtitle: Fmt.shortDay(b.workout.start) + (b.estimated ? ", geschätzt" : ""),
                                        value: (b.estimated ? "≈ " : "") + Fmt.clock(b.seconds), valueColor: Theme.text)
                            }
                        }
                    }
                    .buttonStyle(.press)
                }
                RowGroup {
                    if let l = longest { ListRow(title: "Längster Lauf", subtitle: Fmt.shortDay(l.start), value: Fmt.km(l.distance ?? 0), chevron: false) }
                    if let w = week { ListRow(title: "Größte Woche", subtitle: "Ab \(Fmt.shortDay(w.0))", value: Fmt.num(w.1, 1) + " km", chevron: false) }
                    ListRow(title: "Wochen in Folge", value: "\(streak)", chevron: false)
                }
                if let v = model.vo2.last {
                    SectionHeader("Möglich mit deiner VO2max")
                    RowGroup {
                        ForEach(RaceDistance.allCases.filter { $0 != .ultra50 }) { d in
                            ListRow(title: d.label, value: Fmt.clock(VDOT.raceTime(meters: d.meters, vdot: v.value)), chevron: false)
                        }
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 30)
        }
        .screenBackground()
        .navigationTitle("Bestzeiten")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                InfoButton(title: "Bestzeiten", text: "Die Zeiten kommen aus deinen Läufen in Apple Health. War ein Lauf deutlich länger als die Distanz, schätzt die App aus dem Durchschnittstempo (≈).\n\nDie möglichen Zeiten rechnet die App aus deiner VO2max nach Daniels. Sie sind mit gezieltem Training realistisch, nicht ab morgen.")
            }
        }
    }
}

// MARK: Schuhe

struct ShoesView: View {
    @Environment(DataStore.self) private var store
    @Environment(AppModel.self) private var model
    @State private var editing: Shoe?

    var body: some View {
        List {
            if store.data.shoes.isEmpty {
                Text("Laufschuhe verlieren nach 600 bis 800 km ihre Dämpfung. Trag deine Schuhe ein, die App zählt die Kilometer aus deinen Läufen und warnt rechtzeitig.")
                    .font(.footnote).foregroundStyle(Theme.muted).listRowBackground(Theme.card)
            }
            ForEach(store.data.shoes.sorted { !$0.retired && $1.retired }) { s in
                let km = store.shoeKm(s, workouts: model.workouts)
                Button { editing = s } label: {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text(s.name).font(.subheadline.weight(.semibold)).foregroundStyle(s.retired ? Theme.muted : Theme.text)
                            if s.isDefault && !s.retired { Badge(text: "STANDARD", color: Theme.accent) }
                            if s.retired { Badge(text: "AUSGEMUSTERT", color: Theme.muted) }
                            Spacer()
                            Text("\(Fmt.num(km)) / \(Fmt.num(s.limitKm)) km").font(.subheadline.weight(.semibold)).foregroundStyle(km >= s.limitKm ? Theme.bad : km >= s.limitKm * 0.85 ? Theme.warn : Theme.text)
                        }
                        Bar(fraction: km / max(1, s.limitKm), color: km >= s.limitKm ? Theme.bad : km >= s.limitKm * 0.85 ? Theme.warn : Theme.good, height: 6)
                        if km >= s.limitKm * 0.85 && !s.retired {
                            Text(km >= s.limitKm ? "Grenze erreicht. Neue Schuhe schützen Knie und Achillessehne." : "Noch etwa \(Fmt.num(s.limitKm - km)) km, dann ist er durch.")
                                .font(.caption).foregroundStyle(Theme.warn)
                        }
                    }
                }
                .listRowBackground(Theme.card)
            }
        }
        .scrollContentBackground(.hidden)
        .background(Theme.bg.ignoresSafeArea())
        .navigationTitle("Schuhe")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .topBarTrailing) { Button { editing = Shoe(name: "", isDefault: store.data.shoes.isEmpty) } label: { Image(systemName: "plus") } } }
        .sheet(item: $editing) { s in ShoeEditor(shoe: s) }
    }
}

struct ShoeEditor: View {
    @Environment(DataStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State var shoe: Shoe

    var body: some View {
        NavigationStack {
            SwiftUI.Form {
                Section {
                    TextField("Modell, z. B. Pegasus 41", text: $shoe.name)
                    DatePicker("Seit", selection: $shoe.since, displayedComponents: .date)
                    Stepper("Schon gelaufen: \(Fmt.num(shoe.startKm)) km", value: $shoe.startKm, in: 0...2000, step: 10)
                    Stepper("Grenze: \(Fmt.num(shoe.limitKm)) km", value: $shoe.limitKm, in: 300...1500, step: 50)
                } footer: { Text("Leichte Wettkampfschuhe halten eher 400 km, gedämpfte Trainingsschuhe 700 bis 900 km.") }
                Section {
                    Toggle("Standardschuh", isOn: $shoe.isDefault)
                    Toggle("Ausgemustert", isOn: $shoe.retired)
                } footer: { Text("Läufe ohne zugeordneten Schuh zählen zum Standardschuh. Im Lauf-Detail kannst du den Schuh pro Lauf ändern.") }
                if store.data.shoes.contains(where: { $0.id == shoe.id }) {
                    Section { Button("Löschen", role: .destructive) { store.update { $0.shoes.removeAll { $0.id == shoe.id } }; dismiss() } }
                }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.bg.ignoresSafeArea())
            .navigationTitle(shoe.name.isEmpty ? "Neuer Schuh" : shoe.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Abbrechen") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Speichern") {
                        let s = shoe
                        store.update { d in
                            if s.isDefault { for i in d.shoes.indices { d.shoes[i].isDefault = false } }
                            if let i = d.shoes.firstIndex(where: { $0.id == s.id }) { d.shoes[i] = s } else { d.shoes.append(s) }
                        }
                        dismiss()
                    }
                    .disabled(shoe.name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
    }
}

// MARK: Wettkampftag

struct RaceDayView: View {
    @Environment(DataStore.self) private var store
    @Environment(AppModel.self) private var model
    @State private var targetMinutes: Double = 0
    @State private var showPreview = false

    var body: some View {
        if let plan = store.data.plan {
            let meters = plan.settings.distance.meters
            let predicted = VDOT.raceTime(meters: meters, vdot: plan.vdot)
            let target = targetMinutes > 0 ? targetMinutes * 60 : (plan.settings.targetSeconds ?? predicted)
            let start = Calendar.current.date(bySettingHour: 9, minute: 0, second: 0, of: plan.raceDay) ?? plan.raceDay
            let rp = RacePlan.make(distance: meters, targetSeconds: target, maxHR: model.maxHR, start: start)
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(plan.settings.raceName.isEmpty ? plan.settings.distance.label : plan.settings.raceName).font(.title2.weight(.semibold))
                        Text("\(Fmt.day(plan.raceDay)), noch \(max(0, Calendar.current.dateComponents([.day], from: Calendar.current.startOfDay(for: .now), to: plan.raceDay).day ?? 0)) Tage").font(.subheadline).foregroundStyle(Theme.muted)
                    }
                    .padding(.horizontal, 4)
                    Card {
                        VStack(alignment: .leading, spacing: 14) {
                            HStack {
                                VStack(alignment: .leading, spacing: 0) {
                                    Text("Zielzeit").font(.footnote).foregroundStyle(Theme.muted)
                                    BigValue(value: Fmt.clock(target))
                                }
                                Spacer()
                                Stepper("", value: $targetMinutes, in: 10...600, step: 1).labelsHidden()
                                    .onAppear { if targetMinutes == 0 { targetMinutes = (target / 60).rounded() } }
                            }
                            HStack {
                                StatInline(title: "Tempo", value: Fmt.pace(rp.goalPace) + " /km")
                                StatInline(title: "Prognose", value: Fmt.clock(predicted))
                                StatInline(title: "Puls anfangs", value: "≤ \(rp.hrCap)")
                            }
                        }
                    }
                    if target < predicted * 0.97 {
                        Verdict(text: "Dein Ziel liegt mehr als 3 % über deiner Form. Lieber nach Prognose starten und in der zweiten Hälfte zulegen.", color: Theme.warn).padding(.horizontal, 4)
                    }

                    Card {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Zwischenzeiten").font(.subheadline.weight(.semibold))
                            ForEach(rp.checkpoints, id: \.label) { c in
                                HStack {
                                    Text(c.label).font(.subheadline)
                                    Spacer()
                                    Text(Fmt.clock(c.time)).font(.subheadline.weight(.semibold)).monospacedDigit()
                                }
                            }
                            Divider().overlay(Theme.line)
                            HStack { Text("Ziel").font(.subheadline.weight(.semibold)); Spacer(); Text(Fmt.clock(target)).font(.subheadline.weight(.semibold)).monospacedDigit().foregroundStyle(Theme.accent) }
                        }
                    }

                    Card {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Tempo pro Kilometer").font(.subheadline.weight(.semibold))
                            Chart(rp.splits, id: \.km) { s in
                                LineMark(x: .value("km", s.km), y: .value("Tempo", -s.pace))
                                    .interpolationMethod(.stepCenter).foregroundStyle(Theme.accent).lineStyle(StrokeStyle(lineWidth: 2.5))
                            }
                            .chartYScale(domain: (-rp.goalPace * 1.05)...(-rp.goalPace * 0.95))
                            .chartYAxis { AxisMarks(position: .trailing, values: .automatic(desiredCount: 3)) { v in AxisGridLine(); AxisValueLabel { if let d = v.as(Double.self) { Text(Fmt.pace(-d)) } } } }
                            .frame(height: 120)
                            Text("Ruhig anlaufen, dann Zieltempo, am Ende zulegen. Oben ist schneller.").font(.footnote).foregroundStyle(Theme.muted)
                        }
                    }

                    if WatchExport.isSupported {
                        let run = PlannedRun(date: plan.raceDay, type: .race, title: "Wettkampf", purpose: "", structure: raceStructure(rp))
                        Button { showPreview = true } label: { Label("Pacing an Apple Watch senden", systemImage: "applewatch") }
                            .buttonStyle(.main)
                            .workoutPreview(WatchExport.workoutPlan(for: run, paces: plan.paces), isPresented: $showPreview)
                    }

                    Card {
                        VStack(alignment: .leading, spacing: 10) {
                            Text("Ablauf").font(.subheadline.weight(.semibold))
                            ForEach(rp.timeline, id: \.when) { t in
                                HStack(alignment: .top, spacing: 10) {
                                    Text(t.when).font(.footnote).foregroundStyle(Theme.muted).frame(width: 96, alignment: .leading)
                                    Text(t.what).font(.subheadline).fixedSize(horizontal: false, vertical: true)
                                }
                            }
                        }
                    }
                    Card {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Verpflegung und Puls").font(.subheadline.weight(.semibold))
                            ForEach(rp.fueling, id: \.self) { f in
                                HStack(alignment: .top, spacing: 8) {
                                    Image(systemName: "checkmark").font(.footnote.weight(.semibold)).foregroundStyle(Theme.good)
                                    Text(f).font(.subheadline).fixedSize(horizontal: false, vertical: true)
                                }
                            }
                            Text("Einlaufen: \(rp.warmup).").font(.footnote).foregroundStyle(Theme.soft)
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 30)
            }
            .screenBackground()
            .navigationTitle("Wettkampftag")
            .navigationBarTitleDisplayMode(.inline)
        }
    }

    /// Drei Abschnitte in Wettkampfzone, die Watch warnt nur bei Tempo-Abweichung
    private func raceStructure(_ rp: RacePlan) -> RunStructure {
        let d = rp.distance
        var s = RunStructure()
        s.blocks = [
            Block(repeats: 1, work: .m(d * 0.1, .race)),
            Block(repeats: 1, work: .m(d * 0.7, .race)),
            Block(repeats: 1, work: .m(d * 0.2, .race)),
        ]
        return s
    }
}

// MARK: Plan pausieren

struct PlanPauseSheet: View {
    @Environment(DataStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var until = Calendar.current.addDays(7, to: .now)

    var body: some View {
        NavigationStack {
            SwiftUI.Form {
                Section {
                    DatePicker("Pause bis", selection: $until, in: Date.now..., displayedComponents: .date)
                } footer: {
                    Text("Urlaub, Prüfungen, Dienstreise. Alle Läufe bis dahin werden zu Ruhetagen. Der Plan läuft danach normal weiter, bei mehr als 10 Tagen Pause startet er mit zwei lockeren Tagen.")
                }
                if store.data.planPausedUntil != nil {
                    Section { Button("Pause beenden", role: .destructive) { store.update { $0.planPausedUntil = nil }; dismiss() } }
                }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.bg.ignoresSafeArea())
            .navigationTitle("Plan pausieren")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Abbrechen") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Pausieren") { let u = Calendar.current.startOfDay(for: until); store.update { $0.planPausedUntil = u }; dismiss() } }
            }
        }
        .presentationDetents([.medium])
    }
}
