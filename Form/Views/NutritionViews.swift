import SwiftUI
import Charts
import VisionKit

// MARK: Ziele berechnen

extension DataStore {
    func entries(on day: Date) -> [FoodEntry] {
        data.entries.filter { Calendar.current.isDate($0.date, inSameDayAs: day) }
    }

    /// Kalorien- und Makroziel für einen Tag: Grundumsatz, Aktivität, geplanter Lauf und Ziel
    func nutritionTargets(model: AppModel, day: Date) -> NutritionTargets {
        var p = data.profile
        if let w = model.weightKg, w > 30 { p.weightKg = w }
        let isToday = Calendar.current.isDateInToday(day)
        var runKm: Double = 0
        if let plan = data.plan, let r = plan.run(on: day), r.type != .rest, r.type != .cross, r.status != .missed {
            runKm = plan.paces.totalMeters(r.structure) / 1000
        }
        // Heute zählt der geplante Lauf vorab, damit du vor dem Lauf genug isst.
        // Ist er schon gelaufen, steckt er in der aktiven Energie und wird nicht doppelt gezählt.
        if isToday, let r = data.plan?.run(on: day), r.status == .done { runKm = 0 }
        return NutritionTargets.make(profile: p, activeKcal: isToday ? model.activeKcalToday : 0, plannedRunKm: runKm)
    }

    var favoriteFoods: [FoodItem] {
        let all = data.foods + recentFoods + FoodDB.basics
        return data.favoriteFoods.compactMap { id in all.first { $0.id == id } }
    }

    var recentFoods: [FoodItem] {
        var seen = Set<String>()
        var out: [FoodItem] = []
        for e in data.entries.sorted(by: { $0.date > $1.date }) where !seen.contains(e.food.id) {
            seen.insert(e.food.id)
            out.append(e.food)
            if out.count >= 25 { break }
        }
        return out
    }
}

// MARK: Tagesansicht

/// Ernährung: was noch übrig ist, vier Mahlzeiten, Wasser und Gewicht
struct NutritionView: View {
    @Environment(DataStore.self) private var store
    @Environment(AppModel.self) private var model
    @State private var day = Calendar.current.startOfDay(for: .now)
    @State private var addMeal: Meal?

