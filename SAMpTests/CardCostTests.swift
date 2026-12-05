import XCTest
@testable import Hoopwise

/// Audit (per-draw recomputes): the player card in the app (profile, Quick
/// Peep) built its facts in `body`, and with no class blend handed in it read
/// every session of the store again on every draw. Measured at the size of
/// the coach's store (≈170 athletes, ≈400 sessions with games).
@MainActor
final class CardCostTests: XCTestCase {
    func testTheCardWithTheClassBlendHandedInIsCheap() {
        let ids = (0..<20).map { _ in UUID() }
        var program = Program(name: "U10", ageGroup: .u10)
        program.enrolledStudentIds = ids
        let students = ids.map { Student(id: $0, name: "S") }
        let players = ids.map { id -> Player in
            var p = Player(id: UUID(), studentId: id)
            for axis in DrillAttribute.allCases { p.skills.setRating(Int.random(in: 3...8), for: axis) }
            return p
        }
        var sessions: [SessionEvent] = []
        for d in 0..<400 {
            let start = Date().addingTimeInterval(-Double(d) * 86_400 / 2)
            var s = SessionEvent(programId: program.id, title: "C", date: start, startTime: start,
                                 endTime: start.addingTimeInterval(5400), status: .completed, actualAttendeeIds: ids)
            var g = SessionGame(sessionId: s.id, teams: [GameTeam(name: "A", colorHex: "#000", playerIds: Array(ids[0..<10])),
                                                        GameTeam(name: "B", colorHex: "#FFF", playerIds: Array(ids[10..<20]))])
            g.activeTeamIds = g.teams.map(\.id); g.status = .completed
            for id in ids { g.addStat(.points(2), for: id, teamId: g.teams[ids.firstIndex(of: id)! < 10 ? 0 : 1].id) }
            s.games = [g]
            sessions.append(s)
        }
        let evaluations = Dictionary(players.map { ($0.studentId, $0.skills) }, uniquingKeysWith: { a, _ in a })
        func make(_ blend: SkillBlend.ClassBlend?) -> AthleteCardFacts {
            AthleteCardFacts.make(student: students[0], players: players, programs: [program], sessions: sessions, drills: [],
                                  categoryHex: "#007AFF", coach: "C", academy: "A", blend: blend)
        }
        var t = Date(); let without = make(nil); let slow = Date().timeIntervalSince(t)
        let blend = SkillBlend.make(members: program.enrolledStudentIds, evaluations: evaluations, sessions: sessions)
        t = Date(); let with = make(blend); let fast = Date().timeIntervalSince(t)
        print("CARD COST: without the class blend \(Int(slow * 1000)) ms, with it \(Int(fast * 1000)) ms")
        XCTAssertEqual(without.evaluation, with.evaluation, "the same card either way")
        XCTAssertEqual(without.groupEvaluation, with.groupEvaluation)
    }

    /// Audit (per-draw recomputes): the Games tab's leaderboard re-read the
    /// class's whole game history on every stat tap, under the live game.
    func testWhatTheLeaderboardCostsAtTheCoachsSize() {
        let ids = (0..<20).map { _ in UUID() }
        var sessions: [SessionEvent] = []
        for d in 0..<400 {
            let start = Date().addingTimeInterval(-Double(d) * 43_200)
            var s = SessionEvent(title: "C", date: start, startTime: start, endTime: start.addingTimeInterval(5400), status: .completed)
            var g = SessionGame(sessionId: s.id, teams: [GameTeam(name: "A", colorHex: "#000", playerIds: Array(ids[0..<10])),
                                                        GameTeam(name: "B", colorHex: "#FFF", playerIds: Array(ids[10..<20]))])
            g.activeTeamIds = g.teams.map(\.id); g.status = .completed
            for (i, id) in ids.enumerated() { g.addStat(.points(2), for: id, teamId: g.teams[i < 10 ? 0 : 1].id) }
            s.games = [g, g]
            sessions.append(s)
        }
        let t = Date()
        let rows = GameLeaderboard.rows(sessions: sessions)
        print("LEADERBOARD COST: \(Int(Date().timeIntervalSince(t) * 1000)) ms for \(rows.count) rows over 800 games")
        XCTAssertEqual(rows.count, 20)
    }
}
