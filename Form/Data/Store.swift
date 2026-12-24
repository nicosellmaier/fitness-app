import SwiftUI
import Observation

// MARK: Profil

enum Sex: String, Codable, CaseIterable, Identifiable {
    case male, female
    var id: String { rawValue }
    var label: String { self == .male ? "Männlich" : "Weiblich" }
}

enum NutritionGoal: String, Codable, CaseIterable, Identifiable {
    case cut, maintain, bulk
    var id: String { rawValue }
    var label: String {
        switch self {
        case .cut: return "Abnehmen"
        case .maintain: return "Gewicht halten"
        case .bulk: return "Muskelaufbau"
        }
    }
    var kcalDelta: Double {
        switch self {
        case .cut: return -400
        case .maintain: return 0
        case .bulk: return 250
        }
    }
}

struct Profile: Codable, Hashable {
    var sex: Sex = .male
    var birthYear: Int = 2003
    var heightCm: Double = 180
    var weightKg: Double = 75
    var goal: NutritionGoal = .maintain
    var proteinPerKg: Double = 1.8
    var restSeconds: Int = 120
    var saveStrengthToHealth: Bool = true
    var bedtimeReminder: Bool = false
    var name: String = ""

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = Profile()
        sex = (try? c.decodeIfPresent(Sex.self, forKey: .sex)) ?? d.sex
        birthYear = (try? c.decodeIfPresent(Int.self, forKey: .birthYear)) ?? d.birthYear
        heightCm = (try? c.decodeIfPresent(Double.self, forKey: .heightCm)) ?? d.heightCm
        weightKg = (try? c.decodeIfPresent(Double.self, forKey: .weightKg)) ?? d.weightKg
        goal = (try? c.decodeIfPresent(NutritionGoal.self, forKey: .goal)) ?? d.goal
        proteinPerKg = (try? c.decodeIfPresent(Double.self, forKey: .proteinPerKg)) ?? d.proteinPerKg
        restSeconds = (try? c.decodeIfPresent(Int.self, forKey: .restSeconds)) ?? d.restSeconds
        saveStrengthToHealth = (try? c.decodeIfPresent(Bool.self, forKey: .saveStrengthToHealth)) ?? d.saveStrengthToHealth
        bedtimeReminder = (try? c.decodeIfPresent(Bool.self, forKey: .bedtimeReminder)) ?? d.bedtimeReminder
        name = (try? c.decodeIfPresent(String.self, forKey: .name)) ?? d.name
    }

    var age: Int { max(14, Calendar.current.component(.year, from: .now) - birthYear) }
}

// MARK: Krafttraining

struct RoutineItem: Identifiable, Codable, Hashable {
    var id = UUID()
    var exerciseId: String
    var sets: Int = 3
    var repMin: Int = 6
    var repMax: Int = 10
    var superset: Int? = nil
    var note: String = ""

    init(exerciseId: String, sets: Int = 3, repMin: Int = 6, repMax: Int = 10, superset: Int? = nil, note: String = "") {
        self.exerciseId = exerciseId; self.sets = sets; self.repMin = repMin; self.repMax = repMax; self.superset = superset; self.note = note
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = (try? c.decode(UUID.self, forKey: .id)) ?? UUID()
        exerciseId = try c.decode(String.self, forKey: .exerciseId)
        sets = (try? c.decode(Int.self, forKey: .sets)) ?? 3
        repMin = (try? c.decode(Int.self, forKey: .repMin)) ?? 6
        repMax = (try? c.decode(Int.self, forKey: .repMax)) ?? 10
        superset = try? c.decodeIfPresent(Int.self, forKey: .superset)
        note = (try? c.decodeIfPresent(String.self, forKey: .note)) ?? ""
    }
}

struct Routine: Identifiable, Codable, Hashable {
    var id = UUID()
    var name: String
    var items: [RoutineItem]
}

struct SetEntry: Identifiable, Codable, Hashable {
    var id = UUID()
    var weight: Double
    var reps: Int
    var done: Bool = false

    init(id: UUID = UUID(), weight: Double, reps: Int, done: Bool = false) {
        self.id = id; self.weight = weight; self.reps = reps; self.done = done
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = (try? c.decode(UUID.self, forKey: .id)) ?? UUID()
        weight = (try? c.decode(Double.self, forKey: .weight)) ?? 0
        reps = (try? c.decode(Int.self, forKey: .reps)) ?? 0
        done = (try? c.decode(Bool.self, forKey: .done)) ?? false
    }
}