    var body: some View {
        let sum = Macros.sum(store.entries(on: day))
        let t = store.nutritionTargets(model: model, day: day)
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    DayStepper(day: $day, first: Calendar.current.addDays(-365, to: .now))
                    summary(sum, t)
                    meals
                    RowGroup {
                        WaterCard(day: day)
                        WeightCard(day: day)
                    }
                    RowGroup {
                        NavigationLink { NutritionHistoryView() } label: { ListRow(icon: "chart.bar.fill", color: Theme.food, title: "Verlauf") }
                        NavigationLink { TargetView(targets: t) } label: { ListRow(icon: "function", color: Color(uiColor: .systemGray), title: "So entsteht dein Ziel", value: "\(Fmt.num(t.kcal)) kcal") }
                        NavigationLink { RecipeListView() } label: { ListRow(icon: "book.fill", color: Theme.good, title: "Rezepte", value: store.data.recipes.isEmpty ? nil : "\(store.data.recipes.count)") }
                    }
                    .buttonStyle(.press)
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 24)
            }
            .screenBackground()
            .shotScroll()
            .navigationTitle("Ernährung")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { addMeal = Meal.now } label: { Image(systemName: "plus") }.accessibilityLabel("Lebensmittel eintragen")
                }
            }
            .sheet(item: $addMeal) { meal in AddFoodView(meal: meal, day: day) }
        }
    }

    private func summary(_ m: Macros, _ t: NutritionTargets) -> some View {
        let left: Double = t.kcal - m.kcal
        return VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 22) {
                ZStack {
                    Ring(progress: m.kcal / max(1, t.kcal), color: Theme.food, lineWidth: 13)
                    VStack(spacing: 0) {
                        Text(Fmt.num(abs(left))).font(.system(size: 26, weight: .semibold, design: .rounded)).monospacedDigit().contentTransition(.numericText())
                        Text(left >= 0 ? "kcal übrig" : "kcal drüber").font(.caption).foregroundStyle(Theme.muted)
                    }
                }
                .frame(width: 130, height: 130)
                VStack(spacing: 12) {
                    MacroBar(name: "Eiweiß", value: m.protein, target: t.protein, color: Theme.load)
                    MacroBar(name: "Kohlenhydrate", value: m.carbs, target: t.carbs, color: Theme.food)
                    MacroBar(name: "Fett", value: m.fat, target: t.fat, color: Theme.body)
                }
            }
            if t.plannedBonus > 0 {
                Text("Heute \(Fmt.num(t.plannedBonus)) kcal mehr wegen deines Laufs, am besten Kohlenhydrate.").font(.footnote).foregroundStyle(Theme.muted)
            } else if store.restrictions.trainingPaused {
                Text("Du bist krank. Iss genug, jetzt ist kein guter Moment für ein Defizit.").font(.footnote).foregroundStyle(Theme.muted)
            }
        }
        .padding(16)
        .background(CardBackground())
    }

    private var meals: some View {
        RowGroup {
            ForEach(Meal.allCases) { meal in
                let e = store.entries(on: day).filter { $0.meal == meal }
                if e.isEmpty {
                    Button { addMeal = meal } label: { row(meal, e) }
                } else {
                    NavigationLink { MealView(meal: meal, day: day) } label: { row(meal, e) }
                }
            }
        }
        .buttonStyle(.press)
    }

    private func row(_ meal: Meal, _ e: [FoodEntry]) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(meal.label).font(.body).foregroundStyle(Theme.text)
                if !e.isEmpty { Text(e.map(\.food.name).joined(separator: ", ")).font(.footnote).foregroundStyle(Theme.muted).lineLimit(1) }
            }
            Spacer(minLength: 8)
            if e.isEmpty {
                Image(systemName: "plus").font(.body.weight(.semibold)).foregroundStyle(Theme.accent)
            } else {
                Text("\(Fmt.num(e.reduce(0) { $0 + $1.kcal })) kcal").foregroundStyle(Theme.muted).monospacedDigit()
                Chevron()
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 11)
        .frame(minHeight: 50)
        .rowLine()
        .contentShape(Rectangle())
    }
}

/// Eine Mahlzeit mit allen Einträgen
struct MealView: View {
    @Environment(DataStore.self) private var store
    let meal: Meal
    let day: Date
    @State private var adding = false
    @State private var quick = false
    @State private var templates = false
    @State private var saving = false
    @State private var templateName = ""
    @State private var editing: FoodEntry?

    var body: some View {
        let entries = store.entries(on: day).filter { $0.meal == meal }
        let m = Macros.sum(entries)
        List {
            Section {
                HStack {
                    StatInline(title: "kcal", value: Fmt.num(m.kcal))
                    StatInline(title: "Eiweiß", value: Fmt.num(m.protein) + " g")
                    StatInline(title: "Kohlenh.", value: Fmt.num(m.carbs) + " g")
                    StatInline(title: "Fett", value: Fmt.num(m.fat) + " g")
                }
            }
            Section {
                ForEach(entries) { e in
                    Button { editing = e } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(e.food.title).foregroundStyle(Theme.text).lineLimit(1)
                                Text("\(Fmt.num(e.grams)) g").font(.footnote).foregroundStyle(Theme.muted)
                            }
                            Spacer()
                            Text(Fmt.num(e.kcal)).foregroundStyle(Theme.muted).monospacedDigit()
                        }
                    }
                }
                .onDelete { idx in
                    let ids = Set(idx.map { entries[$0].id })
                    store.update { $0.entries.removeAll { ids.contains($0.id) } }
                }
                Button { adding = true } label: { Label("Lebensmittel hinzufügen", systemImage: "plus") }
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle(meal.label)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button { quick = true } label: { Label("Nur Kalorien eintragen", systemImage: "bolt") }
                    Button { templates = true } label: { Label("Gespeicherte Mahlzeit einfügen", systemImage: "tray.and.arrow.down") }
                    Button { copyYesterday() } label: { Label("Von gestern übernehmen", systemImage: "doc.on.doc") }
                    if !entries.isEmpty { Button { templateName = ""; saving = true } label: { Label("Als Mahlzeit sichern", systemImage: "square.and.arrow.down") } }
                } label: { Image(systemName: "ellipsis.circle") }
            }
        }
        .sheet(isPresented: $adding) { AddFoodView(meal: meal, day: day) }
        .sheet(isPresented: $quick) { QuickAddView(meal: meal, day: day) }
        .sheet(isPresented: $templates) { MealTemplatesView(meal: meal, day: day) }
        .sheet(item: $editing) { e in AmountView(food: e.food, meal: e.meal, day: e.date, existing: e) { editing = nil } }
        .alert("Mahlzeit sichern", isPresented: $saving) {
            TextField("Name, z. B. Mein Frühstück", text: $templateName)
            Button("Sichern") {
                let items = entries.map { RecipeIngredient(food: $0.food, grams: $0.grams) }
                let name = templateName.isEmpty ? meal.label : templateName
                store.update { $0.mealTemplates.append(MealTemplate(name: name, items: items)) }
            }
            Button("Abbrechen", role: .cancel) {}
        }
    }

    private func copyYesterday() {
        let y = Calendar.current.addDays(-1, to: day)
        let items = store.entries(on: y).filter { $0.meal == meal }
        guard !items.isEmpty else { return }
        let stamp = entryDate(for: day)
        store.update { d in for e in items { d.entries.append(FoodEntry(date: stamp, meal: meal, food: e.food, grams: e.grams)) } }
    }
}

