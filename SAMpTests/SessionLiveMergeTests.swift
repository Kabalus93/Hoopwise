import SwiftData
import XCTest
@testable import Hoopwise

@MainActor
final class SessionLiveMergeTests: XCTestCase {
    private func fixture() throws -> (SwiftDataManager, SDSessionEvent) {
        let data = SwiftDataManager.inMemoryForTesting()
        let program = Program(name: "Live U10", ageGroup: .u10)
        data.addProgram(program)
        let event = data.createSession(.init(group: .program(program.id), start: Date(), durationMinutes: 90)).session
        let stored = try data.modelContext.fetch(FetchDescriptor<SDSessionEvent>())
        return (data, try XCTUnwrap(stored.first { $0.id == event.id }))
    }

    func testStaleImportAndIndependentEditsConverge() async throws {
        let (data, session) = try fixture()
        let id = session.id, first = UUID(), second = UUID()
        let local = SessionGame(sessionId: id, gameNumber: 1, status: .completed)
        let remote = SessionGame(sessionId: id, gameNumber: 2)
        data.appendSessionGame(toSessionId: id, game: local)
        data.setStudentAttendanceState(sessionId: id, studentId: first, state: .present)
        data.setSessionAttendancePhoto(sessionId: id, path: "local.jpg")
        // Another device's entire row replaced our fields. A different
        // athlete and game, and the remote note, must all survive.
        session.games = [remote]
        session.actualAttendeeIds = []
        session.excusedAbsences = [first, second]
        session.attendancePhotoPath = nil
        session.notes = "away"
        try data.modelContext.save()
        await data.refreshAllCaches()
        let fresh = try XCTUnwrap(data.sessionEvents.first { $0.id == id })
        XCTAssertEqual(fresh.games.map(\.id), [local.id, remote.id])
        XCTAssertEqual(fresh.actualAttendeeIds, [first])
        XCTAssertEqual(fresh.excusedAbsences, [second])
        XCTAssertEqual(fresh.attendancePhotoPath, "local.jpg")
        XCTAssertEqual(fresh.notes, "away")
        XCTAssertFalse(SessionLiveEdit.merge(try data.liveRows(for: id), into: session))
    }

    func testExplicitRemovalSurvivesReplayedRowsAndPhotoUpload() async throws {
        let (data, session) = try fixture()
        let id = session.id, player = UUID()
        let game = SessionGame(sessionId: id)
        data.appendSessionGame(toSessionId: id, game: game)
        data.setStudentAttendanceState(sessionId: id, studentId: player, state: .present)
        data.setSessionAttendancePhoto(sessionId: id, path: "first.jpg")
        data.setSessionAttendancePhoto(sessionId: id, path: "second.jpg")
        data.setAttendancePhotoReferences([id: "obsolete"], replacing: [id: "first.jpg"])
        XCTAssertEqual(session.attendancePhotoPath, "second.jpg")
        data.setSessionAttendancePhoto(sessionId: id, path: nil)
        data.setAttendancePhotoReferences([id: "late"], replacing: [id: "second.jpg"])
        XCTAssertNil(session.attendancePhotoPath)
        data.deleteSessionGame(inSessionId: id, gameId: game.id)
        data.setStudentAttendanceState(sessionId: id, studentId: player, state: .unmarked)
        session.games = [game]
        session.attendancePhotoPath = "first.jpg"
        session.unexcusedAbsences = [player]
        try data.modelContext.save()
        await data.refreshAllCaches()
        XCTAssertTrue(session.games.isEmpty)
        XCTAssertNil(session.attendancePhotoPath)
        XCTAssertTrue(session.unexcusedAbsences.isEmpty)
        XCTAssertEqual(try data.liveRows(for: id).count, 3)
    }

    func testConcurrentEditsIgnoreDeliveryOrderAndKeepDistinctStudents() throws {
        let (_, session) = try fixture()
        let first = UUID(), second = UUID()
        func row(_ edit: SessionLiveEdit, _ time: TimeInterval) throws -> SDEntityRevision {
            SDEntityRevision(entityId: session.id, entityType: .sessionLive, reason: .manualEdit,
                createdAt: Date(timeIntervalSince1970: time), snapshotData: try JSONEncoder().encode(edit))
        }
        let rows = try [row(.attendance(first, .present), 1), row(.attendance(first, .excused), 2),
                        row(.attendance(second, .present), 1)]
        SessionLiveEdit.merge(rows.reversed(), into: session)
        XCTAssertEqual(session.actualAttendeeIds, [second])
        XCTAssertEqual(session.excusedAbsences, [first])
        XCTAssertFalse(SessionLiveEdit.merge(rows, into: session))
    }

    func testPendingScoreOverlaysOnlyItsGameDuringRefresh() throws {
        let (data, session) = try fixture()
        let first = SessionGame(sessionId: session.id)
        let second = SessionGame(sessionId: session.id, gameNumber: 2)
        data.appendSessionGame(toSessionId: session.id, game: first)
        data.appendSessionGame(toSessionId: session.id, game: first)
        let writes = LiveGameWrites()
        var scored = first
        scored.teamScores[UUID()] = 2
        writes.schedule(scored, sessionId: session.id, dataManager: data)
        XCTAssertEqual(writes.overlay(on: [second, first], sessionId: session.id), [second, scored])
        XCTAssertEqual(writes.overlay(on: [second], sessionId: session.id), [second])
        writes.flush()
        XCTAssertEqual(session.games, [scored])
    }

    func testCardsUseTheCompleteEarnedShelf() throws {
        let data = SwiftDataManager.inMemoryForTesting()
        let student = Student(name: "Player")
        var player = Player(studentId: student.id)
        player.skills.earnedBadges = Set(PlayerArchetype.allCases)
        data.addStudent(student, player: player)
        var program = Program(name: "U10", ageGroup: .u10)
        program.enrolledStudentIds = [student.id]
        data.addProgram(program)
        data.rebuildSkillTiers()
        let expected = try XCTUnwrap(data.badgeShelves[student.id]?.ordered)
        XCTAssertEqual(expected.count, PlayerArchetype.allCases.count)
        XCTAssertEqual(data.athleteCard(for: student).emblems, expected)
        XCTAssertEqual(data.athleteCard(for: student, shared: true).emblems, expected)
        XCTAssertEqual(data.athleteCards(forProgram: program).first?.emblems, expected)
    }
}