struct SessionExercise: Identifiable, Codable, Hashable {
    var id = UUID()
    var exerciseId: String
    var repMin: Int
    var repMax: Int
    var sets: [SetEntry]
    var replaced: String? = nil
    /// Supersatz-Gruppe: Übungen mit derselben Nummer werden im Wechsel gemacht
    var superset: Int? = nil
    var note: String = ""

    init(id: UUID = UUID(), exerciseId: String, repMin: Int, repMax: Int, sets: [SetEntry], replaced: String? = nil, superset: Int? = nil, note: String = "") {
        self.id = id; self.exerciseId = exerciseId; self.repMin = repMin; self.repMax = repMax
        self.sets = sets; self.replaced = replaced; self.superset = superset; self.note = note
    }

    // Tolerant lesen: Fehlt in alten Daten ein neues Feld, gilt der Standardwert.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = (try? c.decode(UUID.self, forKey: .id)) ?? UUID()
        exerciseId = try c.decode(String.self, forKey: .exerciseId)
        repMin = (try? c.decode(Int.self, forKey: .repMin)) ?? 6
        repMax = (try? c.decode(Int.self, forKey: .repMax)) ?? 10
        sets = (try? c.decode([SetEntry].self, forKey: .sets)) ?? []
        replaced = try? c.decodeIfPresent(String.self, forKey: .replaced)
        superset = try? c.decodeIfPresent(Int.self, forKey: .superset)
        note = (try? c.decodeIfPresent(String.self, forKey: .note)) ?? ""
    }
}

struct StrengthSession: Identifiable, Codable, Hashable {
    var id = UUID()
    var routineId: UUID?
    var name: String
    var start: Date
    var end: Date?
    var exercises: [SessionExercise]
    /// Anstrengung 1 bis 10, nach der Einheit abgefragt
    var rpe: Int? = nil
    var note: String = ""

    init(id: UUID = UUID(), routineId: UUID?, name: String, start: Date, end: Date? = nil, exercises: [SessionExercise], rpe: Int? = nil, note: String = "") {
        self.id = id; self.routineId = routineId; self.name = name; self.start = start; self.end = end
        self.exercises = exercises; self.rpe = rpe; self.note = note
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = (try? c.decode(UUID.self, forKey: .id)) ?? UUID()
        routineId = try? c.decodeIfPresent(UUID.self, forKey: .routineId)
        name = (try? c.decode(String.self, forKey: .name)) ?? "Krafttraining"
        start = try c.decode(Date.self, forKey: .start)
        end = try? c.decodeIfPresent(Date.self, forKey: .end)
        exercises = (try? c.decode([SessionExercise].self, forKey: .exercises)) ?? []
        rpe = try? c.decodeIfPresent(Int.self, forKey: .rpe)
        note = (try? c.decodeIfPresent(String.self, forKey: .note)) ?? ""
    }

    var volume: Double {
        exercises.reduce(0) { acc, e in acc + e.sets.filter(\.done).reduce(0) { $0 + $1.weight * Double($1.reps) } }
    }
    var doneSets: Int { exercises.reduce(0) { $0 + $1.sets.filter(\.done).count } }
}

// MARK: Verletzung und Krankheit

enum Side: String, Codable, CaseIterable, Identifiable {
    case left, right, both
    var id: String { rawValue }
    var label: String {
        switch self {
        case .left: return "links"
        case .right: return "rechts"
        case .both: return "beidseitig"
        }
    }
}

struct Injury: Identifiable, Codable, Hashable {
    var id = UUID()
    var region: BodyRegion
    var side: Side? = nil
    var severity: Int = 2
    var start: Date = .now
    var expectedDays: Int = 14
    var resolved: Date? = nil
    var note: String = ""

    var active: Bool { resolved == nil }
    var title: String { region.label + (side.map { " " + $0.label } ?? "") }
    var severityLabel: String { ["", "Ziept leicht", "Schmerz bei Belastung", "Schmerz auch in Ruhe"][max(1, min(3, severity))] }
    var expectedEnd: Date { Calendar.current.addDays(expectedDays, to: start) }
}

struct Illness: Codable, Hashable {
    var start: Date = .now
    var aboveNeckOnly: Bool = true
    var fever: Bool = false
    var resolved: Date? = nil

    var active: Bool { resolved == nil }
}