/// Woraus sich das Kalorienziel zusammensetzt, dazu der gemessene Verbrauch
struct TargetView: View {
    @Environment(DataStore.self) private var store
    @Environment(AppModel.self) private var model
    let targets: NutritionTargets

    var body: some View {
        let t = targets
        List {
            Section {
                line("Grundumsatz", "Mifflin-St Jeor aus Größe, Gewicht, Alter", Fmt.num(t.bmr))
                line("Alltag und Bewegung", "Aktive Energie der Watch", "+" + Fmt.num(t.activity))
                if t.plannedBonus > 0 { line("Geplanter Lauf", "Etwa 1 kcal pro kg und km", "+" + Fmt.num(t.plannedBonus)) }
                if t.goalDelta != 0 { line("Ziel " + store.data.profile.goal.label, nil, (t.goalDelta > 0 ? "+" : "−") + Fmt.num(abs(t.goalDelta))) }
                LabeledContent("Dein Ziel", value: Fmt.num(t.kcal) + " kcal").fontWeight(.semibold)
            }
            Section {
                LabeledContent("Eiweiß", value: "\(Fmt.num(t.protein)) g")
            } footer: {
                Text("\(Fmt.num(store.data.profile.proteinPerKg, 1)) g pro kg Körpergewicht, einstellbar im Profil.")
            }
            Section {
                if let e = model.energyBalance {
                    LabeledContent("Aus Essen und Waage", value: "\(Fmt.num(e.expenditure)) kcal")
                    LabeledContent("Unsicherheit", value: "± \(Fmt.num(e.margin)) kcal")
                } else {
                    Text("Trag drei Wochen lang dein Essen ein und wieg dich dreimal pro Woche. Dann rechnet die App deinen echten Verbrauch aus.")
                        .foregroundStyle(Theme.muted)
                }
            } header: {
                Text("Dein echter Verbrauch")
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle("Kalorienziel")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func line(_ t: String, _ sub: String?, _ v: String) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(t)
                if let sub { Text(sub).font(.footnote).foregroundStyle(Theme.muted) }
            }
            Spacer()
            Text(v).foregroundStyle(Theme.muted).monospacedDigit()
        }
    }
}

/// Einträge für heute bekommen die aktuelle Uhrzeit, andere Tage 12 Uhr
func entryDate(for day: Date) -> Date {
    let cal = Calendar.current
    if cal.isDateInToday(day) { return .now }
    return cal.date(bySettingHour: 12, minute: 0, second: 0, of: day) ?? day
}

struct MacroBar: View {
    let name: String
    let value: Double
    let target: Double
    let color: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack {
                Text(name).font(.footnote)
                Spacer()
                Text("\(Fmt.num(value)) / \(Fmt.num(target)) g").font(.footnote).foregroundStyle(Theme.muted).monospacedDigit()
            }
            .lineLimit(1).minimumScaleFactor(0.8)
            Bar(fraction: value / max(1, target), color: color)
        }
    }
}

