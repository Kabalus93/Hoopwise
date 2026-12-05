import XCTest
import SwiftUI
@testable import Hoopwise

/// Insights (Services/ClassInsights.swift, Services/SessionGameSummary.swift —
/// 5 Dec 2026, phase 3 of the evidence model): the class page's three tables,
/// the athlete's "Why this graph", and the game page's this-session numbers.
final class ClassInsightsTests: XCTestCase {

    private func id(_ n: Int) -> UUID { UUID(uuidString: String(format: "00000000-0000-0000-0000-%012d", n))! }
    private let day0 = Date(timeIntervalSince1970: 1_780_000_000)
    /// Fifty days after day 0: days 1…50 are inside the eight weeks.
    private var now: Date { day0.addingTimeInterval(50 * 86_400) }
    private var eight: [UUID] { (1...8).map(id) }
    private var program: Program {
        var p = Program(id: id(900), name: "U10 Saturday", ageGroup: .u10)
        p.enrolledStudentIds = eight
        return p
    }

    private func rated(_ ids: [UUID], _ rating: Int = 6) -> [UUID: SkillsEvaluation] {
        var out: [UUID: SkillsEvaluation] = [:]
        for id in ids {
            var e = SkillsEvaluation()
            for axis in DrillAttribute.allCases { e.setRating(rating, for: axis) }
            e.lastEvaluatedDate = day0
            out[id] = e
        }
        return out
    }

    private func session(day: Int, present: [UUID] = [], absent: [UUID] = []) -> SessionEvent {
        let start = day0.addingTimeInterval(Double(day) * 86_400)
        var s = SessionEvent(programId: id(900), title: "U10", date: start, startTime: start,
                             endTime: start.addingTimeInterval(3600), status: .completed, attendeeIds: [])
        s.actualAttendeeIds = present
        s.unexcusedAbsences = absent
        return s
    }

    private var ft20: ShootingSetup { ShootingSetup(drill: .freeThrows, mode: .attempts, shots: 20) }

    private func shooting(day: Int, _ makes: [UUID: Int], present: [UUID] = [], absent: [UUID] = []) -> SessionEvent {
        var s = session(day: day, present: present, absent: absent)
        var run = ShootingRun(setup: ft20)
        for (id, m) in makes { run.entries.append(ShootingEntry(studentId: id, makes: [m])) }
        s.curriculum.shooting = [run]
        return s
    }

    private struct Line { var points = 0, rebounds = 0, assists = 0, steals = 0, turnovers = 0 }

    private func game(day: Int, _ lines: [UUID: Line], present: [UUID] = []) -> SessionEvent {
        var s = session(day: day, present: present)
        let ids = lines.keys.sorted { $0.uuidString < $1.uuidString }
        let half = (ids.count + 1) / 2
        var a = GameTeam(id: id(1000), name: "Black", colorHex: "#000000", playerIds: Array(ids.prefix(half)))
        a.starters = a.playerIds.count
        var b = GameTeam(id: id(1001), name: "White", colorHex: "#FFFFFF", playerIds: Array(ids.dropFirst(half)))
        b.starters = b.playerIds.count
        var g = SessionGame(sessionId: s.id, gameType: .twoTeam, teams: [a, b], durationMinutes: 4, status: .completed)
        g.activeTeamIds = [a.id, b.id]
        for (player, line) in lines {
            var stats = SessionPlayerStats(playerId: player, gameId: g.id, teamId: a.playerIds.contains(player) ? a.id : b.id,
                                           points: line.points, rebounds: line.rebounds, assists: line.assists, steals: line.steals)
            stats.turnovers = line.turnovers
            g.playerStats.append(stats)
        }
        s.games = [g]
        return s
    }

    /// Free throws over four sessions (80 shots each): the first athlete
    /// makes 4 of 20, the others 12.
    private var poorShooter: [SessionEvent] {
        (1...4).map { day in
            shooting(day: day * 7, Dictionary(uniqueKeysWithValues: eight.map { ($0, $0 == eight[0] ? 4 : 12) }), present: eight)
        }
    }

    // MARK: Why this graph

