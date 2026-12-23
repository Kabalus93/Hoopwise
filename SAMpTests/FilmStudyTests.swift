import XCTest
import SwiftData
@testable import Hoopwise

/// Film Study, step 1 (10 Dec 2026): films named in Photos, the clips cut from
/// them, and filing — a linked clip on a play, a drill or a studied player,
/// written through the writers those places already have.
@MainActor
final class FilmStudyTests: XCTestCase {
    private func photo(_ local: String, cloud: String? = nil) -> VaultPhoto {
        VaultPhoto(localId: local, cloudId: cloud, addedAt: Date(timeIntervalSince1970: 1_700_000_000))
    }

    private let made = Date(timeIntervalSince1970: 1_765_000_000)

    private func cleanManager() -> SwiftDataManager {
        let clean = SwiftDataManager.inMemoryForTesting()
        clean.loadFilms()
        for film in clean.studyFilms { clean.deleteFilm(film.id) }
        clean.loadPlayerStudy()
        for player in clean.studyPlayers { clean.deleteStudyPlayer(player.id) }
        clean.loadPlayFootage()
        return clean
    }

    private func rows(_ manager: SwiftDataManager) throws -> [SDDrillMedia] {
        let kind = FilmStudy.kind
        return try manager.modelContext.fetch(FetchDescriptor<SDDrillMedia>(predicate: #Predicate { $0.kindRaw == kind }))
    }

    // MARK: The record

    func testAFilmRoundTripsThroughItsCaption() throws {
        let film = StudyFilm(media: photo("f", cloud: "F"), title: "vs Riverside", kind: .game, duration: 2530,
                             cuts: [FilmCut(name: "Short roll", start: 1084.2, end: 1091,
                                            tags: [FilmTag(kind: .play, ref: "starter:horns", label: "Horns Flare")],
                                            result: .make, createdAt: made)],
                             createdAt: made)
        let caption = try XCTUnwrap(FilmStudy.caption(film))
        XCTAssertTrue(caption.hasPrefix(FilmStudy.prefix))
        XCTAssertEqual(FilmStudy.decode(caption: caption), film)
        XCTAssertNil(FilmStudy.decode(caption: PlayerStudy.caption(StudyPlayer(name: "X"))), "a studied player is not a film")
        XCTAssertNil(FilmStudy.decode(caption: nil))
    }

    func testARecordWithFewerKeysStillReads() throws {
        let json = #"{"id":"0A6A11E5-0000-4000-8000-0000000000F1","media":{"id":"0A6A11E5-0000-4000-8000-0000000000F2","localId":"x","addedAt":0},"cuts":[{"start":1,"end":2,"tags":[{"kind":"future","ref":"r","label":"?"}],"result":"dunk"}],"later":true}"#
        let film = try XCTUnwrap(FilmStudy.decode(caption: FilmStudy.prefix + Data(json.utf8).base64EncodedString()))
        XCTAssertEqual(film.kind, .game)
        XCTAssertEqual(film.title, "")
        XCTAssertEqual(film.cuts.count, 1)
        XCTAssertTrue(film.cuts[0].tags.isEmpty, "a tag this build does not know drops, the cut stays")
        XCTAssertNil(film.cuts[0].result, "an unknown result is none")
    }

    // MARK: The arithmetic

    func testACutIsPutInOrderInsideTheFilmAndNeedsTwoFrames() throws {
        let a = try XCTUnwrap(FilmStudy.cut(start: 12, end: 4, duration: 60))
        XCTAssertEqual(a.start, 4); XCTAssertEqual(a.end, 12)
        let b = try XCTUnwrap(FilmStudy.cut(start: -3, end: 90, duration: 60))
        XCTAssertEqual(b.start, 0); XCTAssertEqual(b.end, 60)
        XCTAssertNil(FilmStudy.cut(start: 5, end: 5.01, duration: 60))
        XCTAssertNil(FilmStudy.cut(start: .nan, end: 4, duration: 60))
        XCTAssertNotNil(FilmStudy.cut(start: 0, end: 60, duration: 60), "the whole film is a cut too")
    }

    func testTagChangesAndOnePlaceOnlyOnce() {
        let play = FilmTag(kind: .play, ref: "created:1765000000000", label: "Horns")
        let samePlay = FilmTag(kind: .play, ref: "created:1765000000001", label: "Horns")
        let athlete = FilmTag(kind: .athlete, ref: UUID().uuidString, label: "Liú Chén")
        XCTAssertTrue(play.sameTarget(as: samePlay), "a play's key within a millisecond is the same play")
        XCTAssertEqual(FilmStudy.adding(samePlay, to: [play]).count, 1)
        let change = FilmStudy.changes(from: [play], to: [athlete])
        XCTAssertEqual(change.added.map(\.kind), [.athlete])
        XCTAssertEqual(change.removed.map(\.kind), [.play])
        XCTAssertTrue(change.kept.isEmpty)
        XCTAssertFalse(athlete.isLinked, "an athlete gets a copy, not a linked clip")
    }

    func testTheFiledClipFollowsTheCutAndKeepsWhatWasMarkedThere() {
        let film = StudyFilm(media: photo("f"), title: "Film")
        var cut = FilmCut(name: "Short roll", start: 10, end: 14)
        var clip = cut.clip(of: film)
        XCTAssertEqual(clip.id, cut.id)
        XCTAssertEqual(clip.trim, ClipTrim(start: 10, end: 14))
        XCTAssertEqual(clip.note, "Short roll")
        // Filed, then a moment marked on the play's page.
        var list = FilmStudy.upsert(clip, previousName: nil, in: [])
        list[0].moments = [ClipMoment(name: "Pocket pass", time: 12)]
        // The cut is changed.
        cut.end = 15
        cut.name = "Short roll, early"
        clip = cut.clip(of: film)
        list = FilmStudy.upsert(clip, previousName: "Short roll", in: list)
        XCTAssertEqual(list.count, 1)
        XCTAssertEqual(list[0].trim, ClipTrim(start: 10, end: 15))
        XCTAssertEqual(list[0].note, "Short roll, early", "the note followed the name")
        XCTAssertEqual(list[0].moments?.first?.name, "Pocket pass", "moments marked there stay")
        // A note written on the page is the coach's: a rename leaves it.
        list[0].note = "Watch the tag man"
        list = FilmStudy.upsert(cut.clip(of: film), previousName: "Short roll, early", in: list)
        XCTAssertEqual(list[0].note, "Watch the tag man")
        XCTAssertTrue(FilmStudy.removing(cut: cut.id, from: list).isEmpty)
    }

    func testTwoCutsOfOneFilmAreTwoClipsOfAPlay() {
        let film = StudyFilm(media: photo("f", cloud: "F"), title: "Film")
        let first = FilmCut(start: 1, end: 3).clip(of: film)
        let second = FilmCut(start: 8, end: 11).clip(of: film)
        let merged = PlayFootage.merged([PlayFootageRecord(key: "starter:horns", clips: [first, second])])
        XCTAssertEqual(merged.count, 2, "the same film, two parts of it")
        let again = PlayFootage.merged([PlayFootageRecord(key: "starter:horns", clips: [first]),
                                        PlayFootageRecord(key: "starter:horns", clips: [first])])
        XCTAssertEqual(again.count, 1, "the same clip from two rows is still one")
    }

    func testRecentAndCountsAcrossFilms() {
        let athlete = UUID().uuidString
        let a = StudyFilm(media: photo("a"), title: "A", cuts: [
            FilmCut(start: 0, end: 1, tags: [FilmTag(kind: .athlete, ref: athlete, label: "L")], createdAt: made),
        ], createdAt: made)
        let b = StudyFilm(media: photo("b"), title: "B", cuts: [
            FilmCut(start: 0, end: 1, tags: [FilmTag(kind: .athlete, ref: athlete, label: "L")], createdAt: made.addingTimeInterval(60)),
            FilmCut(start: 2, end: 3, createdAt: made.addingTimeInterval(30)),
        ], createdAt: made.addingTimeInterval(10))
        XCTAssertEqual(FilmStudy.counts(of: .athlete, in: [a, b])[athlete], 2)
        XCTAssertEqual(FilmStudy.recent([a, b]).map(\.film.title), ["B", "B", "A"], "newest cut first")
        XCTAssertEqual(FilmStudy.listed([a, b]).map(\.title), ["B", "A"], "newest film first")
    }

    func testLabels() {
        XCTAssertEqual(FilmStudy.length(2530), "42:10")
        XCTAssertEqual(FilmStudy.length(3725), "1:02:05")
        XCTAssertEqual(FilmStudy.label(759.0), "12:39.0")
        XCTAssertEqual(FilmStudy.defaultName(after: [FilmCut(start: 0, end: 1)], chinese: false), "Clip 2")
    }

    // MARK: The store and filing

    func testAFilmIsOneRowWithNoDrillWrittenByItsWriter() throws {
        let manager = cleanManager()
        let film = StudyFilm(media: photo("f"), title: "Practice", kind: .practice, duration: 300, createdAt: made)
        manager.addFilm(film)
        XCTAssertEqual(try rows(manager).count, 1)
        XCTAssertNil(try rows(manager).first?.drill, "no drill — no older screen lists it")
        manager.setFilm(film.id) { $0.title = "Tuesday practice"; $0.id = UUID() }
        XCTAssertEqual(manager.studyFilm(film.id)?.title, "Tuesday practice", "a change keeps the film's identity")
        manager.deleteFilm(film.id)
        XCTAssertTrue(try rows(manager).isEmpty)
        XCTAssertTrue(manager.studyFilms.isEmpty)
    }

    func testSavingACutFilesItOnAPlayAndAStudiedPlayerAndMovesItWithItsTags() throws {
        let manager = cleanManager()
        var player = StudyPlayer(name: "Demo Guard")
        player = PlayerStudy.adding(aspect: "Jump shot", skill: "shooting", to: player)
        manager.addStudyPlayer(player)
        let aspect = try XCTUnwrap(manager.studyPlayer(player.id)?.aspects.first)
        let film = StudyFilm(media: photo("f", cloud: "F"), title: "Game", duration: 600, createdAt: made)
        manager.addFilm(film)
        let play = FilmTag(kind: .play, ref: "starter:test-horns", label: "Horns")
        let study = FilmTag(kind: .study, ref: player.id.uuidString, aspect: aspect.id, label: "Demo Guard · Jump shot")
        var cut = FilmCut(name: "Pull-up", start: 30, end: 36, tags: [play, study])
        manager.saveCut(cut, in: film.id)

        XCTAssertEqual(manager.studyFilm(film.id)?.cuts.map(\.name), ["Pull-up"])
        let onPlay = manager.playClips(play.ref)
        XCTAssertEqual(onPlay.map(\.id), [cut.id])
        XCTAssertEqual(onPlay.first?.trim, ClipTrim(start: 30, end: 36))
        XCTAssertEqual(manager.studyClips(player: player.id, aspect: aspect.id).map(\.id), [cut.id])

        // The cut changes and loses the play.
        cut.end = 38
        cut.tags = [study]
        manager.saveCut(cut, in: film.id)
        XCTAssertTrue(manager.playClips(play.ref).isEmpty, "the play lost its tag, so its clip")
        XCTAssertEqual(manager.studyClips(player: player.id, aspect: aspect.id).first?.trim, ClipTrim(start: 30, end: 38))

        // Deleting the cut takes it out of the studied player too.
        manager.deleteCut(cut.id, in: film.id)
        XCTAssertTrue(manager.studyClips(player: player.id, aspect: aspect.id).isEmpty)
        XCTAssertEqual(manager.studyFilm(film.id)?.cuts.count, 0)

        manager.deleteFilm(film.id)
        manager.deleteStudyPlayer(player.id)
        manager.setPlayClips(play.ref) { $0 = [] }
    }
}

extension FilmStudyTests {
    func testLibraryGroupsAnglesButKeepsIndependentRecordings() {
        let session = UUID()
        let info = GameFilmInfo(sessionId: session, start: made)
        let a = StudyFilm(media: photo("A"), title: "Game", game: info)
        let b = StudyFilm(media: photo("B"), title: "Game", game: info)
        let independent = StudyFilm(media: photo("C"), title: "Game", createdAt: made.addingTimeInterval(-60))
        let groups = FilmLibraryGroup.grouped([independent, b, a], sessions: [])
        XCTAssertEqual(groups.map(\.id), [session, independent.id])
        XCTAssertEqual(Set(groups.first?.films.map(\.id) ?? []), Set([a.id, b.id]))
    }

    func testEditedReelSurvivesReopeningAndChangesToSources() throws {
        let data = cleanManager()
        data.loadReels()
        let player = UUID()
        let first = UUID()
        let other = UUID()
        let cut = FilmCut(name: "Drive", start: 2, end: 7, players: [player])
        let source = StudyFilm(media: photo("game-a"), title: "Game", duration: 30, cuts: [cut],
                               game: GameFilmInfo(sessionId: first, start: made))
        data.addFilm(source)
        data.addFilm(StudyFilm(media: photo("game-b"), title: "Game", duration: 30, cuts: [cut],
                               game: GameFilmInfo(sessionId: other, start: made)))
        let id = try XCTUnwrap(data.makeSessionReel(session: first, chinese: false))
        data.setReel(id) { $0.clips[0].speed = 0.5 }
        data.loadReels()
        XCTAssertEqual(data.makeSessionReel(session: first, chinese: true), id)
        XCTAssertNotEqual(try XCTUnwrap(data.makeSessionReel(session: other, chinese: false)), id)
        data.setFilm(source.id) { $0.cuts[0].end = 8 }
        let revised = try XCTUnwrap(data.makeSessionReel(session: first, chinese: false))
        XCTAssertNotEqual(revised, id)
        XCTAssertEqual(data.studyReel(revised)?.clips.first?.end, 8)
        XCTAssertEqual(data.studyReel(id)?.clips.first?.speed, 0.5)
        XCTAssertEqual(data.studyReel(id)?.clips.first?.end, 7)
    }
}