// MARK: Hinzufügen

struct AddFoodView: View {
    @Environment(DataStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State var meal: Meal
    let day: Date

    @State private var query = ""
    @State private var results: [FoodItem] = []
    @State private var searching = false
    @State private var searchError: String?
    @State private var selected: FoodItem?
    @State private var scanning = false
    @State private var lookingUp = false
    @State private var notFound: String?
    @State private var missingCode: String?
    @State private var showCustom = false
    @State private var tab = 0

    init(meal: Meal, day: Date) {
        _meal = State(initialValue: meal)
        self.day = day
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Picker("Mahlzeit", selection: $meal) {
                        ForEach(Meal.allCases) { Text($0.label).tag($0) }
                    }
                    if scannerAvailable {
                        Button { scanning = true } label: {
                            Label(lookingUp ? "Suche Produkt …" : "Barcode scannen", systemImage: "barcode.viewfinder")
                        }
                        .disabled(lookingUp)
                    }
                    Button { missingCode = nil; showCustom = true } label: { Label("Eigenes Lebensmittel anlegen", systemImage: "square.and.pencil") }
                }
                .listRowBackground(Theme.card)

                if let nf = notFound {
                    Section {
                        Text(nf).font(.footnote).foregroundStyle(Theme.warn)
                        if missingCode != nil {
                            Button { showCustom = true } label: { Label("Jetzt anlegen", systemImage: "plus") }
                        }
                    }
                    .listRowBackground(Theme.card)
                }

                if query.trimmingCharacters(in: .whitespaces).isEmpty {
                    Section {
                        Picker("", selection: $tab) {
                            Text("Zuletzt").tag(0)
                            Text("Favoriten").tag(3)
                            Text("Rezepte").tag(4)
                            Text("Basis").tag(1)
                            Text("Eigene").tag(2)
                        }
                        .pickerStyle(.segmented)
                        .listRowBackground(Color.clear)
                        .listRowInsets(EdgeInsets())
                    }
                    Section {
                        let list = tab == 0 ? store.recentFoods : tab == 1 ? FoodDB.basics : tab == 3 ? store.favoriteFoods
                            : tab == 4 ? store.data.recipes.map(\.asFood) : store.data.foods.filter(\.custom)
                        if list.isEmpty {
                            Text(tab == 0 ? "Noch nichts eingetragen. Suche oben oder scanne einen Barcode."
                                 : tab == 3 ? "Noch keine Favoriten. Lebensmittel lange drücken und mit Stern markieren."
                                 : tab == 4 ? "Noch keine Rezepte. Anlegen über das Buch-Symbol auf der Ernährungsseite."
                                 : "Noch keine eigenen Lebensmittel.")
                                .font(.footnote).foregroundStyle(Theme.muted)
                        }
                        ForEach(list) { f in foodRow(f) }
                            .onDelete(perform: tab == 2 ? deleteCustom : nil)
                    }
                    .listRowBackground(Theme.card)
                } else {
                    let local = localMatches
                    if !local.isEmpty {
                        Section("Deine Lebensmittel") { ForEach(local) { foodRow($0) } }
                            .listRowBackground(Theme.card)
                    }
                    Section {
                        if searching {
                            HStack { ProgressView(); Text("Suche in Open Food Facts …").foregroundStyle(Theme.muted) }
                        } else if let e = searchError {
                            Text(e).font(.footnote).foregroundStyle(Theme.warn)
                        } else if results.isEmpty {
                            Text("Nichts gefunden. Versuch es mit einem anderen Wort oder lege es selbst an.").font(.footnote).foregroundStyle(Theme.muted)
                        }
                        ForEach(results) { foodRow($0) }
                    } header: {
                        Text("Datenbank")
                    } footer: {
                        Text("Daten von Open Food Facts. Werte pro 100 g.")
                    }
                    .listRowBackground(Theme.card)
                }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.bg.ignoresSafeArea())
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Lebensmittel oder Marke")
            .task(id: query) { await search() }
            .navigationTitle("Hinzufügen")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Fertig") { dismiss() } } }
            .sheet(item: $selected) { f in
                AmountView(food: f, meal: meal, day: day, existing: nil) { dismiss() }
            }
            .sheet(isPresented: $showCustom) {
                CustomFoodView(barcode: missingCode) { f in
                    showCustom = false
                    notFound = nil
                    missingCode = nil
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { selected = f }
                }
            }
            .fullScreenCover(isPresented: $scanning) {
                ScannerScreen { code in
                    scanning = false
                    Task { await lookup(code) }
                }
            }
        }
    }

    private var scannerAvailable: Bool {
        DataScannerViewController.isSupported && DataScannerViewController.isAvailable
    }

    private var localMatches: [FoodItem] {
        let q = query.lowercased()
        var seen = Set<String>()
        return (store.data.foods + store.recentFoods + FoodDB.basics).filter { f in
            guard !seen.contains(f.id), f.title.lowercased().contains(q) else { return false }
            seen.insert(f.id)
            return true
        }
    }

    private func foodRow(_ f: FoodItem) -> some View {
        let fav = store.data.favoriteFoods.contains(f.id)
        return Button { selected = f } label: {
            HStack {
                VStack(alignment: .leading, spacing: 1) {
                    Text(f.name).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.text).lineLimit(2)
                    Text((f.brand.isEmpty ? "" : f.brand + " · ") + "E \(Fmt.num(f.protein, 1)) · K \(Fmt.num(f.carbs, 1)) · F \(Fmt.num(f.fat, 1))")
                        .font(.caption).foregroundStyle(Theme.muted).lineLimit(1)
                }
                Spacer()
                if fav { Image(systemName: "star.fill").font(.caption).foregroundStyle(Theme.warn) }
                VStack(alignment: .trailing, spacing: 0) {
                    Text(Fmt.num(f.kcal)).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.text).monospacedDigit()
                    Text("kcal").font(.caption2).foregroundStyle(Theme.muted)
                }
            }
        }
        .contextMenu {
            Button {
                store.update { d in
                    if fav { d.favoriteFoods.removeAll { $0 == f.id } } else { d.favoriteFoods.append(f.id); if !d.foods.contains(where: { $0.id == f.id }) { d.foods.append(f) } }
                }
            } label: { Label(fav ? "Aus Favoriten entfernen" : "Zu Favoriten", systemImage: fav ? "star.slash" : "star") }
        }
    }

    private func deleteCustom(_ idx: IndexSet) {
        let list = store.data.foods.filter(\.custom)
        let ids = Set(idx.map { list[$0].id })
        store.update { $0.foods.removeAll { ids.contains($0.id) } }
    }

    private func search() async {
        let q = query.trimmingCharacters(in: .whitespaces)
        searchError = nil
        guard q.count >= 2 else { results = []; return }
        try? await Task.sleep(nanoseconds: 450_000_000)
        if Task.isCancelled { return }
        searching = true
        defer { searching = false }
        do {
            let r = try await FoodDB.search(q)
            if Task.isCancelled { return }
            results = r
        } catch {
            if Task.isCancelled || (error as? URLError)?.code == .cancelled { return }
            searchError = "Suche gerade nicht erreichbar. Prüfe die Verbindung."
        }
    }

    private func lookup(_ code: String) async {
        notFound = nil
        missingCode = nil
        if let known = (store.data.foods + store.recentFoods).first(where: { $0.id == code }) {
            selected = known
            return
        }
        lookingUp = true
        defer { lookingUp = false }
        do {
            if let f = try await FoodDB.product(barcode: code) {
                selected = f
            } else {
                missingCode = code
                notFound = "Produkt \(code) ist nicht in der Datenbank. Lege es einmal als eigenes Lebensmittel an, dann kennt die App es."
            }
        } catch {
            notFound = "Konnte das Produkt nicht laden. Prüfe die Verbindung."
        }
    }
}

