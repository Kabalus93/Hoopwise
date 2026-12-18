import XCTest
@testable import Hoopwise

/// Taking media back out (18 Dec 2026): several at once, moved to another
/// athlete, highlights with their stats kept unless asked, and Undo for all
/// of it. Nothing here touches Photos.
@MainActor
final class MediaRemovalTests: XCTestCase {
    private let start = Date(timeIntervalSince1970: 1_800_000_000)

    private func photo(_ id: String, session: UUID? = nil, minutes: Double = 0) -> VaultPhoto {
        VaultPhoto(localId: id, cloudId: nil, addedAt: start, takenAt: start.addingTimeInterval(minutes * 60), sessionId: session)
    }

    // MARK: Pure

    func testClipsComeBackWhereTheyWere() {
        let a = SessionClip(media: photo("a")), b = SessionClip(media: photo("b")), c = SessionClip(media: photo("c"))
        let (kept, removed) = MediaRemoval.removing(clips: [b.id], from: [a, b, c])
        XCTAssertEqual(kept.map(\.id), [a.id, c.id])
        XCTAssertEqual(MediaRemoval.restoring(clips: removed, into: kept).map(\.id), [a.id, b.id, c.id])
        XCTAssertEqual(MediaRemoval.restoring(clips: removed, into: [a, b, c]).count, 3, "never doubled")
    }

    func testTheVaultGroupsBySessionThenByHand() {
        let early = UUID(), late = UUID()
        let dates = [early: start, late: start.addingTimeInterval(86_400)]
        let vault = [photo("h"), photo("e", session: early), photo("l1", session: late), photo("l2", session: late),
                     photo("gone", session: UUID())]
        let groups = MediaRemoval.groups(vault) { dates[$0] }
        XCTAssertEqual(groups.map(\.sessionId), [late, early, nil], "newest session first, then by hand")
        XCTAssertEqual(groups.last?.entries.map(\.localId).sorted(), ["gone", "h"], "a session no longer there counts as by hand")
    }

    func testMovingGivesTheOtherAthleteANewEntryWithoutTheFace() {
        var entry = photo("x")
        entry.face = VaultFace(rect: CGRect(x: 0, y: 0, width: 0.2, height: 0.2), pixels: 300)
        let added = MediaRemoval.adding([entry], to: [])
        XCTAssertEqual(added.count, 1)
        XCTAssertNotEqual(added[0].id, entry.id)
        XCTAssertNil(added[0].face, "a face found for one athlete is not the next one's")
        XCTAssertEqual(MediaRemoval.adding([entry], to: added).count, 1, "an athlete who has it gets nothing")
    }

    func testTheQuestionSaysWhatGoes() {
        let s = UUID()
        XCTAssertEqual(MediaRemoval.describe([.vault(student: s, entry: UUID()), .vault(student: s, entry: UUID())], chinese: false),
                       "2 photos and videos")
        XCTAssertEqual(MediaRemoval.describe([.highlight(session: s, key: "k")], chinese: false), "1 highlight")
        XCTAssertEqual(MediaRemoval.describe([.highlight(session: s, key: "k"), .vault(student: s, entry: UUID())], chinese: false),
                       "2 items")
    }

    // MARK: The store

    func testSeveralAtOnceAndUndo() {
        let dm = SwiftDataManager.inMemoryForTesting()
        let kid = Student(name: "Maya Chen")
        dm.addStudent(kid)
        let session = UUID()
        dm.addToVaults([photo("a", session: session), photo("b", session: session), photo("c")], studentIds: [kid.id])
        let vault = dm.students.first { $0.id == kid.id }!.mediaAssets.vault
        let fromSession = Set(vault.filter { $0.sessionId == session }.map { MediaPick.vault(student: kid.id, entry: $0.id) })

        let undo = dm.remove(fromSession)
        XCTAssertEqual(dm.students.first { $0.id == kid.id }?.mediaAssets.vault.map(\.localId), ["c"])
        dm.undo(undo)
        XCTAssertEqual(dm.students.first { $0.id == kid.id }?.mediaAssets.vault.map(\.localId).sorted(), ["a", "b", "c"])
        XCTAssertEqual(Set(dm.students.first { $0.id == kid.id }!.mediaAssets.vault.map(\.id)), Set(vault.map(\.id)),
                       "the same entries come back")
    }

    func testMovingToAnotherAthleteAndBack() {
        let dm = SwiftDataManager.inMemoryForTesting()
        let wrong = Student(name: "Leo Martin"), right = Student(name: "Maya Chen")
        dm.addStudent(wrong); dm.addStudent(right)
        dm.addToVaults([photo("a"), photo("b")], studentIds: [wrong.id])
        let a = dm.students.first { $0.id == wrong.id }!.mediaAssets.vault.first { $0.localId == "a" }!

        let undo = dm.moveVaultEntries([a.id], from: wrong.id, to: [right.id])
        XCTAssertEqual(dm.students.first { $0.id == wrong.id }?.mediaAssets.vault.map(\.localId), ["b"])
        XCTAssertEqual(dm.students.first { $0.id == right.id }?.mediaAssets.vault.map(\.localId), ["a"])

        dm.undo(undo)
        XCTAssertEqual(dm.students.first { $0.id == wrong.id }?.mediaAssets.vault.map(\.localId).sorted(), ["a", "b"])
        XCTAssertEqual(dm.students.first { $0.id == right.id }?.mediaAssets.vault.count, 0)
    }

