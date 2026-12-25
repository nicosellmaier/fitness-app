import Foundation
import SwiftUI

// Eigene Schlüsse aus deinen Daten. Rechenwege, Grenzen und Quellen: docs/WISSENSCHAFT.md, Abschnitt 15

// MARK: Statistik

enum Stats {
    /// Ränge mit gemittelten Bindungen
    static func ranks(_ v: [Double]) -> [Double] {
        let idx = v.indices.sorted { v[$0] < v[$1] }
        var r = [Double](repeating: 0, count: v.count)
        var i = 0
        while i < idx.count {
            var j = i
            while j + 1 < idx.count && v[idx[j + 1]] == v[idx[i]] { j += 1 }
            let mean: Double = Double(i + j) / 2 + 1
            for k in i...j { r[idx[k]] = mean }
            i = j + 1
        }
        return r
    }

    static func pearson(_ x: [Double], _ y: [Double]) -> Double {
        guard x.count == y.count, x.count > 2 else { return 0 }
        let n = Double(x.count)
        let mx: Double = x.reduce(0, +) / n, my: Double = y.reduce(0, +) / n
        var sxy: Double = 0, sxx: Double = 0, syy: Double = 0
        for i in x.indices {
            let dx: Double = x[i] - mx, dy: Double = y[i] - my
            sxy += dx * dy; sxx += dx * dx; syy += dy * dy
        }
        guard sxx > 0, syy > 0 else { return 0 }
        return sxy / (sxx * syy).squareRoot()
    }

    static func spearman(_ x: [Double], _ y: [Double]) -> Double { pearson(ranks(x), ranks(y)) }

    /// Kleinste-Quadrate-Gerade mit Standardfehler der Steigung
    static func line(_ x: [Double], _ y: [Double]) -> (slope: Double, intercept: Double, se: Double)? {
        guard x.count == y.count, x.count >= 3 else { return nil }
        let n = Double(x.count)
        let mx: Double = x.reduce(0, +) / n, my: Double = y.reduce(0, +) / n
        var sxx: Double = 0, sxy: Double = 0
        for i in x.indices { sxx += (x[i] - mx) * (x[i] - mx); sxy += (x[i] - mx) * (y[i] - my) }
        guard sxx > 0 else { return nil }
        let b: Double = sxy / sxx
        let a: Double = my - b * mx
        var sse: Double = 0
        for i in x.indices { let e: Double = y[i] - (a + b * x[i]); sse += e * e }
        return (b, a, (sse / max(1, n - 2) / sxx).squareRoot())
    }

    /// Entfernt einen linearen Trend, damit zwei Reihen nicht nur deshalb zusammenhängen, weil beide mit der Zeit steigen
    static func detrend(_ v: [Double]) -> [Double] {
        let x = v.indices.map(Double.init)
        guard let l = line(x, v) else { return v }
        return v.indices.map { v[$0] - (l.intercept + l.slope * x[$0]) }
    }

    /// Autokorrelation mit dem Vortag
    static func lag1(_ v: [Double]) -> Double {
        guard v.count > 4 else { return 0 }
        return pearson(Array(v.dropLast()), Array(v.dropFirst()))
    }

    /// p-Wert für Spearman: Fisher-Transformation mit effektiver Stichprobe.
    /// Aufeinanderfolgende Tage sind nicht unabhängig, deshalb schrumpft n um die gemeinsame Autokorrelation (Bartlett).
    static func association(_ x: [Double], _ y: [Double]) -> (rho: Double, p: Double, n: Int)? {
        guard x.count == y.count, x.count >= 20 else { return nil }
        let dx = detrend(x), dy = detrend(y)
        let rho = spearman(dx, dy)
        let a: Double = max(-0.95, min(0.95, lag1(dx) * lag1(dy)))
        let neff: Double = max(4, min(Double(x.count), Double(x.count) * (1 - a) / (1 + a)))
        let r: Double = max(-0.999, min(0.999, rho))
        let z: Double = abs(atanh(r)) * (max(0.5, neff - 3) / 1.06).squareRoot()
        return (rho, erfc(z / 2.0.squareRoot()), x.count)
    }

    /// Benjamini-Hochberg: welche p-Werte bestehen bei einer Falschentdeckungsrate q
    static func benjaminiHochberg(_ p: [Double], q: Double) -> [Bool] {
        let idx = p.indices.sorted { p[$0] < p[$1] }
        var cut = -1
        for (k, i) in idx.enumerated() where p[i] <= q * Double(k + 1) / Double(p.count) { cut = k }
        var out = [Bool](repeating: false, count: p.count)
        if cut >= 0 { for k in 0...cut { out[idx[k]] = true } }
        return out
    }

    static func mean(_ v: [Double]) -> Double? { v.isEmpty ? nil : v.reduce(0, +) / Double(v.count) }

    /// Schnitt des Ergebnisses im unteren, mittleren und oberen Drittel des Einflusses
    static func thirds(_ x: [Double], _ y: [Double]) -> (low: Double, mid: Double, high: Double, cutLow: Double, cutHigh: Double)? {
        guard x.count == y.count, x.count >= 15 else { return nil }
        let idx = x.indices.sorted { x[$0] < x[$1] }
        let k = idx.count / 3
        let a = idx.prefix(k), c = idx.suffix(k), b = idx.dropFirst(k).dropLast(k)
        guard let l = mean(a.map { y[$0] }), let m = mean(b.map { y[$0] }), let h = mean(c.map { y[$0] }) else { return nil }
        return (l, m, h, x[idx[k]], x[idx[idx.count - k - 1]])
    }
}

// MARK: Erkenntnis

struct FindingBar: Identifiable {
    let id = UUID()
    let label: String
    let value: Double
    let text: String
    var highlight = false
}

enum FindingChart {
    /// Mengen, Balken ab null
    case bars([FindingBar])
    /// Durchschnitte im Vergleich, als Punkte ohne Nulllinie
    case dots([FindingBar])
    /// Verlauf mit optionalem Zielbereich
    case line([Point], band: ClosedRange<Double>?)
}

struct Finding: Identifiable {
    enum Area: String, CaseIterable {
        case recovery = "Erholung", sleep = "Schlaf", running = "Laufen", strength = "Kraft", nutrition = "Ernährung", health = "Gesundheit"

        var icon: String {
            switch self {
            case .recovery: return "bolt.heart.fill"
            case .sleep: return "bed.double.fill"
            case .running: return "figure.run"
            case .strength: return "dumbbell.fill"
            case .nutrition: return "fork.knife"
            case .health: return "heart.fill"
            }
        }

        var color: Color {
            switch self {
            case .recovery: return Theme.good
            case .sleep: return Theme.sleep
            case .running: return Theme.accent
            case .strength: return Theme.lift
            case .nutrition: return Theme.food
            case .health: return Theme.heart
            }
        }
    }

    enum Tone: Int {
        case alarm = 0, act = 1, pattern = 2, good = 3