// MARK: Menge wählen

struct AmountView: View {
    @Environment(DataStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    let food: FoodItem
    let day: Date
    let existing: FoodEntry?
    let done: () -> Void
    @State private var meal: Meal
    @State private var grams: Double
    @FocusState private var focused: Bool

    init(food: FoodItem, meal: Meal, day: Date, existing: FoodEntry?, done: @escaping () -> Void) {
        self.food = food
        self.day = day
        self.existing = existing
        self.done = done
        _meal = State(initialValue: existing?.meal ?? meal)
        _grams = State(initialValue: existing?.grams ?? food.serving ?? 100)
    }

    var body: some View {
        let f = grams / 100
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(food.name).font(.title3.weight(.semibold))
                        if !food.brand.isEmpty { Text(food.brand).font(.subheadline).foregroundStyle(Theme.muted) }
                    }
                    HStack(alignment: .firstTextBaseline) {
                        TextField("Menge", value: $grams, format: .number.precision(.fractionLength(0...1)).locale(Fmt.de))
                            .keyboardType(.decimalPad)
                            .focused($focused)
                            .font(.system(size: 44, weight: .semibold))
                            .monospacedDigit()
                            .fixedSize()
                        Text("g").font(.title2.weight(.semibold)).foregroundStyle(Theme.muted)
                        Spacer()
                        Stepper("", value: $grams, in: 0...5000, step: 5).labelsHidden()
                    }
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            if let s = food.serving, s > 0 {
                                chip("1 Portion (\(Fmt.num(s)) g)") { grams = s }
                                chip("2 Portionen") { grams = s * 2 }
                            }
                            ForEach([50.0, 100, 150, 200, 250, 300], id: \.self) { g in chip("\(Int(g)) g") { grams = g } }
                        }
                    }
                    HStack(spacing: 8) {
                        StatTile(title: "Kalorien", value: Fmt.num(food.kcal * f), unit: "kcal")
                        StatTile(title: "Eiweiß", value: Fmt.num(food.protein * f, 1), unit: "g")
                    }
                    HStack(spacing: 8) {
                        StatTile(title: "Kohlenhydrate", value: Fmt.num(food.carbs * f, 1), unit: "g")
                        StatTile(title: "Fett", value: Fmt.num(food.fat * f, 1), unit: "g")
                    }
                    Picker("Mahlzeit", selection: $meal) {
                        ForEach(Meal.allCases) { Text($0.label).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    Text("Pro 100 g: \(Fmt.num(food.kcal)) kcal · E \(Fmt.num(food.protein, 1)) g · K \(Fmt.num(food.carbs, 1)) g · F \(Fmt.num(food.fat, 1)) g")
                        .font(.caption).foregroundStyle(Theme.muted)
                    if existing != nil {
                        Button(role: .destructive) {
                            store.update { $0.entries.removeAll { $0.id == existing?.id } }
                            dismiss()
                            done()
                        } label: {
                            Text("Eintrag löschen").font(.subheadline.weight(.semibold)).frame(maxWidth: .infinity).padding(.vertical, 12)
                                .background(CardBackground(radius: 14))
                        }
                    }
                }
                .padding(16)
            }
            .screenBackground()
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Abbrechen") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(existing == nil ? "Hinzufügen" : "Sichern") { save() }.disabled(grams <= 0).fontWeight(.bold)
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Fertig") { focused = false }
                }
            }
        }
        .presentationDetents([.large])
    }

    private func chip(_ t: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(t).font(.footnote.weight(.semibold)).padding(.horizontal, 12).padding(.vertical, 8)
                .background(Theme.card2, in: Capsule())
        }
        .buttonStyle(.press)
    }

    private func save() {
        if let e = existing {
            store.update { d in
                if let i = d.entries.firstIndex(where: { $0.id == e.id }) {
                    d.entries[i].grams = grams
                    d.entries[i].meal = meal
                }
            }
        } else {
            store.update { $0.entries.append(FoodEntry(date: entryDate(for: day), meal: meal, food: food, grams: grams)) }
        }
        dismiss()
        done()
    }
}

