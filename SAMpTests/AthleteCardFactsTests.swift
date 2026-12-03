import XCTest
@testable import Hoopwise

/// The player card (16 Nov 2026): every number is a fact the app has — this
/// month's classes where attendance was taken, games, and what the classes
/// they ATTENDED trained. Nothing invented.
@MainActor
final class AthleteCardFactsTests: XCTestCase {

    private let now = Calendar.current.date(from: DateComponents(year: 2026, month: 11, day: 20, hour: 12))!
    private var student = Student(name: "Maya Chen", chineseName: "陈玛雅")
    private lazy var program: Program = {
        var p = Program(name: "Elite U8", ageGroup: .u8)
        p.enrolledStudentIds = [student.id]
        return p
    }()

    private func drill(_ scores: [DrillAttribute: Int]) -> DrillItem {
        var d = DrillItem(name: "D", category: .skills, durationMinutes: 10)
        d.tags = AttributeProfile(scores: scores).tags(byCoach: true)
        return d
    }

    private func session(month: Int = 11, day: Int, plan: DrillItem? = nil, present: Bool = false,
                         excused: Bool = false, games: [SessionGame] = []) -> SessionEvent {
        let start = Calendar.current.date(from: DateComponents(year: 2026, month: month, day: day, hour: 9))!
        var s = SessionEvent(programId: program.id, title: "U8", date: start, startTime: start,
                             endTime: start.addingTimeInterval(3600), status: .completed, attendeeIds: [])
        if let plan {
            s.curriculum.skillDrillIds = [plan.id]
            s.curriculum.skillsMinutes = 30
        }
        if present { s.actualAttendeeIds = [student.id] }
        if excused { s.excusedAbsences = [student.id] }
        s.games = games
        return s
    }

    private func game(points: Int) -> SessionGame {
        let id = UUID()
        return SessionGame(sessionId: UUID(), gameType: .twoTeam,
                           playerStats: [SessionPlayerStats(playerId: student.id, gameId: id, teamId: UUID(),
                                                            points: points, rebounds: 2, assists: 1)],
                           basketValue: 2, status: .completed)
    }

    private func card(_ sessions: [SessionEvent], drills: [DrillItem] = []) -> AthleteCardFacts {
        AthleteCardFacts.make(student: student, players: [], programs: [program], sessions: sessions, drills: drills,
                              categoryHex: "#007AFF", coach: "Jordan", academy: "Riverside", now: now)
    }

    func testClassesCountOnlyWhereAttendanceWasTaken() {
        let c = card([
            session(day: 3, present: true),
            session(day: 10, excused: true),
            session(day: 17),                 // roll call never taken: not a miss
            session(month: 10, day: 27, present: true),   // last month
        ])
        XCTAssertEqual(c.classesAttended, 1)
        XCTAssertEqual(c.classesExpected, 2, "the class nobody marked is left out — unmarked is not absent")
    }

    func testTheOctagonReadsOnlyClassesTheyAttended() {
        let passing = drill([.passing: 3]), defense = drill([.defense: 3])
        let c = card([session(day: 3, plan: passing, present: true),
                      session(day: 10, plan: defense)], drills: [passing, defense])
        XCTAssertEqual(c.trainedScope, .month)
        XCTAssertEqual(c.trainedClasses, 1)
        XCTAssertEqual(c.trained[.passing] ?? 0, 1, accuracy: 0.001)
        XCTAssertEqual(c.trained[.defense] ?? 0, 0, accuracy: 0.001, "a class they missed did not train them")
    }

    func testOctagonFallsBackToEveryClassThenToNothing() {
        let passing = drill([.passing: 3])
        let earlier = card([session(month: 10, day: 6, plan: passing, present: true)], drills: [passing])
        XCTAssertEqual(earlier.trainedScope, .allTime)
        let none = card([session(day: 3, present: true)])
        XCTAssertEqual(none.trainedScope, .none)
        XCTAssertTrue(none.trained.isEmpty, "no plan, no octagon — never a guess")
    }

    func testGamesPerGameAndThisMonth() {
        let c = card([session(month: 10, day: 6, games: [game(points: 4)]),
                      session(day: 3, games: [game(points: 8)])])
        XCTAssertEqual(c.gamesPlayed, 2)
        XCTAssertEqual(c.gamesThisMonth, 1)
        XCTAssertEqual(c.perGame[.points] ?? 0, 6, accuracy: 0.001)
        XCTAssertTrue(card([]).perGame.isEmpty, "no games, no averages")
    }