        var label: String {
            switch self {
            case .alarm: return "Achtung"
            case .act: return "Zu tun"
            case .pattern: return "Dein Muster"
            case .good: return "Läuft gut"
            }
        }
        var color: Color {
            switch self {
            case .alarm: return Theme.bad
            case .act: return Theme.warn
            case .pattern: return Theme.accent
            case .good: return Theme.good
            }
        }
    }

    enum Certainty: String { case high = "Hoch", medium = "Mittel", low = "Gering" }

    let id: String
    let area: Area
    let tone: Tone
    /// Der Schluss, in einem kurzen Satz
    let title: String
    /// Was das für dich heißt
    let text: String
    /// Was du konkret tun kannst
    var action: String? = nil
    var chart: FindingChart? = nil
    var chartTitle: String = ""
    let certainty: Certainty
    /// Wie die App darauf kommt, mit Datenmenge
    let basis: String
    /// Studie oder Leitlinie dahinter
    var source: String? = nil
    /// Höher = weiter oben innerhalb derselben Dringlichkeit
    var weight: Double = 0
}

/// Der Satz des Tages: was heißt das alles für heute
struct DayVerdict {
    let title: String
    let reason: String
    let color: Color
}

// MARK: Daten für die Auswertung

struct FindingInput {
    var days: [DayMetrics] = []
    var nights: [SleepNight] = []
    var workouts: [WorkoutItem] = []
    var sessions: [StrengthSession] = []
    var strain: [Point] = []
    var steps: [Date: Double] = [:]
    var vo2: [Point] = []
    var rhr: [Point] = []
    var weights: [Point] = []
    var entries: [FoodEntry] = []
    var hr: [HRPoint] = []
    var plan: TrainingPlan?
    var vitals: [VitalStatus] = []
    var hrvTrend: HRVTrend?
    var debtHours: Double = 0
    var sri: Double?
    var journal: [JournalInsight] = []
    var weightKg: Double = 75
    var maxHR: Double = 190
    var goal: NutritionGoal = .maintain
    var targetKcal: Double?
    var cycleActive = false
    var now: Date = .now
}

enum FindingEngine {
    static var cal: Calendar { Calendar.current }

    static func all(_ i: FindingInput) -> [Finding] {
        var out: [Finding] = []
        out += [vitals(i), hrvState(i), debt(i), regularity(i)].compactMap { $0 }
        out += [longRunJump(i), intensity(i), fitness(i)].compactMap { $0 }
        out += [stalled(i), strongest(i), muscleGap(i)].compactMap { $0 }
        out += [protein(i), energy(i), weightRate(i), steps(i)].compactMap { $0 }
        out += associations(i)
        out += journal(i)
        return out.sorted { a, b in
            a.tone.rawValue != b.tone.rawValue ? a.tone.rawValue < b.tone.rawValue : a.weight > b.weight
        }
    }

    // MARK: Gesundheit und Erholung

    static func vitals(_ i: FindingInput) -> Finding? {
        let out = i.vitals.filter(\.outside)
        guard let f = out.first else { return nil }
        let names = out.map(\.name).joined(separator: " und ")
        if out.count == 1 {
            return Finding(id: "vitals", area: .health, tone: .act,
                           title: "\(f.name) liegt außerhalb deines Bereichs",
                           text: "Letzte Nacht \(f.value), üblich sind bei dir \(f.range). Ein einzelner Wert ist oft Zufall: spätes Essen, Alkohol, Hitze oder hartes Training.",
                           action: "Heute beobachten. Kommt morgen ein zweiter Wert dazu, Training rausnehmen.",
                           certainty: .medium, basis: "Letzte Nacht gegen deine 30 Tage davor. Auffällig heißt: mehr als zwei Standardabweichungen in der ungünstigen Richtung.",
                           weight: 60)
        }
        return Finding(id: "vitals", area: .health, tone: .alarm,
                       title: "\(out.count) Nachtwerte sind gleichzeitig auffällig",
                       text: "\(names) liegen außerhalb deines Bereichs. Mehrere Werte zusammen passen zu einem beginnenden Infekt oder starker Überlastung. Das ist ein Hinweis, keine Diagnose.",
                       action: "Heute kein hartes Training. Bei Fieber oder Beschwerden in der Brust ärztlich abklären.",
                       certainty: .medium, basis: "Letzte Nacht gegen deine 30 Tage davor, \(out.count) von \(i.vitals.count) Werten mehr als zwei Standardabweichungen daneben.",
                       source: "Mishra et al. 2020, Nature Biomedical Engineering; Quer et al. 2021, Nature Medicine", weight: 100)
    }

    static func hrvState(_ i: FindingInput) -> Finding? {
        guard let t = i.hrvTrend, t.state != .within else { return nil }
        let pts = t.series.suffix(28).compactMap { s in s.rolling.map { Point(date: s.date, value: $0) } }
        let chart = FindingChart.line(pts, band: t.lower...t.upper)
        if t.state == .below {
            return Finding(id: "hrv-trend", area: .recovery, tone: .act,
                           title: "Deine HRV ist seit Tagen zu niedrig",
                           text: "Der 7-Tage-Schnitt liegt bei \(Fmt.num(t.rolling7)) ms, normal sind bei dir \(Fmt.num(t.lower)) bis \(Fmt.num(t.upper)) ms. Dein Körper hat die letzte Belastung noch nicht verarbeitet.",
                           action: "Nur lockere Einheiten, bis der Schnitt wieder im Band ist. Der Laufplan rechnet das schon ein.",
                           chart: chart, chartTitle: "HRV, 7-Tage-Schnitt in ms",
                           certainty: .high, basis: "7-Tage-Schnitt der logarithmierten HRV gegen Mittelwert ± 0,5 Standardabweichungen aus 60 Tagen.",
                           source: "Plews et al. 2013, IJSPP; Javaloyes et al. 2019, IJSPP", weight: 80)
        }
        return Finding(id: "hrv-trend", area: .recovery, tone: .good,
                       title: "Deine HRV liegt über deinem Normalbereich",
                       text: "7-Tage-Schnitt \(Fmt.num(t.rolling7)) ms, normal sind \(Fmt.num(t.lower)) bis \(Fmt.num(t.upper)) ms. Meist heißt das: gut erholt und angepasst.",
                       action: "Gute Phase für harte Einheiten. Fühlst du dich trotzdem schwer, ist es Zeit für eine Pause.",
                       chart: chart, chartTitle: "HRV, 7-Tage-Schnitt in ms",
                       certainty: .medium, basis: "7-Tage-Schnitt der logarithmierten HRV gegen Mittelwert ± 0,5 Standardabweichungen aus 60 Tagen.",
                       source: "Plews et al. 2013, IJSPP", weight: 30)
    }

