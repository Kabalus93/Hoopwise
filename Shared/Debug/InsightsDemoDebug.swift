#if DEBUG
import SwiftUI

// A DEMO CLASS FOR THE INSIGHTS (5 Dec 2026, phase 3) — DEBUG, the demo store
// only (HOOPWISE_SCREENSHOT_STORE=1; it refuses the real store). The demo
// stores hold no class with ratings and games, so the three pages had nothing
// to show: this writes one, once — eight athletes with ratings, five weeks of
// free throws and games, and today's session with two games — through the
// app's own writers. HOOPWISE_SHOT=insightsClass | insightsAthlete |
// insightsGame open the class page, the first athlete's profile and today's
// Games tab on it.
@MainActor
enum InsightsDemo {
    static let className = "Demo Insights U10"
    private static var done = false

    static func program(_ dm: DataManager) -> Program? { dm.programs.first { $0.name == className } }

    /// The demo class, written on the first call.
    @discardableResult
    static func seed(_ dm: DataManager) -> Program? {
        guard ScreenshotStore.isActive else { return nil }
        if let existing = program(dm), done || dm.sessionEvents.contains(where: { $0.programId == existing.id && !$0.games.isEmpty }) {
            done = true
            return existing
        }
        done = true
        let names = [("Demo Ava", 6), ("Demo Ben", 6), ("Demo Chen", 5), ("Demo Dara", 7),
                     ("Demo Eli", 6), ("Demo Fay", 5), ("Demo Gus", 6), ("Demo Hui", 6)]
        var ids: [UUID] = []
        for (name, base) in names {
            let student = dm.students.first { $0.name == name } ?? {
                let s = Student(name: name)
                dm.addStudent(s, player: Player(studentId: s.id))
                return s
            }()
            ids.append(student.id)
            var player = dm.player(for: student.id) ?? Player(studentId: student.id)
            var skills = SkillsEvaluation()
            for axis in DrillAttribute.allCases { skills.setRating(base, for: axis) }
            // Ava is rated high at shooting and low at passing; Chen low at shooting.
            if name == "Demo Ava" { skills.setRating(8, for: .shooting); skills.setRating(3, for: .passing) }
            if name == "Demo Chen" { skills.setRating(3, for: .shooting) }
            skills.swept = true
            skills.recordEvaluation(replacing: player.skills, at: Date().addingTimeInterval(-70 * 86_400))
            player.skills = skills
            if dm.player(for: student.id) == nil { dm.addPlayer(player) } else { dm.updatePlayer(player) }
        }
        var program = Program(name: className, ageGroup: .u10)
        program.enrolledStudentIds = []
        dm.addProgram(program)
        for id in ids { dm.addStudentEnrollment(studentId: id, programId: program.id) }

        func teams(_ players: [UUID]) -> [GameTeam] {
            let half = (players.count + 1) / 2
            var a = GameTeam(name: "Black", colorHex: "#1C1C1E", playerIds: Array(players.prefix(half)))
            a.starters = a.playerIds.count
            var b = GameTeam(name: "White", colorHex: "#F5F5F5", playerIds: Array(players.dropFirst(half)))
            b.starters = b.playerIds.count
            return [a, b]
        }
        /// points, rebounds, assists, steals, turnovers per athlete index.
        func game(_ sessionId: UUID, _ players: [UUID], _ line: (Int) -> (Int, Int, Int, Int, Int)) -> SessionGame {
            let t = teams(players)
            var g = SessionGame(sessionId: sessionId, gameType: .twoTeam, teams: t, durationMinutes: 6, status: .completed)
            g.activeTeamIds = t.map(\.id)
            for player in players {
                let i = ids.firstIndex(of: player) ?? 0
                let (pts, reb, ast, stl, to) = line(i)
                var stats = SessionPlayerStats(playerId: player, gameId: g.id, teamId: t[0].playerIds.contains(player) ? t[0].id : t[1].id,
                                               points: pts, rebounds: reb, assists: ast, steals: stl)
                stats.turnovers = to
                g.playerStats.append(stats)
                g.teamScores[stats.teamId, default: 0] += pts
            }
            return g
        }
        // The usual: Ava passes a lot (rated 3), Chen scores nothing, Dara rebounds.
        func usual(_ i: Int) -> (Int, Int, Int, Int, Int) {
            switch i {
            case 0: (2, 1, 4, 1, 1)
            case 2: (0, 1, 0, 0, 3)
            case 3: (4, 5, 1, 1, 0)
            default: (2, 1, 0, i == 6 ? 2 : 0, 1)
            }
        }
        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())
        for week in (1...5).reversed() {
            for offset in [0, 3] {
                guard let day = cal.date(byAdding: .day, value: -(week * 7) + offset, to: today),
                      let start = cal.date(bySettingHour: 16, minute: 0, second: 0, of: day) else { continue }
                var s = dm.createSession(.init(group: .program(program.id), start: start, durationMinutes: 60, status: .completed)).session
                // Fay misses the first three weeks.
                let present = ids.enumerated().filter { !($0.offset == 5 && week >= 3) }.map(\.element)
                s.actualAttendeeIds = present
                s.unexcusedAbsences = ids.filter { !present.contains($0) }
                var run = ShootingRun(setup: ShootingSetup(drill: .freeThrows, mode: .attempts, shots: 10))
                for player in present {
                    let i = ids.firstIndex(of: player) ?? 0
                    run.entries.append(ShootingEntry(studentId: player, makes: [i == 0 ? 3 : i == 2 ? 2 : i == 3 ? 8 : 6]))
                }
                s.curriculum.shooting = [run]
                s.games = [game(s.id, present, usual)]
                dm.updateSessionEvent(s, keepLiveFields: false)
            }
        }
        // Today: two games; Gus and Hui are present and never get on; Ben stands out.
        if let start = cal.date(byAdding: .hour, value: -1, to: Date()) {
            var s = dm.createSession(.init(group: .program(program.id), start: start, durationMinutes: 60, status: .inProgress)).session
            s.actualAttendeeIds = ids
            let six = Array(ids.prefix(6))
            var second = game(s.id, six) { i in i == 1 ? (6, 2, 1, 1, 0) : usual(i) }
            second.gameNumber = 2
            s.games = [game(s.id, six) { i in i == 1 ? (8, 4, 0, 2, 0) : usual(i) }, second]
            dm.updateSessionEvent(s, keepLiveFields: false)
        }
        return self.program(dm)
    }

    static func todaysSession(_ dm: DataManager) -> SessionEvent? {
        guard let program = program(dm) else { return nil }
        return dm.sessionEvents.filter { $0.programId == program.id && $0.games.count >= 2 }
            .max { $0.startTime < $1.startTime }
    }
}
#endif
