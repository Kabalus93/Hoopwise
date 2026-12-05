import XCTest
import SwiftData
@testable import Hoopwise

/// Audit #4 and the duplicate-id traps: CloudKit cannot keep ids unique (each
/// device seeds the library itself; a bundle imported on two devices writes
/// the same ids twice; a roster can name an athlete twice), and
/// Dictionary(uniqueKeysWithValues:) traps on a repeated key.
@MainActor
final class DuplicateIdTests: XCTestCase {
    func testTwoDrillRowsWithOneIdDoNotCrashTheLiveSession() {
        let drill = DrillItem(name: "Lay-ups", category: .shooting, description: "")
        let names = SessionStatusMonitor.drillNames([drill, drill])
        XCTAssertEqual(names[drill.id], "Lay-ups")
    }

    func testTwoSessionRowsWithOneIdDoNotCrashARefresh() throws {
        let dm = SwiftDataManager.inMemoryForTesting()
        let id = UUID(), start = Date()
        dm.modelContext.insert(SDSessionEvent(id: id, title: "A", date: start, startTime: start, endTime: start.addingTimeInterval(60)))
        dm.modelContext.insert(SDSessionEvent(id: id, title: "B", date: start, startTime: start, endTime: start.addingTimeInterval(60)))
        try dm.modelContext.save()
        dm.addStudent(Student(name: "Anyone"))      // any write refreshes every cache
        XCTAssertEqual(dm.sessionEvents.filter { $0.id == id }.count, 2)
    }

    func testARosterNamingAnAthleteTwiceCanStillBeEdited() throws {
        let dm = SwiftDataManager.inMemoryForTesting()
        let kid = Student(name: "Twice")
        dm.addStudent(kid)
        let start = Date().addingTimeInterval(-3600)
        let session = SessionEvent(title: "Class", date: start, startTime: start, endTime: start.addingTimeInterval(5400),
                                   attendeeIds: [kid.id, kid.id])
        dm.addSessionEvent(session)
        dm.setStudentAttendanceStates(sessionId: session.id, states: [kid.id: .present])
        dm.removeStudentsFromSessionOnly(sessionId: session.id, studentIds: [kid.id, kid.id])
        dm.addStudentsToSessionOnly(sessionId: session.id, studentIds: [kid.id, kid.id])
        XCTAssertTrue(dm.sessionEvents.first { $0.id == session.id }!.actualAttendeeIds.contains(kid.id))
    }
}