    static func debt(_ i: FindingInput) -> Finding? {
        guard i.nights.count >= 7, i.debtHours >= 5 else { return nil }
        let last = i.nights.suffix(14)
        let bars = last.map { Point(date: cal.startOfDay(for: $0.wakeDay), value: $0.asleep / 3600) }
        return Finding(id: "debt", area: .sleep, tone: .act,
                       title: "Du schleppst \(Fmt.num(i.debtHours, 1)) Stunden Schlafschuld mit",
                       text: "So viel hast du in den letzten zwei Wochen weniger geschlafen als du brauchst, jüngste Nächte zählen stärker. Reaktion und Konzentration leiden, auch wenn du dich daran gewöhnt hast.",
                       action: "Eine Woche lang 45 Minuten früher ins Bett. Einmal ausschlafen reicht dafür nicht.",
                       chart: .line(bars, band: nil), chartTitle: "Schlaf pro Nacht in Stunden",
                       certainty: .high, basis: "\(last.count) Nächte gegen deinen Grundbedarf, gewichtet nach Aktualität.",
                       source: "Van Dongen et al. 2003, Sleep", weight: 40 + i.debtHours * 2)
    }

    static func regularity(_ i: FindingInput) -> Finding? {
        guard let s = i.sri, i.nights.count >= 7 else { return nil }
        if s >= 85 {
            return Finding(id: "sri", area: .sleep, tone: .good,
                           title: "Du schläfst sehr regelmäßig",
                           text: "Regelmäßigkeit \(Fmt.num(s)) von 100. Menschen mit festen Schlafzeiten haben ein deutlich geringeres Sterberisiko, unabhängig von der Schlafdauer.",
                           certainty: .high, basis: "Sleep Regularity Index über deine letzten 7 Nächte.",
                           source: "Windred et al. 2024, Sleep", weight: 20)
        }
        guard s < 72 else { return nil }
        let beds = i.nights.suffix(14).map { Point(date: cal.startOfDay(for: $0.wakeDay), value: Analytics.noonMinutes($0.fellAsleep) / 60 + 12) }
        let v = beds.map(\.value).sorted()
        let spread: Double = (v.last ?? 0) - (v.first ?? 0)
        return Finding(id: "sri", area: .sleep, tone: .act,
                       title: "Deine Schlafzeiten springen",
                       text: "Zwischen deinem frühesten und spätesten Einschlafen lagen zuletzt \(Fmt.num(spread, 1)) Stunden. Regelmäßigkeit \(Fmt.num(s)) von 100. Das verschiebt deine innere Uhr wie ein kleiner Jetlag.",
                       action: "Steh jeden Tag in derselben Stunde auf, auch am Wochenende. Das Einschlafen zieht nach.",
                       chart: .line(beds, band: nil), chartTitle: "Eingeschlafen um (Uhr, 24 = Mitternacht)",
                       certainty: .high, basis: "Sleep Regularity Index über deine letzten 7 Nächte.",
                       source: "Windred et al. 2024, Sleep; Phillips et al. 2017, Scientific Reports", weight: 50)
    }

    // MARK: Laufen

    /// Längster Lauf der nächsten 7 Tage gegen den längsten der letzten 30 Tage
    static func longRunJump(_ i: FindingInput) -> Finding? {
        guard let plan = i.plan else { return nil }
        let today = cal.startOfDay(for: i.now)
        let recent = i.workouts.filter { $0.activity == .running && $0.start >= cal.addDays(-30, to: today) }.compactMap(\.distance)
        guard recent.count >= 3, let longest = recent.max(), longest > 3000 else { return nil }
        let next = plan.runs.filter { $0.date >= today && $0.date < cal.addDays(7, to: today) && $0.status == .planned && $0.type != .rest && $0.type != .cross && $0.type != .race }
        guard let big = next.max(by: { plan.paces.totalMeters($0.structure) < plan.paces.totalMeters($1.structure) }) else { return nil }
        let m = plan.paces.totalMeters(big.structure)
        let jump: Double = m / longest - 1
        guard jump > 0.10 else { return nil }
        return Finding(id: "long-run", area: .running, tone: .act,
                       title: "Der lange Lauf wächst zu schnell",
                       text: "Geplant sind \(Fmt.km(m)), dein längster Lauf der letzten 30 Tage war \(Fmt.km(longest)). Das sind \(Fmt.num(jump * 100)) % mehr. In einer Studie mit 5.205 Läufern gab es bei Sprüngen von 10 bis 30 % rund 64 % mehr Überlastungsverletzungen.",
                       action: "Bleib bei höchstens \(Fmt.km(longest * 1.1)). Den Rest verteilst du auf andere Tage.",
                       chart: .bars([FindingBar(label: "Längster (30 T.)", value: longest / 1000, text: Fmt.num(longest / 1000, 1) + " km"),
                                     FindingBar(label: "Sicher bis", value: longest * 1.1 / 1000, text: Fmt.num(longest * 1.1 / 1000, 1) + " km"),
                                     FindingBar(label: "Geplant", value: m / 1000, text: Fmt.num(m / 1000, 1) + " km", highlight: true)]),
                       chartTitle: "Distanz im Vergleich",
                       certainty: .high, basis: "Längster geplanter Lauf der nächsten 7 Tage gegen \(recent.count) Läufe der letzten 30 Tage.",
                       source: "Frandsen et al. 2025, British Journal of Sports Medicine 59:1203", weight: 85)
    }

    /// Anteil lockerer Laufzeit aus dem Pulsverlauf der letzten 14 Tage
    static func intensity(_ i: FindingInput) -> Finding? {
        let from = cal.addDays(-14, to: i.now)
        let runs = i.workouts.filter { $0.activity == .running && $0.start >= from }
        guard runs.count >= 4 else { return nil }
        var easy: Double = 0, mid: Double = 0, hard: Double = 0
        for w in runs {
            let pts = i.hr.filter { $0.date >= w.start && $0.date <= w.end }
            if pts.count >= 5 {
                let each: Double = w.duration / 60 / Double(pts.count)
                for p in pts {
                    let x: Double = p.bpm / i.maxHR
                    if x < 0.82 { easy += each } else if x < 0.88 { mid += each } else { hard += each }
                }
            } else if let h = w.avgHR {
                let x: Double = h / i.maxHR
                if x < 0.82 { easy += w.duration / 60 } else if x < 0.88 { mid += w.duration / 60 } else { hard += w.duration / 60 }
            }
        }
        let total: Double = easy + mid + hard
        guard total >= 90 else { return nil }
        let share: Double = easy / total
        let bars = FindingChart.bars([
            FindingBar(label: "Locker", value: easy / total * 100, text: Fmt.num(easy / total * 100) + " %", highlight: true),
            FindingBar(label: "Mittel", value: mid / total * 100, text: Fmt.num(mid / total * 100) + " %"),
            FindingBar(label: "Hart", value: hard / total * 100, text: Fmt.num(hard / total * 100) + " %")])
        let basis = "\(runs.count) Läufe, \(Fmt.num(total)) Minuten aus 14 Tagen. Locker heißt unter 82 % deines Maximalpulses, hart über 88 %."
        let src = "Seiler 2010, IJSPP; Rosenblat et al. 2025, Sports Medicine 55:655"
        if share < 0.7 {
            return Finding(id: "intensity", area: .running, tone: .act,
                           title: "Du läufst zu oft im mittleren Bereich",
                           text: "Nur \(Fmt.num(share * 100)) % deiner Laufzeit waren locker, bei Leistungssportlern sind es meist rund 80 %. Zwischen den üblichen Verteilungen gibt es kaum Unterschiede in der Leistung. Viel mittleres Tempo kostet dich aber Erholung für die harten Einheiten.",
                           action: "Lockere Läufe so langsam, dass du in ganzen Sätzen reden kannst.",
                           chart: bars, chartTitle: "Laufzeit nach Intensität",
                           certainty: .medium, basis: basis, source: src, weight: 45)
        }
        return Finding(id: "intensity", area: .running, tone: .good,
                       title: "Deine Intensitäten sind gut verteilt",
                       text: "\(Fmt.num(share * 100)) % deiner Laufzeit waren locker, der Rest gezielt schneller. So bleibt genug Kraft für die harten Einheiten.",
                       chart: bars, chartTitle: "Laufzeit nach Intensität",
                       certainty: .medium, basis: basis, source: src, weight: 25)
    }

