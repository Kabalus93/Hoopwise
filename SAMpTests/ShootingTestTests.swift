import XCTest
import SwiftUI
@testable import Hoopwise

/// Tracked shooting drills (20 Nov 2026): scoring, comparability, history,
/// evidence and the plan engine's signal.
@MainActor
final class ShootingTestTests: XCTestCase {

    private let a = UUID(), b = UUID(), c = UUID()

    private func session(day: Int, _ runs: [ShootingRun], status: SessionEventStatus = .completed) -> SessionEvent {
        let start = Calendar.current.date(from: DateComponents(year: 2026, month: 11, day: day, hour: 9))!
        var s = SessionEvent(programId: nil, title: "U10", date: start, startTime: start,
                             endTime: start.addingTimeInterval(3600), status: status, attendeeIds: [])
        s.curriculum.shooting = runs
        return s
    }

    private func run(_ setup: ShootingSetup, _ makes: [UUID: [Int?]]) -> ShootingRun {
        var r = ShootingRun(setup: setup)
        for (id, m) in makes { r.entries.append(ShootingEntry(studentId: id, makes: m)) }
        return r
    }

    private var twosMid10: ShootingSetup { ShootingSetup(drill: .twos, mode: .attempts, shots: 10, range: .mid) }
    private var ft10: ShootingSetup { ShootingSetup(drill: .freeThrows, mode: .attempts, shots: 10) }

    func testMadeOutOfShotsIsAShareOverTheSpotsReported() {
        let r = run(twosMid10, [a: [5, 6, nil, 7, 2]])
        let result = r.result(for: a)!
        XCTAssertEqual(result.made, 20)
        XCTAssertEqual(result.value, 20.0 / 40.0, accuracy: 0.0001, "four spots reported of 10 shots")
        XCTAssertEqual(result.spotValue(1)!, 0.6, accuracy: 0.0001)
        XCTAssertNil(result.spotValue(2))
    }

    func testTimedIsMakesAMinute() {
        let setup = ShootingSetup(drill: .threes, mode: .timed, seconds: 30)
        let result = run(setup, [a: [3, 4, 2, 3, 3]]).result(for: a)!
        XCTAssertEqual(result.value, 15.0 / 2.5, accuracy: 0.0001, "15 makes over 5 × 30 s")
    }

    func testOnlyLikeIsComparedWithLike() {
        XCTAssertNotEqual(twosMid10.key, ShootingSetup(drill: .twos, mode: .attempts, shots: 10, range: .short).key)
        XCTAssertNotEqual(ft10.key, ShootingSetup(drill: .freeThrows, mode: .attempts, shots: 20).key)
        XCTAssertNotEqual(ft10.key, ShootingSetup(drill: .freeThrows, mode: .timed, seconds: 60).key)
        let s1 = session(day: 1, [run(ft10, [a: [4]])])
        let s2 = session(day: 2, [run(ShootingSetup(drill: .freeThrows, mode: .attempts, shots: 20), [a: [12]])])
        XCTAssertEqual(ShootingHistory.series(for: a, sessions: [s1, s2]).count, 2, "two different tests")
    }

    func testSettingAndClearingAnEntry() {
        var r = ShootingRun(setup: twosMid10)
        r.set(6, for: a, spot: 2)
        XCTAssertEqual(r.makes(a, spot: 2), 6)
        XCTAssertNil(r.makes(a, spot: 0))
        r.set(nil, for: a, spot: 2)
        XCTAssertTrue(r.entries.isEmpty, "an athlete with nothing reported has no entry")
    }

