import SwiftUI

/// Erscheinungsbild der App. Hell ist der Standard.
enum AppLook: String, CaseIterable, Identifiable {
    case light, system, dark
    var id: String { rawValue }
    var label: String {
        switch self {
        case .light: return "Hell"
        case .system: return "Automatisch"
        case .dark: return "Dunkel"
        }
    }
    var scheme: ColorScheme? {
        switch self {
        case .light: return .light
        case .system: return nil
        case .dark: return .dark
        }
    }
}

/// Profil-Blatt: alles, was man selten braucht. Öffnet sich über das Personen-Symbol auf Heute.
struct ProfileView: View {
    @Environment(AppModel.self) private var model
    @Environment(DataStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @AppStorage("look") private var look = AppLook.light

    var body: some View {
        NavigationStack {
            List {
                Section {
                    NavigationLink { PersonSettings() } label: {
                        HStack(spacing: 14) {
                            Image(systemName: "person.crop.circle.fill").font(.system(size: 46)).foregroundStyle(Theme.accent)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(store.data.profile.name.isEmpty ? "Dein Profil" : store.data.profile.name).font(.title3.weight(.semibold))
                                Text("Körperdaten, Ziel, Eiweiß").font(.subheadline).foregroundStyle(Theme.muted)
                            }
                        }
                        .padding(.vertical, 4)
                    }
                }
                Section("Auswertung") {
                    row("Wochenbericht", "chart.bar.fill", Theme.accent) { WeeklyReportView() }
                    row("Erkenntnisse", "lightbulb.fill", Theme.food) { FindingsView() }
                }
                Section("Einstellungen") {
                    Picker(selection: $look) {
                        ForEach(AppLook.allCases) { Text($0.label).tag($0) }
                    } label: { label("Erscheinungsbild", "circle.lefthalf.filled", Color(uiColor: .systemGray)) }
                    row("Training und Puls", "figure.run", Theme.accent) { TrainingSettings() }
                    row("Schlaf und Wecker", "bed.double.fill", Theme.sleep) { SleepPrefsView() }
                    row("Mitteilungen", "bell.badge.fill", Theme.heart) { ReminderSettings() }
                    row("Coach", "sparkles", Theme.body) { CoachSettings() }
                }
                Section("Daten") {
                    row("Apple Health", "heart.fill", Theme.load) { HealthSettings() }
                    row("iCloud-Backup", "icloud.fill", Theme.water) { BackupView() }
                    row("Daten exportieren", "square.and.arrow.up", Color(uiColor: .systemGray)) { ExportView() }
                    row("Widgets", "square.grid.2x2.fill", Color(uiColor: .systemGray)) { WidgetGallery(page: 0) }
                }
                Section {
                    Link(destination: URL(string: "https://github.com/nicosellmaier/fitness-app/blob/main/docs/WISSENSCHAFT.md")!) {
                        label("So rechnet die App", "book.fill", Theme.good)
                    }
                } footer: {
                    Text("Form \(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "") (\(Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? ""))")
                        .frame(maxWidth: .infinity).padding(.top, 8)
                }
            }
            .listStyle(.insetGrouped)
            .navigationTitle("Profil")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Fertig") { dismiss() } } }
        }
        .preferredColorScheme(look.scheme)
    }

    private func label(_ title: String, _ icon: String, _ color: Color) -> some View {
        HStack(spacing: 12) {
            IconTile(icon: icon, color: color)
            Text(title).foregroundStyle(Theme.text)
        }
    }

    private func row<D: View>(_ title: String, _ icon: String, _ color: Color, @ViewBuilder _ destination: @escaping () -> D) -> some View {
        NavigationLink { destination() } label: { label(title, icon, color) }
    }
}

// MARK: Unterseiten

struct PersonSettings: View {
    @Environment(AppModel.self) private var model
    @Environment(DataStore.self) private var store