    /// VO2max und Ruhepuls: beide Trends zusammen gelesen
    static func fitness(_ i: FindingInput) -> Finding? {
        func trend(_ pts: [Point], days: Int) -> (perMonth: Double, p: Double, pts: [Point])? {
            let v = pts.filter { $0.date >= cal.addDays(-days, to: i.now) }
            guard v.count >= 6, let a = v.first, let b = v.last, b.date.timeIntervalSince(a.date) > 30 * 86400 else { return nil }
            let x = v.map { $0.date.timeIntervalSince(a.date) / 86400 }
            guard let l = Stats.line(x, v.map(\.value)), l.se > 0 else { return nil }
            return (l.slope * 30, erfc(abs(l.slope / l.se) / 2.0.squareRoot()), v)
        }
        guard let v = trend(i.vo2, days: 90), v.p < 0.05, abs(v.perMonth) >= 0.3 else { return nil }
        let up = v.perMonth > 0
        let r = trend(i.rhr, days: 90)
        var extra = ""
        if let r, r.p < 0.05 {
            if up && r.perMonth < -0.3 { extra = " Dein Ruhepuls sinkt gleichzeitig um \(Fmt.num(abs(r.perMonth), 1)) Schläge pro Monat. Zwei Messungen, dieselbe Aussage: Die Ausdauer wird besser." }
            if !up && r.perMonth > 0.3 { extra = " Dein Ruhepuls steigt gleichzeitig um \(Fmt.num(r.perMonth, 1)) Schläge pro Monat. Beides zusammen spricht für nachlassende Ausdauer." }
        }
        return Finding(id: "fitness", area: .running, tone: up ? .good : .act,
                       title: up ? "Deine Ausdauer steigt" : "Deine Ausdauer lässt nach",
                       text: "Die VO2max \(up ? "steigt" : "fällt") um \(Fmt.num(abs(v.perMonth), 1)) pro Monat und steht bei \(Fmt.num(v.pts.last?.value ?? 0, 1))." + extra,
                       action: up ? nil : "Eine Intervall-Einheit pro Woche hebt die VO2max am zuverlässigsten.",
                       chart: .line(v.pts, band: nil), chartTitle: "VO2max in ml/kg/min",
                       certainty: extra.isEmpty ? .medium : .high,
                       basis: "Trendgerade über \(v.pts.count) Messungen in 90 Tagen. Die Watch schätzt die VO2max aus Läufen draußen, der Trend ist genauer als der Einzelwert.",
                       source: "Mandsager et al. 2018, JAMA Network Open", weight: up ? 60 : 55)
    }

    // MARK: Kraft

    private static func lifts(_ i: FindingInput) -> [(ex: Exercise, pts: [Point])] {
        let from = cal.addDays(-84, to: i.now)
        let recent = i.sessions.filter { $0.start >= from }
        let ids = Set(recent.flatMap { $0.exercises.map(\.exerciseId) })
        return ids.compactMap { id -> (ex: Exercise, pts: [Point])? in
            guard let ex = ExerciseDB.find(id), ex.compound else { return nil }
            let p = Strength.progress(id, sessions: recent)
            return p.count >= 4 ? (ex: ex, pts: p) : nil
        }
        .sorted { $0.pts.count != $1.pts.count ? $0.pts.count > $1.pts.count : $0.ex.name < $1.ex.name }
    }

    static func stalled(_ i: FindingInput) -> Finding? {
        for l in lifts(i) {
            let last = l.pts.suffix(4)
            guard let best = last.map(\.value).max(), let first = last.first?.value, let start = last.first?.date, let end = last.last?.date,
                  first > 0, end.timeIntervalSince(start) >= 14 * 86400 else { continue }
            guard best <= first * 1.01 else { continue }
            return Finding(id: "stalled", area: .strength, tone: .act,
                           title: "\(l.ex.name) steht seit \(last.count) Einheiten",
                           text: "Dein rechnerisches Maximum hängt bei \(Fmt.num(first)) kg. Nach so vielen Einheiten ohne Fortschritt braucht der Muskel einen anderen Reiz.",
                           action: "Einen Satz pro Woche mehr, oder Gewicht um 10 % runter und zwei Wochen neu aufbauen.",
                           chart: .line(l.pts, band: nil), chartTitle: "Rechnerisches Maximum in kg",
                           certainty: .medium, basis: "\(l.pts.count) Einheiten in 12 Wochen, Maximum nach Epley aus Gewicht und Wiederholungen.",
                           source: "Pelland et al. 2024, Meta-Regression zu Trainingsvolumen und Kraft", weight: 42)
        }
        return nil
    }

    static func strongest(_ i: FindingInput) -> Finding? {
        let g = lifts(i).compactMap { l -> (Exercise, [Point], Double)? in
            guard let a = l.pts.first?.value, let b = l.pts.last?.value, a > 0 else { return nil }
            return (l.ex, l.pts, b / a - 1)
        }
        guard let top = g.max(by: { $0.2 < $1.2 }), top.2 >= 0.04 else { return nil }
        let days = (top.1.last?.date.timeIntervalSince(top.1.first?.date ?? i.now) ?? 0) / 86400
        return Finding(id: "stronger", area: .strength, tone: .good,
                       title: "\(top.0.name): \(Fmt.num(top.2 * 100)) % stärker",
                       text: "In \(Fmt.num(max(1, days / 7))) Wochen ging dein rechnerisches Maximum von \(Fmt.num(top.1.first?.value ?? 0)) auf \(Fmt.num(top.1.last?.value ?? 0)) kg. Die Steigerung in kleinen Schritten funktioniert.",
                       chart: .line(top.1, band: nil), chartTitle: "Rechnerisches Maximum in kg",
                       certainty: .high, basis: "\(top.1.count) Einheiten, Maximum nach Epley.", weight: 50)
    }