// MARK: Eigenes Lebensmittel

struct CustomFoodView: View {
    @Environment(DataStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    var barcode: String? = nil
    let created: (FoodItem) -> Void
    @State private var name = ""
    @State private var brand = ""
    @State private var kcal: Double?
    @State private var protein: Double?
    @State private var carbs: Double?
    @State private var fat: Double?
    @State private var serving: Double?

    var body: some View {
        NavigationStack {
            SwiftUI.Form {
                Section {
                    TextField("Name", text: $name)
                    TextField("Marke (optional)", text: $brand)
                }
                Section {
                    numField("Kalorien", "kcal", $kcal)
                    numField("Eiweiß", "g", $protein)
                    numField("Kohlenhydrate", "g", $carbs)
                    numField("Fett", "g", $fat)
                } header: {
                    Text("Pro 100 g")
                } footer: {
                    Text("Steht auf der Verpackung in der Nährwerttabelle.")
                }
                Section("Portion (optional)") {
                    numField("Eine Portion", "g", $serving)
                }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.bg.ignoresSafeArea())
            .navigationTitle("Eigenes Lebensmittel")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Abbrechen") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Sichern") { save() }.disabled(name.trimmingCharacters(in: .whitespaces).isEmpty || kcal == nil)
                }
            }
        }
    }

    private func numField(_ title: String, _ unit: String, _ value: Binding<Double?>) -> some View {
        HStack {
            Text(title)
            Spacer()
            TextField("0", value: value, format: .number.locale(Fmt.de))
                .keyboardType(.decimalPad).multilineTextAlignment(.trailing).frame(width: 90)
            Text(unit).foregroundStyle(Theme.muted).frame(width: 34, alignment: .leading)
        }
    }

    private func save() {
        let f = FoodItem(id: barcode ?? "c_" + UUID().uuidString, name: name.trimmingCharacters(in: .whitespaces),
                         brand: brand.trimmingCharacters(in: .whitespaces), kcal: kcal ?? 0, protein: protein ?? 0,
                         carbs: carbs ?? 0, fat: fat ?? 0, serving: serving, custom: true)
        store.update { $0.foods.append(f) }
        created(f)
    }
}

