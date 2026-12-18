import AVFoundation
import XCTest
@testable import Hoopwise

/// Game film kept as a file (FilmFiles.swift), not in Photos.
@MainActor
final class FilmFilesTests: XCTestCase {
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
}
