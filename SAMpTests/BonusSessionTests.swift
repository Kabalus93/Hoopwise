import XCTest
@testable import Hoopwise

/// BONUS SHOOTING SESSIONS (12 Dec 2026, Luther: "not deducted from the total
/// contract bundle … the bonus tag … preloaded with 3pts, 2pts and free
/// throws tracked drills").
@MainActor
final class BonusSessionTests: XCTestCase {
    func testABonusSessionIsNeverChargedAndStaysBonus() {
        let dm = SwiftDataManager.inMemoryForTesting()
        let client = Student(name: "Bonus Client")
        dm.addStudent(client)
        dm.addContract(Contract(studentId: client.id, contractNumber: 1, kind: .privateBundle, bundleSize: 10,
                                bundlePurchaseDate: Date(timeIntervalSince1970: 1_600_000_000)))
        let start = Date().addingTimeInterval(-7200)
        let bonus = dm.createSession(SessionCreation.Intent(
            group: .privateClient(client.id), start: start, durationMinutes: 90,
            curriculum: .bonusShooting(minutes: 90), actualAttendeeIds: [client.id])).session
        dm.redeemPrivateAttendance(sessionId: bonus.id, studentId: client.id)
        let regular = dm.createSession(SessionCreation.Intent(
            group: .privateClient(client.id), start: start.addingTimeInterval(-86_400), durationMinutes: 60)).session
        dm.setStudentAttendanceState(sessionId: regular.id, studentId: client.id, state: .present)

        let contract = dm.contracts.first { $0.studentId == client.id }!
        XCTAssertEqual(contract.bundleRedemptionsRemaining, 9, "only the regular session is charged")
        XCTAssertFalse(contract.bundleSessionIds.contains(bonus.id))

        // An absence marked on it charges nothing either.
        dm.setStudentAttendanceState(sessionId: bonus.id, studentId: client.id, state: .absent)
        XCTAssertEqual(dm.contracts.first { $0.studentId == client.id }?.bundleRedemptionsRemaining, 9)

        // The plan: Threes, Twos, Free Throws as Skills, for the whole length.
        var stored = dm.sessionEvents.first { $0.id == bonus.id }!
        XCTAssertTrue(stored.curriculum.bonus)
        XCTAssertEqual(stored.curriculum.skillDrillIds, [ShootingDrill.threes, .twos, .freeThrows].map(\.drillId))
        XCTAssertEqual(stored.curriculum.skillsMinutes, 90)

        // A whole-session save from a copy that lost the flag keeps it.
        stored.curriculum.bonus = false
        dm.updateSessionEvent(stored)
        XCTAssertTrue(dm.sessionEvents.first { $0.id == bonus.id }!.curriculum.bonus)

        // The flag round-trips through the JSON.
        let data = try! JSONEncoder().encode(SessionCurriculum.bonusShooting(minutes: 60))
        XCTAssertTrue(try! JSONDecoder().decode(SessionCurriculum.self, from: data).bonus)
        let plain = try! JSONEncoder().encode(SessionCurriculum())
        XCTAssertFalse(String(data: plain, encoding: .utf8)!.contains("bonus"), "written only when true")
    }

    func testABonusSessionIsNotPayPerSessionRevenue() {
        let dm = SwiftDataManager.inMemoryForTesting()
        let client = Student(name: "PAYG Client")
        dm.addStudent(client)
        dm.addContract(Contract(studentId: client.id, contractNumber: 1, kind: .privatePayPerSession, pricePerSession: 300))
        let start = Date().addingTimeInterval(-3600)
        _ = dm.createSession(SessionCreation.Intent(
            group: .privateClient(client.id), start: start, durationMinutes: 60,
            curriculum: .bonusShooting(minutes: 60), actualAttendeeIds: [client.id]))
        _ = dm.createSession(SessionCreation.Intent(
            group: .privateClient(client.id), start: start.addingTimeInterval(-7200), durationMinutes: 60,
            actualAttendeeIds: [client.id]))
        let revenue = dm.revenueEvents(in: Date()).filter { $0.kind == .paygAttendance }
        XCTAssertEqual(revenue.count, 1, "the bonus session earns nothing")
        XCTAssertEqual(AttendanceStatementDocument.paygSessions(studentId: client.id, dataManager: dm).count, 1)
    }
}
