import XCTest
@testable import Hoopwise

/// The games dashboard's sentences (GameStory, 28 Nov 2026) and the coach's
/// arrangement of it.
final class GameStoryTests: XCTestCase {

    private func id(_ n: Int) -> UUID { UUID(uuidString: String(format: "00000000-0000-0000-0000-%012d", n))! }
    private func name(_ id: UUID) -> String { "P" + String(id.uuidString.suffix(2)) }
    private let noChemistry = GameChemistry.summary(sessions: [])

    private func games(_ n: Int) -> [GameImpact.TeamGame] {
        (0..<n).map { GameImpact.TeamGame(date: Date(timeIntervalSince1970: Double($0) * 86_400), sessionId: id(500 + $0),
                                          a: [id(1), id(2)], b: [id(3), id(4)], margin: 2) }
    }

    private func report(impact: [GameImpact.PlayerImpact] = [], pairs: [GameImpact.Pair] = [],
                        watch: GameImpact.Watch = .init(), games count: Int = 8) -> GameImpact.Report {
        GameImpact.Report(games: games(count), ratings: [:], impact: impact, pairs: pairs, transfer: [],
                          mismatches: [], watch: watch)
    }

    private func take(_ report: GameImpact.Report, shooting: [GameStatsReport.ShootingLine] = [],
                      hidden: Set<GameDashboardSection> = [], chinese: Bool = false) -> [GameStory.Takeaway] {
        GameStory.takeaways(report: report, shooting: shooting, chemistry: noChemistry, hidden: hidden,
                            chinese: chinese, name: name)
    }

    func testTheHeadlineIsTheRecordNotTheModelsNumber() {
        let top = GameImpact.PlayerImpact(playerId: id(1), games: 7, wins: 6, losses: 1, margin: 1.5, worth: 0.8)
        let all = take(report(impact: [top]))
        XCTAssertEqual(all.first?.headline, "P01's teams have won 6 of 7")
        XCTAssertEqual(all.first?.basis, "From 7 games")
        XCTAssertEqual(all.first?.trust, .early)
        XCTAssertEqual(all.first?.tone, .good)
        XCTAssertTrue(all.first?.meaning.contains("0.8 baskets a game") ?? false)
    }

    func testNothingIsSaidBeforeEnoughGames() {
        let top = GameImpact.PlayerImpact(playerId: id(1), games: 4, wins: 4, losses: 0, margin: 2, worth: 1.2)
        XCTAssertTrue(take(report(impact: [top], games: GameImpact.minimumGames - 1)).isEmpty)
    }

    func testAWinningRecordIsNeededToBeCalledAWinner() {
        // The model likes them, but their teams have lost more than won:
        // "has won 2 of 6" as good news would not be believed.
        let odd = GameImpact.PlayerImpact(playerId: id(1), games: 6, wins: 2, losses: 4, margin: -0.5, worth: 0.6)
        XCTAssertTrue(take(report(impact: [odd])).isEmpty)
    }

    func testALosingPairAndOnePlayerCarryingTheScoring() {
        let pair = GameImpact.Pair(first: id(1), second: id(2), games: 5, wins: 1, losses: 4, margin: -1.6)
        let watch = GameImpact.Watch(dependence: .init(top: id(3), topShare: 0.57, topTwoShare: 0.8, games: 9), quiet: [])
        let all = take(report(pairs: [pair], watch: watch))
        XCTAssertEqual(all.map(\.section), [.watch, .pairs])
        XCTAssertEqual(all[0].headline, "P03 makes 57% of all the baskets")
        XCTAssertEqual(all[1].headline, "P01 and P02 on the same team: 1 won, 4 lost in 5 games")
        XCTAssertEqual(all[1].tone, .concern)
    }

    func testDrawsAreNotLosses() {
        // One win, one heavy loss, two draws: not a pair that "loses together".
        let pair = GameImpact.Pair(first: id(1), second: id(2), games: 4, wins: 1, losses: 1, margin: -0.75)
        XCTAssertTrue(take(report(pairs: [pair])).isEmpty)
    }

    func testTrainingIsOnlyAFindingWhenThePrintedNumbersMove() {
        func transfer(_ before: Double, _ now: Double, _ axis: DrillAttribute = .defense,
                      _ metric: GameImpact.TransferMetric = .stocks) -> GameImpact.Transfer {
            GameImpact.Transfer(axis: axis, metric: metric, share: 0.3, classes: 2, before: before, now: now)
        }
        var r = report()
        r.transfer = [transfer(0.131, 0.134)]          // +2 %: no direction
        XCTAssertTrue(take(r).isEmpty)
        r.transfer = [transfer(0.13, 0.15)]
        XCTAssertTrue(take(r).first?.meaning.contains("0.13 in earlier games, 0.15 in the latest") ?? false)
        // From nothing to something is the biggest move, not the smallest.
        r.transfer = [transfer(1.0, 1.04, .shooting, .baskets), transfer(0, 0.3, .passing, .offAPass)]
        XCTAssertEqual(take(r).first?.id, "transfer.passing")
    }