    func testHistoryLastTimeAndSkippedSessionsLeftOut() {
        let s1 = session(day: 1, [run(ft10, [a: [4]])])
        let s2 = session(day: 2, [run(ft10, [a: [9]])], status: .skipped)
        let s3 = session(day: 3, [run(ft10, [a: [6]])])
        let s4 = session(day: 4, [run(ft10, [a: [7]])])
        let series = ShootingHistory.series(for: a, sessions: [s4, s2, s1, s3])
        XCTAssertEqual(series.first?.points.map(\.result.made), [4, 6, 7], "oldest first, skipped out")
        XCTAssertEqual(series.first?.best ?? 0, 0.7, accuracy: 0.0001)
        let last = ShootingHistory.previous(a, setup: ft10, before: s4.startTime, sessions: [s1, s2, s3, s4])
        XCTAssertEqual(last?.made, 6)
    }

    func testEvidenceTrendAndRankAmongPeers() {
        let days = (1...6).map { d in session(day: d, [run(ft10, [a: [d <= 3 ? 4 : 7], b: [5], c: [8]])]) }
        let e = ShootingHistory.evidence(for: a, peers: [a, b, c], sessions: days)
        XCTAssertEqual(e.count, 1)
        XCTAssertEqual(e[0].recent, 0.7, accuracy: 0.0001)
        XCTAssertEqual(e[0].earlier ?? 0, 0.4, accuracy: 0.0001)
        XCTAssertEqual(e[0].rank, 2)
        XCTAssertEqual(e[0].of, 3)
        let text = ShootingHistory.text(e[0], chinese: false)
        XCTAssertTrue(text.contains("70%") && text.contains("up from 40%") && text.contains("2nd of 3"), text)
    }

    func testOlderPlansDecodeWithNoShooting() throws {
        let old = SessionCurriculum(warmupDrillIds: [], skillDrillIds: [])
        var json = try JSONSerialization.jsonObject(with: JSONEncoder().encode(old)) as! [String: Any]
        json.removeValue(forKey: "shooting")
        let back = try JSONDecoder().decode(SessionCurriculum.self, from: JSONSerialization.data(withJSONObject: json))
        XCTAssertTrue(back.shooting.isEmpty)
        var withRuns = old
        withRuns.shooting = [run(ft10, [a: [5]])]
        let again = try JSONDecoder().decode(SessionCurriculum.self, from: JSONEncoder().encode(withRuns))
        XCTAssertEqual(again.shooting.first?.result(for: a)?.made, 5)
    }

    func testTrackedDrillsAreRecognised() {
        var ids = Set<UUID>()
        for t in ShootingDrill.allCases {
            XCTAssertEqual(ShootingDrill.of(t.drillItem), t)
            let main: DrillAttribute = (t == .layups || t == .mikan) ? .finishing : .shooting
            XCTAssertEqual(t.drillItem.attributes[main], t == .dribbleShoot ? 2 : 3, t.rawValue)
            XCTAssertTrue(ids.insert(t.drillId).inserted, "ids are unique")
            XCTAssertEqual(t.defaultSetup.drill, t)
        }
        // The first three keep the ids results were saved under.
        XCTAssertEqual(ShootingDrill.freeThrows.drillId.uuidString, "5A0715F0-0001-4000-8000-000000000001")
        XCTAssertEqual(ShootingDrill.twos.drillId.uuidString, "5A0715F0-0002-4000-8000-000000000002")
        XCTAssertEqual(ShootingDrill.threes.drillId.uuidString, "5A0715F0-0003-4000-8000-000000000003")
        XCTAssertEqual(ShootingDrill.layups.spotCount, 2)
        XCTAssertEqual(ShootingDrill.midRange.spotCount, 1)
    }

    func testThePlanEngineHearsALowShootingGroup() {
        let low = run(ft10, [a: [2], b: [3], c: [3]])
        XCTAssertNotNil(DrillPlanGenerator.shootingSignal(runs: [low], roster: [a, b, c]))
        let good = run(ft10, [a: [6], b: [7], c: [5]])
        XCTAssertNil(DrillPlanGenerator.shootingSignal(runs: [low, good], roster: [a, b, c]), "the later results win")
        XCTAssertNil(DrillPlanGenerator.shootingSignal(runs: [low], roster: [a, b]), "fewer than three athletes")
    }

