import SwiftUI
import Charts

struct TimeBlock: View {
    let title: String
    let time: Date
    let icon: String
    let color: Color
    var trailing = false

    var body: some View {
        VStack(alignment: trailing ? .trailing : .leading, spacing: 2) {
            Label(title, systemImage: icon).font(.caption.weight(.semibold)).foregroundStyle(color)
            Text(Fmt.time(time)).font(.system(size: 34, weight: .semibold)).monospacedDigit()
        }
    }
}

struct AlarmButtonRow: View {
    let plan: SleepPlan
    @State private var scheduled = WakeAlarm.scheduledFor
    @State private var busy = false
    @State private var note: String?

    var body: some View {
        let isSet = scheduled.map { abs($0.timeIntervalSince(plan.wake)) < 60 } ?? false
        VStack(alignment: .leading, spacing: 6) {
            Button {
                busy = true
                Task { @MainActor in
                    if isSet {
                        await WakeAlarm.cancel()
                        note = nil
                    } else {
                        let r = await WakeAlarm.set(plan.wake)
                        switch r {
                        case .alarm: note = "Echter Wecker gestellt, klingelt auch im Lautlos-Modus."
                        case .notification: note = "Als Mitteilung gestellt. Für einen echten Wecker in den iPhone-Einstellungen Form den Wecker-Zugriff erlauben."
                        case .failed: note = "Der Zeitpunkt liegt in der Vergangenheit."
                        }
                    }
                    scheduled = WakeAlarm.scheduledFor
                    busy = false
                }
            } label: {
                Label(isSet ? "Wecker gestellt · \(Fmt.time(plan.wake))" : "Wecker auf \(Fmt.time(plan.wake)) stellen",
                      systemImage: isSet ? "checkmark.circle.fill" : "alarm")
                    .font(.subheadline.weight(.semibold)).frame(maxWidth: .infinity).padding(.vertical, 12)
                    .background(isSet ? Theme.card2 : Theme.accent, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .foregroundStyle(isSet ? Theme.text : Theme.onAccent)
            }
            .disabled(busy)
            if let n = note { Text(n).font(.caption).foregroundStyle(Theme.soft) }
            if let s = scheduled, !isSet {
                Text("Gestellt ist noch \(Fmt.time(s)). Tippen stellt auf den neuen Plan um.").font(.caption).foregroundStyle(Theme.warn)
            }
        }
        .onAppear { scheduled = WakeAlarm.scheduledFor }
    }
}

// MARK: Schlafplan im Detail

struct SleepPlanView: View {
    @Environment(AppModel.self) private var model
    @Environment(DataStore.self) private var store
    @State private var editWake = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if let p = model.sleepPlan {
                    hero(p)
                    Card {
                        VStack(alignment: .leading, spacing: 12) {
                            Text("Deine Energie heute").font(.subheadline.weight(.semibold))
                            EnergyCard()
                        }
                    }
                    SectionHeader("Dein Tag")
                    PlanTimeline(steps: model.planSteps)
                } else {
                    ContentUnavailableView("Noch kein Plan", systemImage: "alarm", description: Text("Nach ein paar Nächten mit der Watch kennt die App deine Zeiten."))
                }
                RowGroup {
                    NavigationLink { DebtView() } label: {
                        ListRow(icon: "hourglass", color: Theme.sleep, title: "Schlafschuld", value: "\(Fmt.num(model.sleepDebt.hours, 1)) h", valueColor: model.sleepDebt.color)
                    }
                    if let c = model.chronotype {
                        ListRow(icon: "sunrise.fill", color: Theme.food, title: "Chronotyp", subtitle: c.text, value: c.label, chevron: false)
                    }
                    NavigationLink { SleepPrefsView() } label: {
                        ListRow(icon: "gearshape.fill", color: Color(uiColor: .systemGray), title: "Weckzeiten und Kalender")
                    }
                }
                .buttonStyle(.press)
                .padding(.top, 6)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
        }
        .screenBackground()
        .navigationTitle("Schlafplan")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if let p = model.sleepPlan {
                ToolbarItem(placement: .topBarTrailing) { InfoButton(title: "So entsteht der Plan", text: why(p)) }
            }
        }
        .sheet(isPresented: $editWake) { WakeOverrideSheet() }
    }

    private func why(_ p: SleepPlan) -> String {
        var t = [p.sourceText,
                 "Du brauchst \(Fmt.hm(p.need)) h Schlaf. Dazu kommen \(Fmt.num(p.extra / 60)) min zum Einschlafen und für kurze Wachphasen, das ist dein Schnitt.",
                 "Das Schlaffenster deiner inneren Uhr liegt zwischen \(Fmt.time(p.sleepGate.lowerBound)) und \(Fmt.time(p.sleepGate.upperBound)). Davor schläfst du schlecht ein."]
        t += p.reasons.filter { !$0.hasPrefix(p.sourceText) }
        t.append("Die Energiekurve kommt aus dem Zwei-Prozess-Modell: innere Uhr plus Schlafdruck, angepasst an deine Aufwachzeit und Schlafschuld.")
        return t.joined(separator: "\n\n")
    }

    private func hero(_ p: SleepPlan) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .bottom) {
                TimeBlock(title: "Ins Bett", time: p.bedtime, icon: "bed.double.fill", color: Theme.sleep)
                Spacer()
                VStack(spacing: 3) {
                    Text(Fmt.hm(p.planned) + " h").font(.footnote.weight(.semibold)).foregroundStyle(Theme.muted)
                    Image(systemName: "arrow.right").font(.footnote.weight(.semibold)).foregroundStyle(Theme.muted)
                }
                .padding(.bottom, 8)
                Spacer()
                TimeBlock(title: "Wecker", time: p.wake, icon: "alarm.fill", color: Theme.food, trailing: true)
            }
            if p.clampedEarly, let r = p.reasons.first(where: { !$0.hasPrefix(p.sourceText) }) {
                Text(r).font(.footnote).foregroundStyle(Theme.muted).fixedSize(horizontal: false, vertical: true)
            }
            AlarmButtonRow(plan: p)
            Button("Weckzeit für morgen ändern") { editWake = true }.font(.subheadline).frame(maxWidth: .infinity)
        }
        .padding(18)
        .background(CardBackground())
    }
}