    func testWhyThisGraphSaysWhatMovedAndWhatToWorkOn() {
        let both = ClassInsights.blends(members: eight, evaluations: rated(eight), sessions: poorShooter, now: now)
        let why = ClassInsights.why(eight[0], blend: both.now, earlier: both.earlier)
        XCTAssertEqual(why.rows.count, 8)
        let shooting = why.rows.first { $0.axis == .shooting }
        XCTAssertEqual(shooting?.rating, 6)
        XCTAssertTrue(shooting?.moved == true)
        XCTAssertLessThan(shooting?.value ?? 9, 6)
        XCTAssertLessThan(shooting?.versusClass ?? 0, -ClassInsights.standsApart)
        XCTAssertNotNil(shooting?.lead, "the strongest evidence is named on the row")
        // Behind the class on shooting only: that is what to work on, and it reads first.
        XCTAssertEqual(why.workOn, [.shooting])
        XCTAssertFalse(why.workOnIsPick)
        XCTAssertEqual(why.ordered.first?.axis, .shooting)
        XCTAssertNil(why.strongest, "level with the class everywhere else")
        // A skill with no data is the rating alone.
        let iq = why.rows.first { $0.axis == .gameIQ }
        XCTAssertNil(iq?.lead)
        XCTAssertEqual(iq?.value, 6)
        XCTAssertFalse(iq?.moved ?? true)
        // The coach's own pick stands.
        let picked = ClassInsights.why(eight[0], pick: [.passing], blend: both.now)
        XCTAssertEqual(picked.workOn, [.passing])
        XCTAssertTrue(picked.workOnIsPick)
        // Level with the class everywhere: their own two lowest.
        let level = ClassInsights.why(eight[1], blend: SkillBlend.make(members: eight, evaluations: rated(eight), sessions: [], now: now))
        XCTAssertEqual(level.workOn.count, 2)
        // Not rated: nothing to say.
        var some = rated(eight); some[eight[2]] = nil
        XCTAssertFalse(ClassInsights.why(eight[2], blend: SkillBlend.make(members: eight, evaluations: some, sessions: poorShooter, now: now)).isRated)
    }

    func testATrendIsTheValueNowAgainstFourWeeksAgo() {
        // The poor shooting all happened in the last three weeks: four weeks
        // ago the graph drew the rating, now it is lower.
        let recent = (0..<4).map { i in
            shooting(day: 30 + i * 5, Dictionary(uniqueKeysWithValues: eight.map { ($0, $0 == eight[0] ? 4 : 12) }))
        }
        let both = ClassInsights.blends(members: eight, evaluations: rated(eight), sessions: recent, now: now)
        let why = ClassInsights.why(eight[0], blend: both.now, earlier: both.earlier)
        XCTAssertEqual(why.rows.first { $0.axis == .shooting }?.trend, .down)
        XCTAssertEqual(why.rows.first { $0.axis == .passing }?.trend, .flat)
        XCTAssertEqual(ClassInsights.trend(now: 6.2, then: 6.0), .flat, "a step under 0.3 is level")
        XCTAssertNil(ClassInsights.trend(now: 6, then: nil))
        // An evaluation made after that day did not stand then.
        var late = rated(eight)
        late[eight[0]]?.lastEvaluatedDate = now.addingTimeInterval(-86_400)
        let then = ClassInsights.evaluations(late, asOf: now.addingTimeInterval(-28 * 86_400))
        XCTAssertNil(then[eight[0]]?.rating(.shooting))
        XCTAssertEqual(then[eight[1]]?.rating(.shooting), 6)
    }

    // MARK: The class page

    func testGroupFocusNamesWhatStandsOutAndSaysWhatWasTrained() {
        // The class is rated 4 on passing and 6 elsewhere.
        var evaluations = rated(eight)
        for id in eight { evaluations[id]?.setRating(4, for: .passing) }
        let report = ClassInsights.make(program: program, evaluations: evaluations, sessions: [], drills: [], now: now)
        XCTAssertEqual(report.rated, 8)
        XCTAssertEqual(report.focus.count, 8)
        XCTAssertEqual(report.focus.first?.axis, .passing)
        XCTAssertTrue(report.focus.first?.isFocus == true)
        XCTAssertEqual(report.focus.first?.rated ?? 0, 4, accuracy: 0.0001)
        XCTAssertEqual(report.focus.filter(\.isFocus).count, 1, "only what stands out — never two for the sake of two")
        XCTAssertNil(report.focus.first?.trained, "no planned session: nothing under Trained")
        // A level class has no focus.
        let level = ClassInsights.make(program: program, evaluations: rated(eight), sessions: [], drills: [], now: now)
        XCTAssertFalse(level.focus.contains(where: \.isFocus))
    }

