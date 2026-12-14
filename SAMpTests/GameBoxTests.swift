import XCTest
import SwiftUI
@testable import Hoopwise

/// The stats sheet and a coach's games by format (9 Dec 2026): one player's
/// numbers over one game or several, the format read from the teams on
/// court, which columns a sheet prints, and the page itself.
/// TEST_RUNNER_HOOPWISE_RENDER_STATS=1 writes the sample pages and prints the
/// folder.
final class GameBoxTests: XCTestCase {

    private func id(_ n: Int) -> UUID { UUID(uuidString: String(format: "00000000-0000-0000-0000-%012d", n))! }
    private let day0 = Date(timeIntervalSince1970: 1_780_000_000)
    private var red: UUID { id(1000) }
    private var green: UUID { id(1001) }

    private func session(day: Int = 0) -> SessionEvent {
        let start = day0.addingTimeInterval(Double(day) * 86_400)
        var s = SessionEvent(programId: nil, title: "Coaches' scrimmage", date: start, startTime: start,
                             endTime: start.addingTimeInterval(3600), status: .completed, attendeeIds: [])
        s.location = "Main Court"
        return s
    }

    /// A two-team game, `side` a side (ids 1… for Red, 11… for Green), with
    /// `bench` more on each team, built by logging events like the live screen.
    private func game(in s: SessionEvent, number: Int = 1, side: Int = 3, bench: Int = 0, chip: Int? = nil,
                      seconds: [UUID: Int]? = nil, _ events: [GameStatAction] = []) -> SessionGame {
        var one = GameTeam(id: red, name: "Red", colorHex: "#E74C3C", playerIds: (1...(side + bench)).map { id($0) })
        one.starters = side
        var two = GameTeam(id: green, name: "Green", colorHex: "#22C55E", playerIds: (1...(side + bench)).map { id(10 + $0) })
        two.starters = side
        var g = SessionGame(sessionId: s.id, gameNumber: number, gameType: .twoTeam, teams: [one, two],
                            durationMinutes: 20, status: .completed)
        g.activeTeamIds = [red, green]
        g.playersPerSide = chip
        for event in events {
            if event.kind == .miss { g.tracksShots = true }
            event.apply(to: &g)
            g.events = (g.events ?? []) + [event]
        }
        g.teamScores = [red: g.playerStats.filter { $0.teamId == red }.reduce(0) { $0 + $1.points },
                        green: g.playerStats.filter { $0.teamId == green }.reduce(0) { $0 + $1.points }]
        g.secondsOnCourt = seconds
        g.startedAt = s.startTime
        g.endedAt = s.startTime.addingTimeInterval(33 * 60)
        return g
    }

    private func basket(_ p: Int, assist: Int? = nil) -> GameStatAction {
        GameStatAction(playerId: id(p), teamId: p < 10 ? red : green, kind: .points(2), assistId: assist.map { id($0) })
    }
    private func act(_ p: Int, _ kind: GameStatAction.Kind) -> GameStatAction {
        GameStatAction(playerId: id(p), teamId: p < 10 ? red : green, kind: kind)
    }
    private func many(_ n: Int, _ make: () -> GameStatAction) -> [GameStatAction] { (0..<n).map { _ in make() } }

    /// Player 1: 4 baskets (1 assisted) on 6 shots, 1 assist, 1 turnover, a
    /// rebound of each kind. Player 11: 2 baskets on 5 shots, a foul.
    private var script: [GameStatAction] {
        [basket(1), basket(1, assist: 2), basket(1), basket(1),
         act(1, .miss), act(1, .rebound),             // their own miss: offensive
         act(1, .miss), act(11, .rebound),
         basket(2, assist: 1), act(1, .turnover),
         basket(11), basket(11), act(11, .miss), act(1, .rebound),   // the other team's miss: defensive
         act(11, .miss), act(11, .miss), act(11, .foul), act(12, .steal), act(13, .block)]
    }

    // MARK: The format