    // MARK: Shot chart (21 Nov 2026)

    private var chart: ShootingSetup { ShootingSetup(drill: .shotChart, mode: .chart) }

    func testChartModeIsMadeOverAttemptedPerZone() {
        var r = ShootingRun(setup: chart)
        r.set(4, for: a, spot: 6); r.setAttempts(9, for: a, spot: 6)
        r.set(7, for: a, spot: 0); r.setAttempts(10, for: a, spot: 0)
        r.set(3, for: a, spot: 2)                       // no attempts yet: not counted
        let result = r.result(for: a)!
        XCTAssertEqual(result.made, 11)
        XCTAssertEqual(result.attempted, 19)
        XCTAssertEqual(result.value, 11.0 / 19.0, accuracy: 0.0001)
        XCTAssertEqual(result.zoneValues[6]?.share ?? 0, 4.0 / 9.0, accuracy: 0.0001)
        XCTAssertNil(result.zoneValues[2])
        XCTAssertEqual(ShootingDrill.shotChart.spotCount, 10)
    }

    func testOtherDrillsFillTheAthletesMap() {
        let threes = run(ShootingSetup(drill: .threes, mode: .attempts, shots: 10), [a: [3, 4, 5, 6, 7]])
        let twos = run(twosMid10, [a: [6, 4, 8, 2, 5]])
        let shortTwos = run(ShootingSetup(drill: .twos, mode: .attempts, shots: 10, range: .short), [a: [9, 9, 9, 9, 9]])
        let lay = run(ShootingSetup(drill: .layups, mode: .attempts, shots: 10), [a: [8, 6]])
        let timed = run(ShootingSetup(drill: .threes, mode: .timed, seconds: 30), [a: [5, 5, 5, 5, 5]])
        let map = ShootingHistory.zoneMap(for: a, sessions: [session(day: 1, [threes, twos, shortTwos, lay, timed])])
        XCTAssertEqual(map[0]?.share ?? 0, 14.0 / 20.0, accuracy: 0.0001, "lay-ups both hands at the rim")
        XCTAssertEqual(map[1]?.share ?? 0, 0.6, accuracy: 0.0001, "corner two → left baseline mid")
        XCTAssertEqual(map[2]?.attempted ?? 0, 15, accuracy: 0.0001, "left wing + half the top")
        XCTAssertEqual(map[2]?.made ?? 0, 8, accuracy: 0.0001)
        XCTAssertEqual(map[5]?.share ?? 0, 0.3, accuracy: 0.0001, "threes: left corner")
        XCTAssertEqual(map[9]?.share ?? 0, 0.7, accuracy: 0.0001, "threes: right corner — the timed run adds nothing")
    }

    func testMapDeltasAndFreeThrowsBesideIt() {
        let first = session(day: 1, [run(ShootingSetup(drill: .threes, mode: .attempts, shots: 10), [a: [2, 2, 2, 2, 2]]),
                                     run(ft10, [a: [5]])])
        let second = session(day: 2, [run(ShootingSetup(drill: .threes, mode: .attempts, shots: 10), [a: [6, 6, 6, 6, 6]]),
                                      run(ft10, [a: [7]])])
        let now = ShootingHistory.zoneMap(for: a, sessions: [first, second])
        let before = ShootingHistory.zoneMap(for: a, sessions: [first, second], before: second.startTime)
        XCTAssertEqual(ShootingHistory.deltas(now, before)[7] ?? 0, 0.4 - 0.2, accuracy: 0.0001)
        XCTAssertEqual(ShootingHistory.latestMapSession(for: a, sessions: [first, second])?.id, second.id)
        XCTAssertEqual(ShootingHistory.freeThrows(for: a, sessions: [first, second])?.share ?? 0, 0.6, accuracy: 0.0001)
    }

