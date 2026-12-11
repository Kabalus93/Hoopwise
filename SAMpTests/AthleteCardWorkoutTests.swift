import XCTest
import SwiftUI
@testable import Hoopwise

/// A private client's card (12 Dec 2026, Luther): their workout on the front
/// (3PT 2PT FT / FG% SHOTS SESSIONS) and their shot chart with the trend on
/// the back, in place of game numbers and an octagon that stood against nobody.
@MainActor
final class AthleteCardWorkoutTests: XCTestCase {

    private let now = Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 12, hour: 12))!
    private let client = Student(name: "Frank")
    private let mate = Student(name: "Mason")

    private func privateProgram() -> Program {
        var p = Program(name: "Private · Frank", ageGroup: .u10)
        p.programType = .privateSessions
        p.enrolledStudentIds = [client.id]
        return p
    }

    /// One lesson: five threes spots of 10, five mid twos of 10, 10 free throws.
    private func lesson(month: Int, day: Int, threes: Int, twos: Int, freeThrows: Int, program: Program) -> SessionEvent {
        let start = Calendar.current.date(from: DateComponents(year: 2026, month: month, day: day, hour: 9))!
        var s = SessionEvent(programId: program.id, title: "Private", date: start, startTime: start,
                             endTime: start.addingTimeInterval(3600), status: .completed, attendeeIds: [client.id])
        s.actualAttendeeIds = [client.id]
        var three = ShootingRun(setup: ShootingSetup(drill: .threes, mode: .attempts, shots: 10))
        three.entries = [ShootingEntry(studentId: client.id, makes: Array(repeating: threes, count: 5))]
        var two = ShootingRun(setup: ShootingSetup(drill: .twos, mode: .attempts, shots: 10, range: .mid))
        two.entries = [ShootingEntry(studentId: client.id, makes: Array(repeating: twos, count: 5))]
        var ft = ShootingRun(setup: ShootingSetup(drill: .freeThrows, mode: .attempts, shots: 10))
        ft.entries = [ShootingEntry(studentId: client.id, makes: [freeThrows])]
        s.curriculum.shooting = [three, two, ft]
        return s
    }

    private func card(_ sessions: [SessionEvent], programs: [Program], student: Student? = nil) -> AthleteCardFacts {
        AthleteCardFacts.make(student: student ?? client, players: [], programs: programs, sessions: sessions,
                              drills: [], categoryHex: "#0A84FF", coach: "", academy: "Riverside", now: now,
                              chinese: false)
    }

    func testAPrivateClientCarriesTheirWorkout() throws {
        let program = privateProgram()
        let sessions = [lesson(month: 11, day: 20, threes: 3, twos: 4, freeThrows: 6, program: program),
                        lesson(month: 12, day: 5, threes: 4, twos: 5, freeThrows: 8, program: program)]
        let workout = try XCTUnwrap(card(sessions, programs: [program]).workout)
        XCTAssertEqual(workout.threes?.made, 35)
        XCTAssertEqual(workout.threes?.attempted, 100)
        XCTAssertEqual(workout.twos?.made, 45)
        XCTAssertEqual(workout.freeThrows?.made, 14)
        XCTAssertEqual(workout.freeThrows?.attempted, 20)
        XCTAssertEqual(workout.all?.attempted, 220)
        XCTAssertEqual(workout.sessionsAttended, 2)
        // December's card: only the December lesson's shots.
        XCTAssertEqual(workout.shotsThisMonth, 110)
        XCTAssertEqual(workout.trend.count, 2)
        // The map: five three-point zones and the four mid-range ones.
        XCTAssertEqual(workout.zones[5...9].compactMap { $0 }.count, 5)
        XCTAssertEqual(workout.zones[1...4].compactMap { $0 }.count, 4)
    }

    func testAnAthleteInAGroupClassKeepsTheGameCard() {
        var group = Program(name: "Elite U10", ageGroup: .u10)
        group.enrolledStudentIds = [client.id, mate.id]
        var program = privateProgram()
        program.enrolledStudentIds = [client.id]
        let sessions = [lesson(month: 12, day: 5, threes: 4, twos: 5, freeThrows: 8, program: program)]
        XCTAssertNil(card(sessions, programs: [group, program]).workout)
        XCTAssertNil(card([], programs: [group], student: mate).workout)
    }

    /// Both sides render at the card's size, with one lesson and with a
    /// season; TEST_RUNNER_HOOPWISE_RENDER_CARDS=1 writes them and prints
    /// the folder.
    func testTheWorkoutCardRenders() throws {
        let write = ProcessInfo.processInfo.environment["HOOPWISE_RENDER_CARDS"] == "1"
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("workout-cards", isDirectory: true)
        if write {
            try? FileManager.default.removeItem(at: folder)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        }
        let program = privateProgram()
        let season = [(10, 3, 4, 6), (17, 3, 5, 6), (24, 4, 5, 7)].map {
            lesson(month: 11, day: $0.0, threes: $0.1, twos: $0.2, freeThrows: $0.3, program: program)
        } + [lesson(month: 12, day: 5, threes: 5, twos: 6, freeThrows: 8, program: program)]
        let previous = AreaLanguage.choice(for: .playerCard)
        defer { AreaLanguage.set(previous, for: .playerCard) }
        for chinese in [false, true] {
            AreaLanguage.set(chinese ? .chinese : .english, for: .playerCard)
            // Ten lessons, every one attended: the attendance strength shares the back.
            let long = (1...6).map { lesson(month: 10, day: $0 * 4, threes: 3, twos: 4, freeThrows: 6, program: program) } + season
            for (name, sessions, line) in [("one", Array(season.suffix(1)), ""), ("season", season, ""),
                                           ("strength", long, ""), ("coach", long, "Great month — elbow in on the release.")] {
                let facts = AthleteCardFacts.make(student: client, players: [], programs: [program], sessions: sessions,
                                                  drills: [], categoryHex: "#0A84FF", coach: "", academy: "Riverside",
                                                  coachLine: line, now: now, chinese: chinese)
                if name == "strength" { XCTAssertFalse(facts.strengths.isEmpty, "ten of ten lessons is a strength") }
                XCTAssertNotNil(facts.workout)
                let image = try XCTUnwrap(AthleteCardRenderer.shareImage(facts, scale: 2))
                XCTAssertEqual(image.size.height, AthleteCardLayout.size.height + 2 * AthleteCardSpread.gap, accuracy: 1)
                if write {
                    try image.pngData()?.write(to: folder.appendingPathComponent("workout-\(chinese ? "zh" : "en")-\(name).png"))
                }
            }
        }
        if write { print("WORKOUT CARDS: \(folder.path)") }
    }
}
