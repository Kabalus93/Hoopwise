import AVFoundation
import XCTest
@testable import Hoopwise

/// Game film kept as a file (FilmFiles.swift), not in Photos.
@MainActor
final class FilmFilesTests: XCTestCase {
    func testRetirementRequiresLastReferenceGraceAndKnownMovie() throws {
        let start = Date(timeIntervalSince1970: 1_000_000)
        let media = VaultPhoto(localId: "test", cloudId: nil, addedAt: start)
        let name = FilmPreviews.url(media: media, start: 5, end: 9).lastPathComponent
        var state = ClipRetirement()
        state.observe([name, "../movie.mov", "unrelated.mov"], now: start)
        state.observe([], now: start)
        let day7 = start.addingTimeInterval(ClipRetirement.grace)
        XCTAssertTrue(state.eligible(now: day7.addingTimeInterval(-1), referenced: []).isEmpty)
        XCTAssertEqual(state.eligible(now: day7, referenced: []), [name])
        XCTAssertTrue(state.eligible(now: day7, referenced: [name]).isEmpty)
        state.observe([name], now: day7)
        XCTAssertTrue(state.removed.isEmpty)
        state.observe([], now: day7)
        let restored = try JSONDecoder().decode(ClipRetirement.self, from: JSONEncoder().encode(state))
        XCTAssertTrue(restored.eligible(now: day7, referenced: []).isEmpty)
    }

    func testOnlyValidTrimsAreStoredAndReferencesShareTheSameMovie() throws {
        let media = VaultPhoto(localId: "test", cloudId: nil, addedAt: Date())
        var clip = SessionClip(media: media)
        XCTAssertNil(FilmPreviews.url(clip))
        clip.trim = ClipTrim(start: 2, end: 1)
        XCTAssertNil(FilmPreviews.url(clip))
        clip.trim = ClipTrim(start: 1, end: 100)
        let file = try XCTUnwrap(FilmPreviews.url(clip))
        XCTAssertTrue(file.path.hasPrefix(FilmFiles.localRoot().path + "/Clips/"))
        let film = StudyFilm(media: media, title: "Test", cuts: [FilmCut(start: 1, end: 100)])
        let item = try XCTUnwrap(FilmEvidence.sessionClips([film]).first)
        XCTAssertEqual(FilmPreviews.url(item), file)
        clip.trim?.start = 1.5
        XCTAssertNotEqual(FilmPreviews.url(clip), file)
    }

    func testMovieCopyIsCompleteAndNeverOverwritesAnExistingClip() throws {
        let root = URL.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let source = root.appendingPathComponent("source.mov")
        let local = root.appendingPathComponent("Clips/cut.mov")
        XCTAssertFalse(FilmPreviews.copyMovie(from: source, to: local))
        XCTAssertFalse(FileManager.default.fileExists(atPath: local.path))
        let original = Data([1, 2, 3])
        try original.write(to: source)
        XCTAssertTrue(FilmPreviews.copyMovie(from: source, to: local))
        try Data([4]).write(to: source)
        XCTAssertTrue(FilmPreviews.copyMovie(from: source, to: local))
        XCTAssertEqual(try Data(contentsOf: local), original)
    }

    /// An old vault entry (no `file`) still reads, and a Photos entry never
    /// writes the key.
    func testVaultPhotoFileKeyIsOptional() throws {
        let old = #"{"id":"6F1C2A44-0000-4000-8000-000000000001","localId":"ABC/L0/001","addedAt":0}"#
        let decoded = try JSONDecoder().decode(VaultPhoto.self, from: Data(old.utf8))
        XCTAssertNil(decoded.file)
        let written = String(decoding: try JSONEncoder().encode(decoded), as: UTF8.self)
        XCTAssertFalse(written.contains("\"file\""))

        let film = VaultPhoto(localId: "file:Game Film/a.mov", cloudId: nil, addedAt: Date(), file: "Game Film/a.mov")
        let back = try JSONDecoder().decode(VaultPhoto.self, from: JSONEncoder().encode(film))
        XCTAssertEqual(back.file, "Game Film/a.mov")
        XCTAssertTrue(FilmFiles.isFile(back))
    }