    func testTheZonesAreDrawn() {
        for zone in ShotChartGeometry.zones {
            XCTAssertFalse(zone.boundingBox.isEmpty, "every zone has an area")
        }
        // The corner three is a strip outside x = 6.6 m below where the arc meets it.
        XCTAssertTrue(ShotChartGeometry.zones[9].contains(CGPoint(x: 7.0, y: 1.0)))
        XCTAssertTrue(ShotChartGeometry.zones[0].contains(CGPoint(x: 0, y: 2.0)), "at the rim")
        XCTAssertTrue(ShotChartGeometry.zones[7].contains(CGPoint(x: 0, y: 9.0)), "top three")
        XCTAssertTrue(ShotChartGeometry.zones[3].contains(CGPoint(x: 1.5, y: 5.0)), "right elbow")
    }

    func testDribbleOutAndShootComparesHalfAndFullCourtApart() {
        let half = ShootingDrill.dribbleShoot.defaultSetup
        XCTAssertEqual(half.mode, .timed)
        XCTAssertEqual(half.court, .half)
        var full = half
        full.court = .full
        XCTAssertNotEqual(half.key, full.key)
        XCTAssertTrue(full.summary(chinese: false).contains("Full court"))
        // Older setups (no court) decode and keep their key.
        let old = try! JSONDecoder().decode(ShootingSetup.self, from: JSONEncoder().encode(ft10))
        XCTAssertNil(old.court)
        XCTAssertEqual(old.key, ft10.key)
    }

    // MARK: Rounds (23 Nov 2026)

    func testMadeOfShotsPoolsEveryRound() throws {
        var r = run(ShootingSetup(drill: .threes, mode: .attempts, shots: 10), [a: [3, 4, 5, 2, 6]])
        XCTAssertEqual(r.roundCount, 1)
        let second = r.addRound()
        r.setRound(second, entries: [ShootingEntry(studentId: a, makes: [7, 6, nil, 5, 8]),
                                     ShootingEntry(studentId: b, makes: [5, 5, 5, 5, 5])])
        XCTAssertEqual(r.roundCount, 2)
        XCTAssertEqual(r.round(0).result(for: a)?.made, 20, "a round reads alone")
        XCTAssertEqual(try XCTUnwrap(r.round(1).result(for: a)).value, 26.0 / 40.0, accuracy: 0.0001)
        let pooled = try XCTUnwrap(r.result(for: a))
        XCTAssertEqual(pooled.made, 46)
        XCTAssertEqual(pooled.attempted, 90, "5 spots + 4 spots of 10")
        XCTAssertEqual(pooled.shots(at: 0)?.attempted, 20)
        XCTAssertEqual(pooled.shots(at: 2)?.attempted, 10, "the spot only one round reported")
        XCTAssertEqual(r.result(for: b)?.made, 25, "someone who only shot in round 2")
        XCTAssertEqual(Set(r.reporters), [a, b])
        // The shot chart gets every shot.
        let zones = ShootingHistory.zones(of: r, student: a)
        XCTAssertEqual(zones[5]?.attempted, 20); XCTAssertEqual(zones[5]?.made, 10)
        // Round trip, and a run without rounds writes no key.
        let back = try JSONDecoder().decode(ShootingRun.self, from: JSONEncoder().encode(r))
        XCTAssertEqual(back, r)
        let plain = String(data: try JSONEncoder().encode(run(ft10, [a: [5]])), encoding: .utf8)!
        XCTAssertFalse(plain.contains("more"))
    }

    func testATimedDrillKeepsItsBestRound() throws {
        var r = run(ShootingSetup(drill: .mikan, mode: .timed, seconds: 60), [a: [14]])
        r.setRound(r.addRound(), entries: [ShootingEntry(studentId: a, makes: [19])])
        r.setRound(r.addRound(), entries: [ShootingEntry(studentId: a, makes: [16])])
        XCTAssertEqual(try XCTUnwrap(r.result(for: a)).made, 19)
    }