    func testTheWordsFollowThePrintedPercentage() {
        let a = id(1), b = id(2)
        func chemistry(assisted: Int, of total: Int) -> GameChemistry.Summary {
            var game = SessionGame(sessionId: id(700), gameType: .twoTeam, teams: [], status: .completed)
            for i in 0..<total {
                game.baskets.append(GameBasket(scorerId: a, assisterId: i < assisted ? b : nil, points: 2, teamId: id(1000)))
            }
            return GameChemistry.summary(games: [game])
        }
        func meaning(_ assisted: Int) -> String {
            GameStory.takeaways(report: report(games: 0), shooting: [], chemistry: chemistry(assisted: assisted, of: 100),
                                chinese: false, name: name).first?.meaning ?? ""
        }
        XCTAssertTrue(meaning(27).hasPrefix("More baskets are self-created"))
        XCTAssertTrue(meaning(50).hasPrefix("About an even mix"))
        XCTAssertTrue(meaning(20).hasPrefix("Most baskets are self-created"))
    }

    func testTrustGrowsWithGames() {
        XCTAssertEqual(GameStory.Trust.from(games: 6), .early)
        XCTAssertEqual(GameStory.Trust.from(games: 10), .firming)
        XCTAssertEqual(GameStory.Trust.from(games: 20), .solid)
    }

    func testShootingNeedsTwentyShots() {
        let few = [GameStatsReport.ShootingLine(playerId: id(1), made: 4, attempts: 10, games: 2)]
        XCTAssertTrue(take(report(), shooting: few).isEmpty)
        let enough = [GameStatsReport.ShootingLine(playerId: id(1), made: 6, attempts: 15, games: 3),
                      GameStatsReport.ShootingLine(playerId: id(2), made: 6, attempts: 10, games: 3)]
        let all = take(report(), shooting: enough)
        XCTAssertEqual(all.first?.headline, "The group makes 48% of its shots")
        XCTAssertEqual(all.first?.players, [id(2), id(1)])
    }

    func testAHiddenSectionSaysNothing() {
        let watch = GameImpact.Watch(dependence: .init(top: id(3), topShare: 0.5, topTwoShare: 0.7, games: 9), quiet: [])
        XCTAssertTrue(take(report(watch: watch), hidden: [.watch]).isEmpty)
    }

    func testTheLeadTakesOneASectionFirst() {
        let top = GameImpact.PlayerImpact(playerId: id(1), games: 8, wins: 7, losses: 1, margin: 2, worth: 1.5)
        let low = GameImpact.PlayerImpact(playerId: id(2), games: 8, wins: 1, losses: 7, margin: -2, worth: -1.5)
        let best = GameImpact.Pair(first: id(1), second: id(3), games: 5, wins: 5, losses: 0, margin: 2)
        let watch = GameImpact.Watch(dependence: .init(top: id(3), topShare: 0.45, topTwoShare: 0.7, games: 9), quiet: [id(4)])
        let all = take(report(impact: [top, low], pairs: [best], watch: watch))
        let lead = GameStory.lead(all)
        XCTAssertEqual(lead.count, 3)
        XCTAssertEqual(Set(lead.map(\.section)).count, 3, "three different sections before any speaks twice")
        XCTAssertEqual(lead.first?.id, "impact.top.\(id(1))")
    }

    func testChineseSentences() {
        let top = GameImpact.PlayerImpact(playerId: id(1), games: 7, wins: 6, losses: 1, margin: 1.5, worth: 0.8)
        XCTAssertEqual(take(report(impact: [top]), chinese: true).first?.headline, "P01 所在的队 7 场赢了 6 场")
    }

    // MARK: The coach's arrangement

    func testOrderKeepsTheCoachsAndAddsWhatIsMissing() {
        let order = GameDashboardLayout.order(from: "shooting,impact,nonsense,shooting")
        XCTAssertEqual(Array(order.prefix(2)), [.shooting, .impact])
        XCTAssertEqual(Set(order), Set(GameDashboardSection.allCases))
        XCTAssertEqual(order.count, GameDashboardSection.allCases.count)
        XCTAssertEqual(GameDashboardLayout.order(from: ""), GameDashboardSection.allCases)
    }

    func testHiddenRoundTrips() {
        let raw = GameDashboardLayout.raw([.watch, .pairs] as Set)
        XCTAssertEqual(GameDashboardLayout.hidden(from: raw), [.watch, .pairs])
        XCTAssertEqual(GameDashboardLayout.raw([GameDashboardSection.shooting, .impact]), "shooting,impact")
    }
}
