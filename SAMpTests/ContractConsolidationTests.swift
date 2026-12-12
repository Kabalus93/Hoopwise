import XCTest
@testable import Hoopwise

/// One group enrolment per athlete, and an attendance history read from the
/// sessions (12 Dec 2026). The duplicate contracts were auto-made, one per
/// device, at launch; the history page read a contract's charged list.
@MainActor
final class ContractConsolidationTests: XCTestCase {

    private let kid = UUID()
    private let t0 = Date(timeIntervalSince1970: 1_770_000_000)

    private func group(_ created: TimeInterval, notes: String? = "Auto-created tracking contract",
                       program: UUID? = nil, charged: [UUID] = [], size: Int = 0) -> Contract {
        var c = Contract(studentId: kid, contractNumber: 1, kind: .group,
                         enrollmentDate: t0.addingTimeInterval(created), bundleSize: size,
                         bundleSessionIds: charged, programId: program, notes: notes)
        c.createdAt = t0.addingTimeInterval(created)
        return c
    }

    // MARK: The plan (pure)

    func testThreeAutoMadeEnrolmentsBecomeOneAndNothingIsLost() {
        let s1 = UUID(), s2 = UUID(), cls = UUID()
        var b = group(60, program: cls, charged: [s2])
        b.consents = [MediaConsentEntry(purpose: .publicPublication, granted: true, date: t0)]
        b.signedDate = t0.addingTimeInterval(500)
        let a = group(0, charged: [s1])
        let c = group(120, notes: "Pays with sibling")
        let merges = ContractConsolidation.plan([c, b, a])
        XCTAssertEqual(merges.count, 1)
        let m = merges[0]
        XCTAssertEqual(m.survivor.id, a.id, "the earliest created survives")
        XCTAssertEqual(Set(m.removed.map(\.id)), [b.id, c.id])
        XCTAssertEqual(Set(m.survivor.bundleSessionIds), [s1, s2])
        XCTAssertEqual(m.survivor.programId, cls)
        XCTAssertEqual(m.survivor.consents.count, 1)
        XCTAssertEqual(m.survivor.signedDate, b.signedDate)
        XCTAssertEqual(m.survivor.enrollmentDate, a.enrollmentDate)
        XCTAssertEqual(m.survivor.notes, "Auto-created tracking contract\nPays with sibling")
    }

    func testPrivateContractsAndGroupBalancesAreNeverMerged() {
        var bundle1 = group(0); bundle1.kind = .privateBundle; bundle1.bundleSize = 10
        var bundle2 = group(10); bundle2.kind = .privateBundle; bundle2.bundleSize = 10
        let balance = group(20, size: 24)
        let enrolment = group(30)
        XCTAssertTrue(ContractConsolidation.plan([bundle1, bundle2, balance, enrolment]).isEmpty,
                      "one enrolment, two bundles and a balance: nothing to fold")
    }

    func testEveryDeviceKeepsTheSameSurvivorWhateverOrderItReads() {
        let a = group(0), b = group(0), c = group(5)   // a and b made the same second
        let first = ContractConsolidation.plan([a, b, c])[0].survivor.id
        let second = ContractConsolidation.plan([c, b, a])[0].survivor.id
        let partial = ContractConsolidation.plan([b, a])[0].survivor.id
        XCTAssertEqual(first, second)
        XCTAssertEqual(first, partial, "a device missing a later row keeps the same one")
        XCTAssertEqual(first, [a, b].min { $0.id.uuidString < $1.id.uuidString }!.id)
    }

    // MARK: The writer