struct DebtView: View {
    var body: some View {
        ScrollView { DebtCard().padding(16) }
            .screenBackground()
            .navigationTitle("Schlafschuld")
            .navigationBarTitleDisplayMode(.inline)
    }
}

struct EnergyCard: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let pts = model.energyToday
        let steps = model.planSteps.filter { ["Morgenhoch", "Nachmittagstief", "Abendhoch"].contains($0.title) }
        if pts.isEmpty {
            Text(model.nights.count >= 7 ? "Die Kurve erscheint nach dem Aufwachen." : "Noch zu wenig Schlafdaten für deine Energiekurve.").font(.footnote).foregroundStyle(Theme.muted)
        } else {
            VStack(alignment: .leading, spacing: 12) {
                Chart {
                    ForEach(steps) { s in
                        RectangleMark(xStart: .value("von", s.time), xEnd: .value("bis", s.end ?? s.time), yStart: .value("u", 0), yEnd: .value("o", 100))
                            .foregroundStyle(s.color.opacity(0.10))
                    }
                    ForEach(pts) { p in
                        LineMark(x: .value("Zeit", p.date), y: .value("Energie", p.level))
                            .foregroundStyle(Theme.accent).lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round)).interpolationMethod(.monotone)
                    }
                    if let first = pts.first?.date, let last = pts.last?.date, Date.now > first, Date.now < last {
                        RuleMark(x: .value("Jetzt", Date.now)).foregroundStyle(Theme.muted)
                            .annotation(position: .top, alignment: .center) {
                                Text("Jetzt").font(.caption).foregroundStyle(Theme.muted)
                            }
                    }
                }
                .chartYScale(domain: 0...105)
                .chartYAxis(.hidden)
                .chartXAxis {
                    AxisMarks(values: .stride(by: .hour, count: 4)) { v in
                        AxisValueLabel { Text(Fmt.hour(v.as(Date.self))) }
                    }
                }
                .frame(height: 160)
                .padding(.top, 14)
                HStack(spacing: 8) {
                    ForEach(steps) { s in
                        VStack(alignment: .leading, spacing: 1) {
                            Text(s.title).font(.caption).foregroundStyle(s.color).lineLimit(1).minimumScaleFactor(0.8)
                            Text(Fmt.time(s.time)).font(.subheadline.weight(.semibold)).monospacedDigit()
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }
        }
    }
}

/// Was heute noch kommt. Antippen zeigt die Begründung.
struct PlanTimeline: View {
    let steps: [PlanStep]
    @State private var open: Set<String> = []