/// Was durch Verletzung oder Krankheit gerade nicht geht
struct Restrictions {
    var blockedRegions: Set<BodyRegion> = []
    var runAllowed = true
    var runEasyOnly = false
    var trainingPaused = false
    var strengthAllowed = true
    /// Gründe, die das Laufen einschränken
    var reasons: [String] = []
    /// Alle aktiven Verletzungen und Krankheiten
    var allReasons: [String] = []

    var isEmpty: Bool { blockedRegions.isEmpty && runAllowed && !runEasyOnly && !trainingPaused }
    var affectsRunning: Bool { !runAllowed || runEasyOnly || trainingPaused }

    static func from(injuries: [Injury], illness: Illness?) -> Restrictions {
        var r = Restrictions()
        for i in injuries where i.active {
            r.blockedRegions.insert(i.region)
            r.allReasons.append(i.title)
            if i.region.affectsRunning {
                if i.severity >= 2 { r.runAllowed = false } else { r.runEasyOnly = true }
                r.reasons.append(i.title)
            }
        }
        let cal = Calendar.current
        if let ill = illness {
            if ill.active {
                if ill.fever || !ill.aboveNeckOnly {
                    r.trainingPaused = true
                    r.runAllowed = false
                    r.strengthAllowed = false
                } else {
                    r.runEasyOnly = true
                }
                r.reasons.append("Krankheit")
                r.allReasons.append("Krankheit")
            } else if let res = ill.resolved, cal.dateComponents([.day], from: cal.startOfDay(for: res), to: cal.startOfDay(for: .now)).day ?? 99 < 3 {
                r.runEasyOnly = true
                r.reasons.append("Wiedereinstieg nach Krankheit")
                r.allReasons.append("Wiedereinstieg nach Krankheit")
            }
        }
        return r
    }
}

// MARK: Journal

struct JournalBehavior: Identifiable, Codable, Hashable {
    var id: String
    var label: String
    var icon: String
    var question: String
    var custom = false

    static let defaults: [JournalBehavior] = [
        JournalBehavior(id: "alcohol", label: "Alkohol", icon: "wineglass", question: "Alkohol getrunken?"),
        JournalBehavior(id: "caffeine_late", label: "Koffein nach 14 Uhr", icon: "cup.and.saucer", question: "Koffein nach 14 Uhr?"),
        JournalBehavior(id: "late_meal", label: "Spät gegessen", icon: "fork.knife", question: "Weniger als 2 Stunden vor dem Schlafen gegessen?"),
        JournalBehavior(id: "screen_bed", label: "Handy im Bett", icon: "iphone", question: "Im Bett noch aufs Handy geschaut?"),
        JournalBehavior(id: "stress", label: "Stressiger Tag", icon: "brain.head.profile", question: "War der Tag stressig?"),
        JournalBehavior(id: "sick", label: "Krankheitsgefühl", icon: "allergens", question: "Krank oder angeschlagen gefühlt?"),
        JournalBehavior(id: "hydrated", label: "Genug getrunken", icon: "drop", question: "Mindestens 2 Liter Wasser?"),
        JournalBehavior(id: "mobility", label: "Dehnen / Mobility", icon: "figure.flexibility", question: "Gedehnt oder Mobility gemacht?"),
        JournalBehavior(id: "sauna", label: "Sauna", icon: "flame", question: "In der Sauna gewesen?"),
        JournalBehavior(id: "reading", label: "Gelesen vorm Schlafen", icon: "book", question: "Vor dem Schlafen gelesen statt Bildschirm?"),
    ]

    static let fmt: DateFormatter = {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = .current
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    static func key(_ d: Date) -> String { fmt.string(from: d) }
    static func date(_ k: String) -> Date? { fmt.date(from: k) }
}

// MARK: KI-Coach

struct CoachMessage: Identifiable, Codable, Hashable {
    var id = UUID()
    var role: String        // "user" oder "assistant"
    var text: String
    var date: Date = .now
}

// MARK: Gesamte gespeicherte Daten

/// Notiz zu einem Workout aus Apple Health (RPE, Schuh, Text)
struct WorkoutNote: Codable, Hashable {
    var rpe: Int? = nil
    var shoeId: UUID? = nil
    var text: String = ""
    var treadmill: Bool = false