    /// Wochensätze pro Muskelgruppe im Schnitt der letzten 4 Wochen
    static func muscleGap(_ i: FindingInput) -> Finding? {
        let from = cal.addDays(-28, to: i.now)
        let recent = i.sessions.filter { $0.start >= from }
        guard recent.count >= 6, let first = recent.map(\.start).min(), i.now.timeIntervalSince(first) >= 20 * 86400 else { return nil }
        let sets = Strength.setsPerMuscle(recent, from: from)
        // Arme und Gesäß bekommen bei Zug-, Druck- und Beinübungen viel indirekte Arbeit und zählen hier nicht
        let groups: [MuscleGroup] = [.chest, .back, .shoulders, .quads, .hamstrings, .calves]
        let weekly: [(MuscleGroup, Double)] = groups.map { ($0, Double(sets[$0] ?? 0) / 4) }.sorted { $0.1 != $1.1 ? $0.1 > $1.1 : $0.0.label < $1.0.label }
        guard let low = weekly.last, let high = weekly.first, low.1 < 5, high.1 >= 6 else { return nil }
        let shown = Array(weekly.prefix(3)) + [low]
        return Finding(id: "muscle-gap", area: .strength, tone: .act,
                       title: "Zu wenig Training für \(low.0.label)",
                       text: "Im Schnitt \(Fmt.num(low.1, 1)) Sätze pro Woche, \(high.0.label) dagegen \(Fmt.num(high.1, 1)). Die ersten zusätzlichen Sätze bringen am meisten, danach flacht der Nutzen ab.",
                       action: "Zwei bis drei Sätze pro Woche für \(low.0.label) ergänzen.",
                       chart: .bars(shown.map { FindingBar(label: $0.0.label, value: $0.1, text: Fmt.num($0.1, 1), highlight: $0.0 == low.0) }),
                       chartTitle: "Sätze pro Woche",
                       certainty: .medium, basis: "\(recent.count) Einheiten in 28 Tagen. Gezählt wird nur der Hauptmuskel, Arme und Gesäß sind wegen der indirekten Arbeit ausgenommen.",
                       source: "Schoenfeld et al. 2017, Journal of Sports Sciences; Pelland et al. 2024", weight: 35)
    }

    // MARK: Ernährung

    /// Tage, die nach vollständigem Tagebuch aussehen
    private static func loggedDays(_ i: FindingInput, back: Int) -> [(day: Date, kcal: Double, protein: Double)] {
        let today = cal.startOfDay(for: i.now)
        let from = cal.addDays(-back, to: today)
        return Dictionary(grouping: i.entries.filter { $0.date >= from && $0.date < today }) { cal.startOfDay(for: $0.date) }
            .map { (day: $0.key, kcal: $0.value.reduce(0) { $0 + $1.kcal }, protein: $0.value.reduce(0) { $0 + $1.protein }) }
            .filter { $0.kcal >= 1200 }
            .sorted { $0.day < $1.day }
    }

    static func protein(_ i: FindingInput) -> Finding? {
        let d = loggedDays(i, back: 14)
        guard d.count >= 4, let avg = Stats.mean(d.map(\.protein)) else { return nil }
        let per: Double = avg / max(40, i.weightKg)
        let goalG: Double = 1.6 * i.weightKg
        let pts = d.map { Point(date: $0.day, value: $0.protein) }
        if per < 1.4 {
            return Finding(id: "protein", area: .nutrition, tone: .act,
                           title: "Zu wenig Eiweiß für dein Training",
                           text: "Im Schnitt \(Fmt.num(avg)) g am Tag, das sind \(Fmt.num(per, 1)) g pro kg. Bis etwa 1,6 g pro kg bringt mehr Eiweiß auch mehr Muskelaufbau.",
                           action: "Es fehlen rund \(Fmt.num(goalG - avg)) g am Tag. 250 g Magerquark sind schon 30 g.",
                           chart: .line(pts, band: goalG...(2.2 * i.weightKg)), chartTitle: "Eiweiß pro Tag in g",
                           certainty: .high, basis: "\(d.count) vollständig eingetragene Tage aus 14.",
                           source: "Morton et al. 2018, British Journal of Sports Medicine", weight: 48)
        }
        guard per >= 1.6 else { return nil }
        return Finding(id: "protein", area: .nutrition, tone: .good,
                       title: "Dein Eiweiß passt",
                       text: "Im Schnitt \(Fmt.num(avg)) g am Tag, \(Fmt.num(per, 1)) g pro kg. Über 1,6 g pro kg ist der Nutzen für den Muskelaufbau weitgehend ausgeschöpft.",
                       chart: .line(pts, band: goalG...(2.2 * i.weightKg)), chartTitle: "Eiweiß pro Tag in g",
                       certainty: .high, basis: "\(d.count) vollständig eingetragene Tage aus 14.",
                       source: "Morton et al. 2018, British Journal of Sports Medicine", weight: 15)
    }

    struct EnergyBalance {
        let intake: Double
        let kgPerWeek: Double
        let expenditure: Double
        let margin: Double       // 95 %
        let days: Int
        let weighIns: Int
    }

    /// Dein echter Verbrauch: gegessene Energie minus Energie, die in der Gewichtsänderung steckt (7.700 kcal pro kg)
    static func balance(_ i: FindingInput) -> EnergyBalance? {
        let logs = loggedDays(i, back: 35)
        guard logs.count >= 14, let a = logs.first?.day, let b = logs.last?.day else { return nil }
        let span: Double = b.timeIntervalSince(a) / 86400 + 1
        guard span >= 20, Double(logs.count) / span >= 0.6 else { return nil }
        let w = i.weights.filter { $0.date >= a && $0.date <= cal.addDays(1, to: b) }
        guard w.count >= 8, let l = Stats.line(w.map { $0.date.timeIntervalSince(a) / 86400 }, w.map(\.value)) else { return nil }
        guard let intake = Stats.mean(logs.map(\.kcal)) else { return nil }
        let sdK = Analytics.meanSD(logs.map(\.kcal))?.sd ?? 0
        let seIntake: Double = sdK / Double(logs.count).squareRoot()
        let seWeight: Double = l.se * 7700
        let margin: Double = 1.96 * (seIntake * seIntake + seWeight * seWeight).squareRoot()
        return EnergyBalance(intake: intake, kgPerWeek: l.slope * 7, expenditure: intake - l.slope * 7700, margin: margin, days: logs.count, weighIns: w.count)
    }

