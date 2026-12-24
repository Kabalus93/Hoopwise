import XCTest
@testable import Hoopwise

/// The clip card's player bubbles (19 Dec 2026, Luther: a basket of 1, 2 or 3,
/// an assist or a highlight move for a player marked present): one act a
/// player, the name said for it, and a credited clip as that player's play.
@MainActor
final class FilmCreditsTests: XCTestCase {
    private let a = UUID(), b = UUID(), c = UUID()
    private let session = UUID()
    private let start = Date(timeIntervalSince1970: 1_800_000_000)
    private func who(_ id: UUID) -> String { id == a ? "Chén" : id == b ? "Wú" : "Lǐ" }

    func testOneActAPlayerAndTheSameAgainTakesItOff() {
        var credits = FilmCredits.toggled([], player: a, act: .two)
        credits = FilmCredits.toggled(credits, player: b, act: .assist)
        XCTAssertEqual(FilmCredits.act(of: a, in: credits), .two)
        credits = FilmCredits.toggled(credits, player: a, act: .three)
        XCTAssertEqual(credits.count, 2, "another act replaces the first")
        XCTAssertEqual(FilmCredits.act(of: a, in: credits), .three)
        credits = FilmCredits.toggled(credits, player: a, act: .three)
        XCTAssertNil(FilmCredits.act(of: a, in: credits), "the same act again takes it off")
        XCTAssertEqual(credits.count, 1)
    }

    func testTheNameSaysBasketsThenAssistsThenMoves() {
        let credits = [FilmCredit(player: c, act: .move), FilmCredit(player: b, act: .assist), FilmCredit(player: a, act: .two)]
        XCTAssertEqual(FilmCredits.name(credits, chinese: false, name: who), "Chén 2 pts · ast Wú · Lǐ move")
        XCTAssertEqual(FilmCredits.name([FilmCredit(player: a, act: .one)], chinese: false, name: who), "Chén 1 pt")
        XCTAssertEqual(FilmCredits.name([FilmCredit(player: a, act: .three)], chinese: true, name: who), "Chén 得3分")
        XCTAssertEqual(FilmCredits.result(credits), .make)
        XCTAssertNil(FilmCredits.result([FilmCredit(player: b, act: .assist)]))
    }