    func testTheStoreKeepsOneEnrolmentAndTheClassRosterIsUntouched() {
        let dm = SwiftDataManager.inMemoryForTesting()
        let student = Student(name: "Twice Enrolled")
        dm.addStudent(student)
        let left = Program(name: "Left this class", ageGroup: .u8)
        dm.addProgram(left)
        var a = Contract(studentId: student.id, kind: .group)
        a.createdAt = t0
        var b = Contract(studentId: student.id, kind: .group, programId: left.id, notes: "second device")
        b.createdAt = t0.addingTimeInterval(60)
        dm.addContract(a)
        // `addContract` enrols a group contract's class; take them off again,
        // as a coach would have.
        dm.addContract(b)
        dm.removeStudentEnrollment(studentId: student.id, programId: left.id)
        XCTAssertEqual(dm.contracts.filter { $0.studentId == student.id }.count, 2)

        XCTAssertEqual(dm.consolidateGroupContracts(), 1)
        let kept = dm.contracts.filter { $0.studentId == student.id }
        XCTAssertEqual(kept.map(\.id), [a.id])
        XCTAssertEqual(kept.first?.notes, "second device")
        XCTAssertFalse(dm.programs.first { $0.id == left.id }!.enrolledStudentIds.contains(student.id),
                       "folding a contract must not put the athlete back on a class")
        XCTAssertEqual(dm.consolidateGroupContracts(), 0, "a second run changes nothing")
    }

    // MARK: Attendance read from the sessions

    func testTheHistoryCountsEveryMarkedSessionNotTheChargedList() {
        let dm = SwiftDataManager.inMemoryForTesting()
        let student = Student(name: "Eleven Sessions")
        dm.addStudent(student)
        let cls = Program(name: "U6 Group", ageGroup: .u6)
        dm.addProgram(cls)
        dm.addStudentEnrollment(studentId: student.id, programId: cls.id)
        dm.addContract(Contract(studentId: student.id, kind: .group))
        var ids: [UUID] = []
        for day in 0..<4 {
            let start = Date().addingTimeInterval(Double(-30 + day * 7) * 86_400)
            let event = SessionEvent(programId: cls.id, title: cls.name, date: start, startTime: start,
                                     endTime: start.addingTimeInterval(5400), status: .completed,
                                     attendeeIds: [student.id])
            dm.addSessionEvent(event)
            ids.append(event.id)
        }
        dm.setStudentAttendanceState(sessionId: ids[0], studentId: student.id, state: .present)
        dm.setStudentAttendanceState(sessionId: ids[1], studentId: student.id, state: .excused)
        dm.setStudentAttendanceState(sessionId: ids[2], studentId: student.id, state: .present)
        // ids[3]: expected, never marked.

        let entries = AthleteAttendance.entries(for: student.id, sessions: dm.sessionEvents, programs: dm.programs)
        let totals = AthleteAttendance.totals(entries)
        XCTAssertEqual(totals.present, 2)
        XCTAssertEqual(totals.excused, 1)
        XCTAssertEqual(totals.notMarked, 1)
        XCTAssertEqual(totals.rate, 67)
        XCTAssertEqual(entries.first?.session.id, ids[3], "newest first")

        // Attended → excused from the history, through the roster's writer.
        dm.setStudentAttendanceState(sessionId: ids[2], studentId: student.id, state: .excused)
        let after = AthleteAttendance.totals(AthleteAttendance.entries(
            for: student.id, sessions: dm.sessionEvents, programs: dm.programs))
        XCTAssertEqual(after.present, 1)
        XCTAssertEqual(after.excused, 2)
    }

    func testClassesBeforeTheFirstMarkAreNotGaps() {
        let dm = SwiftDataManager.inMemoryForTesting()
        let student = Student(name: "Joined Late")
        dm.addStudent(student)
        let cls = Program(name: "U8 Group", ageGroup: .u8)
        dm.addProgram(cls)
        dm.addStudentEnrollment(studentId: student.id, programId: cls.id)
        var ids: [UUID] = []
        for day in 0..<3 {
            let start = Date().addingTimeInterval(Double(-21 + day * 7) * 86_400)
            let event = SessionEvent(programId: cls.id, title: cls.name, date: start, startTime: start,
                                     endTime: start.addingTimeInterval(5400), status: .completed, attendeeIds: [])
            dm.addSessionEvent(event)
            ids.append(event.id)
        }
        dm.setStudentAttendanceState(sessionId: ids[2], studentId: student.id, state: .present)
        let entries = AthleteAttendance.entries(for: student.id, sessions: dm.sessionEvents, programs: dm.programs)
        XCTAssertEqual(entries.map(\.session.id), [ids[2]], "the two classes before they joined are not listed")
    }
}