    func testTheFormatIsWhatTheTeamsOnCourtShow() {
        let s = session()
        XCTAssertEqual(game(in: s, side: 3).sideSize, 3)
        XCTAssertEqual(game(in: s, side: 5, bench: 3).sideSize, 5, "the bench is not on the floor")
        XCTAssertEqual(game(in: s, side: 3, chip: 5).sideSize, 3, "three a side under a chip still reading 5v5 is a 3v3")
        var solo = game(in: s)
        solo.gameType = SessionGameType.allCases.first { $0.isIndividual } ?? solo.gameType
        if solo.gameType.isIndividual { XCTAssertNil(solo.sideSize) }
        XCTAssertEqual(GameBox.formatLabel(4), "4v4")
    }

    // MARK: One player's numbers

    func testALineAddsUpWithoutFloors() throws {
        var s = session()
        s.games = [game(in: s, script)]
        let lines = GameLedger.lines(sessions: [s])
        let one = GameBox.line(id(1), try XCTUnwrap(lines[id(1)]))
        XCTAssertEqual(one.games, 1)
        XCTAssertEqual(one.points, 8)
        XCTAssertEqual(one.made, 4)
        XCTAssertEqual(one.attempts, 6)
        XCTAssertEqual(try XCTUnwrap(one.fieldGoalShare), 4.0 / 6, accuracy: 0.001)
        XCTAssertEqual(try XCTUnwrap(one.pointsPerShot), 8.0 / 6, accuracy: 0.001, "shown from the first game — no floor")
        XCTAssertEqual(one.turnovers, 1)
        XCTAssertEqual(one.offensive, 1)
        XCTAssertEqual(one.defensive, 1)
        // Red's plays: 6 shots + 1 turnover (player 1), 1 shot (player 2).
        XCTAssertEqual(try XCTUnwrap(one.usage), 7.0 / 8, accuracy: 0.001)
        // 8 + 2 REB + 1 AST − 2 missed − 1 TO.
        XCTAssertEqual(try XCTUnwrap(one.efficiency), 8, accuracy: 0.001)
        XCTAssertEqual(GameBox.assistTurnover(one.assistTurnover), "1.0")
        XCTAssertEqual(one.wins, 1)
        XCTAssertNil(one.minutes, "the clock never ran: no minutes, never zero")
        XCTAssertNil(one.plusMinus)
        XCTAssertNil(one.fouls.flatMap { $0 > 0 ? $0 : nil })

        // A game that only counts makes says nothing about shots.
        var plain = session(day: 1)
        plain.games = [game(in: plain, [basket(1), basket(11)])]
        let bare = GameBox.line(id(1), try XCTUnwrap(GameLedger.lines(sessions: [plain])[id(1)]))
        XCTAssertNil(bare.attempts)
        XCTAssertNil(bare.pointsPerShot)
        XCTAssertNil(bare.efficiency)
        XCTAssertEqual(GameBox.text(.fieldGoals, bare), "–")
        XCTAssertEqual(GameBox.assistTurnover((assists: 5, turnovers: 0)), "5:0")
        XCTAssertEqual(GameBox.signed(-4), "−4")
    }

    func testGamesAreKeptByFormat() throws {
        var a = session()
        a.games = [game(in: a, side: 3, script)]
        var b = session(day: 2)
        b.games = [game(in: b, side: 5, [basket(1), basket(1), basket(11), basket(11), basket(11)])]
        var c = session(day: 3)
        c.games = [game(in: c, side: 3, [basket(1), basket(11)])]
        let lines = try XCTUnwrap(GameLedger.lines(sessions: [a, b, c])[id(1)])
        XCTAssertEqual(Set(lines.compactMap(\.side)), [3, 5])
        let formats = GameBox.formats(id(1), lines)
        XCTAssertEqual(formats.sides, [3, 5])
        XCTAssertEqual(formats.all.games, 3)
        XCTAssertEqual(formats.bySide[3]?.games, 2)
        XCTAssertEqual(formats.bySide[3]?.points, 10)
        XCTAssertEqual(formats.bySide[5]?.points, 4)
        XCTAssertEqual(formats.bySide[5]?.losses, 1)
        XCTAssertEqual(formats.bySide[3]?.wins, 1, "the 2–2 game is neither")
        XCTAssertNil(formats.other)
    }

    // MARK: The sheet

