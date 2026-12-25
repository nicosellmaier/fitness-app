import SwiftUI
import XCTest
@testable import Form

final class DecodingTests: XCTestCase {
    private func decode(_ json: String) throws -> AppData {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .secondsSince1970
        return try d.decode(AppData.self, from: Data(json.utf8))
    }

    /// Einheiten aus der Zeit vor Notizen und Supersätzen müssen lesbar bleiben
    func testOldSessionsSurvive() throws {
        let data = try decode("""
        {"seeded":true,"sessions":[{"id":"11111111-1111-1111-1111-111111111111","name":"Oberkörper","start":1760000000,"end":1760003000,
          "exercises":[{"id":"22222222-2222-2222-2222-222222222222","exerciseId":"bench","repMin":6,"repMax":10,
            "sets":[{"id":"33333333-3333-3333-3333-333333333333","weight":80,"reps":8,"done":true}]}]}]}
        """)
        XCTAssertEqual(data.sessions.count, 1)
        XCTAssertEqual(data.sessions[0].exercises[0].sets[0].weight, 80)
        XCTAssertEqual(data.sessions[0].doneSets, 1)
        XCTAssertEqual(data.skippedOnRead, 0)
    }

    /// Ein kaputter Eintrag darf nicht die ganze Liste löschen
    func testBrokenEntryOnlyLosesItself() throws {
        let data = try decode("""
        {"sessions":[{"name":"ohne Datum"},{"name":"Beine","start":1760000000,"exercises":[]}],"profile":{"name":"Test","showFinance":true}}
        """)
        XCTAssertEqual(data.sessions.map(\.name), ["Beine"])
        XCTAssertEqual(data.skippedOnRead, 1)
        XCTAssertEqual(data.profile.name, "Test")
    }

    func testRoundTrip() throws {
        var a = AppData()
        a.sessions = [StrengthSession(routineId: nil, name: "A", start: Date(timeIntervalSince1970: 1_760_000_000),
                                      exercises: [SessionExercise(exerciseId: "bench", repMin: 6, repMax: 10, sets: [SetEntry(weight: 77.5, reps: 9, done: true)])], rpe: 8, note: "gut")]
        a.reminders.water = true
        let enc = JSONEncoder(); enc.dateEncodingStrategy = .secondsSince1970
        let b = try decode(String(data: enc.encode(a), encoding: .utf8)!)
        XCTAssertEqual(b.sessions, a.sessions)
        XCTAssertTrue(b.reminders.water)
    }
}

final class FlowTests: XCTestCase {
    private func ex(_ id: String, _ done: Int, of n: Int, group: Int? = nil) -> SessionExercise {
        SessionExercise(exerciseId: id, repMin: 6, repMax: 10, sets: (0..<n).map { SetEntry(weight: 50, reps: 8, done: $0 < done) }, superset: group)
    }
    private func session(_ e: [SessionExercise]) -> StrengthSession { StrengthSession(routineId: nil, name: "T", start: .now, exercises: e) }

    func testStaysThenMovesOn() {
        XCTAssertEqual(SessionFlow.next(in: session([ex("a", 1, of: 3), ex("b", 0, of: 3)]), after: 0), 0)
        XCTAssertEqual(SessionFlow.next(in: session([ex("a", 3, of: 3), ex("b", 0, of: 3)]), after: 0), 1)
        XCTAssertNil(SessionFlow.next(in: session([ex("a", 3, of: 3)]), after: 0))
    }

    func testSkippedExerciseComesBack() {
        XCTAssertEqual(SessionFlow.next(in: session([ex("a", 0, of: 3), ex("b", 3, of: 3)]), after: 1), 0)
    }

    func testSupersetAlternates() {
        var s = session([ex("a", 1, of: 2, group: 1), ex("b", 0, of: 2, group: 1), ex("c", 0, of: 1)])
        XCTAssertEqual(SessionFlow.next(in: s, after: 0), 1)
        XCTAssertTrue(SessionFlow.midRound(in: s, from: 0, to: 1))
        s.exercises[1].sets[0].done = true
        XCTAssertEqual(SessionFlow.next(in: s, after: 1), 0)
        XCTAssertFalse(SessionFlow.midRound(in: s, from: 1, to: 0))
        s.exercises[0].sets[1].done = true
        s.exercises[1].sets[1].done = true
        XCTAssertEqual(SessionFlow.next(in: s, after: 1), 2)
    }
}

final class StatsTests: XCTestCase {
    private var seed: UInt64 = 7
    private func rnd() -> Double {
        seed = seed &* 6364136223846793005 &+ 1442695040888963407
        return Double(seed >> 11) / Double(UInt64(1) << 53)
    }
    private func gauss() -> Double { (0..<12).reduce(0.0) { a, _ in a + rnd() } - 6 }

    func testRanksAndSpearman() {
        XCTAssertEqual(Stats.ranks([10, 20, 20, 5]), [2, 3.5, 3.5, 1])
        XCTAssertEqual(Stats.spearman([1, 2, 3, 4], [1, 4, 9, 16]), 1, accuracy: 1e-9)
    }

    func testLine() {
        let l = Stats.line([0, 1, 2, 3], [1, 3, 5, 7])!
        XCTAssertEqual(l.slope, 2, accuracy: 1e-9)
        XCTAssertEqual(l.intercept, 1, accuracy: 1e-9)
    }