    /// 3 Dec 2026 (Luther: a player with three December games still had
    /// November's card with 0 games): in a month's first week the card in the
    /// app is last month's only while this month is empty for the athlete.
    func testTheCardMovesToThisMonthOnceTheAthleteHasSomethingInIt() {
        let third = Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 3, hour: 12))!
        func make(_ sessions: [SessionEvent], _ period: AthleteCardFacts.Period = .live) -> AthleteCardFacts {
            AthleteCardFacts.make(student: student, players: [], programs: [program], sessions: sessions, drills: [],
                                  categoryHex: "#007AFF", coach: "", academy: "", now: third, period: period)
        }
        let november = session(day: 24, present: true)
        XCTAssertEqual(make([november]).monthNumber, 11, "nothing in December yet: November's card")
        XCTAssertEqual(make([november, session(month: 12, day: 2)]).monthNumber, 11,
                       "a December class nobody marked is not something of theirs")

        let december = session(month: 12, day: 2, present: true, games: [game(points: 4), game(points: 2)])
        let live = make([november, december])
        XCTAssertEqual(live.monthNumber, 12)
        XCTAssertEqual(live.gamesThisMonth, 2)
        XCTAssertEqual(live.classesAttended, 1)

        let sheet = make([november, december], .byDate)
        XCTAssertEqual(sheet.monthNumber, 11, "a sheet printed in the first week is one month for everyone")
        XCTAssertEqual(sheet.gamesThisMonth, 0)
        XCTAssertEqual(make([november, december], .month(third)).gamesThisMonth, 2, "the month the coach chose")

        let choices = AthleteCardFacts.monthChoices(now: third)
        XCTAssertEqual(choices.map { Calendar.current.component(.month, from: $0) }, [11, 12])
    }

    func testNamesProgramAndNothingInvented() {
        LocalizationManager.shared.currentLanguage = .english
        let c = card([])
        XCTAssertEqual(c.name, "Maya Chen")
        XCTAssertEqual(c.secondName, "陈玛雅")
        XCTAssertEqual(c.program, "Elite U8")
        XCTAssertNil(c.ageGroup, "U8 is already in the program's name")
        XCTAssertNil(c.jersey, "no number given, none shown")
        XCTAssertEqual(c.academy, "Riverside")
    }

    func testTheCardRendersBothSidesTheSameSize() throws {
        let c = card([session(day: 3, present: true, games: [game(points: 6)])])
        let front = try XCTUnwrap(AthleteCardRenderer.image(AthleteCardFront(card: c), scale: 1))
        let back = try XCTUnwrap(AthleteCardRenderer.image(AthleteCardBack(card: c), scale: 1))
        XCTAssertEqual(front.size, AthleteCardLayout.size)
        XCTAssertEqual(back.size, front.size, "front and back must line up when printed")
        let share = try XCTUnwrap(AthleteCardRenderer.shareImage(c, scale: 1))
        XCTAssertGreaterThan(share.size.width, share.size.height, "front and back side by side")
        let pdf = try XCTUnwrap(AthleteCardRenderer.printSheet([c, c]))
        let document = try XCTUnwrap(CGPDFDocument(CGDataProvider(data: pdf as CFData)!))
        XCTAssertEqual(document.numberOfPages, 2, "fronts, then backs")
    }

    /// The header runs out to the colour behind the child in their photo: the
    /// corners of the photo, not its middle.
    func testTheHeaderColourIsThePhotoBackground() throws {
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: 120, height: 120))
        let photo = renderer.jpegData(withCompressionQuality: 0.95) { ctx in
            UIColor(red: 0.2, green: 0.6, blue: 0.3, alpha: 1).setFill()       // the swatch
            ctx.fill(CGRect(x: 0, y: 0, width: 120, height: 120))
            UIColor.orange.setFill()                                             // the child
            ctx.cgContext.fillEllipse(in: CGRect(x: 20, y: 20, width: 80, height: 80))
        }
        let hex = try XCTUnwrap(AthleteCardFacts.backgroundHex(ofPhoto: photo))
        let value = try XCTUnwrap(UInt32(hex.dropFirst(), radix: 16))
        XCTAssertEqual(Double((value >> 16) & 0xFF) / 255, 0.2, accuracy: 0.05)
        XCTAssertEqual(Double((value >> 8) & 0xFF) / 255, 0.6, accuracy: 0.05)
        XCTAssertEqual(Double(value & 0xFF) / 255, 0.3, accuracy: 0.05)
        XCTAssertGreaterThan(AthleteCardFacts.luminance(ofHex: "#F5F0E6"), 0.72, "cream takes dark type")
        XCTAssertLessThan(AthleteCardFacts.luminance(ofHex: hex), 0.72, "green keeps white type")
    }

    /// The back compares the athlete with the group (27 Nov 2026): the
    /// group's average on each skill two or more of its athletes are rated on.
    func testTheGroupAverageIsTheProgramsRatedAthletes() {
        let mate = UUID(), outsider = UUID()
        var group = program
        group.enrolledStudentIds = [student.id, mate]
        func player(_ id: UUID, _ ratings: [DrillAttribute: Int]) -> Player {
            var p = Player(studentId: id)
            for (axis, r) in ratings { p.skills.setRating(r, for: axis) }
            return p
        }
        let players = [player(student.id, [.shooting: 8, .defense: 4]),
                       player(mate, [.shooting: 4]),
                       player(outsider, [.shooting: 10, .defense: 10])]
        let card = AthleteCardFacts.make(student: student, players: players, programs: [group], sessions: [], drills: [],
                                         categoryHex: "#007AFF", coach: "Jordan", academy: "Riverside", now: now)
        XCTAssertEqual(card.evaluation[.shooting] ?? 0, 0.8, accuracy: 0.001)
        XCTAssertEqual(card.groupEvaluation[.shooting] ?? 0, 0.6, accuracy: 0.001, "the two in the program, not the outsider")
        XCTAssertNil(card.groupEvaluation[.defense], "one rated athlete is not a group")
        // A private client has no group to compare with.
        var privateProgram = group
        privateProgram.programType = .privateSessions
        XCTAssertTrue(AthleteCardFacts.make(student: student, players: players, programs: [privateProgram], sessions: [], drills: [],
                                            categoryHex: "#007AFF", coach: "Jordan", academy: "Riverside", now: now).groupEvaluation.isEmpty)
    }

    /// The print sheet (27 Nov 2026 — the printed backs sat off their fronts):
    /// the grid is centred, and each back is where its front lands when the
    /// sheet is turned over, either way.
    @MainActor func testEachBackLiesBehindItsFrontWhicheverWayTheSheetTurns() {
        let page = AthleteCardRenderer.pageSize
        let origin = AthleteCardRenderer.gridOrigin
        let last = AthleteCardRenderer.frame(index: AthleteCardRenderer.perPage - 1, back: false, flip: .shortEdge)
        XCTAssertEqual(origin.x, page.width - last.maxX, accuracy: 0.01, "as much room left as right")
        XCTAssertEqual(origin.y, page.height - last.maxY, accuracy: 0.01, "as much room above as below")
        for index in 0..<AthleteCardRenderer.perPage {
            let front = AthleteCardRenderer.frame(index: index, back: false, flip: .shortEdge)
            // Turned across the short edge: left and right swap.
            let short = AthleteCardRenderer.frame(index: index, back: true, flip: .shortEdge)
            XCTAssertEqual(short.minX, page.width - front.maxX, accuracy: 0.01)
            XCTAssertEqual(short.minY, front.minY, accuracy: 0.01)
            // Turned across the long edge: top and bottom swap.
            let long = AthleteCardRenderer.frame(index: index, back: true, flip: .longEdge)
            XCTAssertEqual(long.minX, front.minX, accuracy: 0.01)
            XCTAssertEqual(long.minY, page.height - front.maxY, accuracy: 0.01)
        }
        XCTAssertEqual(CardPrint.instructions(flip: .shortEdge, chinese: false).count,
                       CardPrint.instructions(flip: .longEdge, chinese: true).count)
        XCTAssertTrue(CardPrint.sheetLines(flip: .longEdge, chinese: false)[1].contains("long edge"))
    }
}
