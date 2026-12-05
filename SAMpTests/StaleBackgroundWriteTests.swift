import XCTest
import SwiftData
@testable import Hoopwise

/// Audit #3: an iCloud import changes the store without refreshing the
/// in-memory copies, and the background writers (auto-start every 30 s,
/// auto-close) saved those older copies whole — putting back an older plan,
/// notes or roster over what another device had changed.
@MainActor
final class StaleBackgroundWriteTests: XCTestCase {
    func testAutoCloseWritesOnlyItsStatusOverNewerData() throws {
        let dm = SwiftDataManager.inMemoryForTesting()
        let start = Date().addingTimeInterval(-30 * 3600)          // ended long past the 12 h grace
        let session = SessionEvent(title: "Class", date: start, startTime: start, endTime: start.addingTimeInterval(5400),
                                   status: .scheduled, notes: "old note")
        dm.addSessionEvent(session)

        // Another device's edit arrives: the store changes, the cache does not.
        let id = session.id
        let row = try XCTUnwrap(dm.modelContext.fetch(FetchDescriptor<SDSessionEvent>(predicate: #Predicate { $0.id == id })).first)
        row.notes = "newer note from the iPad"
        var plan = row.curriculum
        plan.warmupMinutes = 17
        row.curriculum = plan
        row.attendeeIds = [UUID()]
        try dm.modelContext.save()
        XCTAssertEqual(dm.sessionEvents.first { $0.id == id }?.notes, "old note", "the copy in memory is stale")

        AttentionEngine.runAutomation(dataManager: dm, force: true)

        let stored = try XCTUnwrap(dm.modelContext.fetch(FetchDescriptor<SDSessionEvent>(predicate: #Predicate { $0.id == id })).first)
        XCTAssertEqual(stored.status, .completed, "it was closed")
        XCTAssertTrue(stored.notes?.hasPrefix("newer note from the iPad") == true, "the newer note stays: \(stored.notes ?? "nil")")
        XCTAssertEqual(stored.curriculum.warmupMinutes, 17, "the newer plan stays")
        XCTAssertEqual(stored.attendeeIds.count, 1, "the newer roster stays")
    }
}