    func testAPrivateCandidateIsBehindWithDataAgreeingAndAttends() {
        // Rated 4 on shooting where the class is 6, and the free throws agree.
        var evaluations = rated(eight)
        evaluations[eight[0]]?.setRating(4, for: .shooting)
        let report = ClassInsights.make(program: program, evaluations: evaluations, sessions: poorShooter, drills: [], now: now)
        XCTAssertEqual(report.candidates.map(\.studentId), [eight[0]])
        let c = report.candidates[0]
        XCTAssertEqual(c.focus, [.shooting])
        XCTAssertLessThanOrEqual(c.gap, -ClassInsights.privateGap)
        XCTAssertNotNil(c.evidence)
        XCTAssertEqual(c.attendance, 1)
        XCTAssertTrue(report.absentees.isEmpty)

        // Rated low with NO data behind it: not a candidate (the data must agree).
        let unbacked = ClassInsights.make(program: program, evaluations: evaluations, sessions: [], drills: [], now: now)
        XCTAssertTrue(unbacked.candidates.isEmpty)

        // The same athlete missing half the sessions needs attendance first.
        let missing = (1...4).map { day -> SessionEvent in
            var s = shooting(day: day * 7, Dictionary(uniqueKeysWithValues: eight.map { ($0, $0 == eight[0] ? 4 : 12) }),
                             present: Array(eight.dropFirst()))
            if day <= 2 { s.unexcusedAbsences = [eight[0]] } else { s.actualAttendeeIds.append(eight[0]) }
            return s
        }
        let absent = ClassInsights.make(program: program, evaluations: evaluations, sessions: missing, drills: [], now: now)
        XCTAssertTrue(absent.candidates.isEmpty)
        XCTAssertEqual(absent.absentees.map(\.studentId), [eight[0]])
        XCTAssertEqual(absent.absentees.first?.attendance ?? 0, 0.5, accuracy: 0.0001)
        XCTAssertEqual(absent.absentees.first?.axis, .shooting)
    }

    func testADisagreementNeedsEnoughSampleBehindTheData() {
        // Rated 9 at shooting; 80 free throws say otherwise.
        var evaluations = rated(eight)
        evaluations[eight[0]]?.setRating(9, for: .shooting)
        let report = ClassInsights.make(program: program, evaluations: evaluations, sessions: poorShooter, drills: [], now: now)
        let d = report.disagreements.first
        XCTAssertEqual(d?.studentId, eight[0])
        XCTAssertEqual(d?.axis, .shooting)
        XCTAssertEqual(d?.rating, 9)
        XCTAssertLessThan(d?.data ?? 9, 7.5)
        XCTAssertEqual(d?.sample.shots, 80)
        XCTAssertEqual(d?.sample.text(chinese: false), "80 sh")
        XCTAssertEqual(d?.ratedOn, day0, "the rating's age is carried")
        // One session of 20 shots is under the floor: nothing is said.
        let thin = ClassInsights.make(program: program, evaluations: evaluations, sessions: Array(poorShooter.prefix(1)), drills: [], now: now)
        XCTAssertTrue(thin.disagreements.isEmpty)
        // Seven games are too few, eight are enough: a passer rated 2.
        var passer = rated(eight)
        passer[eight[0]]?.setRating(2, for: .passing)
        func games(_ n: Int) -> [SessionEvent] {
            (1...n).map { day in
                game(day: day * 5, Dictionary(uniqueKeysWithValues: eight.map { ($0, Line(points: 2, assists: $0 == eight[0] ? 4 : 0)) }))
            }
        }
        XCTAssertTrue(ClassInsights.make(program: program, evaluations: passer, sessions: games(7), drills: [], now: now)
            .disagreements.filter { $0.axis == .passing }.isEmpty)
        let enough = ClassInsights.make(program: program, evaluations: passer, sessions: games(8), drills: [], now: now)
        XCTAssertEqual(enough.disagreements.first { $0.axis == .passing }?.sample.games, 8)
    }

    func testAPrivateClassHasNothingToCompare() {
        let report = ClassInsights.make(program: Program(name: "Empty", ageGroup: .u10), evaluations: [:], sessions: [], drills: [], now: now)
        XCTAssertEqual(report.members, 0)
        XCTAssertTrue(report.focus.isEmpty)
    }

    // MARK: The game page

