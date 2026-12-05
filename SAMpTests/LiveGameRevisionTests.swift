import XCTest
import SwiftData
@testable import Hoopwise

/// Audit #10: every live-game write took a full restore point and only ten
/// are kept, so with the clock writing every 15 s the ten turned over in
/// about 2.5 minutes. A live game's writes now take one at most every five
/// minutes; everything else still takes one before every write.
@MainActor
final class LiveGameRevisionTests: XCTestCase {
    private func revisions(_ dm: SwiftDataManager, _ id: UUID) throws -> [SDEntityRevision] {
        let type = RevisionEntityType.session.rawValue
        return try dm.modelContext.fetch(FetchDescriptor<SDEntityRevision>(
            predicate: #Predicate { $0.entityId == id && $0.entityTypeRaw == type }))
    }

    func testALiveGameKeepsRestorePointsThatSpanTheGame() throws {
        let dm = SwiftDataManager.inMemoryForTesting()
        let start = Date()
        let session = SessionEvent(title: "Class", date: start, startTime: start, endTime: start.addingTimeInterval(5400))
        dm.addSessionEvent(session)
        var game = SessionGame(sessionId: session.id)
        dm.appendSessionGame(toSessionId: session.id, game: game)
        XCTAssertEqual(try revisions(dm, session.id).count, 1, "adding the game takes one")

        for i in 0..<20 {                       // a few minutes of play
            game.durationMinutes = 10 + i
            dm.updateSessionGame(inSessionId: session.id, game: game)
        }
        XCTAssertEqual(try revisions(dm, session.id).count, 1, "the live game's writes do not use up the restore points")
        XCTAssertEqual(dm.sessionEvents.first { $0.id == session.id }?.games.first?.durationMinutes, 29, "every write still lands")

        // Five minutes on, the next write takes a new one.
        for rev in try revisions(dm, session.id) { rev.createdAt = start.addingTimeInterval(-301) }
        dm.updateSessionGame(inSessionId: session.id, game: game)
        XCTAssertEqual(try revisions(dm, session.id).count, 2)

        // Attendance still takes one before every write.
        let kid = UUID()
        dm.setStudentAttendanceStates(sessionId: session.id, states: [kid: .present])
        XCTAssertEqual(try revisions(dm, session.id).count, 3)
    }
}
