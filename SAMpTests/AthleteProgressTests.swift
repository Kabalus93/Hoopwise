import XCTest
import SwiftUI
@testable import Hoopwise

/// The Progress back (15 Dec 2026, Luther: "a feel good place"): the child
/// against their own past only — no ranking, no class average, nothing that
/// went down.
@MainActor
final class AthleteProgressTests: XCTestCase {

    private let cal = Calendar.current
    /// 1 December: the card is November's.
    private lazy var now = cal.date(from: DateComponents(year: 2026, month: 12, day: 1, hour: 12))!
    private let students: [Student] = [
        Student(name: "Liú Chén", chineseName: "刘晨"), Student(name: "Mason"), Student(name: "Ava"),
        Student(name: "Noah"), Student(name: "Mia"), Student(name: "Leo"),
    ]
    private lazy var program: Program = {
        var p = Program(name: "Elite U10", ageGroup: .u10)
        p.enrolledStudentIds = students.map(\.id)
        return p
    }()

    /// One class on `month`/`day` with one game: `lines[i]` = student i's
    /// points, rebounds, assists, steals, blocks.
    private func session(month: Int, day: Int, lines: [[Int]], present: Bool = true, best: Int? = nil) -> SessionEvent {
        let start = cal.date(from: DateComponents(year: 2026, month: month, day: day, hour: 9))!
        let gameId = UUID(), team = UUID()
        let stats = lines.enumerated().map { i, l in
            SessionPlayerStats(playerId: students[i].id, gameId: gameId, teamId: team,
                               points: l[0], rebounds: l[1], assists: l[2], steals: l[3], blocks: l[4])
        }
        var s = SessionEvent(programId: program.id, title: "U10", date: start, startTime: start,
                             endTime: start.addingTimeInterval(3600), status: .completed, attendeeIds: [])
        s.games = [SessionGame(id: gameId, sessionId: s.id, gameType: .twoTeam, playerStats: stats,
                               basketValue: 2, status: .completed)]
        if present { s.actualAttendeeIds = students.map(\.id) }
        s.manOfTheMatchId = best.map { students[$0].id }
        return s
    }

    private let quiet = [[2, 1, 0, 0, 0], [6, 1, 0, 1, 0], [2, 1, 1, 0, 0], [2, 0, 0, 0, 0], [2, 1, 0, 0, 0], [0, 1, 0, 0, 0]]

    private func card(_ index: Int = 0, players: [Player] = [], sessions: [SessionEvent],
                      back: CardBackStyle = .progress, chinese: Bool = false) -> AthleteCardFacts {
        AthleteCardFacts.make(student: students[index], players: players, programs: [program], sessions: sessions,
                              drills: [], categoryHex: "#007AFF", coach: "Jordan", academy: "Riverside",
                              now: now, back: back, chinese: chinese)
    }

    /// October: three ordinary games. November: a 10-point game and a player
    /// of the session.
    private var season: [SessionEvent] {
        var out = (1...3).map { session(month: 10, day: $0 * 7, lines: quiet) }
        var big = quiet
        big[0] = [10, 2, 1, 0, 0]
        out.append(session(month: 11, day: 5, lines: big, best: 0))
        out.append(session(month: 11, day: 12, lines: quiet))
        return out
    }

    func testANewBestLeadsTheMonth() {
        let c = card(sessions: season)
        XCTAssertEqual(c.highlight?.title, "New best: 10 points")
        XCTAssertEqual(c.highlight?.detail, "In one game · best before was 2")
        XCTAssertEqual(c.highlight?.figure, "10")
        XCTAssertTrue(c.progress!.items.contains { $0.kind == .award }, "player of the session this month")
        XCTAssertEqual(card(sessions: season, chinese: true).highlight?.title, "个人新高：10 分")
    }

    /// The Progress back never says where the child stands in the group.
    func testNothingIsComparedWithAnyone() {
        // Athlete 0 rebounds more than anyone: a "top 15%" on the other back.
        let boards = (1...4).map { d in
            session(month: 11, day: d * 3, lines: [[0, 4, 2, 0, 1]] + quiet.dropFirst())
        }
        let compared = card(sessions: boards, back: .comparison)
        XCTAssertTrue(compared.strengths.contains { $0.ranked }, "the class back ranks")
        XCTAssertNil(compared.progress)
        let mine = card(sessions: boards)
        for item in mine.progress!.items {
            XCTAssertFalse((item.figure ?? "").contains("TOP"), item.title)
            XCTAssertFalse(item.short.lowercased().contains("group"), item.short)
        }
    }