    func testBenjaminiHochberg() {
        XCTAssertEqual(Stats.benjaminiHochberg([0.01, 0.04, 0.03, 0.5], q: 0.05), [true, false, false, false])
        XCTAssertEqual(Stats.benjaminiHochberg([0.01, 0.02, 0.03, 0.5], q: 0.05), [true, true, true, false])
    }

    /// Unabhängige, aber träge Reihen dürfen nur selten als Zusammenhang durchgehen
    func testFalsePositiveRateWithAutocorrelation() {
        var hits = 0
        let runs = 400
        for _ in 0..<runs {
            var x: [Double] = [], y: [Double] = []
            var a = 0.0, b = 0.0
            for _ in 0..<80 { a = 0.6 * a + gauss(); b = 0.6 * b + gauss(); x.append(a); y.append(b) }
            if let r = Stats.association(x, y), r.p < 0.05 { hits += 1 }
        }
        XCTAssertLessThan(Double(hits) / Double(runs), 0.09)
    }

    /// Gemeinsamer Zeittrend allein ist kein Zusammenhang
    func testTrendIsRemoved() {
        var hits = 0
        for _ in 0..<200 {
            let x = (0..<80).map { Double($0) * 0.2 + gauss() }
            let y = (0..<80).map { Double($0) * 0.2 + gauss() }
            if let r = Stats.association(x, y), r.p < 0.05 { hits += 1 }
        }
        XCTAssertLessThan(Double(hits) / 200, 0.10)
    }

    func testFindsRealAssociation() {
        var hits = 0
        for _ in 0..<100 {
            let x = (0..<60).map { _ in gauss() }
            let y = x.map { 0.6 * $0 + gauss() }
            if let r = Stats.association(x, y), r.p < 0.05, r.rho > 0 { hits += 1 }
        }
        XCTAssertGreaterThan(hits, 90)
    }
}

final class FindingTests: XCTestCase {
    private let cal = Calendar.current

    /// 2.500 kcal gegessen und 0,5 kg pro Woche verloren: Verbrauch rund 3.050 kcal
    func testEnergyBalance() {
        var i = FindingInput()
        let today = cal.startOfDay(for: i.now)
        let food = FoodItem(id: "x", name: "x", kcal: 100, protein: 10, carbs: 10, fat: 2)
        for back in 1...30 {
            let d = cal.addDays(-back, to: today)
            i.entries.append(FoodEntry(date: d.addingTimeInterval(43200), meal: .lunch, food: food, grams: 2500))
            i.weights.append(Point(date: d, value: 80 + Double(back) * 0.5 / 7))
        }
        i.weights.sort { $0.date < $1.date }
        let e = FindingEngine.balance(i)
        XCTAssertNotNil(e)
        XCTAssertEqual(e?.expenditure ?? 0, 3050, accuracy: 5)
        XCTAssertEqual(e?.kgPerWeek ?? 0, -0.5, accuracy: 0.01)
    }

    func testNoFindingsWithoutData() {
        XCTAssertTrue(FindingEngine.all(FindingInput()).isEmpty)
    }

    func testAlarmComesFirst() {
        var i = FindingInput()
        let out = VitalStatus(name: "Ruhepuls", value: "60 bpm", range: "44–52 bpm", outside: true, icon: "heart")
        let out2 = VitalStatus(name: "Atemfrequenz", value: "17 /min", range: "13–15 /min", outside: true, icon: "lungs")
        i.vitals = [out, out2]
        i.steps = Dictionary(uniqueKeysWithValues: (1...10).map { (cal.addDays(-$0, to: cal.startOfDay(for: .now)), 3000.0) })
        let f = FindingEngine.all(i)
        XCTAssertEqual(f.first?.id, "vitals")
        XCTAssertEqual(f.first?.tone, .alarm)
        XCTAssertTrue(f.contains { $0.id == "steps" })
    }

    func testVerdict() {
        let r = Recovery(score: 20, label: "", color: .red, text: "Test", hrvDelta: -12, rhrDelta: 4)
        let run = PlannedRun(date: .now, type: .intervals, title: "5 × 1000 m", purpose: "", structure: .steady(8, .interval))
        let v = FindingEngine.verdict(recovery: r, night: nil, run: run, strengthToday: false, restrictions: Restrictions(), vitalsOutside: 0, debtHours: 0)
        XCTAssertEqual(v.title, "Heute nicht hart trainieren.")
        XCTAssertTrue(v.reason.contains("12 ms unter"))
    }
}

final class StrengthTests: XCTestCase {
    /// 12 Sätze Brust in 2 Wochen sind 6 pro Woche, nicht 3
    func testWeeklySetsShortHistory() {
        let now = Date.now
        func s(_ back: Int) -> StrengthSession {
            StrengthSession(routineId: nil, name: "T", start: Calendar.current.addDays(-back, to: now),
                            exercises: [SessionExercise(exerciseId: "bench", repMin: 6, repMax: 10, sets: (0..<6).map { _ in SetEntry(weight: 60, reps: 8, done: true) })])
        }
        XCTAssertEqual(Strength.weeklySets([s(14), s(7)], now: now)[.chest] ?? 0, 6, accuracy: 0.05)
        XCTAssertTrue(Strength.weeklySets([], now: now).isEmpty)
    }
}