    var body: some View {
        let next = steps.filter { ($0.end ?? $0.time) >= .now }
        RowGroup {
            ForEach(next.isEmpty ? steps : next) { s in
                Button {
                    withAnimation(.snappy) { if open.contains(s.title) { open.remove(s.title) } else { open.insert(s.title) } }
                } label: {
                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                        Text(Fmt.time(s.time)).font(.body).monospacedDigit().foregroundStyle(Theme.muted).frame(width: 52, alignment: .leading)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(s.title).font(.body).foregroundStyle(Theme.text).multilineTextAlignment(.leading)
                            if open.contains(s.title) {
                                Text(s.detail).font(.footnote).foregroundStyle(Theme.muted).multilineTextAlignment(.leading)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                        Spacer(minLength: 0)
                        Image(systemName: s.icon).font(.footnote).foregroundStyle(s.color)
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                    .rowLine(inset: 80)
                }
                .buttonStyle(.press)
            }
        }
    }
}

struct DebtCard: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let d = model.sleepDebt
        Card {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .firstTextBaseline) {
                    Text(Fmt.num(d.hours, 1) + " h").font(.title.weight(.semibold))
                    Text(d.label).font(.subheadline.weight(.semibold)).foregroundStyle(d.color)
                    Spacer()
                    Text("Bedarf \(Fmt.hm(d.need)) h").font(.caption).foregroundStyle(Theme.muted)
                }
                Chart {
                    ForEach(d.nights, id: \.date) { n in
                        BarMark(x: .value("Nacht", n.date, unit: .day), y: .value("Schlaf", n.slept / 3600))
                            .foregroundStyle(n.slept >= d.need ? Theme.good : n.slept >= d.need - 3600 ? Theme.warn : Theme.bad)
                            .cornerRadius(3)
                    }
                    RuleMark(y: .value("Bedarf", d.need / 3600)).foregroundStyle(Theme.muted).lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 4]))
                }
                .chartYScale(domain: 0...max(10, (d.nights.map { $0.slept / 3600 }.max() ?? 9) + 0.5))
                .frame(height: 120)
                Text("Summe aus Bedarf minus Schlaf der letzten 14 Nächte. Neuere Nächte zählen mehr, lange Nächte zahlen zurück. Unter 5 Stunden ist gut. Am besten baust du sie in kleinen Schritten ab: früher ins Bett statt am Wochenende lang ausschlafen.")
                    .font(.footnote).foregroundStyle(Theme.muted)
            }
        }
    }
}

struct WakeOverrideSheet: View {
    @Environment(DataStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var time = Date.now

    private var key: String { JournalBehavior.key(SleepPlanner.nextWakeDay()) }

    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                DatePicker("Weckzeit", selection: $time, displayedComponents: .hourAndMinute)
                    .datePickerStyle(.wheel).labelsHidden().environment(\.locale, Fmt.de)
                Text("Gilt nur für morgen. Danach plant die App wieder automatisch.").font(.footnote).foregroundStyle(Theme.soft)
                if store.data.sleepPrefs.wakeOverride[key] != nil {
                    Button("Automatisch planen", role: .destructive) {
                        store.update { $0.sleepPrefs.wakeOverride[key] = nil }
                        dismiss()
                    }
                }
                Spacer()
            }
            .padding(20)
            .background(Theme.bg.ignoresSafeArea())
            .navigationTitle("Weckzeit morgen")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Abbrechen") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Sichern") {
                        let c = Calendar.current.dateComponents([.hour, .minute], from: time)
                        let m = (c.hour ?? 7) * 60 + (c.minute ?? 0)
                        let k = key
                        store.update { d in
                            d.sleepPrefs.wakeOverride = d.sleepPrefs.wakeOverride.filter { ($0.key >= JournalBehavior.key(.now)) }
                            d.sleepPrefs.wakeOverride[k] = m
                        }
                        dismiss()
                    }
                }
            }
        }
        .presentationDetents([.medium])
    }
}

// MARK: Einstellungen

struct SleepPrefsView: View {
    @Environment(DataStore.self) private var store
    @Environment(AppModel.self) private var model
    @State private var prefs = SleepPrefs()
    @State private var calAuthorized = CalendarService.authorized
    @State private var loaded = false

    private let days: [(Int, String)] = [(2, "Montag"), (3, "Dienstag"), (4, "Mittwoch"), (5, "Donnerstag"), (6, "Freitag"), (7, "Samstag"), (1, "Sonntag")]