    init(rpe: Int? = nil, shoeId: UUID? = nil, text: String = "", treadmill: Bool = false) {
        self.rpe = rpe; self.shoeId = shoeId; self.text = text; self.treadmill = treadmill
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        rpe = try? c.decodeIfPresent(Int.self, forKey: .rpe)
        shoeId = try? c.decodeIfPresent(UUID.self, forKey: .shoeId)
        text = (try? c.decodeIfPresent(String.self, forKey: .text)) ?? ""
        treadmill = (try? c.decodeIfPresent(Bool.self, forKey: .treadmill)) ?? false
    }
}

struct Shoe: Identifiable, Codable, Hashable {
    var id = UUID()
    var name: String
    var startKm: Double = 0
    var limitKm: Double = 700
    var since: Date = .now
    var retired: Bool = false
    var isDefault: Bool = false
}

/// Schnell-Eintrag für Wasser (ml) pro Tag
struct WaterLog: Codable, Hashable {
    var ml: Double = 0
}

/// Liest eine Liste Eintrag für Eintrag. Ein unlesbarer Eintrag kostet nur sich selbst, nie die ganze Liste.
struct LossyList<T: Codable>: Codable {
    var items: [T] = []
    /// Anzahl der Einträge, die nicht gelesen werden konnten
    var skipped = 0

    private struct Anything: Codable {}

    init(from decoder: Decoder) throws {
        var c = try decoder.unkeyedContainer()
        while !c.isAtEnd {
            if let v = try? c.decode(T.self) {
                items.append(v)
            } else {
                let before = c.currentIndex
                _ = try? c.decode(Anything.self)
                skipped += 1
                if c.currentIndex == before { break }
            }
        }
    }

    func encode(to encoder: Encoder) throws { try items.encode(to: encoder) }
}

extension KeyedDecodingContainer {
    func list<T: Codable>(_ key: Key, _ skipped: inout Int) -> [T] {
        guard contains(key) else { return [] }
        guard let l = try? decode(LossyList<T>.self, forKey: key) else { skipped += 1; return [] }
        skipped += l.skipped
        return l.items
    }
}

struct AppData: Codable {
    var profile = Profile()
    var routines: [Routine] = []
    var sessions: [StrengthSession] = []
    var customExercises: [Exercise] = []
    var injuries: [Injury] = []
    var illness: Illness? = nil
    var plan: TrainingPlan? = nil
    var foods: [FoodItem] = []
    var entries: [FoodEntry] = []
    var seeded = false
    /// Tag (yyyy-MM-dd) → Verhalten → ja/nein
    var journal: [String: [String: Bool]] = [:]
    var customBehaviors: [JournalBehavior] = []
    var hiddenBehaviors: [String] = []
    var coachMemory: [String] = []
    var coachHistory: [CoachMessage] = []
    var sleepPrefs = SleepPrefs()
    /// Profil beim ersten Start ausgefüllt
    var profileDone = false
    /// Zeitpunkt des letzten Speicherns, entscheidet beim Start zwischen lokaler und iCloud-Kopie
    var savedAt = Date.distantPast
    /// Workout-UUID → RPE, Schuh, Notiz
    var workoutNotes: [String: WorkoutNote] = [:]
    var shoes: [Shoe] = []
    /// Tag (yyyy-MM-dd) → Wasser in ml
    var water: [String: Double] = [:]
    /// Tag (yyyy-MM-dd) → Gewicht in kg (manuell eingetragen)
    var weightLog: [String: Double] = [:]
    var recipes: [Recipe] = []
    var mealTemplates: [MealTemplate] = []
    var favoriteFoods: [String] = []
    /// Plan pausiert bis (Urlaub)
    var planPausedUntil: Date? = nil
    var reminders = ReminderPrefs()
    /// Beim Lesen übersprungene Einträge. Wird nicht gespeichert, löst nur eine Sicherheitskopie aus.
    var skippedOnRead = 0

    init() {}

    private enum CodingKeys: String, CodingKey {
        case profile, routines, sessions, customExercises, injuries, illness, plan, foods, entries, seeded
        case journal, customBehaviors, hiddenBehaviors, coachMemory, coachHistory, sleepPrefs, profileDone, savedAt
        case workoutNotes, shoes, water, weightLog, recipes, mealTemplates, favoriteFoods, planPausedUntil, reminders
    }