    /// A picked video is copied into Game Film (the original left alone),
    /// named by its path, and opens through the same loader films use.
    func testFilingAVideoFileCopiesItAndOpensIt() async throws {
        let source = FileManager.default.temporaryDirectory.appendingPathComponent("FilmFilesTest-\(UUID().uuidString).mov")
        await GameFilmDemo.makeFilm(seconds: 3, to: source)
        defer { try? FileManager.default.removeItem(at: source) }
        XCTAssertTrue(FileManager.default.fileExists(atPath: source.path), "demo film written")

        let filed = try await FilmFiles.file(source, sessionId: nil)
        let path = try XCTUnwrap(filed.media.file)
        XCTAssertTrue(path.hasPrefix(FilmFiles.folder + "/"))
        XCTAssertEqual(filed.media.localId, FilmFiles.idPrefix + path)
        XCTAssertEqual(filed.duration, 3, accuracy: 0.3)
        XCTAssertTrue(FileManager.default.fileExists(atPath: source.path), "original untouched")
        let copy = try XCTUnwrap(FilmFiles.url(for: filed.media))
        defer { try? FileManager.default.removeItem(at: copy) }

        // A second filing of the same file doesn't overwrite the first.
        let again = try await FilmFiles.file(source, sessionId: nil)
        XCTAssertNotEqual(again.media.file, path)
        if let u = FilmFiles.url(for: again.media) { try? FileManager.default.removeItem(at: u) }

        // Filing a file already in the folder uses it where it is.
        let inPlace = try await FilmFiles.file(copy, sessionId: nil)
        XCTAssertEqual(inPlace.media.file, path)

        let result = await FilmFiles.load(filed.media) { _ in }
        guard case .success(let asset) = result else { return XCTFail("film file did not open: \(result)") }
        let tracks = try await asset.loadTracks(withMediaType: .video)
        XCTAssertFalse(tracks.isEmpty)

        let footage = AngleFootage()
        let film = StudyFilm(media: filed.media, title: "File film", kind: .game, duration: filed.duration)
        let loaded = await footage.load(film)
        XCTAssertNotNil(loaded)
        XCTAssertTrue(footage.problems.isEmpty)
        XCTAssertTrue(footage.missing.isEmpty)
    }

    /// A file film whose file isn't on this device says so (not an endless "Opening…").
    func testMissingFileFilmIsReportedMissing() async {
        let media = VaultPhoto(localId: "file:Game Film/nowhere.mov", cloudId: nil, addedAt: Date(),
                               file: "Game Film/nowhere-\(UUID().uuidString).mov")
        let footage = AngleFootage()
        let film = StudyFilm(media: media, title: "Gone", kind: .game)
        let loaded = await footage.load(film)
        XCTAssertNil(loaded)
        XCTAssertTrue(footage.missing.contains(film.id))
    }

    private func linkedMedia() -> VaultPhoto {
        let id = UUID()
        let marker = "external:" + id.uuidString
        return VaultPhoto(id: id, localId: FilmFiles.idPrefix + marker, addedAt: Date(), file: marker)
    }

    func testUnlinkedMacKeepsTheFilmAndClipIdentity() async throws {
        let media = linkedMedia()
        let cut = FilmCut(start: 10, end: 14)
        let film = StudyFilm(media: media, title: "Archived game", duration: 90, cuts: [cut])
        let caption = try XCTUnwrap(FilmStudy.caption(film))
        XCTAssertFalse(caption.contains("/Volumes/"))
        let restored = try XCTUnwrap(FilmStudy.decode(caption: caption))
        XCTAssertTrue(FilmFiles.linked(restored.media))
        XCTAssertNil(FilmFiles.url(for: restored.media))
        XCTAssertNil(FilmFiles.localAsset(restored.media))
        guard case .failure(let issue) = await FilmFiles.load(restored.media, progress: { _ in }) else {
            return XCTFail("An absent bookmark must not resolve through Photos or iCloud Drive")
        }
        XCTAssertTrue(issue.notHere)
        XCTAssertFalse(issue.inCloud)
        XCTAssertEqual(FilmPreviews.url(cut.clip(of: film)), FilmPreviews.url(cut.clip(of: restored)))
        XCTAssertTrue(ClipRetirement.valid(try XCTUnwrap(FilmPreviews.url(cut.clip(of: restored))).lastPathComponent))
    }

    func testStandaloneLinkedCutIsAvailableToTheTaggedAthleteWithoutPhotos() {
        let data = SwiftDataManager.inMemoryForTesting()
        let player = Student(name: "Guard")
        let other = Student(name: "Wing")
        let film = StudyFilm(media: linkedMedia(), title: "Game", duration: 300)
        data.addFilm(film)
        defer { data.deleteFilm(film.id) }
        let tag = FilmTag(kind: .athlete, ref: player.id.uuidString, label: player.name)
        let cut = FilmCut(name: "Closeout", start: 15, end: 18, tags: [tag])
        data.saveCut(cut, in: film.id)
        XCTAssertFalse(AthleteVideoLibrary(student: player, data: data, resolved: []).isEmpty)
        XCTAssertTrue(AthleteVideoLibrary(student: other, data: data, resolved: []).isEmpty)
        XCTAssertNil(data.studyFilm(film.id)?.cut(cut.id)?.tags.first?.copy)
        XCTAssertNotNil(FilmPreviews.references(data)[FilmPreviews.url(media: film.media, start: 15, end: 18)])
    }
}