    static func energy(_ i: FindingInput) -> Finding? {
        guard let e = balance(i), e.margin < 600, e.expenditure > 1200, e.expenditure < 6000 else { return nil }
        var text = "Du hast im Schnitt \(Fmt.num(e.intake)) kcal gegessen, dein Gewicht hat sich dabei um \(e.kgPerWeek >= 0 ? "+" : "−")\(Fmt.num(abs(e.kgPerWeek), 2)) kg pro Woche verändert. Daraus folgt dein echter Verbrauch. Das ist meist genauer als eine Formel, die nur Größe und Gewicht kennt."
        var bars = [FindingBar(label: "Gegessen", value: e.intake, text: Fmt.num(e.intake)),
                    FindingBar(label: "Verbraucht", value: e.expenditure, text: Fmt.num(e.expenditure), highlight: true)]
        if let t = i.targetKcal {
            bars.append(FindingBar(label: "Ziel (Formel)", value: t, text: Fmt.num(t)))
            if abs(t - i.goal.kcalDelta - e.expenditure) > e.margin + 100 { text += " Die Formel liegt bei dir daneben." }
        }
        let want: Double = e.expenditure + i.goal.kcalDelta
        return Finding(id: "energy", area: .nutrition, tone: .pattern,
                       title: "Du verbrauchst rund \(Fmt.num((e.expenditure / 50).rounded() * 50)) kcal am Tag",
                       text: text,
                       action: "Für dein Ziel \(i.goal.label) sind etwa \(Fmt.num((want / 50).rounded() * 50)) kcal am Tag richtig.",
                       chart: .bars(bars), chartTitle: "kcal pro Tag",
                       certainty: e.days >= 28 && e.margin < 300 ? .high : .medium,
                       basis: "\(e.days) eingetragene Tage und \(e.weighIns) Wiegungen, Unsicherheit ± \(Fmt.num(e.margin)) kcal. Vergessene Snacks machen den Wert zu niedrig.",
                       source: "Hall und Chow 2011, American Journal of Clinical Nutrition; Sanghvi et al. 2015", weight: 70)
    }

    static func weightRate(_ i: FindingInput) -> Finding? {
        let w = i.weights.filter { $0.date >= cal.addDays(-28, to: i.now) }
        guard w.count >= 6, let a = w.first, let b = w.last, b.date.timeIntervalSince(a.date) >= 14 * 86400,
              let l = Stats.line(w.map { $0.date.timeIntervalSince(a.date) / 86400 }, w.map(\.value)) else { return nil }
        let perWeek: Double = l.slope * 7
        let pct: Double = perWeek / max(40, i.weightKg) * 100
        guard erfc(abs(l.slope / max(l.se, 1e-9)) / 2.0.squareRoot()) < 0.05 else { return nil }
        let basis = "Trendgerade über \(w.count) Wiegungen in 4 Wochen. Einzelne Tage schwanken um 1 bis 2 kg durch Wasser."
        if pct < -1 {
            return Finding(id: "weight", area: .nutrition, tone: .act, title: "Du nimmst zu schnell ab",
                           text: "\(Fmt.num(abs(perWeek), 2)) kg pro Woche, das sind \(Fmt.num(abs(pct), 1)) % deines Gewichts. In einer Studie bauten Sportler bei 0,7 % pro Woche sogar Muskeln auf, bei 1,4 % nicht mehr. Dazu kommt das Risiko für Energiemangel.",
                           action: "Rund 300 kcal am Tag mehr essen, vor allem Kohlenhydrate um das Training.",
                           chart: .line(w, band: nil), chartTitle: "Gewicht in kg", certainty: .high, basis: basis,
                           source: "Garthe et al. 2011, IJSNEM; Mountjoy et al. 2023, IOC-Konsens zu REDs", weight: 75)
        }
        if i.goal == .bulk && pct > 0.5 {
            return Finding(id: "weight", area: .nutrition, tone: .act, title: "Du nimmst schneller zu als nötig",
                           text: "\(Fmt.num(perWeek, 2)) kg pro Woche. Ein größerer Überschuss brachte in einer Studie vor allem mehr Fett, kaum mehr Muskeln.",
                           action: "Rund 200 kcal am Tag weniger.",
                           chart: .line(w, band: nil), chartTitle: "Gewicht in kg", certainty: .medium, basis: basis,
                           source: "Helms et al. 2023, Sports Medicine Open", weight: 38)
        }
        return nil
    }

    static func steps(_ i: FindingInput) -> Finding? {
        let today = cal.startOfDay(for: i.now)
        let v = i.steps.filter { $0.key >= cal.addDays(-14, to: today) && $0.key < today && $0.value > 200 }.sorted { $0.key < $1.key }
        guard v.count >= 7, let avg = Stats.mean(v.map(\.value)), avg < 7000 else { return nil }
        return Finding(id: "steps", area: .health, tone: .act,
                       title: "Neben dem Training bewegst du dich wenig",
                       text: "Im Schnitt \(Fmt.num(avg)) Schritte am Tag. Der Gesundheitsnutzen steigt bis etwa 8.000 bis 10.000 Schritte.",
                       action: "Zweimal am Tag 15 Minuten gehen bringt rund 3.000 Schritte.",
                       chart: .line(v.map { Point(date: $0.key, value: $0.value) }, band: nil), chartTitle: "Schritte pro Tag",
                       certainty: .high, basis: "\(v.count) Tage aus Apple Health.",
                       source: "Paluch et al. 2022, Lancet Public Health", weight: 28)
    }

    // MARK: Persönliche Muster

    private struct Candidate {
        let id: String
        let area: Finding.Area
        let x: [Double]
        let y: [Double]
        /// Text für das untere und obere Drittel, der Schnittwert wird eingesetzt
        let low: (Double) -> String
        let high: (Double) -> String
        let outcome: String
        let unit: String
        let digits: Int
        let moreIsBetter: Bool
        let minEffect: Double
        /// (steigt mit x) → Titel
        let title: (Bool) -> String
        let action: (Bool) -> String?
    }