    func testEmptyRoundsAreDroppedAndARoundCanBeDeleted() {
        var r = run(ft10, [a: [5]])
        r.addRound()
        XCTAssertEqual(r.roundCount, 2)
        XCTAssertEqual(r.result(for: a)?.made, 5, "an empty round changes nothing")
        r.dropEmptyRounds()
        XCTAssertEqual(r.roundCount, 1); XCTAssertNil(r.more)
        r.setRound(r.addRound(), entries: [ShootingEntry(studentId: a, makes: [8])])
        r.removeRound(0)
        XCTAssertEqual(r.roundCount, 1)
        XCTAssertEqual(r.result(for: a)?.made, 8, "round 2 became the only round")
        r.removeRound(0)
        XCTAssertEqual(r.roundCount, 1, "never the only one")
    }

    // MARK: Target makes, the five-spot courts, the trend (11 Dec 2026)

    func testTargetMakesCountsTheShotsItTook() throws {
        let setup = ShootingSetup(drill: .threes, mode: .target, shots: 10)
        XCTAssertNotEqual(setup.key, ShootingSetup(drill: .threes, mode: .attempts, shots: 10).key, "never compared with made of 10")
        var r = ShootingRun(setup: setup)
        r.setLogged(25, for: a, spot: 0)
        r.setLogged(20, for: a, spot: 4)
        XCTAssertEqual(r.logged(a, spot: 0), 25, "the number typed is the shots it took")
        XCTAssertEqual(r.makes(a, spot: 0), 10, "the target is the makes")
        let result = try XCTUnwrap(r.result(for: a))
        XCTAssertEqual(result.value, 20.0 / 45.0, accuracy: 0.0001)
        XCTAssertEqual(result.madeText(chinese: false), "20/45")
        // Fewer shots than the target is not possible: the makes follow.
        r.setLogged(4, for: a, spot: 2)
        XCTAssertEqual(r.makes(a, spot: 2), 4)
        r.setLogged(nil, for: a, spot: 2)
        XCTAssertNil(r.logged(a, spot: 2))
        r.setLogged(nil, for: a, spot: 0); r.setLogged(nil, for: a, spot: 4)
        XCTAssertTrue(r.entries.isEmpty, "cleared: no entry left")
        // It joins the map like any made-of drill.
        r.setLogged(25, for: a, spot: 2)
        let map = ShootingHistory.zones(of: r, student: a)
        XCTAssertEqual(map[7]?.made, 10); XCTAssertEqual(map[7]?.attempted, 25)
        // And round-trips through the plan's JSON.
        let back = try JSONDecoder().decode(ShootingRun.self, from: JSONEncoder().encode(r))
        XCTAssertEqual(back, r)
    }

    func testFiveSpotDrillsLogOnTheirOwnCourt() {
        XCTAssertEqual(ShootingDrill.threes.courtLayout, .threes)
        XCTAssertEqual(ShootingDrill.twos.courtLayout, .twos)
        XCTAssertEqual(ShootingDrill.shotChart.courtLayout, .full)
        XCTAssertNil(ShootingDrill.freeThrows.courtLayout)
        for layout in [ShotChartLayout.twos, .threes] {
            XCTAssertEqual(layout.zones.count, 5)
            XCTAssertEqual(layout.labels.count, 5)
            XCTAssertNotNil(layout.backdrop)
            // Each label sits inside its own zone.
            for (i, z) in layout.zones.enumerated() {
                XCTAssertFalse(z.isEmpty, "\(layout) zone \(i) is drawn")
                XCTAssertTrue(z.contains(layout.labels[i].0), "\(layout) label \(i) inside its zone")
            }
        }
        XCTAssertEqual(ShotChartLayout.threes.name(0, chinese: false), "Left corner three")
        XCTAssertEqual(ShootingMode.choices(for: .threes), [.attempts, .timed, .target])
        XCTAssertEqual(ShootingMode.choices(for: .shotChart), [.chart, .attempts])
    }