// MARK: Barcode-Scanner

struct ScannerScreen: View {
    @Environment(\.dismiss) private var dismiss
    let found: (String) -> Void

    var body: some View {
        ZStack(alignment: .top) {
            BarcodeScanner(found: found).ignoresSafeArea()
            VStack {
                HStack {
                    Spacer()
                    Button { dismiss() } label: {
                        Image(systemName: "xmark").font(.headline).padding(12).background(.ultraThinMaterial, in: Circle())
                    }
                }
                Spacer()
                Text("Barcode in den Rahmen halten").font(.subheadline.weight(.semibold))
                    .padding(.horizontal, 16).padding(.vertical, 10)
                    .background(.ultraThinMaterial, in: Capsule())
                    .padding(.bottom, 40)
            }
            .padding(16)
        }
    }
}

struct BarcodeScanner: UIViewControllerRepresentable {
    let found: (String) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(found: found) }

    func makeUIViewController(context: Context) -> DataScannerViewController {
        let vc = DataScannerViewController(
            recognizedDataTypes: [.barcode(symbologies: [.ean13, .ean8, .upce, .code128])],
            qualityLevel: .balanced,
            recognizesMultipleItems: false,
            isHighFrameRateTrackingEnabled: false,
            isHighlightingEnabled: true
        )
        vc.delegate = context.coordinator
        try? vc.startScanning()
        return vc
    }

    func updateUIViewController(_ vc: DataScannerViewController, context: Context) {
        if !vc.isScanning { try? vc.startScanning() }
    }

    static func dismantleUIViewController(_ vc: DataScannerViewController, coordinator: Coordinator) {
        vc.stopScanning()
    }

    final class Coordinator: NSObject, DataScannerViewControllerDelegate {
        let found: (String) -> Void
        private var done = false

        init(found: @escaping (String) -> Void) { self.found = found }

        func dataScanner(_ dataScanner: DataScannerViewController, didAdd addedItems: [RecognizedItem], allItems: [RecognizedItem]) {
            handle(addedItems)
        }

        func dataScanner(_ dataScanner: DataScannerViewController, didTapOn item: RecognizedItem) {
            handle([item])
        }

        private func handle(_ items: [RecognizedItem]) {
            guard !done else { return }
            for item in items {
                if case .barcode(let b) = item, let code = b.payloadStringValue, !code.isEmpty {
                    done = true
                    UINotificationFeedbackGenerator().notificationOccurred(.success)
                    found(code)
                    return
                }
            }
        }
    }
}