    var behaviors: [JournalBehavior] {
        (JournalBehavior.defaults + customBehaviors).filter { !hiddenBehaviors.contains($0.id) }
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        profile = (try? c.decodeIfPresent(Profile.self, forKey: .profile)) ?? Profile()
        routines = c.list(.routines, &skippedOnRead)
        sessions = c.list(.sessions, &skippedOnRead)
        customExercises = c.list(.customExercises, &skippedOnRead)
        injuries = c.list(.injuries, &skippedOnRead)
        illness = try? c.decodeIfPresent(Illness.self, forKey: .illness)
        plan = try? c.decodeIfPresent(TrainingPlan.self, forKey: .plan)
        foods = c.list(.foods, &skippedOnRead)
        entries = c.list(.entries, &skippedOnRead)
        seeded = (try? c.decodeIfPresent(Bool.self, forKey: .seeded)) ?? false
        journal = (try? c.decodeIfPresent([String: [String: Bool]].self, forKey: .journal)) ?? [:]
        customBehaviors = c.list(.customBehaviors, &skippedOnRead)
        hiddenBehaviors = (try? c.decodeIfPresent([String].self, forKey: .hiddenBehaviors)) ?? []
        coachMemory = (try? c.decodeIfPresent([String].self, forKey: .coachMemory)) ?? []
        coachHistory = c.list(.coachHistory, &skippedOnRead)
        sleepPrefs = (try? c.decodeIfPresent(SleepPrefs.self, forKey: .sleepPrefs)) ?? SleepPrefs()
        // Bestehende Daten ohne das Feld stammen von vor dem Profil-Dialog: nicht erneut fragen
        profileDone = (try? c.decodeIfPresent(Bool.self, forKey: .profileDone)) ?? true
        savedAt = (try? c.decodeIfPresent(Date.self, forKey: .savedAt)) ?? .distantPast
        workoutNotes = (try? c.decodeIfPresent([String: WorkoutNote].self, forKey: .workoutNotes)) ?? [:]
        shoes = c.list(.shoes, &skippedOnRead)
        water = (try? c.decodeIfPresent([String: Double].self, forKey: .water)) ?? [:]
        weightLog = (try? c.decodeIfPresent([String: Double].self, forKey: .weightLog)) ?? [:]
        recipes = c.list(.recipes, &skippedOnRead)
        mealTemplates = c.list(.mealTemplates, &skippedOnRead)
        favoriteFoods = (try? c.decodeIfPresent([String].self, forKey: .favoriteFoods)) ?? []
        planPausedUntil = try? c.decodeIfPresent(Date.self, forKey: .planPausedUntil)
        reminders = (try? c.decodeIfPresent(ReminderPrefs.self, forKey: .reminders)) ?? ReminderPrefs()
    }
}

@Observable
final class DataStore {
    private(set) var data = AppData()
    var activeSession: StrengthSession?

    private let url = AppGroup.containerURL.appendingPathComponent("form-data.json")
    private let sessionURL = AppGroup.containerURL.appendingPathComponent("form-active-session.json")

    init() {
        let dec = JSONDecoder()
        dec.dateDecodingStrategy = .secondsSince1970
        if let d = try? Data(contentsOf: url) {
            if let decoded = try? dec.decode(AppData.self, from: d) {
                data = decoded
                if decoded.skippedOnRead > 0 { keepCopy(d) }
            } else {
                // Unlesbar: Original aufheben, bevor irgendetwas überschrieben wird
                keepCopy(d)
            }
        }
        // Neuere Kopie in iCloud (neues iPhone, zweites Gerät)? Dann die nehmen.
        if let cloud = CloudBackup.read(), cloud.savedAt > data.savedAt.addingTimeInterval(2) {
            data = cloud
            restoredFromCloud = true
        }
        if let d = try? Data(contentsOf: sessionURL), let s = try? dec.decode(StrengthSession.self, from: d) {
            activeSession = s
        }
        ExerciseDB.custom = data.customExercises
        if !data.seeded {
            data.routines = DataStore.defaultRoutines
            data.seeded = true
            save()
        }
    }

    /// Sicherheitskopie der Rohdaten, bevor sie überschrieben werden
    private func keepCopy(_ d: Data) {
        let copy = url.deletingLastPathComponent().appendingPathComponent("form-data-vorher-\(JournalBehavior.key(.now)).json")
        if !FileManager.default.fileExists(atPath: copy.path) { try? d.write(to: copy, options: .atomic) }
    }

    /// Nach einem Kurzbefehl im Hintergrund: Datei neu laden, wenn sie neuer ist
    func reloadIfChanged() {
        let dec = JSONDecoder()
        dec.dateDecodingStrategy = .secondsSince1970
        guard let d = try? Data(contentsOf: url), let decoded = try? dec.decode(AppData.self, from: d),
              decoded.savedAt > data.savedAt else { return }
        data = decoded
        ExerciseDB.custom = data.customExercises
    }

    func update(_ change: (inout AppData) -> Void) {
        change(&data)
        ExerciseDB.custom = data.customExercises
        save()
    }