    func testTheTrendSplitsThreesTwosAndFreeThrows() {
        let threes = ShootingSetup(drill: .threes, mode: .attempts, shots: 10)
        let short = ShootingSetup(drill: .twos, mode: .attempts, shots: 10, range: .short)
        let timed = ShootingSetup(drill: .threes, mode: .timed, seconds: 30)
        let s1 = session(day: 1, [run(threes, [a: [3, 3, 3, 3, 3]]), run(ft10, [a: [6]])])
        let s2 = session(day: 2, [run(twosMid10, [a: [5, 5, 5, 5, 5]]), run(short, [a: [8, nil, nil, nil, nil]])])
        let s3 = session(day: 3, [run(timed, [a: [4, 4, 4, 4, 4]])])
        let skipped = session(day: 4, [run(threes, [a: [9, 9, 9, 9, 9]])], status: .skipped)
        let t = ShootingHistory.trend(for: a, sessions: [skipped, s3, s2, s1])
        XCTAssertEqual(t.count, 2, "a timed drill and a skipped session make no point")
        XCTAssertEqual(t[0].threes?.share ?? 0, 0.3, accuracy: 0.0001)
        XCTAssertEqual(t[0].freeThrows?.share ?? 0, 0.6, accuracy: 0.0001)
        XCTAssertNil(t[0].twos)
        XCTAssertEqual(t[1].twos?.made ?? 0, 33, accuracy: 0.0001, "mid twos on the map + short twos off it")
        XCTAssertEqual(t[1].twos?.attempted ?? 0, 60, accuracy: 0.0001)
    }

    /// TEST_RUNNER_HOOPWISE_RENDER_SHOOTING=1 writes the athlete's combined
    /// map and trend, and the two five-spot courts, as pictures.
    func testTheProfilePiecesDraw() throws {
        let threes = ShootingSetup(drill: .threes, mode: .attempts, shots: 10)
        let sessions = (1...6).map { d in
            session(day: d, [run(threes, [a: [2 + d % 3, 3, 4, 3 + d % 2, 2]]),
                             run(twosMid10, [a: [5, 6, 4 + d % 3, 5, 6]]),
                             run(ft10, [a: [5 + d % 4]])])
        }
        let trend = ShootingHistory.trend(for: a, sessions: sessions)
        XCTAssertEqual(trend.count, 6)
        let map = ShootingHistory.zoneMap(for: a, sessions: sessions)
        let ft = ShootingHistory.freeThrows(for: a, sessions: sessions)
        let views: [(String, AnyView)] = [
            ("profile-map", AnyView(ShotChartMap(zones: map, freeThrow: ft).frame(width: 600))),
            ("profile-trend", AnyView(ShootingTrendView(points: trend).frame(width: 600).padding())),
            ("court-threes", AnyView(ShotChartMap(zones: [ShotZoneValue(made: 4, attempted: 10), nil, ShotZoneValue(made: 6, attempted: 10), nil, ShotZoneValue(made: 2, attempted: 10)], layout: .threes).frame(width: 600))),
            ("court-twos-timed", AnyView(ShotChartMap(zones: Array(repeating: nil, count: 5), layout: .twos, counts: [4, 6, nil, 3, 5]).frame(width: 600))),
        ]
        let write = ProcessInfo.processInfo.environment["HOOPWISE_RENDER_SHOOTING"] == "1"
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("shooting-render")
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        for (name, view) in views {
            let r = ImageRenderer(content: view.background(Color(white: 0.12)).environment(\.colorScheme, .dark))
            r.scale = 2
            let image = try XCTUnwrap(r.uiImage, name)
            XCTAssertGreaterThan(image.size.height, 50, name)
            if write { try image.pngData()?.write(to: folder.appendingPathComponent("\(name).png")) }
        }
        if write { print("SHOOTING RENDER: \(folder.path)") }
    }
}