    func testOneGameIsTwoTeamTablesWithOnlyWhatWasRecorded() {
        var s = session()
        let g = game(in: s, script)
        s.games = [g]
        let sheet = GameBox.sheet(games: [g], in: s)
        XCTAssertEqual(sheet.groups.map(\.name), ["Red", "Green"])
        XCTAssertEqual(sheet.groups.map(\.score), [10, 4])
        XCTAssertEqual(sheet.groups.map(\.won), [true, false])
        XCTAssertEqual(sheet.groups[0].lines.first?.playerId, id(1), "most points first")
        XCTAssertEqual(sheet.groups[0].lines.count, 3, "everyone on the floor, with or without a stat")
        XCTAssertEqual(sheet.groups[0].total.points, 10)
        XCTAssertEqual(sheet.side, 3)
        XCTAssertEqual(sheet.lengthMinutes, 33)
        XCTAssertEqual(sheet.mvp, id(1))
        XCTAssertEqual(sheet.leaders.first { $0.stat == .points }?.value, 8)
        XCTAssertEqual(sheet.columns, [.points, .fieldGoals, .fieldGoalShare, .rebounds, .reboundKinds, .assists, .steals, .blocks,
                                       .turnovers, .fouls, .pointsPerShot, .usage, .assistTurnover, .efficiency])
        XCTAssertFalse(sheet.columns.contains(.minutes), "no clock, no minutes column")
        XCTAssertEqual(GameBox.text(.usage, sheet.groups[0].total, total: true), "", "a team has no share of itself")

        let plain = GameBox.sheet(games: [g], in: s, advanced: false)
        XCTAssertFalse(plain.columns.contains { $0.isAdvanced })
        XCTAssertTrue(plain.columns.contains(.fieldGoalShare))

        // A makes-only game: the five counted stats, nothing worked out from shots.
        let bare = game(in: s, number: 2, [basket(1), basket(11)])
        XCTAssertEqual(GameBox.sheet(games: [bare], in: s).columns, [.points, .rebounds, .assists, .steals, .blocks])
    }

    func testSeveralGamesAddUp() {
        var s = session()
        let first = game(in: s, number: 1, script)
        let second = game(in: s, number: 2, [basket(11), basket(11), basket(1)])
        var unplayed = game(in: s, number: 3)
        unplayed.status = .setup
        s.games = [first, second, unplayed]
        let sheet = GameBox.sheet(games: s.games, in: s)
        XCTAssertEqual(sheet.gameNumbers, [1, 2], "a game never started is left out")
        XCTAssertEqual(sheet.results.count, 2)
        XCTAssertEqual(sheet.columns.first, .games)
        XCTAssertFalse(sheet.columns.contains(.reboundKinds))
        XCTAssertEqual(sheet.groups.count, 2, "the same two teams, nobody changed side")
        XCTAssertEqual(sheet.groups[0].wins, 1)
        XCTAssertEqual(sheet.groups[0].losses, 1)
        XCTAssertNil(sheet.groups[0].score)
        let one = sheet.groups[0].lines.first { $0.playerId == id(1) }
        XCTAssertEqual(one?.games, 2)
        XCTAssertEqual(one?.points, 10)

        // Different teams in the second game: everyone in one table.
        var mixed = game(in: s, number: 2, [basket(1)])
        mixed.teams[0] = GameTeam(id: id(2000), name: "Black", colorHex: "#1A1A1A", playerIds: [id(1), id(11), id(12)])
        mixed.teams[0].starters = 3
        mixed.activeTeamIds = [id(2000), green]
        XCTAssertEqual(GameBox.sheet(games: [first, mixed], in: s).groups.count, 1)
    }

    // MARK: The page

    /// A drawn face, so the page can be seen with photos.
    private func portrait(_ n: Int) -> UIImage {
        let size = CGSize(width: 96, height: 96)
        return UIGraphicsImageRenderer(size: size).image { ctx in
            UIColor(hue: CGFloat(n % 10) / 10, saturation: 0.35, brightness: 0.85, alpha: 1).setFill()
            ctx.fill(CGRect(origin: .zero, size: size))
            UIColor(white: 0.25, alpha: 1).setFill()
            ctx.cgContext.fillEllipse(in: CGRect(x: 30, y: 18, width: 36, height: 40))
            ctx.cgContext.fillEllipse(in: CGRect(x: 14, y: 60, width: 68, height: 60))
        }
    }