    /// Was bei dir zusammenhängt. Nur Muster, die nach Korrektur für viele Vergleiche übrig bleiben.
    static func associations(_ i: FindingInput) -> [Finding] {
        let byDay = Dictionary(i.days.map { ($0.day, $0) }, uniquingKeysWith: { a, _ in a })
        let strain = Dictionary(i.strain.map { (cal.startOfDay(for: $0.date), $0.value) }, uniquingKeysWith: { a, _ in a })
        let nights = i.nights.suffix(90)
        // Letztes Training am Vortag: Ende in Stunden vor dem Einschlafen
        func gap(_ n: SleepNight) -> Double? {
            let ends = i.workouts.map(\.end).filter { $0 < n.fellAsleep && n.fellAsleep.timeIntervalSince($0) < 14 * 3600 }
            return ends.max().map { n.fellAsleep.timeIntervalSince($0) / 3600 }
        }
        func pairs(_ f: (SleepNight, DayMetrics) -> (Double?, Double?)) -> ([Double], [Double]) {
            var x: [Double] = [], y: [Double] = []
            for n in nights {
                guard let d = byDay[cal.startOfDay(for: n.wakeDay)] else { continue }
                let (a, b) = f(n, d)
                if let a, let b { x.append(a); y.append(b) }
            }
            return (x, y)
        }
        func prev(_ n: SleepNight) -> Date { cal.addDays(-1, to: cal.startOfDay(for: n.wakeDay)) }
        let rm = i.days.suffix(90).filter { $0.rmssd != nil }.count >= 20
        let hrvOf: (DayMetrics) -> Double? = { rm ? $0.rmssd : $0.hrv }
        let clock: (Double) -> String = { m in
            let t = (Int(m.rounded()) + 720) % 1440
            return "\(t / 60):" + String(format: "%02d", t % 60)
        }
        var c: [Candidate] = []
        func add(_ id: String, _ area: Finding.Area, _ p: ([Double], [Double]), low: @escaping (Double) -> String, high: @escaping (Double) -> String,
                 outcome: String, unit: String, digits: Int = 0, better: Bool, min: Double,
                 title: @escaping (Bool) -> String, action: @escaping (Bool) -> String?) {
            guard p.0.count >= 25 else { return }
            c.append(Candidate(id: id, area: area, x: p.0, y: p.1, low: low, high: high, outcome: outcome, unit: unit, digits: digits,
                               moreIsBetter: better, minEffect: min, title: title, action: action))
        }

        add("sleep-hrv", .sleep, pairs { n, d in (n.asleep / 3600, hrvOf(d)) },
            low: { "Unter \(Fmt.hm($0 * 3600)) h" }, high: { "Über \(Fmt.hm($0 * 3600)) h" }, outcome: "HRV", unit: "ms", better: true, min: 2,
            title: { $0 ? "In langen Nächten ist deine HRV höher" : "In langen Nächten ist deine HRV niedriger" },
            action: { $0 ? "Plane vor harten Tagen bewusst die längere Nacht." : "Ausschlafen kommt bei dir oft nach harten Tagen. Achte auf die Belastung davor." })
        add("bed-hrv", .sleep, pairs { n, d in (Analytics.noonMinutes(n.fellAsleep), hrvOf(d)) },
            low: { "Vor \(clock($0)) Uhr" }, high: { "Nach \(clock($0)) Uhr" }, outcome: "HRV", unit: "ms", better: true, min: 2,
            title: { $0 ? "Nach spätem Einschlafen ist deine HRV höher" : "Nach spätem Einschlafen ist deine HRV niedriger" },
            action: { $0 ? nil : "Teste es: zwei Wochen lang 30 Minuten früher schlafen und den Wert vergleichen." })
        add("bed-rhr", .sleep, pairs { n, d in (Analytics.noonMinutes(n.fellAsleep), d.rhr) },
            low: { "Vor \(clock($0)) Uhr" }, high: { "Nach \(clock($0)) Uhr" }, outcome: "Ruhepuls", unit: "bpm", digits: 1, better: false, min: 0.8,
            title: { $0 ? "Nach spätem Einschlafen ist dein Ruhepuls höher" : "Nach spätem Einschlafen ist dein Ruhepuls niedriger" },
            action: { $0 ? "Halte deine Bettzeit auch am Wochenende in einem Fenster von einer Stunde." : nil })
        add("strain-hrv", .recovery, pairs { n, d in (strain[prev(n)], hrvOf(d)) },
            low: { "Unter \(Fmt.num($0, 1))" }, high: { "Über \(Fmt.num($0, 1))" }, outcome: "HRV am nächsten Morgen", unit: "ms", better: true, min: 2,
            title: { $0 ? "Nach harten Tagen ist deine HRV höher" : "Nach harten Tagen ist deine HRV niedriger" },
            action: { $0 ? "Du verträgst deine aktuelle Belastung gut." : "Lege nach harten Tagen einen lockeren. So fällt die nächste harte Einheit in einen erholten Tag." })
        add("strain-rhr", .recovery, pairs { n, d in (strain[prev(n)], d.rhr) },
            low: { "Unter \(Fmt.num($0, 1))" }, high: { "Über \(Fmt.num($0, 1))" }, outcome: "Ruhepuls am nächsten Tag", unit: "bpm", digits: 1, better: false, min: 0.8,
            title: { $0 ? "Nach harten Tagen ist dein Ruhepuls höher" : "Nach harten Tagen ist dein Ruhepuls niedriger" },
            action: { $0 ? "Ein erhöhter Ruhepuls am Tag danach ist bei dir normal. Bleibt er zwei Tage oben, Pause." : nil })
        add("strain-deep", .sleep, pairs { n, _ in (strain[prev(n)], n.hasStages ? n.time(.deep) / 60 : nil) },
            low: { "Unter \(Fmt.num($0, 1))" }, high: { "Über \(Fmt.num($0, 1))" }, outcome: "Tiefschlaf", unit: "min", better: true, min: 5,
            title: { $0 ? "Nach harten Tagen schläfst du tiefer" : "Nach harten Tagen schläfst du weniger tief" },
            action: { $0 ? nil : "Trainiere an harten Tagen früher und iss danach genug." })
        add("steps-sleep", .sleep, pairs { n, _ in (i.steps[prev(n)], n.asleep / 60) },
            low: { "Unter \(Fmt.num($0))" }, high: { "Über \(Fmt.num($0))" }, outcome: "Schlafdauer", unit: "min", better: true, min: 12,
            title: { $0 ? "Nach aktiven Tagen schläfst du länger" : "Nach aktiven Tagen schläfst du kürzer" },
            action: { $0 ? "An Büro- und Lerntagen lohnt ein Spaziergang doppelt." : nil })
        add("late-training", .sleep, pairs { n, d in (gap(n), hrvOf(d)) },
            low: { "Unter \(Fmt.num($0, 1)) h davor" }, high: { "Über \(Fmt.num($0, 1)) h davor" }, outcome: "HRV", unit: "ms", better: true, min: 2,
            title: { $0 ? "Nach spätem Training ist deine HRV niedriger" : "Nach spätem Training ist deine HRV höher" },
            action: { $0 ? "Teste es: harte Einheiten zwei Wochen lang früher am Tag." : "Abends trainieren passt für dich." })

        let res = c.map { Stats.association($0.x, $0.y) }
        let keep = Stats.benjaminiHochberg(res.map { $0?.p ?? 1 }, q: 0.10)
        var out: [Finding] = []
        for (k, cand) in c.enumerated() {
            guard keep[k], let a = res[k], let t = Stats.thirds(cand.x, cand.y) else { continue }
            let diff: Double = t.high - t.low
            guard abs(diff) >= cand.minEffect, (diff > 0) == (a.rho > 0) else { continue }
            let up = diff > 0
            let lowT = cand.low(t.cutLow), highT = cand.high(t.cutHigh)
            let bestHigh = up == cand.moreIsBetter
            func f(_ v: Double) -> String { Fmt.num(v, cand.digits) + " " + cand.unit }
            out.append(Finding(
                id: "assoc-" + cand.id, area: cand.area, tone: .pattern,
                title: cand.title(up),
                text: "\(cand.outcome): \(f(t.high)) gegen \(f(t.low)). Verglichen werden das obere und untere Drittel deiner Tage (\(highT.lowercasedFirst) gegen \(lowT.lowercasedFirst)). Das ist ein Zusammenhang, kein Beweis für Ursache.",
                action: cand.action(up),
                chart: .dots([FindingBar(label: lowT, value: t.low, text: f(t.low), highlight: !bestHigh),
                              FindingBar(label: "Dazwischen", value: t.mid, text: f(t.mid)),
                              FindingBar(label: highT, value: t.high, text: f(t.high), highlight: bestHigh)]),
                chartTitle: "\(cand.outcome) im Schnitt",
                certainty: a.p < 0.01 && a.n >= 45 ? .high : .medium,
                basis: "\(a.n) Tage, Rangkorrelation \(Fmt.num(a.rho, 2)). Trends sind herausgerechnet, ähnliche Nachbartage und die Zahl der geprüften Vergleiche berücksichtigt.",
                weight: 40 + abs(a.rho) * 40))
        }
        // Höchstens ein Muster pro Einfluss, sonst sagt die App dasselbe dreimal
        var seen = Set<String>()
        return out.sorted { $0.weight > $1.weight }.filter { seen.insert(String($0.id.split(separator: "-")[1])).inserted }
    }

