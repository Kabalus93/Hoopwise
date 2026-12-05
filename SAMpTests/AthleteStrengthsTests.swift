import XCTest
import SwiftUI
@testable import Hoopwise

/// The card's back (1 Dec 2026): the octagon is drawn AGAINST THE GROUP, so a
/// rating point can be seen, and the lower half says what the athlete is good
/// at — only what the numbers show.
@MainActor
final class AthleteStrengthsTests: XCTestCase {

    private let now = Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 1, hour: 12))!
    /// Nine athletes: [0] is the one on the card.
    private let students: [Student] = [
        Student(name: "Liú Chén", chineseName: "刘晨"), Student(name: "Mason"), Student(name: "Ava"),
        Student(name: "Noah"), Student(name: "Mia"), Student(name: "Leo"),
        Student(name: "Zoe"), Student(name: "Eli"), Student(name: "Ivy"),
    ]
    private lazy var program: Program = {
        var p = Program(name: "Elite U10", ageGroup: .u10)
        p.enrolledStudentIds = students.map(\.id)
        return p
    }()

    private func player(_ index: Int, _ ratings: [Int]) -> Player {
        var p = Player(studentId: students[index].id)
        for (axis, r) in zip(DrillAttribute.allCases, ratings) { p.skills.setRating(r, for: axis) }
        return p
    }

    /// One class with one game: `lines[i]` = student i's points, rebounds,
    /// assists, steals, blocks (nil = did not play).
    private func session(day: Int, lines: [[Int]?], present: Bool = true, best: Int? = nil) -> SessionEvent {
        let start = Calendar.current.date(from: DateComponents(year: 2026, month: 11, day: day, hour: 9))!
        let gameId = UUID(), team = UUID()
        let stats = lines.enumerated().compactMap { i, line -> SessionPlayerStats? in
            guard let line else { return nil }
            return SessionPlayerStats(playerId: students[i].id, gameId: gameId, teamId: team,
                                      points: line[0], rebounds: line[1], assists: line[2], steals: line[3], blocks: line[4])
        }
        var s = SessionEvent(programId: program.id, title: "U10", date: start, startTime: start,
                             endTime: start.addingTimeInterval(3600), status: .completed, attendeeIds: [])
        s.games = [SessionGame(id: gameId, sessionId: s.id, gameType: .twoTeam, playerStats: stats,
                               basketValue: 2, status: .completed)]
        if present { s.actualAttendeeIds = students.map(\.id) }
        s.manOfTheMatchId = best.map { students[$0].id }
        return s
    }

    /// Four games: athlete 0 rebounds and blocks more than anyone and passes
    /// more than they score; athlete 1 scores the most.
    private var season: [SessionEvent] {
        (1...4).map { day in
            session(day: day * 3, lines: [
                [0, 3, 2, 0, 1],          // 0: boards, blocks, passes
                [6, 1, 0, 1, 0],          // 1: the scorer
                [2, 1, 1, 0, 0], [2, 0, 0, 0, 0], [2, 1, 0, 0, 0],
                [0, 1, 0, 0, 0], [2, 0, 1, 0, 0], [0, 0, 0, 0, 0], [2, 1, 0, 0, 0],
            ])
        }
    }

    private func strengths(_ index: Int, players: [Player] = [], sessions: [SessionEvent],
                           chinese: Bool = false) -> [AthleteStrengths.Strength] {
        AthleteCardFacts.make(student: students[index], players: players, programs: [program], sessions: sessions,
                              drills: [], categoryHex: "#007AFF", coach: "Jordan", academy: "Riverside",
                              now: now, chinese: chinese).strengths
    }

    // MARK: Strengths

    func testGameStrengthsAreTheTopOfTheGroupOnly() {
        let mine = strengths(0, sessions: season)
        let boards = mine.first { $0.family == .rebounding }
        XCTAssertEqual(boards?.detail, "3.0 rebounds a game")
        XCTAssertEqual(boards?.figure, "TOP 15%", "first of nine is 11 %, said as the next 5 up")
        XCTAssertEqual(boards?.figureLabel, "GROUP · REBOUNDS")
        XCTAssertEqual(boards?.short, "Top 15% of the group in rebounds")
        XCTAssertEqual(mine.first { $0.family == .defense }?.title, "Rim protector")
        XCTAssertEqual(mine.first { $0.family == .passing }?.title, "Court vision")
        XCTAssertNil(mine.first { $0.family == .scoring }, "no points: nothing is said about scoring")

        let scorer = strengths(1, sessions: season)
        XCTAssertEqual(scorer.first { $0.family == .scoring }?.detail, "6.0 points a game")
        XCTAssertEqual(scorer.first { $0.family == .scoring }?.figure, "TOP 15%")
        XCTAssertEqual(strengths(1, sessions: season, chinese: true).first { $0.family == .scoring }?.figure, "前15%")
        XCTAssertEqual(strengths(1, sessions: season, chinese: true).first { $0.family == .scoring }?.figureLabel, "本组 · 得分")
        XCTAssertNil(scorer.first { $0.family == .rebounding }, "level with four others on rebounds is not the top")

        // Someone in the middle of everything gets no game line at all.
        XCTAssertTrue(strengths(3, sessions: season).filter { [.scoring, .rebounding, .passing, .defense].contains($0.family) }.isEmpty)
    }

    /// "Top N%" is the share of the group level with or ahead of them,
    /// rounded up to the next 5, and only inside the top quarter.
    func testTheTopPercentNeverFlatters() {
        XCTAssertEqual(AthleteStrengths.topPercent(level: 1, of: 24), 5)
        XCTAssertEqual(AthleteStrengths.topPercent(level: 1, of: 9), 15)
        XCTAssertEqual(AthleteStrengths.topPercent(level: 3, of: 20), 15)
        XCTAssertEqual(AthleteStrengths.topPercent(level: 6, of: 24), 25)
        XCTAssertEqual(AthleteStrengths.topPercent(level: 1, of: 4), 25)
        XCTAssertNil(AthleteStrengths.topPercent(level: 7, of: 24), "outside the top quarter")
        XCTAssertNil(AthleteStrengths.topPercent(level: 3, of: 9), "three level at the top of nine are a third of the group")
        XCTAssertNil(AthleteStrengths.topPercent(level: 1, of: 3), "three players are not a group to be top of")
    }

    /// The front's corner carries the month's number.
    func testTheCornerIsTheMonth() {
        let card = AthleteCardFacts.make(student: students[0], players: [], programs: [program], sessions: [], drills: [],
                                         categoryHex: "#007AFF", coach: "", academy: "", now: now)
        XCTAssertEqual(card.monthNumber, 11, "made on 1 December, it is November's card")
        let later = Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 8, hour: 12))!
        XCTAssertEqual(AthleteCardFacts.make(student: students[0], players: [], programs: [program], sessions: [], drills: [],
                                             categoryHex: "#007AFF", coach: "", academy: "", now: later).monthNumber, 12)
    }

    func testNothingIsRankedWithoutEnoughGamesOrPlayers() {
        // Two games: under the three a game line needs.
        XCTAssertTrue(strengths(0, sessions: Array(season.prefix(2))).filter { $0.family == .rebounding }.isEmpty)
        // Three players with games: not a group to be top of.
        let few = (1...4).map { session(day: $0 * 3, lines: [[0, 3, 0, 0, 0], [2, 1, 0, 0, 0], [2, 0, 0, 0, 0]]) }
        XCTAssertTrue(strengths(0, sessions: few).filter { $0.family == .rebounding }.isEmpty)
        // A private client is never ranked against anyone.
        var privateProgram = program
        privateProgram.programType = .privateSessions
        let alone = AthleteCardFacts.make(student: students[0], players: [], programs: [privateProgram], sessions: season,
                                          drills: [], categoryHex: "#007AFF", coach: "", academy: "", now: now)
        XCTAssertTrue(alone.strengths.filter { $0.family == .rebounding || $0.family == .defense }.isEmpty)
    }

    func testScoringWithoutBeingTheTop() {
        // Scores in every game but one, never the most: steady, said as a count.
        let games = (1...6).map { day in
            session(day: day * 2, lines: [[day == 3 ? 0 : 2, 0, 0, 0, 0], [8, 0, 0, 0, 0], [6, 0, 0, 0, 0], [6, 0, 0, 0, 0],
                                          [4, 0, 0, 0, 0], [4, 0, 0, 0, 0], [4, 0, 0, 0, 0], [4, 0, 0, 0, 0], [4, 0, 0, 0, 0]])
        }
        let steady = strengths(0, sessions: games).first { $0.family == .scoring }
        XCTAssertEqual(steady?.title, "Consistent scorer")
        XCTAssertEqual(steady?.figure, "5/6")
        XCTAssertEqual(steady?.short, "Scored in 5 of 6 games")
    }

    /// THE LABEL FOLLOWS THE GRAPH (5 Dec 2026, Luther: "the card's 'stands
    /// out' strength read the blended skill, so level, label and graph always
    /// agree"): nine athletes rated alike; one out-rebounds the class over
    /// ten games — Defense bulges on their graph, and that is what stands out.
    func testStandsOutReadsTheBlendedSkill() {
        let players = (0..<9).map { player($0, [5, 5, 5, 5, 5, 5, 5, 5]) }
        let games = (1...10).map { day in
            session(day: day, lines: (0..<9).map { $0 == 0 ? [0, 6, 0, 0, 0] : [0, 1, 0, 0, 0] })
        }
        let skill = strengths(0, players: players, sessions: games).first { $0.family == .skill }
        XCTAssertEqual(skill?.title, "Defense stands out")
        XCTAssertEqual(skill?.detail, "Evaluation and results")
        // On the ratings alone nobody stood out (everyone is level).
        XCTAssertNil(strengths(0, players: players, sessions: []).first { $0.family == .skill })
    }

    func testRatingsAttendanceAndAwards() {
        // The group sits around 5–6; athlete 0 is two points up on defense.
        var players = (1..<9).map { player($0, [5, 6, 5, 6, 5, 6, 5, 6]) }
        players.append(player(0, [5, 6, 5, 6, 5, 6, 8, 6]))
        let classes = (1...9).map { session(day: $0 * 2, lines: [], best: $0 <= 3 ? 0 : nil) }
        let mine = strengths(0, players: players, sessions: classes)
        XCTAssertEqual(mine.first?.title, "Defense stands out", "the bulge on the octagon leads")
        XCTAssertEqual(mine.first?.figure, "TOP 15%")
        XCTAssertEqual(mine.first?.short, "Top 15% of the group in defense")
        XCTAssertEqual(mine.first { $0.family == .award }?.figure, "×3")
        XCTAssertEqual(mine.first { $0.family == .attendance }?.figure, "9/9")
        XCTAssertEqual(mine.map(\.weight), mine.map(\.weight).sorted(by: >), "strongest first")

        // Level with the group everywhere, one skill above their own average:
        // their best skill, nothing about the group.
        let level = players.dropLast() + [player(0, [5, 6, 5, 6, 5, 6, 5, 6])]
        XCTAssertNil(strengths(1, players: Array(level), sessions: []).first { $0.family == .skill },
                     "level with the whole group, and four skills level at the top: no skill line")
        let own = strengths(1, players: [player(1, [5, 8, 5, 6, 5, 6, 5, 6])] + level.dropFirst(), sessions: [])
        XCTAssertEqual(own.first { $0.family == .skill }?.title, "Passing stands out")
        var flat = Array(level)
        flat[0] = player(1, [4, 5, 4, 4, 4, 4, 4, 4])
        let best = strengths(1, players: flat, sessions: []).first { $0.family == .skill }
        XCTAssertEqual(best?.title, "Best skill: Passing", "below the group everywhere still has a best skill")
        XCTAssertEqual(best?.detail, "Highest in the coach's evaluation")

        // In Chinese, on a Chinese card.
        XCTAssertEqual(strengths(0, players: players, sessions: classes, chinese: true).first?.title, "防守突出")
        // An athlete nobody rated, who never played: no line, nothing invented.
        XCTAssertTrue(strengths(4, sessions: []).isEmpty)
    }

    /// The card shows a line from the games beside a line from the octagon
    /// when the athlete has both.
    func testTheCardPairsTheGamesWithTheOctagon() {
        var players = (1..<9).map { player($0, [5, 6, 5, 6, 5, 6, 5, 6]) }
        players.append(player(0, [5, 6, 5, 6, 5, 6, 8, 6]))
        let all = strengths(0, players: players, sessions: season)
        XCTAssertGreaterThan(all.count, 2)
        let shown = AthleteStrengths.lead(all)
        XCTAssertEqual(shown.map(\.family), [.rebounding, .skill], "top of the group on the boards, and the bulge on the octagon")
        // With nothing from the ratings, simply the two strongest.
        XCTAssertEqual(AthleteStrengths.lead(strengths(0, sessions: season)).map(\.family.source), [.games, .games])
    }

    func testGrowthSinceTheFirstEvaluation() {
        var p = player(0, [4, 5, 5, 5, 5, 5, 5, 5])
        let september = Calendar.current.date(from: DateComponents(year: 2026, month: 9, day: 10))!
        var later = p.skills
        later.setRating(7, for: .ballHandling)
        later.recordEvaluation(replacing: p.skills, at: now)
        later.history[0] = EvaluationSnapshot(date: september, axes: later.history[0].axes)
        p.skills = later
        let grown = strengths(0, players: [p], sessions: []).first { $0.family == .growth }
        XCTAssertEqual(grown?.title, "Most improved: Ball handling")
        XCTAssertEqual(grown?.figure, "+3")
        XCTAssertEqual(grown?.short, "Up 3 points since September")
    }

    // MARK: The octagon against the group

    func testARatingPointCanBeSeen() throws {
        var players = (1..<9).map { player($0, [5, 6, 5, 6, 5, 6, 5, 6]) }
        players.append(player(0, [6, 6, 5, 5, 5, 6, 5, 6]))
        let card = AthleteCardFacts.make(student: students[0], players: players, programs: [program], sessions: [],
                                         drills: [], categoryHex: "#007AFF", coach: "", academy: "", now: now)
        let compared = try XCTUnwrap(card.comparison)
        // The class keeps its own shape (6 Dec 2026): rated 6 on passing,
        // playmaking, defense and footwork and 5 elsewhere, it bulges there.
        XCTAssertGreaterThan(compared.group[.passing] ?? 0, 0.5)
        XCTAssertLessThan(compared.group[.shooting] ?? 1, 0.5)
        XCTAssertGreaterThan(Set(compared.group.values.map { ($0 * 1000).rounded() }).count, 1, "not an even octagon")
        XCTAssertEqual(card.groupSpread, AthleteCardFacts.spreadRange.lowerBound, "a group rated alike keeps the widest zoom")
        // One point above the group is a quarter of the radius or more —
        // on the old 0–10 scale it was a tenth.
        let up = try XCTUnwrap(compared.athlete[.ballHandling]), down = try XCTUnwrap(compared.athlete[.finishing])
        XCTAssertGreaterThan(up - (compared.group[.ballHandling] ?? 0), 0.25)
        XCTAssertGreaterThan((compared.group[.finishing] ?? 0) - down, 0.25)
        XCTAssertEqual(compared.athlete[.shooting] ?? 0, compared.group[.shooting] ?? 1, accuracy: 0.05,
                       "level with the group sits on the group's line")
        // The same reach for every card of the group.
        let other = AthleteCardFacts.make(student: students[3], players: players, programs: [program], sessions: [],
                                          drills: [], categoryHex: "#007AFF", coach: "", academy: "", now: now)
        XCTAssertEqual(other.groupSpread, card.groupSpread)

        // One far outlier does not flatten everyone else: the reach stops at
        // three points and the outlier sits on the edge.
        players[0] = player(1, [10, 6, 5, 6, 5, 6, 5, 6])
        let wide = AthleteCardFacts.make(student: students[1], players: players, programs: [program], sessions: [],
                                         drills: [], categoryHex: "#007AFF", coach: "", academy: "", now: now)
        XCTAssertEqual(wide.groupSpread, AthleteCardFacts.spreadRange.upperBound)
        XCTAssertEqual(wide.comparison?.athlete[.ballHandling] ?? 0, 1, accuracy: 0.0001)

        // Without a group average on a skill they are rated on, the ratings
        // are drawn as they are.
        let alone = AthleteCardFacts.make(student: students[0], players: [player(0, [6, 6, 5, 5, 5, 6, 5, 6])],
                                          programs: [program], sessions: [], drills: [], categoryHex: "#007AFF",
                                          coach: "", academy: "", now: now)
        XCTAssertNil(alone.comparison)
    }

    /// Both sides still render at the card's size with the new block, and
    /// with a coach's line beside it. HOOPWISE_RENDER_CARDS=1
    /// (TEST_RUNNER_HOOPWISE_RENDER_CARDS=1) writes sample spreads and prints
    /// the folder.
    func testTheCardRendersWithStrengths() throws {
        let write = ProcessInfo.processInfo.environment["HOOPWISE_RENDER_CARDS"] == "1"
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("card-samples", isDirectory: true)
        if write {
            try? FileManager.default.removeItem(at: folder)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        }
        // Ratings in the narrow band a real group sits in.
        let ratings: [[Int]] = [
            [5, 6, 5, 5, 6, 6, 7, 6], [7, 5, 7, 6, 5, 5, 5, 6], [5, 5, 5, 6, 5, 5, 5, 5],
            [6, 6, 5, 5, 6, 6, 5, 5], [5, 5, 6, 6, 5, 5, 6, 6], [4, 5, 5, 5, 5, 4, 5, 5],
            [6, 7, 5, 5, 7, 7, 5, 5], [5, 5, 4, 5, 5, 5, 6, 6], [6, 6, 6, 6, 6, 6, 6, 6],
        ]
        let players = ratings.indices.map { player($0, ratings[$0]) }
        let previous = AreaLanguage.choice(for: .playerCard)
        defer { AreaLanguage.set(previous, for: .playerCard) }
        for (language, chinese) in [("en", false), ("zh", true)] {
            AreaLanguage.set(chinese ? .chinese : .english, for: .playerCard)
            for (index, line) in [(0, ""), (1, ""), (2, ""), (5, ""), (0, "Great month — keep boxing out.")] {
                let card = AthleteCardFacts.make(student: students[index], players: players, programs: [program],
                                                 sessions: season, drills: [], categoryHex: "#0A84FF", coach: "Jordan",
                                                 academy: "Riverside Basketball", coachLine: line, now: now, chinese: chinese)
                let image = try XCTUnwrap(AthleteCardRenderer.shareImage(card, scale: 2))
                XCTAssertEqual(image.size.height, AthleteCardLayout.size.height + 2 * AthleteCardSpread.gap, accuracy: 1, "the back keeps the card's height")
                if write {
                    try image.pngData()?.write(to: folder.appendingPathComponent("card-\(language)-\(index)\(line.isEmpty ? "" : "-coach").png"))
                }
            }
        }
        if write { print("CARD SAMPLES: \(folder.path)") }
    }
}