    var body: some View {
        SwiftUI.Form {
            Section {
                Stepper("Grundbedarf: \(Fmt.num(model.sleepBaseHours, 2)) h", value: Binding(get: { model.sleepBaseHours }, set: { model.sleepBaseHours = $0 }), in: 6...10, step: 0.25)
            } footer: {
                Text("So viel schläfst du ohne Wecker nach ein paar freien Tagen. Meist 7 bis 9 Stunden.")
            }
            Section {
                Stepper("Vorlauf: \(prefs.prepMinutes) min", value: $prefs.prepMinutes, in: 15...180, step: 5)
            } header: {
                Text("Morgens")
            } footer: {
                Text("Zeit vom Aufwachen bis zum ersten Termin: Duschen, Frühstück, Weg. Bei Pendeln mit Zug oder Auto großzügig rechnen.")
            }

            Section {
                Toggle("Kalender nutzen", isOn: $prefs.useCalendar)
                if prefs.useCalendar {
                    if calAuthorized {
                        ForEach(CalendarService.calendars(), id: \.calendarIdentifier) { c in
                            Toggle(isOn: Binding(
                                get: { prefs.calendarIDs.isEmpty || prefs.calendarIDs.contains(c.calendarIdentifier) },
                                set: { on in
                                    var ids = prefs.calendarIDs.isEmpty ? CalendarService.calendars().map(\.calendarIdentifier) : prefs.calendarIDs
                                    if on { ids.append(c.calendarIdentifier) } else { ids.removeAll { $0 == c.calendarIdentifier } }
                                    let all = CalendarService.calendars().map(\.calendarIdentifier)
                                    prefs.calendarIDs = Set(ids) == Set(all) ? [] : Array(Set(ids))
                                })) {
                                HStack {
                                    Circle().fill(Color(cgColor: c.cgColor)).frame(width: 10, height: 10)
                                    Text(c.title)
                                }
                            }
                        }
                    } else {
                        Button("Zugriff auf Kalender erlauben") {
                            Task { @MainActor in calAuthorized = await CalendarService.requestAccess() }
                        }
                    }
                }
            } header: {
                Text("Kalender")
            } footer: {
                Text("Der erste Termin am Morgen bestimmt die Weckzeit. Ganztägige und als frei markierte Termine zählen nicht. Kalenderdaten bleiben auf dem iPhone.")
            }

            Section {
                ForEach(days, id: \.0) { item in
                    let wd = item.0
                    let name = item.1
                    HStack {
                        Toggle(name, isOn: Binding(
                            get: { prefs.fixedWake[wd] != nil },
                            set: { on in prefs.fixedWake[wd] = on ? (prefs.fixedWake[wd] ?? 6 * 60 + 30) : nil }))
                        if let m = prefs.fixedWake[wd] {
                            DatePicker("", selection: Binding(
                                get: { Calendar.current.startOfDay(for: .now).addingTimeInterval(Double(m) * 60) },
                                set: { d in
                                    let c = Calendar.current.dateComponents([.hour, .minute], from: d)
                                    prefs.fixedWake[wd] = (c.hour ?? 6) * 60 + (c.minute ?? 30)
                                }), displayedComponents: .hourAndMinute)
                                .labelsHidden().environment(\.locale, Fmt.de)
                        }
                    }
                }
            } header: {
                Text("Feste Weckzeiten")
            } footer: {
                Text("Für Tage mit festem Beginn, zum Beispiel Arbeit. Ein früherer Kalendertermin hat trotzdem Vorrang. Ohne feste Zeit und ohne Termin nimmt die App deine übliche Aufstehzeit.")
            }

            Section {
                Toggle("Wecker automatisch stellen", isOn: $prefs.autoAlarm)
            } footer: {
                Text(WakeAlarm.usesRealAlarm ? "Stellt jeden Abend einen echten Wecker auf die geplante Zeit. Er klingelt auch im Lautlos-Modus und lässt sich wie ein normaler Wecker ausschalten." : "Ab iOS 26 stellt die App einen echten Wecker. Davor kommt eine Mitteilung mit Ton.")
            }

            Section("Erinnerungen") {
                Toggle("Letzter Kaffee", isOn: $prefs.remindCaffeine)
                Toggle("Runterfahren (1 h vor dem Schlafen)", isOn: $prefs.remindWindDown)
                Toggle("Tageslicht am Morgen", isOn: $prefs.remindMorningLight)
                Toggle("Schlafenszeit (30 min vorher)", isOn: Binding(
                    get: { store.data.profile.bedtimeReminder },
                    set: { v in store.update { $0.profile.bedtimeReminder = v } }))
            }
        }
        .scrollContentBackground(.hidden)
        .background(Theme.bg.ignoresSafeArea())
        .navigationTitle("Schlaf und Wecker")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            guard !loaded else { return }
            loaded = true
            prefs = store.data.sleepPrefs
        }
        .onChange(of: prefs) { _, new in
            store.update { $0.sleepPrefs = new }
            Task { await Notifications.requestPermission() }
        }
    }
}