    /// Skills then and now: what rose is said; what fell is never said and
    /// never shrinks the shape.
    func testSkillsOnlyGrow() {
        var p = Player(studentId: students[0].id)
        let sep = cal.date(from: DateComponents(year: 2026, month: 9, day: 1))!
        let nov = cal.date(from: DateComponents(year: 2026, month: 11, day: 20))!
        let then: [String: Int] = ["passing": 4, "defense": 7, "shooting": 5, "ballHandling": 5, "footwork": 6]
        let today: [String: Int] = ["passing": 6, "defense": 5, "shooting": 6, "ballHandling": 5, "footwork": 6]
        p.skills.axes = today
        p.skills.history = [EvaluationSnapshot(date: sep, axes: then), EvaluationSnapshot(date: nov, axes: today)]
        let c = card(players: [p], sessions: season)
        let progress = c.progress!
        let skill = progress.items.first { $0.kind == .skill }
        XCTAssertEqual(skill?.title, "Passing")
        XCTAssertEqual(skill?.figure, "+2")
        XCTAssertEqual(skill?.detail, "4 → 6 since September")
        XCTAssertFalse(progress.items.contains { $0.id == "skill.defense" }, "a drop is never printed")
        XCTAssertEqual(progress.start[.defense], progress.now[.defense], "the shape never shrinks")
        XCTAssertLessThan(progress.start[.passing]!, progress.now[.passing]!)
        XCTAssertEqual(progress.since, sep)
    }

    /// A newcomer with nothing else gets the sessions they came to.
    func testANewcomerGetsTheirSessions() {
        let start = cal.date(from: DateComponents(year: 2026, month: 11, day: 10, hour: 9))!
        var s = SessionEvent(programId: program.id, title: "U10", date: start, startTime: start,
                             endTime: start.addingTimeInterval(3600), status: .completed, attendeeIds: [])
        s.actualAttendeeIds = [students[0].id]
        let c = card(sessions: [s])
        XCTAssertEqual(c.highlight?.kind, .sessions)
        XCTAssertEqual(c.highlight?.title, "1 session this month")
        XCTAssertTrue(c.progress!.lines(after: c.highlight).isEmpty)
    }

    /// The coach's pick of the highlight wins while it is there.
    func testTheCoachPicksTheHighlight() {
        var c = card(sessions: season)
        c.highlightId = "award"
        XCTAssertEqual(c.highlight?.kind, .award)
        c.highlightId = "gone"
        XCTAssertEqual(c.highlight?.kind, .careerHigh)
    }

    /// Both backs keep their margins and render. TEST_RUNNER_HOOPWISE_RENDER_CARDS=1
    /// writes sample backs and prints the folder.
    func testTheProgressBackRenders() throws {
        var p = Player(studentId: students[0].id)
        let sep = cal.date(from: DateComponents(year: 2026, month: 9, day: 1))!
        let nov = cal.date(from: DateComponents(year: 2026, month: 11, day: 20))!
        let then: [String: Int] = ["passing": 4, "defense": 6, "shooting": 5, "ballHandling": 5, "footwork": 6,
                                   "finishing": 4, "playmaking": 5, "gameIQ": 5]
        var today = then
        today["passing"] = 6; today["finishing"] = 5; today["shooting"] = 6
        p.skills.axes = today
        p.skills.history = [EvaluationSnapshot(date: sep, axes: then), EvaluationSnapshot(date: nov, axes: today)]
        let write = ProcessInfo.processInfo.environment["HOOPWISE_RENDER_CARDS"] == "1"
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("progress-backs")
        if write { try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true) }
        for (name, facts) in [("progress", card(players: [p], sessions: season)),
                              ("progress-zh", card(players: [p], sessions: season, chinese: true)),
                              ("comparison", card(players: [p], sessions: season, back: .comparison))] {
            var variants = [(name, facts)]
            var worded = facts
            worded = AthleteCardFacts.make(student: students[0], players: [p], programs: [program], sessions: season,
                                           drills: [], categoryHex: "#007AFF", coach: "Jordan", academy: "Riverside",
                                           coachLine: "Big step forward with passing this month!", now: now,
                                           back: facts.backStyle, chinese: name.hasSuffix("zh"))
            variants.append((name + "-coach", worded))
            for (label, c) in variants {
                let image = try XCTUnwrap(AthleteCardRenderer.image(AthleteCardSpread(card: c), scale: 2))
                if write { try image.pngData()?.write(to: folder.appendingPathComponent("\(label).png")) }
            }
        }
        if write { print("PROGRESS BACKS: \(folder.path)") }
    }
}