    /// A long game: `side` a side with `bench`, every stat recorded, the clock run.
    private func bigGame(in s: SessionEvent, number: Int = 1, side: Int, bench: Int = 0, timed: Bool = true) -> SessionGame {
        var events: [GameStatAction] = []
        let people = (1...(side + bench)).flatMap { [$0, 10 + $0] }
        for (i, p) in people.enumerated() {
            let mate = p < 10 ? (p % side) + 1 : 10 + ((p - 10) % side) + 1
            events += many(3 + (i * 7) % 11) { self.basket(p, assist: i % 3 == 0 ? mate : nil) }
            events += many(2 + (i * 5) % 9) { self.act(p, .miss) }
            events += many((i * 3) % 8) { self.act(p, .rebound) }
            events += many(i % 3) { self.act(p, .steal) }
            events += many(i % 4 == 0 ? 1 : 0) { self.act(p, .block) }
            events += many(i % 4) { self.act(p, .turnover) }
            events += many((i + 1) % 3) { self.act(p, .foul) }
        }
        var seconds: [UUID: Int] = [:]
        if timed { for (i, p) in people.enumerated() { seconds[id(p)] = 1980 - (i % 5) * 240 } }
        var g = game(in: s, number: number, side: side, bench: 0, seconds: timed ? seconds : nil, events)
        if bench > 0 {
            // The bench came on: they are on their team's list and took part.
            for t in g.teams.indices {
                let base = t == 0 ? 0 : 10
                g.teams[t].playerIds = (1...(side + bench)).map { id(base + $0) }
                g.teams[t].starters = side
            }
        }
        if timed { g.plusMinus = Dictionary(uniqueKeysWithValues: people.enumerated().map { (id($1), ($1 < 10 ? -1 : 1) * (4 + $0 % 9)) }) }
        return g
    }

    private let givenNames = ["Ming", "Hong Xin", "Kai", "Bo Bo", "Li Hao", "Chao", "Wei", "Jun", "Tao", "Lei"]
    private let chineseNames = ["陈明", "钱泓欣", "杨国超", "张浩博", "李浩", "增凯", "王伟", "刘军", "周涛", "吴磊"]

    @MainActor
    func testThePageDrawsOnOneA4() throws {
        let write = ProcessInfo.processInfo.environment["HOOPWISE_RENDER_STATS"] == "1"
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("game-stats-samples", isDirectory: true)
        if write {
            try? FileManager.default.removeItem(at: folder)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        }
        var s = session()
        let three = bigGame(in: s, side: 3, timed: false)
        let five = bigGame(in: s, number: 2, side: 5, bench: 5)
        let four = bigGame(in: s, number: 3, side: 4)
        let bare = game(in: s, number: 4, [basket(1), basket(1), basket(2, assist: 1), basket(11), act(12, .rebound), act(3, .steal)])
        s.games = [three, five, four, bare]

        func facts(_ games: [SessionGame], chinese: Bool, dark: Bool, photos: Bool = true, advanced: Bool = true) -> GameStatsSheetFacts {
            var faces: [UUID: UIImage] = [:]
            if photos { for n in 1...30 { faces[id(n)] = portrait(n) } }
            return GameStatsSheetFacts.make(games: games, session: s, name: { pid in
                let n = Int(pid.uuidString.suffix(4)) ?? 0
                let list = chinese ? self.chineseNames : self.givenNames
                return list[(n % 10 + (n > 10 ? 4 : 0)) % list.count]
            }, faces: faces, advanced: advanced, chinese: chinese, dark: dark)
        }

        let samples: [(String, GameStatsSheetFacts)] = [
            ("3v3-en-light", facts([three], chinese: false, dark: false)),
            ("3v3-zh-dark", facts([three], chinese: true, dark: true)),
            ("4v4-en-light-timed", facts([four], chinese: false, dark: false)),
            ("5v5-bench-en-light", facts([five], chinese: false, dark: false)),
            ("5v5-bench-zh-light", facts([five], chinese: true, dark: false)),
            ("all-games-en-light", facts(s.games, chinese: false, dark: false)),
            ("makes-only-en-light", facts([bare], chinese: false, dark: false, photos: false)),
            ("3v3-en-basic", facts([three], chinese: false, dark: false, advanced: false)),
        ]
        for (name, f) in samples {
            XCTAssertFalse(f.sheet.isEmpty, name)
            let image = try XCTUnwrap(GameStatsSheetDocument.image(f, scale: 2), name)
            XCTAssertEqual(image.size.width, GameStatsSheetPage.size.width, accuracy: 1, name)
            XCTAssertEqual(image.size.height, GameStatsSheetPage.size.height, accuracy: 1, "\(name): one A4 page, whatever it holds")
            if write { try image.pngData()?.write(to: folder.appendingPathComponent("\(name).png")) }
        }

        // The PDF is one A4 page and its words stay words.
        let data = GameStatsSheetDocument.pdf(samples[0].1)
        let document = try XCTUnwrap(CGPDFDocument(CGDataProvider(data: data as CFData)!))
        XCTAssertEqual(document.numberOfPages, 1)
        let box = try XCTUnwrap(document.page(at: 1)).getBoxRect(.mediaBox)
        XCTAssertEqual(box.width, 595, accuracy: 1)
        XCTAssertEqual(box.height, 842, accuracy: 1)
        if write {
            try data.write(to: folder.appendingPathComponent("3v3-en-light.pdf"))
            print("GAME STATS SAMPLES: \(folder.path)")
        }
    }