    func testThisSessionIsReadAgainstEachPlayersUsual() {
        let four = Array(eight.prefix(4))
        // Six earlier games: everyone scores 2 and takes 1 rebound.
        var sessions = (1...6).map { day in
            game(day: day, Dictionary(uniqueKeysWithValues: four.map { ($0, Line(points: 2, rebounds: 1)) }))
        }
        // Tonight: the first scores 8, the others as usual; two more are present and never play.
        let tonight = game(day: 10, Dictionary(uniqueKeysWithValues: four.map { ($0, Line(points: $0 == four[0] ? 8 : 2, rebounds: 1)) }),
                           present: four + [eight[4], eight[5]])
        sessions.append(tonight)
        let report = SessionGameSummary.make(session: tonight, sessions: sessions)
        XCTAssertEqual(report.games, 1)
        XCTAssertEqual(report.rows.count, 4)
        let top = report.rows[0]
        XCTAssertEqual(top.playerId, four[0], "who stood out reads first")
        XCTAssertEqual(top.now[.points], 8)
        XCTAssertEqual(top.usual[.points], 2)
        XCTAssertEqual(top.usualGames, 6)
        XCTAssertEqual(top.standsOut, [.points])
        XCTAssertTrue(report.rows[1].standsOut.isEmpty)
        XCTAssertEqual(Set(report.presentNotPlayed), [eight[4], eight[5]])
        XCTAssertFalse(report.countsTurnovers)
        XCTAssertNil(top.now[.turnovers], "turnovers only where they were counted")

        // Four earlier games are too few for a usual: a dash, and no accent.
        let short = SessionGameSummary.make(session: tonight, sessions: Array(sessions.dropFirst(2)))
        XCTAssertTrue(short.rows.allSatisfy { $0.usual.isEmpty && $0.standsOut.isEmpty })
        // A later session is not part of anybody's usual.
        let first = sessions[0]
        XCTAssertTrue(SessionGameSummary.make(session: first, sessions: sessions).rows.allSatisfy { $0.usualGames == 0 })
        // The rule: a point or more away AND half the usual or more away.
        XCTAssertTrue(SessionGameSummary.standsOut(now: 4, usual: 2))
        XCTAssertFalse(SessionGameSummary.standsOut(now: 2.5, usual: 2), "half a basket is not news")
        XCTAssertFalse(SessionGameSummary.standsOut(now: 11, usual: 10), "a point on ten is not news")
        // No roll call: nobody is "present, not played".
        var unmarked = tonight; unmarked.actualAttendeeIds = []
        XCTAssertTrue(SessionGameSummary.make(session: unmarked, sessions: sessions).presentNotPlayed.isEmpty)
    }

    func testTurnoversShowOnlyWhereTheyWereCounted() {
        let four = Array(eight.prefix(4))
        let tonight = game(day: 10, Dictionary(uniqueKeysWithValues: four.map { ($0, Line(points: 2, turnovers: $0 == four[0] ? 3 : 1)) }))
        let report = SessionGameSummary.make(session: tonight, sessions: [tonight])
        XCTAssertTrue(report.countsTurnovers)
        XCTAssertEqual(report.rows.first { $0.playerId == four[0] }?.now[.turnovers], 3)
    }

    // MARK: The evidence sheet

    @MainActor func testTheEvidenceSheetDrawsWithItsDates() throws {
        var sessions = poorShooter
        sessions += (1...6).map { day in
            game(day: 30 + day, Dictionary(uniqueKeysWithValues: eight.map { ($0, Line(points: 2, rebounds: $0 == eight[0] ? 4 : 1, turnovers: 1)) }))
        }
        let blend = SkillBlend.make(members: eight, evaluations: rated(eight), sessions: sessions, now: now)
        let skill = try XCTUnwrap(blend.athletes[eight[0]]?[.shooting])
        let signal = try XCTUnwrap(skill.signals.first { $0.unit == .shots })
        XCTAssertEqual(signal.first, day0.addingTimeInterval(7 * 86_400), "the first day the number stands on")
        XCTAssertEqual(signal.last, day0.addingTimeInterval(28 * 86_400))
        let games = SkillEvidenceBody.recentGames(of: eight[0], sessions: sessions, now: now)
        XCTAssertEqual(games.count, 6)
        XCTAssertEqual(games.first?.rebounds, 4)
        XCTAssertEqual(games.first?.turnovers, 1)
        XCTAssertNil(games.first?.minutes, "not timed")
        XCTAssertGreaterThan(games[0].date, games[1].date, "newest first")

        let content = SkillEvidenceBody(axis: .shooting, className: "U10 Saturday", skill: skill,
                                        classAverage: blend.average[.shooting], ratings: [(day0, 6)], ratedOn: day0,
                                        games: games, isChinese: false, now: now)
            .padding(24).frame(width: 640).background(Color.white).environment(\.colorScheme, .light)
        let renderer = ImageRenderer(content: content)
        renderer.scale = 2
        let image = try XCTUnwrap(renderer.uiImage)
        XCTAssertGreaterThan(image.size.height, 300)
        if ProcessInfo.processInfo.environment["HOOPWISE_RENDER_INSIGHTS"] == "1" {
            let folder = FileManager.default.temporaryDirectory.appendingPathComponent("insight-samples", isDirectory: true)
            try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try image.pngData()?.write(to: folder.appendingPathComponent("evidence-shooting.png"))
            print("INSIGHT SAMPLES: \(folder.path)")
        }
    }
}
