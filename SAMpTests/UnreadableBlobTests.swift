import XCTest
import SwiftData
@testable import Hoopwise

/// Audit #6 (6 Dec 2026): a session's games or plan JSON that this build
/// cannot read whole (written by a newer build, or damaged) read as empty, and
/// the next write replaced the stored JSON with that empty reading. Now the
/// stored JSON is kept until this build can read it.
@MainActor
final class UnreadableBlobTests: XCTestCase {
    private func session() -> SDSessionEvent {
        SDSessionEvent(title: "Class", date: Date(), startTime: Date(), endTime: Date().addingTimeInterval(3600))
    }

    private func gameJSON(status: String) -> Data {
        let id = UUID().uuidString, sid = UUID().uuidString, team = UUID().uuidString
        return Data("""
        [{"id":"\(id)","sessionId":"\(sid)","gameNumber":1,"teams":[{"id":"\(team)","name":"Black","colorHex":"#000","playerIds":[]}],
          "teamScores":[],"playerStats":[],"durationMinutes":8,"status":"\(status)"}]
        """.utf8)
    }

    func testGamesThisBuildCannotReadAreNotOverwritten() {
        let sd = session()
        let stored = gameJSON(status: "halftime")          // a status a newer build might add
        sd.gamesData = stored
        XCTAssertEqual(sd.games, [], "this build cannot read it")
        sd.games = [SessionGame(sessionId: sd.id)]
        XCTAssertEqual(sd.gamesData, stored, "and does not write over it")
    }

    func testReadableGamesAreStillWritten() {
        let sd = session()
        sd.gamesData = gameJSON(status: "completed")
        XCTAssertEqual(sd.games.count, 1)
        let added = SessionGame(sessionId: sd.id)
        sd.games = sd.games + [added]
        XCTAssertEqual(sd.games.count, 2)
        sd.games = []
        XCTAssertEqual(sd.games, [], "clearing a readable list is allowed")
    }

    func testAPlanWhosePartsCannotBeReadIsNotOverwritten() throws {
        let sd = session()
        // Valid plan, but its shooting results are in a shape this build cannot read.
        let stored = Data("""
        {"warmupDrillIds":[],"skillDrillIds":[],"gameDrillIds":[],"warmupMinutes":30,"skillsMinutes":30,"gameMinutes":30,
         "plays":[],"coachIds":[],"shooting":[{"drill":"future-drill","entries":{}}],"tracked":[]}
        """.utf8)
        sd.curriculumData = stored
        XCTAssertEqual(sd.curriculum.shooting, [], "the results read as none")
        var plan = sd.curriculum
        plan.warmupMinutes = 20
        sd.curriculum = plan
        XCTAssertEqual(sd.curriculumData, stored, "so the plan is not written over them")
    }

    func testAKeyThisBuildDoesNotKnowDoesNotBlockWrites() {
        let sd = session()
        sd.curriculumData = Data("""
        {"warmupDrillIds":[],"skillDrillIds":[],"gameDrillIds":[],"warmupMinutes":30,"skillsMinutes":30,"gameMinutes":30,
         "plays":[],"coachIds":[],"shooting":[],"tracked":[],"retiredField":[1,2]}
        """.utf8)
        var plan = sd.curriculum
        plan.warmupMinutes = 25
        sd.curriculum = plan
        XCTAssertEqual(sd.curriculum.warmupMinutes, 25)
    }

    func testAPlanThatDoesNotDecodeAtAllIsNotOverwritten() {
        let sd = session()
        let stored = Data("{\"warmupDrillIds\":\"not a list\"}".utf8)
        sd.curriculumData = stored
        sd.curriculum = SessionCurriculum(warmupMinutes: 10)
        XCTAssertEqual(sd.curriculumData, stored)
    }

    /// TEST_RUNNER_HOOPWISE_CHECK_STORE=<folder holding default.store>: every
    /// session of a real store must read whole, or the guard would block its
    /// writes. Read from a temporary copy.
    func testEverySessionOfARealStoreReadsWhole() throws {
        guard let path = ProcessInfo.processInfo.environment["HOOPWISE_CHECK_STORE"] else {
            throw XCTSkip("set TEST_RUNNER_HOOPWISE_CHECK_STORE")
        }
        let temp = FileManager.default.temporaryDirectory.appendingPathComponent("check-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: temp, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: temp) }
        for suffix in ["", "-wal", "-shm"] {
            let from = URL(fileURLWithPath: path).appendingPathComponent("default.store" + suffix)
            if FileManager.default.fileExists(atPath: from.path) {
                try FileManager.default.copyItem(at: from, to: temp.appendingPathComponent("default.store" + suffix))
            }
        }
        let container = try ModelContainer(for: SwiftDataManager.schema, configurations: [
            ModelConfiguration(schema: SwiftDataManager.schema, url: temp.appendingPathComponent("default.store"),
                               allowsSave: false, cloudKitDatabase: .none)])
        let sessions = try ModelContext(container).fetch(FetchDescriptor<SDSessionEvent>())
        var games = 0, plans = 0
        for s in sessions {
            if let g = s.gamesData { games += 1; XCTAssertTrue(StoredJSON.readsWhole(g, as: [SessionGame].self), "games of \(s.title) \(s.id)") }
            if let c = s.curriculumData { plans += 1; XCTAssertTrue(StoredJSON.readsWhole(c, as: SessionCurriculum.self), "plan of \(s.title) \(s.id)") }
        }
        print("CHECKED \(sessions.count) sessions: \(games) games blobs, \(plans) plans")
        XCTAssertGreaterThan(sessions.count, 0)
    }
}