    func testAHighlightGoesAndItsStatStaysUnlessAsked() throws {
        let dm = SwiftDataManager.inMemoryForTesting()
        let blue = UUID(), white = UUID(), scorer = UUID(), other = UUID()
        let session = SessionEvent(title: "Class", date: start, startTime: start, endTime: start.addingTimeInterval(5400))
        dm.addSessionEvent(session)
        var game = SessionGame(sessionId: session.id, gameType: .twoTeam,
                               teams: [GameTeam(id: blue, name: "Blue", colorHex: "#2F6FED", playerIds: [scorer]),
                                       GameTeam(id: white, name: "White", colorHex: "#FFFFFF", playerIds: [other])],
                               status: .inProgress)
        game.activeTeamIds = [blue, white]
        for (seconds, player, team) in [(60.0, scorer, blue), (300.0, other, white)] {
            var basket = GameStatAction(playerId: player, teamId: team, kind: .points(2))
            basket.at = start.addingTimeInterval(seconds)
            basket.apply(to: &game)
            game.events = (game.events ?? []) + [basket]
        }
        dm.appendSessionGame(toSessionId: session.id, game: game)
        dm.fileGameFilm(media: photo("film"), sessionId: session.id, start: start, duration: 600,
                        angle: GameCameraAngle(), offset: 0, settings: GameFilmSettings())
        let plays = dm.gamePlays(ofSession: session.id)
        XCTAssertEqual(plays.count, 2)
        let first = try XCTUnwrap(plays.first { $0.players.contains(scorer) })
        XCTAssertEqual(dm.highlightStats(keys: [first.key], session: session.id).count, 1)

        // Default: the clip goes, the stat stays — and does not come back by itself.
        let kept = dm.remove([.highlight(session: session.id, key: first.key)])
        XCTAssertEqual(dm.gamePlays(ofSession: session.id).count, 1)
        XCTAssertEqual(dm.sessionEvents.first { $0.id == session.id }?.games.first?.events?.count, 2, "the stat stays")
        for film in dm.gameAngles(ofSession: session.id) { dm.reconcileHighlights(film: film.id) }
        XCTAssertEqual(dm.gamePlays(ofSession: session.id).count, 1, "a removed highlight is not cut again")
        dm.undo(kept)
        XCTAssertEqual(dm.gamePlays(ofSession: session.id).count, 2, "Undo brings the clip back")

        // Asked: the stat goes too, and Undo puts the game back.
        let before = dm.sessionEvents.first { $0.id == session.id }!.games.first!
        let both = dm.remove([.highlight(session: session.id, key: first.key)], alsoStats: true)
        let after = dm.sessionEvents.first { $0.id == session.id }!.games.first!
        XCTAssertEqual(after.events?.count, 1)
        XCTAssertEqual(after.teamScores[blue] ?? 0, 0, "the basket is taken back from the score")
        XCTAssertEqual(dm.gamePlays(ofSession: session.id).count, 1)
        dm.undo(both)
        let restored = dm.sessionEvents.first { $0.id == session.id }!.games.first!
        XCTAssertEqual(restored.events?.count, before.events?.count)
        XCTAssertEqual(restored.teamScores[blue], before.teamScores[blue])
        XCTAssertEqual(dm.gamePlays(ofSession: session.id).count, 2)

        // A second camera: a play is taken out of every angle and Undo puts
        // it back in every angle.
        dm.fileGameFilm(media: photo("corner"), sessionId: session.id, start: start, duration: 600,
                        angle: GameCameraAngle(mount: .tripod, place: .corner), offset: 0, settings: GameFilmSettings())
        XCTAssertEqual(dm.gameAngles(ofSession: session.id).count, 2)
        let shared = try XCTUnwrap(dm.gamePlays(ofSession: session.id).first { $0.players.contains(scorer) })
        XCTAssertEqual(shared.angles.count, 2)
        let both2 = dm.remove(Set(dm.gamePlays(ofSession: session.id).map { MediaPick.highlight(session: session.id, key: $0.key) }))
        XCTAssertEqual(dm.gamePlays(ofSession: session.id).count, 0)
        dm.undo(both2)
        XCTAssertEqual(dm.gamePlays(ofSession: session.id).count, 2)
        XCTAssertEqual(dm.gamePlays(ofSession: session.id).first { $0.key == shared.key }?.angles.count, 2)
    }
}