    var body: some View {
        let p = store.data.profile
        SwiftUI.Form {
            Section("Person") {
                TextField("Vorname", text: store.binding(\.profile.name))
                Picker("Geschlecht", selection: store.binding(\.profile.sex)) { ForEach(Sex.allCases) { Text($0.label).tag($0) } }
                Stepper("Geburtsjahr: \(String(p.birthYear))", value: store.binding(\.profile.birthYear), in: 1940...2015)
                Stepper("Größe: \(Int(p.heightCm)) cm", value: store.binding(\.profile.heightCm), in: 140...215)
                Stepper("Gewicht: \(Fmt.num(p.weightKg, 1)) kg", value: store.binding(\.profile.weightKg), in: 40...160, step: 0.5)
                if let w = model.weightKg {
                    LabeledContent("Apple Health", value: "\(Fmt.num(w, 1)) kg")
                }
            }
            Section {
                Picker("Ziel", selection: store.binding(\.profile.goal)) { ForEach(NutritionGoal.allCases) { Text($0.label).tag($0) } }
                Stepper("Eiweiß: \(Fmt.num(p.proteinPerKg, 1)) g pro kg", value: store.binding(\.profile.proteinPerKg), in: 1.0...2.6, step: 0.1)
            } header: {
                Text("Ernährung")
            } footer: {
                Text("Abnehmen zieht 400 kcal ab, Muskelaufbau legt 250 kcal drauf. Sinnvoll sind 1,6 bis 2,0 g Eiweiß pro kg.")
            }
        }
        .navigationTitle("Profil")
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct TrainingSettings: View {
    @Environment(AppModel.self) private var model
    @Environment(DataStore.self) private var store

    var body: some View {
        @Bindable var m = model
        SwiftUI.Form {
            Section {
                Stepper("Satzpause: \(Fmt.clock(Double(store.data.profile.restSeconds)))", value: store.binding(\.profile.restSeconds), in: 30...300, step: 15)
                Toggle("In Apple Health sichern", isOn: store.binding(\.profile.saveStrengthToHealth))
            } header: {
                Text("Kraft")
            } footer: {
                Text("Schwere Grundübungen bekommen mehr Pause, kleine Übungen weniger.")
            }
            Section {
                Stepper("Maximalpuls: \(Int(model.maxHR)) bpm", value: $m.maxHR, in: 150...220)
            } header: {
                Text("Puls")
            } footer: {
                Text("Bestimmt Zonen und Belastung. Am genauesten ist der höchste Wert aus einem harten Wettkampf.")
            }
        }
        .navigationTitle("Training und Puls")
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct ReminderSettings: View {
    @Environment(DataStore.self) private var store

    var body: some View {
        let r = store.data.reminders
        SwiftUI.Form {
            Section {
                toggle("Morgenbriefing", \.reminders.briefing)
                if r.briefing { DatePicker("Uhrzeit", selection: briefingTime, displayedComponents: .hourAndMinute) }
                toggle("Journal ausfüllen", \.reminders.journal)
                if r.journal { Stepper("Um \(r.journalHour):00 Uhr", value: store.binding(\.reminders.journalHour), in: 6...22) }
                toggle("Wochenbericht montags", \.reminders.weeklyReport)
            }
            Section("Ernährung") {
                toggle("Essen eintragen", \.reminders.meals)
                toggle("Trinken", \.reminders.water)
                Stepper("Trinkziel: \(Fmt.num(r.waterGoalMl / 1000, 2)) l", value: store.binding(\.reminders.waterGoalMl), in: 1000...5000, step: 250)
            }
            Section {
                toggle("Vor der Schlafenszeit", \.profile.bedtimeReminder)
            } footer: {
                Text("Alle Mitteilungen plant das iPhone selbst. Es geht nichts an einen Server.")
            }
        }
        .navigationTitle("Mitteilungen")
        .navigationBarTitleDisplayMode(.inline)
    }

    /// Beim Einschalten einmal die Systemerlaubnis holen
    private func toggle(_ title: String, _ path: WritableKeyPath<AppData, Bool>) -> some View {
        let b = store.binding(path)
        return Toggle(title, isOn: Binding(get: { b.wrappedValue }, set: { on in
            b.wrappedValue = on
            if on { Task { await Notifications.requestPermission() } }
        }))
    }

    private var briefingTime: Binding<Date> {
        Binding(get: {
            Calendar.current.date(from: DateComponents(hour: store.data.reminders.briefingHour, minute: store.data.reminders.briefingMinute)) ?? .now
        }, set: { d in
            let c = Calendar.current.dateComponents([.hour, .minute], from: d)
            store.update { $0.reminders.briefingHour = c.hour ?? 7; $0.reminders.briefingMinute = c.minute ?? 30 }
        })
    }
}

struct CoachSettings: View {
    @State private var showSetup = false
    @State private var showMemory = false

    var body: some View {
        SwiftUI.Form {
            Section {
                Button("Verbindung") { showSetup = true }
                Button("Gedächtnis") { showMemory = true }
            } footer: {
                Text(CoachConfig.isConfigured ? "Verbunden mit deinem Worker." : "Noch nicht verbunden. Die Anleitung liegt im Repo unter docs/KI-COACH.md.")
            }
        }
        .navigationTitle("Coach")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showSetup) { CoachSetupView() }
        .sheet(isPresented: $showMemory) { CoachMemoryView() }
    }
}

struct HealthSettings: View {
    @Environment(AppModel.self) private var model
    @State private var demo = false

    var body: some View {
        SwiftUI.Form {
            Section {
                Button("Zugriff erneut anfragen") { Task { await model.requestAccess() } }
                if let e = model.errorText { Text(e).foregroundStyle(Theme.bad).font(.footnote) }
            } footer: {
                Text("Fehlt ein Wert, prüfe in den iPhone-Einstellungen unter Health, Datenzugriff, Form.")
            }
            Section {
                Toggle("Beispieldaten anzeigen", isOn: $demo)
                    .onChange(of: demo) { _, v in
                        guard v != model.forceDemo else { return }
                        model.forceDemo = v
                        Task { await model.load() }
                    }
            }
        }
        .navigationTitle("Apple Health")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { demo = model.forceDemo }
    }
}
