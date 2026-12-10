import XCTest
import SwiftData
@testable import Hoopwise

/// ORGANIZATIONS.md, phase 1. The organization field is read on load, kept on
/// creation, written ONLY by `setOrganization`, and never by a whole-record
/// save — so a stale copy saved from an open screen can never move a record.
@MainActor
final class OrganizationFieldTests: XCTestCase {

    private let other = UUID(uuidString: "0B0B0B0B-0000-4000-8000-00000000000B")!

    // MARK: - Creation and reading keep it

    func testCreationAndReadingKeepTheOrganization() {
        var student = Student(name: "Org Kid")
        student.organizationId = other
        XCTAssertEqual(SDStudent.from(student).toStruct().organizationId, other)

        var program = Program(name: "Org Class", ageGroup: .u10)
        program.organizationId = other
        XCTAssertEqual(SDProgram.from(program).toStruct().organizationId, other)

        var team = Team(name: "Org Team", shortName: "OT")
        team.organizationId = other
        XCTAssertEqual(SDTeam.from(team).toTeam().organizationId, other)

        var location = Location(name: "Org Gym")
        location.organizationId = other
        XCTAssertEqual(SDLocation.from(location).toLocation().organizationId, other)

        var coach = StaffCoach(name: "Org Coach")
        coach.organizationId = other
        XCTAssertEqual(SDStaffCoach.from(coach).toStaffCoach().organizationId, other)
    }

    func testAnOlderStudentJSONReadsAsHome() throws {
        // A student encoded before the field existed (revisions, bundles).
        var student = Student(name: "Old JSON")
        student.organizationId = other
        var object = try JSONSerialization.jsonObject(with: JSONEncoder().encode(student)) as! [String: Any]
        object.removeValue(forKey: "organizationId")
        let data = try JSONSerialization.data(withJSONObject: object)
        XCTAssertNil(try JSONDecoder().decode(Student.self, from: data).organizationId)
    }

    // MARK: - Whole-record saves never write it

    func testWholeRecordSavesNeverMoveARecord() {
        let dm = SwiftDataManager.inMemoryForTesting()

        let student = Student(name: "Stale Copy Kid")
        dm.addStudent(student)
        let program = Program(name: "Stale Copy Class", ageGroup: .u10)
        dm.addProgram(program)
        let team = Team(name: "Stale Copy Team", shortName: "SC")
        dm.addTeam(team)
        let location = Location(name: "Stale Copy Gym")
        dm.addLocation(location)
        let coach = StaffCoach(name: "Stale Copy Coach")
        dm.addStaffCoach(coach)

        XCTAssertEqual(dm.setOrganization(other, of: [
            .student(student.id), .program(program.id), .team(team.id),
            .location(location.id), .staffCoach(coach.id),
        ]), 5)

        // The copies the screens held from BEFORE the move (nil = home),
        // edited and saved whole.
        var s = student; s.name = "Edited"; dm.updateStudent(s)
        var p = program; p.name = "Edited"; dm.updateProgram(p)
        var t = team; t.name = "Edited"; dm.updateTeam(t)
        var l = location; l.name = "Edited"; dm.updateLocation(l)
        var c = coach; c.name = "Edited"; dm.updateStaffCoach(c)

        XCTAssertEqual(dm.students.first { $0.id == student.id }?.name, "Edited")
        XCTAssertEqual(dm.students.first { $0.id == student.id }?.organizationId, other)
        XCTAssertEqual(dm.programs.first { $0.id == program.id }?.organizationId, other)
        XCTAssertEqual(dm.teams.first { $0.id == team.id }?.organizationId, other)
        XCTAssertEqual(dm.locations.first { $0.id == location.id }?.organizationId, other)
        XCTAssertEqual(dm.staffCoaches.first { $0.id == coach.id }?.organizationId, other)
    }

    func testAWholeSessionSaveNeverMovesAOneOff() {
        let dm = SwiftDataManager.inMemoryForTesting()
        let start = Date().addingTimeInterval(86_400)
        let session = SessionEvent(title: "One-off", date: start, startTime: start,
                                   endTime: start.addingTimeInterval(3600))
        dm.addSessionEvent(session)
        dm.setOrganization(other, of: .session(session.id))

        var stale = session
        stale.notes = "Edited elsewhere"
        dm.updateSessionEvent(stale)

        let stored = dm.sessionEvents.first { $0.id == session.id }
        XCTAssertEqual(stored?.notes, "Edited elsewhere")
        XCTAssertEqual(stored?.organizationId, other)
    }

    // MARK: - The writer

    func testHomeIsAlwaysStoredAsNothing() {
        let dm = SwiftDataManager.inMemoryForTesting()
        let student = Student(name: "Back Home")
        dm.addStudent(student)

        XCTAssertEqual(dm.setOrganization(other, of: .student(student.id)), 1)
        XCTAssertEqual(dm.setOrganization(other, of: .student(student.id)), 0, "already there: nothing written")
        XCTAssertEqual(dm.setOrganization(OrganizationStore.recordId, of: .student(student.id)), 1)
        XCTAssertNil(dm.students.first { $0.id == student.id }?.organizationId,
                     "the home organization is stored as nil, like every record from before")
        XCTAssertEqual(dm.setOrganization(nil, of: .student(student.id)), 0)
    }

    func testAnUnknownRecordIsSkipped() {
        let dm = SwiftDataManager.inMemoryForTesting()
        XCTAssertEqual(dm.setOrganization(other, of: [.student(UUID()), .program(UUID())]), 0)
    }
}