    func testTheCutCarriesItsPlayersAndRoundTrips() throws {
        let cut = FilmCredits.applied([FilmCredit(player: a, act: .two), FilmCredit(player: b, act: .assist)],
                                      to: FilmCut(name: "x", start: 10, end: 16))
        XCTAssertEqual(cut.players, [a, b])
        let back = try JSONDecoder().decode(FilmCut.self, from: JSONEncoder().encode(cut))
        XCTAssertEqual(back.credits, cut.credits)
        XCTAssertNil(FilmCredits.applied([], to: cut).players, "no credits, no players")
        var auto = FilmCut(start: 0, end: 5, players: [c], auto: true)
        auto = FilmCredits.applied([FilmCredit(player: a, act: .move)], to: auto)
        XCTAssertEqual(auto.players, [c], "a highlight the app made keeps its stats' players")
        let old = try JSONDecoder().decode(FilmCut.self, from: Data(#"{"start":1,"end":2}"#.utf8))
        XCTAssertNil(old.credits, "an older clip reads with none")
    }

    func testTheBubblesAreWhoWasThereThenWhoPlayed() {
        XCTAssertEqual(FilmCredits.people(present: [b], expected: [a, b], onTeams: [c, b]), [b, c])
        XCTAssertEqual(FilmCredits.people(present: [], expected: [a, b], onTeams: []), [a, b], "no roll call: everyone expected")
    }

    func testACreditedClipIsThatPlayersPlayAndInTheReel() {
        let info = GameFilmInfo(sessionId: session, start: start, angle: GameCameraAngle(mount: .gimbal, confirmed: true))
        var film = StudyFilm(media: VaultPhoto(localId: UUID().uuidString, cloudId: nil, addedAt: start),
                             title: "Game film", kind: .game, duration: 120, game: info)
        let credited = FilmCredits.applied([FilmCredit(player: a, act: .three)], to: FilmCut(name: "Chén 3 pts", start: 20, end: 28))
        film.cuts = [credited, FilmCut(name: "Clip 2", start: 40, end: 45)]
        let plays = GameAngles.plays([film])
        XCTAssertEqual(plays.count, 1, "an uncredited hand clip is not a highlight")
        XCTAssertEqual(plays[0].key, credited.id.uuidString)
        XCTAssertEqual(GameAngles.plays(of: a, in: plays).count, 1)
        XCTAssertTrue(GameAngles.plays(of: b, in: plays).isEmpty)
        let reel = GameAngles.reel([film], games: [], replays: false)
        XCTAssertEqual(reel.map(\.cut.id), [credited.id])

        // Another camera's clip of the same moment does not join the coach's.
        let other = GameFilmInfo(sessionId: session, start: start, angle: GameCameraAngle(mount: .tripod, confirmed: true))
        var corner = StudyFilm(media: VaultPhoto(localId: UUID().uuidString, cloudId: nil, addedAt: start),
                               title: "Corner", kind: .game, duration: 120, game: other)
        corner.cuts = [FilmCut(start: 20, end: 28, event: "k", players: [b], auto: true)]
        let both = GameAngles.plays([film, corner])
        XCTAssertEqual(both.count, 2)
        XCTAssertEqual(both.first { $0.key == credited.id.uuidString }?.angles.count, 1)
    }
}

extension FilmCreditsTests {
    func testReviewAndHighlightCanShareFootageWithoutSharingCredits() throws {
        let highlight = FilmCredits.applied([FilmCredit(player: a, act: .two)], to: FilmCut(start: 10, end: 15))
        let review = FilmReview(player: b, kind: .improve, note: "Box out before chasing the rebound")
        let cut = review.cut(start: 10, end: 15, playerName: "Wu", chinese: false, updating: highlight)
        XCTAssertNotEqual(cut.id, highlight.id)
        XCTAssertNil(cut.players)
        let film = StudyFilm(media: VaultPhoto(localId: "review", cloudId: nil, addedAt: start), title: "Game",
                             duration: 60, cuts: [highlight, cut], game: GameFilmInfo(sessionId: session, start: start))
        let restored = try XCTUnwrap(FilmStudy.decode(caption: FilmStudy.caption(film)))
        XCTAssertEqual(restored.cut(cut.id)?.review, review)
        XCTAssertNil(restored.cut(highlight.id)?.review)
        XCTAssertEqual(GameAngles.reel([restored], games: [], replays: false).map(\.cut.id), [highlight.id])
        XCTAssertTrue(GameAngles.plays(of: b, in: GameAngles.plays([restored])).isEmpty)
        XCTAssertTrue(FilmDeskFind(query: "box out", player: b).matches(cut, name: cut.name))
        XCTAssertFalse(FilmDeskFind(player: a).matches(cut, name: cut.name))
        var discussed = review
        discussed.discussedAt = start
        let changed = discussed.cut(start: 9, end: 16, playerName: "Wu", chinese: true, updating: cut)
        XCTAssertEqual(changed.id, cut.id)
        XCTAssertEqual(changed.review?.discussedAt, start)
    }
}

extension FilmCreditsTests {
    func testOnePointAcrossSessionsKeepsItsEvidenceSeparateFromHighlights() throws {
        let media = VaultPhoto(localId: "review", cloudId: nil, addedAt: start)
        let note = FilmReview(player: b, kind: .observation, note: "Check the weak side", discussedAt: start)
        let original = note.cut(start: 0, end: 4, playerName: "Wu", chinese: false)
        let first = StudyFilm(media: media, title: "Game 1", duration: 60, cuts: [original], game: GameFilmInfo(sessionId: session, start: start))
        let point = try XCTUnwrap(ReviewTopic.list([first]).first)
        let next = point.attachment.cut(start: 15, end: 20, playerName: "Wu", chinese: false)
        let similar = note.cut(start: 30, end: 36, playerName: "Wu", chinese: false)
        let second = StudyFilm(media: media, title: "Game 2", duration: 60, cuts: [next, similar], game: GameFilmInfo(sessionId: UUID(), start: start.addingTimeInterval(3600)))
        let films = [first, try XCTUnwrap(FilmStudy.decode(caption: FilmStudy.caption(second)))]
        let points = ReviewTopic.list(films, player: b)
        XCTAssertEqual(points.count, 2, "Identical wording alone must not combine observations")
        let updated = try XCTUnwrap(points.first { $0.id == original.id })
        XCTAssertEqual(updated.clips.map(\.id), [next.id, original.id])
        XCTAssertNil(updated.review.discussedAt)
        XCTAssertEqual(ReviewTopic.list(films, session: session).first?.clips.count, 1)
        XCTAssertTrue(ReviewTopic.list(films, player: a).isEmpty)
        XCTAssertEqual(ReviewTopic.list([second]).first { $0.id == original.id }?.review.note, note.note)
        XCTAssertTrue(GameAngles.plays(films).isEmpty)
    }

    func testPreviewOnlyFetchesTheRecordingsTouchedByTheCut() {
        let parts = [95.0, 608, 276, 345].map {
            FilmSourcePart(source: UUID(), media: VaultPhoto(localId: UUID().uuidString, cloudId: nil, addedAt: start), duration: $0)
        }
        let third = FilmPreviews.sources(parts, start: 703, end: 710)
        XCTAssertEqual(third.offset, 703)
        XCTAssertEqual(third.parts, [parts[2]])
        XCTAssertEqual(FilmPreviews.sources(parts, start: 93, end: 97).parts, Array(parts.prefix(2)))
        XCTAssertEqual(FilmPreviews.sources(parts, start: 0, end: 95).parts, [parts[0]])
    }
}