    static func journal(_ i: FindingInput) -> [Finding] {
        i.journal.filter(\.significant).prefix(2).map { j in
            let up = j.diff > 0
            return Finding(id: "journal-" + j.behavior, area: .recovery, tone: .pattern,
                           title: "\(j.label): \(up ? "+" : "−")\(Fmt.num(abs(j.diff))) Punkte Erholung",
                           text: "Am Morgen nach Tagen mit „\(j.label)“ ist deine Erholung im Schnitt \(Fmt.num(abs(j.diff))) Punkte \(up ? "höher" : "niedriger"). Mit 95 % Sicherheit liegt der Unterschied zwischen \(Fmt.num(min(abs(j.low), abs(j.high)))) und \(Fmt.num(max(abs(j.low), abs(j.high)))) Punkten.",
                           action: up ? "Baue es vor harten Tagen bewusst ein." : "Lass es vor wichtigen Einheiten weg.",
                           certainty: min(j.yes, j.no) >= 12 ? .high : .medium,
                           basis: "Dein Journal: \(j.yes)-mal ja, \(j.no)-mal nein in 90 Tagen, Welch-Test.",
                           weight: 45 + abs(j.diff))
        }
    }

    // MARK: Satz des Tages

    static func verdict(recovery r: Recovery?, night: SleepNight?, run: PlannedRun?, strengthToday: Bool, restrictions: Restrictions,
                        vitalsOutside: Int, debtHours: Double) -> DayVerdict {
        if restrictions.trainingPaused {
            return DayVerdict(title: "Heute Pause.", reason: "Du bist krank eingetragen. Training kommt zurück, sobald du wieder fit bist.", color: Theme.bad)
        }
        guard let r else {
            return DayVerdict(title: "Noch keine Nacht gemessen.", reason: "Trag die Watch im Schlaf, dann steht hier morgens deine Erholung.", color: Theme.muted)
        }
        var why: [String] = []
        if let h = r.hrvDelta, abs(h) >= 2 { why.append("HRV \(Fmt.num(abs(h))) ms \(h > 0 ? "über" : "unter") deinem Schnitt") }
        if let p = r.rhrDelta, abs(p) >= 1 { why.append("Ruhepuls \(Fmt.num(abs(p))) \(p > 0 ? "höher" : "niedriger") als sonst") }
        if let n = night { why.append("\(Fmt.hm(n.asleep)) h geschlafen") }
        let reason = (why.isEmpty ? r.text : why.joined(separator: ", ")) + "."
        let hard = run.map { $0.status == .planned && $0.type.isQuality } ?? false
        let done = run?.status == .done
        let easyRun = run.map { $0.status == .planned && !$0.type.isQuality && $0.type != .rest } ?? false

        if vitalsOutside >= 2 {
            return DayVerdict(title: "Heute ruhig bleiben.", reason: "\(vitalsOutside) Nachtwerte sind auffällig. " + reason, color: Theme.bad)
        }
        if r.score >= 67 {
            let title: String
            if done { title = "Gut erholt, Lauf ist erledigt." }
            else if hard { title = "Guter Tag für die harte Einheit." }
            else if easyRun { title = "Gut erholt. Lauf trotzdem locker." }
            else if strengthToday { title = "Gut erholt. Heute darf es schwer sein." }
            else { title = "Du bist bereit." }
            return DayVerdict(title: title, reason: reason, color: Theme.good)
        }
        if r.score >= 34 {
            let title = hard ? "Mach die Einheit, aber nichts obendrauf." : done ? "Lauf erledigt. Jetzt erholen." : "Ein normaler Tag. Locker ist richtig."
            return DayVerdict(title: title, reason: reason, color: Theme.warn)
        }
        return DayVerdict(title: hard ? "Heute nicht hart trainieren." : "Dein Körper braucht Ruhe.",
                          reason: reason + (debtHours >= 5 ? " Dazu kommen \(Fmt.num(debtHours, 1)) h Schlafschuld." : ""), color: Theme.bad)
    }
}

extension String {
    var lowercasedFirst: String { prefix(1).lowercased() + dropFirst() }
}

// MARK: Anbindung an die App

extension AppModel {
    /// Neu rechnen, sobald sich Messwerte oder Eingaben ändern
    @MainActor
    func updateFindings(store: DataStore) {
        guard loaded else { return }
        var i = FindingInput()
        i.days = analysisDays
        i.nights = nights
        i.workouts = workouts
        i.sessions = store.data.sessions
        i.strain = points(.strain)
        i.steps = stepsByDay
        i.vo2 = vo2
        i.rhr = points(.rhr)
        i.weights = store.allWeights(model: self)
        i.entries = store.data.entries
        i.hr = hr
        i.plan = store.data.plan
        i.vitals = vitals
        i.hrvTrend = hrvTrend
        i.debtHours = sleepDebt.hours
        i.sri = SleepRegularity.sri(nights)
        i.journal = JournalAnalysis.insights(journal: store.data.journal, behaviors: store.data.behaviors, recoveryByDay: recoveryByDay)
        i.weightKg = weightKg ?? store.data.profile.weightKg
        i.maxHR = maxHR
        i.goal = store.data.profile.goal
        i.targetKcal = store.nutritionTargets(model: self, day: Calendar.current.addDays(-1, to: .now)).kcal
        i.cycleActive = cycle != nil
        findings = FindingEngine.all(i)
        energyBalance = FindingEngine.balance(i)
        let today = Calendar.current.startOfDay(for: .now)
        let wd = Calendar.current.component(.weekday, from: today)
        verdict = FindingEngine.verdict(recovery: recoveryToday, night: lastNight, run: store.data.plan?.run(on: today),
                                        strengthToday: store.data.plan?.settings.strengthDays.contains(wd) ?? false,
                                        restrictions: store.restrictions, vitalsOutside: i.vitals.filter(\.outside).count, debtHours: i.debtHours)
    }
}