    /// Bindung an ein gespeichertes Feld, Änderungen werden sofort gesichert
    func binding<T>(_ path: WritableKeyPath<AppData, T>) -> Binding<T> {
        Binding(get: { self.data[keyPath: path] }, set: { v in self.update { $0[keyPath: path] = v } })
    }

    private(set) var restoredFromCloud = false

    private func save() {
        data.savedAt = .now
        let enc = JSONEncoder()
        enc.dateEncodingStrategy = .secondsSince1970
        guard let d = try? enc.encode(data) else { return }
        try? d.write(to: url, options: .atomic)
        CloudBackup.scheduleWrite(d)
    }

    /// Lokale Daten durch die iCloud-Kopie ersetzen
    func restoreFromCloud() -> Bool {
        guard let cloud = CloudBackup.read() else { return false }
        data = cloud
        ExerciseDB.custom = data.customExercises
        save()
        return true
    }

    /// Jetzt sofort sichern
    func backupNow() {
        let enc = JSONEncoder()
        enc.dateEncodingStrategy = .secondsSince1970
        if let d = try? enc.encode(data) { CloudBackup.write(d) }
    }

    func saveActiveSession() {
        let enc = JSONEncoder()
        enc.dateEncodingStrategy = .secondsSince1970
        if let s = activeSession, let d = try? enc.encode(s) {
            try? d.write(to: sessionURL, options: .atomic)
        } else {
            try? FileManager.default.removeItem(at: sessionURL)
        }
    }

    /// Gewicht aus Apple Health plus von Hand eingetragene Tage
    func allWeights(model: AppModel) -> [Point] {
        let cal = Calendar.current
        var byDay = Dictionary(model.weights.map { (cal.startOfDay(for: $0.date), $0.value) }, uniquingKeysWith: { _, b in b })
        for (k, v) in data.weightLog { if let d = JournalBehavior.date(k) { byDay[cal.startOfDay(for: d)] = v } }
        return byDay.sorted { $0.key < $1.key }.map { Point(date: $0.key, value: $0.value) }
    }

    var restrictions: Restrictions { Restrictions.from(injuries: data.injuries, illness: data.illness) }

    static var defaultRoutines: [Routine] {
        [
            Routine(name: "Oberkörper", items: [
                RoutineItem(exerciseId: "bench", sets: 3, repMin: 6, repMax: 10),
                RoutineItem(exerciseId: "bb_row", sets: 3, repMin: 6, repMax: 10),
                RoutineItem(exerciseId: "db_ohp", sets: 3, repMin: 8, repMax: 12),
                RoutineItem(exerciseId: "pullup", sets: 3, repMin: 5, repMax: 10),
                RoutineItem(exerciseId: "lat_raise", sets: 3, repMin: 12, repMax: 20),
                RoutineItem(exerciseId: "pushdown", sets: 2, repMin: 10, repMax: 15),
                RoutineItem(exerciseId: "curl", sets: 2, repMin: 10, repMax: 15),
            ]),
            Routine(name: "Beine & Rumpf", items: [
                RoutineItem(exerciseId: "squat", sets: 3, repMin: 5, repMax: 8),
                RoutineItem(exerciseId: "rdl", sets: 3, repMin: 6, repMax: 10),
                RoutineItem(exerciseId: "bulgarian", sets: 3, repMin: 8, repMax: 12),
                RoutineItem(exerciseId: "leg_curl", sets: 2, repMin: 10, repMax: 15),
                RoutineItem(exerciseId: "calf_raise", sets: 3, repMin: 10, repMax: 15),
                RoutineItem(exerciseId: "copenhagen", sets: 2, repMin: 20, repMax: 40),
                RoutineItem(exerciseId: "dead_bug", sets: 2, repMin: 10, repMax: 16),
            ]),
            Routine(name: "Läufer-Kraft", items: [
                RoutineItem(exerciseId: "bulgarian", sets: 3, repMin: 6, repMax: 10),
                RoutineItem(exerciseId: "rdl", sets: 3, repMin: 6, repMax: 10),
                RoutineItem(exerciseId: "step_up", sets: 2, repMin: 8, repMax: 12),
                RoutineItem(exerciseId: "seated_calf", sets: 3, repMin: 10, repMax: 15),
                RoutineItem(exerciseId: "tib_raise", sets: 2, repMin: 15, repMax: 25),
                RoutineItem(exerciseId: "side_plank", sets: 2, repMin: 30, repMax: 60),
            ]),
        ]
    }
}
