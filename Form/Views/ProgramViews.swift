import SwiftUI

struct ProgramLibraryView: View {
    var body: some View {
        ScrollView {
            RowGroup {
                ForEach(Presets.programs) { p in
                    NavigationLink { ProgramDetailView(program: p) } label: {
                        ListRow(icon: p.icon, color: Theme.lift, title: p.name, subtitle: "\(p.level), \(p.days), \(p.minutes) min")
                    }
                }
            }
            .buttonStyle(.press)
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
        }
        .screenBackground()
        .navigationTitle("Programme")
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct ProgramDetailView: View {
    @Environment(DataStore.self) private var store
    let program: ProgramPreset
    @State private var confirm = false
    @State private var added = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 8) {
                    Text(program.summary).font(.body).fixedSize(horizontal: false, vertical: true)
                    Text("\(program.level), \(program.days), \(program.minutes) min, \(program.place)").font(.subheadline).foregroundStyle(Theme.muted)
                }
                .padding(.horizontal, 4)
                ForEach(program.routines) { r in
                    SectionHeader(r.name)
                    RowGroup {
                        ForEach(r.items) { it in
                            ListRow(title: ExerciseDB.name(it.exerciseId),
                                    value: "\(it.sets) × \(it.repMin)–\(it.repMax)" + (SetText.timed.contains(it.exerciseId) ? " s" : ""), chevron: false)
                        }
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
        }
        .screenBackground()
        .safeAreaInset(edge: .bottom) {
            Button(added ? "Übernommen" : "Programm übernehmen") { confirm = true }
                .buttonStyle(.main).disabled(added)
                .sensoryFeedback(.success, trigger: added)
                .padding(.horizontal, 20).padding(.vertical, 10)
        }
        .navigationTitle(program.name)
        .navigationBarTitleDisplayMode(.large)
        .confirmationDialog("Programm übernehmen", isPresented: $confirm, titleVisibility: .visible) {
            Button("Zu meinen Routinen hinzufügen") { apply(replace: false) }
            if !store.data.routines.isEmpty {
                Button("Meine Routinen ersetzen", role: .destructive) { apply(replace: true) }
            }
        } message: {
            Text("Dein Verlauf und deine Bestwerte bleiben erhalten.")
        }
    }

    private func apply(replace: Bool) {
        // Neue IDs, damit ein Programm mehrfach übernommen werden kann
        let fresh = program.routines.map { r in
            Routine(name: r.name, items: r.items.map { RoutineItem(exerciseId: $0.exerciseId, sets: $0.sets, repMin: $0.repMin, repMax: $0.repMax) })
        }
        store.update { d in
            if replace { d.routines = fresh } else { d.routines += fresh }
        }
        withAnimation(.snappy) { added = true }
    }
}

// MARK: Profil beim ersten Start

struct ProfileSetupView: View {
    @Environment(DataStore.self) private var store
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var p = Profile()
    @State private var page = 0

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                TabView(selection: $page) {
                    about.tag(0)
                    goals.tag(1)
                }
                .tabViewStyle(.page(indexDisplayMode: .never))
                .animation(.snappy, value: page)
                HStack(spacing: 6) {
                    ForEach(0..<2, id: \.self) { i in
                        Capsule().fill(i == page ? Theme.accent : Theme.track).frame(width: i == page ? 22 : 8, height: 8)
                    }
                }
                .animation(.snappy, value: page)
                .padding(.vertical, 12)
                Button {
                    if page == 0 { page = 1 } else { save() }
                } label: {
                    Text(page == 0 ? "Weiter" : "Los geht's").font(.headline).frame(maxWidth: .infinity).padding(.vertical, 16)
                        .background(Theme.accent, in: RoundedRectangle(cornerRadius: 18, style: .continuous)).foregroundStyle(Theme.onAccent)
                }
                .buttonStyle(.press)
                .sensoryFeedback(.impact(weight: .medium), trigger: page)
                .padding(.horizontal, 20)
                .padding(.bottom, 12)
            }
            .background(Theme.bg.ignoresSafeArea())
            .navigationTitle("Willkommen")
            .navigationBarTitleDisplayMode(.inline)
            .onAppear { p = store.data.profile }
        }
        .interactiveDismissDisabled()
    }

    private var about: some View {
        SwiftUI.Form {
            Section {
                TextField("Vorname", text: $p.name)
                Picker("Geschlecht", selection: $p.sex) {
                    ForEach(Sex.allCases) { Text($0.label).tag($0) }
                }
                Stepper("Geburtsjahr: \(String(p.birthYear))", value: $p.birthYear, in: 1940...2015)
                Stepper("Größe: \(Int(p.heightCm)) cm", value: $p.heightCm, in: 140...215)
                Stepper("Gewicht: \(Fmt.num(p.weightKg, 1)) kg", value: $p.weightKg, in: 40...160, step: 0.5)
            } header: {
                Text("Über dich")
            } footer: {
                Text("Für Kalorienziel, Belastung und Form-Alter. Alles bleibt auf diesem iPhone.")
            }
        }
        .scrollContentBackground(.hidden)
    }

    private var goals: some View {
        SwiftUI.Form {
            Section("Ernährung") {
                Picker("Ziel", selection: $p.goal) {
                    ForEach(NutritionGoal.allCases) { Text($0.label).tag($0) }
                }
            }
            Section {
                Label("Kraftprogramme und Laufpläne findest du im Tab Training.", systemImage: "figure.strengthtraining.traditional")
                    .font(.footnote)
            }
        }
        .scrollContentBackground(.hidden)
    }

    private func save() {
        var prof = p
        prof.name = prof.name.trimmingCharacters(in: .whitespaces)
        store.update { d in
            d.profile = prof
            d.profileDone = true
        }
        dismiss()
    }
}