    /// A game played in quarters (14 Dec 2026): the score line on the first
    /// page and a second page, quarter by quarter; the PDF has both pages and
    /// the picture stacks them. "Stats by quarter" off = one page again.
    @MainActor
    func testAGameInQuartersGetsAQuarterPage() throws {
        let write = ProcessInfo.processInfo.environment["HOOPWISE_RENDER_STATS"] == "1"
        var s = session()
        var g = bigGame(in: s, side: 5, bench: 2)
        g.periods = GamePeriods(mode: .time, minutes: 8)
        g.events = g.events?.enumerated().map { i, e in var e = e; e.period = i % 4 + 1; return e }
        s.games = [g]

        func facts(byQuarter: Bool, chinese: Bool = false) -> GameStatsSheetFacts {
            GameStatsSheetFacts.make(games: [g], session: s, name: { pid in
                let n = Int(pid.uuidString.suffix(4)) ?? 0
                return (chinese ? self.chineseNames : self.givenNames)[(n % 10 + (n > 10 ? 4 : 0)) % 10]
            }, byQuarter: byQuarter, chinese: chinese)
        }
        let f = facts(byQuarter: true)
        let split = try XCTUnwrap(f.split)
        XCTAssertEqual(split.quarters.map(\.number), [1, 2, 3, 4])
        for team in split.teams {
            XCTAssertEqual(team.byQuarter.reduce(0, +), team.total, "the quarters add up to the score")
            XCTAssertEqual(team.players.count, 7, "every player of the team, in every quarter")
        }
        XCTAssertEqual(GameStatsSheetDocument.pages(f).count, 2)
        let data = GameStatsSheetDocument.pdf(f)
        let document = try XCTUnwrap(CGPDFDocument(CGDataProvider(data: data as CFData)!))
        XCTAssertEqual(document.numberOfPages, 2)
        let image = try XCTUnwrap(GameStatsSheetDocument.image(f, scale: 2))
        XCTAssertEqual(image.size.height, GameStatsSheetPage.size.height * 2 + 1, accuracy: 1)

        XCTAssertNil(facts(byQuarter: false).split)
        XCTAssertEqual(GameStatsSheetDocument.pages(facts(byQuarter: false)).count, 1)

        if write {
            let folder = FileManager.default.temporaryDirectory.appendingPathComponent("game-stats-quarters", isDirectory: true)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try image.pngData()?.write(to: folder.appendingPathComponent("quarters-en.png"))
            try GameStatsSheetDocument.image(facts(byQuarter: true, chinese: true), scale: 2)?.pngData()?
                .write(to: folder.appendingPathComponent("quarters-zh.png"))
            try data.write(to: folder.appendingPathComponent("quarters-en.pdf"))
            print("GAME STATS SAMPLES: \(folder.path)")
        }
    }

}
