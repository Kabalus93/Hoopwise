import XCTest
import SwiftUI
import PDFKit
@testable import Hoopwise

/// The printed card sheet (1 Dec 2026, the print shop's review of the first
/// run): A4, square corners, bleed, no border at the edge, and each back
/// exactly behind its own front. And a card made in a month's first week is
/// last month's card.
@MainActor
final class AthleteCardPrintTests: XCTestCase {

    private func date(_ year: Int, _ month: Int, _ day: Int) -> Date {
        Calendar.current.date(from: DateComponents(year: year, month: month, day: day, hour: 12))!
    }

    private let students: [Student] = (0..<10).map { Student(name: "Player \($0 + 1)", chineseName: ["刘晨", "方书昊", "陈玛雅"][$0 % 3]) }
    private lazy var program: Program = {
        var p = Program(name: "Elite U10", ageGroup: .u10)
        p.enrolledStudentIds = students.map(\.id)
        return p
    }()
    private var players: [Player] {
        students.enumerated().map { i, student in
            var p = Player(studentId: student.id)
            for (n, axis) in DrillAttribute.allCases.enumerated() { p.skills.setRating(4 + (i + n * 3) % 4, for: axis) }
            return p
        }
    }

    /// A November class with a game everyone played in, `present` marked.
    private func session(day: Int, month: Int = 11) -> SessionEvent {
        let start = Calendar.current.date(from: DateComponents(year: 2026, month: month, day: day, hour: 9))!
        let gameId = UUID(), team = UUID()
        var s = SessionEvent(programId: program.id, title: "U10", date: start, startTime: start,
                             endTime: start.addingTimeInterval(3600), status: .completed, attendeeIds: [])
        s.games = [SessionGame(id: gameId, sessionId: s.id, gameType: .twoTeam,
                               playerStats: students.enumerated().map { i, student in
                                   SessionPlayerStats(playerId: student.id, gameId: gameId, teamId: team,
                                                      points: (i * 2) % 7, rebounds: i % 4, assists: (i + 1) % 3, steals: i % 2, blocks: i == 0 ? 1 : 0)
                               }, basketValue: 2, status: .completed)]
        s.actualAttendeeIds = students.map(\.id)
        return s
    }

    private func card(_ index: Int, now: Date, sessions: [SessionEvent]) -> AthleteCardFacts {
        AthleteCardFacts.make(student: students[index], players: players, programs: [program], sessions: sessions,
                              drills: [], categoryHex: "#0A84FF", coach: "Jordan", academy: "Riverside Basketball",
                              now: now, chinese: true)
    }

    // MARK: The card's month

    func testACardMadeInTheFirstWeekIsLastMonths() {
        let calendar = Calendar.current
        func month(_ d: Date) -> DateComponents { calendar.dateComponents([.year, .month], from: AthleteCardFacts.cardMonth(for: d).lowerBound) }
        XCTAssertEqual(month(date(2026, 12, 1)).month, 11)
        XCTAssertEqual(month(date(2026, 12, 7)).month, 11)
        XCTAssertEqual(month(date(2026, 12, 8)).month, 12)
        XCTAssertEqual(month(date(2027, 1, 3)), DateComponents(year: 2026, month: 12), "across the new year")

        // Made on 1 December: November's classes and games fill "This month".
        let november = [session(day: 7), session(day: 14), session(day: 21)]
        let early = card(0, now: date(2026, 12, 1), sessions: november)
        XCTAssertEqual(early.monthNumber, 11)
        XCTAssertEqual(early.classesAttended, 3)
        XCTAssertEqual(early.classesExpected, 3)
        XCTAssertEqual(early.gamesThisMonth, 3)
        // Made on the 8th with one December class: December's card.
        let december = november + [session(day: 2, month: 12)]
        let later = card(0, now: date(2026, 12, 8), sessions: december)
        XCTAssertEqual(later.monthNumber, 12)
        XCTAssertEqual(later.classesAttended, 1)
        XCTAssertEqual(later.gamesPlayed, 4, "the averages are still over every game")
    }

    // MARK: Who gets a card

    /// The print setup's choices (1 Dec 2026): conditions an athlete must
    /// ALL meet, names unticked by hand, copies.
    func testWhoGetsACard() {
        let november = [session(day: 7), session(day: 14)]
        var cards = students.indices.map { card($0, now: date(2026, 12, 1), sessions: november) }
        XCTAssertTrue(cards.allSatisfy { CardPrint.Only.playedGame.passes($0) && CardPrint.Only.attended.passes($0) })
        XCTAssertTrue(cards.allSatisfy { !CardPrint.Only.hasPhoto.passes($0) }, "no one in the fixture has a photo")
        XCTAssertTrue(cards.allSatisfy(CardPrint.Only.evaluated.passes))

        // A newcomer: no games, not at class, not rated.
        let newcomer = Student(name: "New Kid")
        var roomier = program
        roomier.enrolledStudentIds.append(newcomer.id)
        cards.append(AthleteCardFacts.make(student: newcomer, players: players, programs: [roomier], sessions: november,
                                           drills: [], categoryHex: "#0A84FF", coach: "", academy: "", now: date(2026, 12, 1)))
        let everyone = CardPrint.Selection.make(cards: cards, only: [], unticked: [], copies: 1)
        XCTAssertEqual(everyone.ids.count, 11, "no condition on: everyone")
        XCTAssertEqual(everyone, .everyone(cards))

        let played = CardPrint.Selection.make(cards: cards, only: [.playedGame], unticked: [], copies: 1)
        XCTAssertEqual(played.ids.count, 10)
        XCTAssertFalse(played.ids.contains(newcomer.id))
        XCTAssertEqual(CardPrint.leftOut(cards[10], by: [.attended, .playedGame]), .playedGame, "the first reason in the list's order")
        XCTAssertNil(CardPrint.leftOut(cards[0], by: [.attended, .playedGame, .evaluated]))
        XCTAssertTrue(CardPrint.Selection.make(cards: cards, only: [.playedGame, .hasPhoto], unticked: [], copies: 1).ids.isEmpty,
                      "every condition that is on must be met")

        // Unticked by hand, and copies side by side in the roster's order.
        let two = CardPrint.Selection.make(cards: cards, only: [.attended], unticked: [students[1].id, students[2].id], copies: 2)
        XCTAssertEqual(two.ids.count, 8)
        XCTAssertEqual(two.cardCount, 16)
        let laid = two.apply(to: cards)
        XCTAssertEqual(laid.count, 16)
        XCTAssertEqual(laid.prefix(4).map(\.studentId), [students[0].id, students[0].id, students[3].id, students[3].id])
        XCTAssertEqual(CardPrint.Selection.make(cards: cards, only: [], unticked: [], copies: 99).copies, CardPrint.maxCopies)

        // The conditions are remembered on the device.
        let before = CardPrint.only
        defer { CardPrint.only = before }
        CardPrint.only = [.attended, .playedGame]
        XCTAssertEqual(CardPrint.only, [.attended, .playedGame])
        CardPrint.only = []
        XCTAssertTrue(CardPrint.only.isEmpty)
    }

    /// 3 Dec 2026: each name in "Choose by name" has the athlete's photo.
    func testANameRowShowsThePhotoOrInitials() throws {
        XCTAssertEqual(CardPrintFace.initials("Liú Chén Lín"), "LC")
        XCTAssertEqual(CardPrintFace.initials("Leo"), "L")
        XCTAssertEqual(CardPrintFace.initials("刘宸麟"), "麟")
        let picture = UIGraphicsImageRenderer(size: CGSize(width: 600, height: 800)).image { context in
            UIColor.systemTeal.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 600, height: 800))
        }
        var withPhoto = students[0]
        withPhoto.profileImageData = picture.jpegData(compressionQuality: 0.8)
        let november = [session(day: 7)]
        let card = AthleteCardFacts.make(student: withPhoto, players: players, programs: [program], sessions: november,
                                         drills: [], categoryHex: "#0A84FF", coach: "", academy: "",
                                         now: date(2026, 12, 1), chinese: false)
        let small = try XCTUnwrap(CardPrintFace.thumbnail(for: card))
        XCTAssertLessThanOrEqual(max(small.size.width, small.size.height), 144, "decoded small, never at full size")
        XCTAssertNil(CardPrintFace.thumbnail(for: self.card(1, now: date(2026, 12, 1), sessions: november)),
                     "no photo: initials")
    }

    /// The "who" block as a picture (HOOPWISE_RENDER_CARDS=1 writes it).
    func testTheWhoBlockDraws() throws {
        let november = [session(day: 7), session(day: 14)]
        var cards = students.indices.map { card($0, now: date(2026, 12, 1), sessions: november) }
        var pictured = students[1]
        pictured.profileImageData = UIGraphicsImageRenderer(size: CGSize(width: 400, height: 400)).image { context in
            UIColor.systemTeal.setFill(); context.fill(CGRect(x: 0, y: 0, width: 400, height: 400))
            UIColor.white.setFill(); context.cgContext.fillEllipse(in: CGRect(x: 120, y: 80, width: 160, height: 160))
        }.jpegData(compressionQuality: 0.8)
        cards[1] = AthleteCardFacts.make(student: pictured, players: players, programs: [program], sessions: november,
                                         drills: [], categoryHex: "#0A84FF", coach: "", academy: "", now: date(2026, 12, 1), chinese: true)
        let newcomer = Student(name: "New Kid", chineseName: "新同学")
        var roomier = program
        roomier.enrolledStudentIds.append(newcomer.id)
        cards.append(AthleteCardFacts.make(student: newcomer, players: players, programs: [roomier], sessions: november,
                                           drills: [], categoryHex: "#0A84FF", coach: "", academy: "", now: date(2026, 12, 1), chinese: true))
        for (name, open) in [("who", false), ("who-names", true)] {
            let view = CardPrintWho(cards: cards, only: .constant([.playedGame]), unticked: .constant([students[2].id]),
                                    copies: .constant(2), namesOpen: open)
                .padding(20)
                .frame(width: 390)
                .background(Color.white)
                .environment(\.colorScheme, .light)
            let image = try XCTUnwrap(AthleteCardRenderer.image(view, scale: 2))
            XCTAssertGreaterThan(image.size.height, open ? 600 : 300)
            if ProcessInfo.processInfo.environment["HOOPWISE_RENDER_CARDS"] == "1" {
                let folder = FileManager.default.temporaryDirectory.appendingPathComponent("card-who", isDirectory: true)
                try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                try image.pngData()?.write(to: folder.appendingPathComponent("\(name).png"))
                print("CARD WHO: \(folder.path)")
            }
        }
    }

    // MARK: The sheet

    func testTheSheetIsA4WithTheCardsEdgeToEdge() {
        let page = AthleteCardRenderer.pageSize
        XCTAssertEqual(page.width * 25.4 / 72, 297, accuracy: 0.0001, "A4 landscape, to the millimetre")
        XCTAssertEqual(page.height * 25.4 / 72, 210, accuracy: 0.0001)
        XCTAssertEqual(AthleteCardRenderer.columns, 4)
        XCTAssertEqual(AthleteCardRenderer.rows, 2)
        XCTAssertEqual(AthleteCardRenderer.bleed, 8.504, accuracy: 0.01, "3 mm")
        XCTAssertEqual(AthleteCardRenderer.printSize, CGSize(width: 180, height: 252), "2.5 × 3.5 in at the cut")

        let count = AthleteCardRenderer.perPage, columns = AthleteCardRenderer.columns
        let cuts = (0..<count).map { AthleteCardRenderer.frame(index: $0, back: false, flip: .shortEdge) }
        // ONE cut between neighbours: the cards touch.
        XCTAssertEqual(cuts[0].maxX, cuts[1].minX, accuracy: 0.001)
        XCTAssertEqual(cuts[0].maxY, cuts[columns].minY, accuracy: 0.001)
        let lines = AthleteCardRenderer.cutLines()
        XCTAssertEqual(lines.x.count, 5, "five cuts down the sheet")
        XCTAssertEqual(lines.y.count, 3, "three across")

        // The block is in the sheet's middle, to a thousandth of a point.
        let origin = AthleteCardRenderer.gridOrigin
        XCTAssertEqual(origin.x, page.width - cuts[count - 1].maxX, accuracy: 0.001)
        XCTAssertEqual(origin.y, page.height - cuts[count - 1].maxY, accuracy: 0.001)

        // Bleed round the OUTSIDE of the block only; nothing printed for one
        // card runs onto another.
        let printed = (0..<count).map { AthleteCardRenderer.printedFrame(index: $0, count: count, back: false, flip: .shortEdge) }
        let whole = printed.dropFirst().reduce(printed[0]) { $0.union($1) }
        XCTAssertEqual(whole.minX, AthleteCardRenderer.inkBounds.minX, accuracy: 0.001)
        XCTAssertEqual(whole.maxY, AthleteCardRenderer.inkBounds.maxY, accuracy: 0.001)
        XCTAssertEqual(printed[0].minX, cuts[0].minX - AthleteCardRenderer.bleed, accuracy: 0.001, "outer left: bleed")
        XCTAssertEqual(printed[0].maxX, cuts[0].maxX, accuracy: 0.001, "towards a neighbour: none")
        XCTAssertEqual(printed[1], CGRect(x: cuts[1].minX, y: cuts[1].minY - AthleteCardRenderer.bleed,
                                          width: cuts[1].width, height: cuts[1].height + AthleteCardRenderer.bleed))
        for (i, rect) in printed.enumerated() {
            for (j, other) in cuts.enumerated() where j != i {
                let overlap = rect.intersection(other)
                XCTAssertTrue(overlap.isNull || overlap.width < 0.01 || overlap.height < 0.01, "card \(i) never prints on card \(j)")
            }
        }
        // All of it, the crosses and the words' rows inside what a laser prints (4.2 mm ≈ 12 pt).
        let printable = CGRect(origin: .zero, size: page).insetBy(dx: 12, dy: 12)
        XCTAssertTrue(printable.insetBy(dx: 10, dy: 10).contains(AthleteCardRenderer.inkBounds))
        for cross in AthleteCardRenderer.registrationCrosses {
            XCTAssertTrue(printable.contains(CGRect(x: cross.x - 5, y: cross.y - 5, width: 10, height: 10)))
            XCTAssertFalse(AthleteCardRenderer.inkBounds.insetBy(dx: -8, dy: -8).contains(cross))
            XCTAssertFalse(lines.x.contains { abs($0 - cross.x) < 8 } || lines.y.contains { abs($0 - cross.y) < 8 }, "clear of every cut line")
        }
        let rule = AthleteCardRenderer.scaleRule
        XCTAssertEqual((rule.end.x - rule.start.x) * 25.4 / 72, 50, accuracy: 0.0001, "the rule is 50 mm")
        XCTAssertTrue(printable.contains(rule.start) && printable.contains(rule.end))
        XCTAssertFalse(lines.x.contains { $0 > rule.start.x - 2 && $0 < rule.end.x + 2 }, "the rule crosses no cut line")

        // Each back lies behind its own front, either way the sheet turns —
        // and so do the cut lines and the crosses.
        for index in 0..<count {
            let front = cuts[index]
            let short = AthleteCardRenderer.frame(index: index, back: true, flip: .shortEdge)
            XCTAssertEqual(short.minX, page.width - front.maxX, accuracy: 0.001)
            XCTAssertEqual(short.minY, front.minY, accuracy: 0.001)
            let long = AthleteCardRenderer.frame(index: index, back: true, flip: .longEdge)
            XCTAssertEqual(long.minX, front.minX, accuracy: 0.001)
            XCTAssertEqual(long.minY, page.height - front.maxY, accuracy: 0.001)
            // THE SECOND ROW IS HEAD DOWN, and a card still turns over like
            // a page: turned on the short edge the back is the same way up
            // as its front, on the long edge the other way.
            let frontDown = AthleteCardRenderer.isHeadDown(index: index, back: false, flip: .shortEdge)
            XCTAssertEqual(frontDown, index >= columns)
            XCTAssertEqual(AthleteCardRenderer.isHeadDown(index: index, back: true, flip: .shortEdge), frontDown)
            XCTAssertEqual(AthleteCardRenderer.isHeadDown(index: index, back: true, flip: .longEdge), !frontDown)
        }
        for flip in CardPrint.Flip.allCases {
            let back = AthleteCardRenderer.cutLines(back: true, flip: flip)
            XCTAssertEqual(back.x.count, 5); XCTAssertEqual(back.y.count, 3)
            for (a, b) in zip(lines.x, back.x) { XCTAssertEqual(a, b, accuracy: 0.001) }
            for (a, b) in zip(lines.y, back.y) { XCTAssertEqual(a, b, accuracy: 0.001) }
        }
        for cross in AthleteCardRenderer.registrationCrosses {
            XCTAssertTrue(AthleteCardRenderer.registrationCrosses.contains { abs($0.x - (page.width - cross.x)) < 0.001 && abs($0.y - cross.y) < 0.001 })
            XCTAssertTrue(AthleteCardRenderer.registrationCrosses.contains { abs($0.x - cross.x) < 0.001 && abs($0.y - (page.height - cross.y)) < 0.001 })
        }

        // A sheet that is not full: a card beside an empty place gets its
        // bleed there, and only the cuts its cards need are drawn.
        let three = (0..<3).map { AthleteCardRenderer.printedFrame(index: $0, count: 3, back: false, flip: .shortEdge) }
        XCTAssertEqual(three[2].maxX, cuts[2].maxX + AthleteCardRenderer.bleed, accuracy: 0.001)
        XCTAssertEqual(three[2].maxY, cuts[2].maxY + AthleteCardRenderer.bleed, accuracy: 0.001)
        XCTAssertEqual(three[1].maxX, cuts[1].maxX, accuracy: 0.001)
        let few = AthleteCardRenderer.cutLines(count: 3)
        XCTAssertEqual(few.x.count, 4); XCTAssertEqual(few.y.count, 2)
        // …and its backs still mirror its fronts.
        let fewBack = AthleteCardRenderer.cutLines(count: 3, back: true, flip: .shortEdge)
        for (a, b) in zip(few.x, fewBack.x.reversed()) { XCTAssertEqual(a, page.width - b, accuracy: 0.001) }
    }

    func testMovingTheBacksIsInHalfMillimetres() {
        XCTAssertEqual(CardPrint.clampedShift(0.74), 0.5)
        XCTAssertEqual(CardPrint.clampedShift(-1.26), -1.5)
        XCTAssertEqual(CardPrint.clampedShift(9), CardPrint.maxShift)
        XCTAssertEqual(CardPrint.shiftWords(1.5, horizontal: true, chinese: false), "1.5 mm right")
        XCTAssertEqual(CardPrint.shiftWords(-0.5, horizontal: true, chinese: false), "0.5 mm left")
        XCTAssertEqual(CardPrint.shiftWords(1, horizontal: false, chinese: false), "1.0 mm down")
        XCTAssertEqual(CardPrint.shiftWords(0, horizontal: false, chinese: false), "Not moved")
        XCTAssertEqual(CardPrint.shiftWords(-2, horizontal: false, chinese: true), "向上 2.0 毫米")
        XCTAssertEqual(CardPrint.sheetLines(flip: .shortEdge, chinese: false).count, 3)
        XCTAssertEqual(CardPrint.instructions(flip: .shortEdge, chinese: true).count,
                       CardPrint.instructions(flip: .longEdge, chinese: false).count)
    }

    func testTheMoveTheBacksRowsDraw() throws {
        let view = CardPrintBackShift(shift: .constant(CGSize(width: 1.5, height: -0.5)))
            .padding(20).frame(width: 390).background(Color.white).environment(\.colorScheme, .light)
        let image = try XCTUnwrap(AthleteCardRenderer.image(view, scale: 2))
        XCTAssertGreaterThan(image.size.height, 150)
        if ProcessInfo.processInfo.environment["HOOPWISE_RENDER_CARDS"] == "1" {
            let folder = FileManager.default.temporaryDirectory.appendingPathComponent("card-who", isDirectory: true)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try image.pngData()?.write(to: folder.appendingPathComponent("move-the-backs.png"))
        }
    }

    // MARK: The printed card

    /// RGBA at a point given in the picture's own points.
    private func sampler(_ image: UIImage) throws -> (CGFloat, CGFloat) -> (r: Int, g: Int, b: Int, a: Int) {
        let cg = try XCTUnwrap(image.cgImage)
        let w = cg.width, h = cg.height
        var bytes = [UInt8](repeating: 0, count: w * h * 4)
        let context = try XCTUnwrap(CGContext(data: &bytes, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                              space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
        let scale = CGFloat(w) / image.size.width
        return { x, y in
            let px = min(w - 1, max(0, Int(x * scale))), py = min(h - 1, max(0, Int(y * scale)))
            let i = (py * w + px) * 4
            return (Int(bytes[i]), Int(bytes[i + 1]), Int(bytes[i + 2]), Int(bytes[i + 3]))
        }
    }
    private func near(_ a: (r: Int, g: Int, b: Int, a: Int), _ b: (r: Int, g: Int, b: Int, a: Int), _ tolerance: Int = 14) -> Bool {
        abs(a.r - b.r) <= tolerance && abs(a.g - b.g) <= tolerance && abs(a.b - b.b) <= tolerance && abs(a.a - b.a) <= tolerance
    }

    func testThePrintedCardIsSquareUnframedAndBleeds() throws {
        let facts = card(0, now: date(2026, 12, 1), sessions: [session(day: 7), session(day: 14), session(day: 21)])
        let size = AthleteCardLayout.size
        let b = AthleteCardRenderer.bleed * size.width / AthleteCardRenderer.printSize.width   // the bleed in card points
        for back in [false, true] {
            let picture = try XCTUnwrap(AthleteCardRenderer.printPicture(facts, back: back))
            XCTAssertEqual(picture.size.width, size.width + 2 * b, accuracy: 1, "the card and its bleed")
            XCTAssertEqual(picture.size.height, size.height + 2 * b, accuracy: 1)
            let at = try sampler(picture)
            // Ink to the very corners of the bleed: nothing clipped round, nothing left white.
            for corner in [(1.0, 1.0), (picture.size.width - 2, 1), (1, picture.size.height - 2), (picture.size.width - 2, picture.size.height - 2)] {
                XCTAssertEqual(at(corner.0, corner.1).a, 255, "\(back ? "back" : "front") corner \(corner) is printed")
            }
            // The cut corners are square: just inside each cut corner is the card's colour, opaque.
            XCTAssertEqual(at(b + 1, b + 1).a, 255)
            XCTAssertEqual(at(b + size.width - 2, b + size.height - 2).a, 255)
            // Across the cut line the colour simply carries on — left, right,
            // top, bottom — so there is no border for an off cut to show.
            let y = b + size.height * 0.62, x = b + size.width * 0.28
            XCTAssertTrue(near(at(b - 6, y), at(b + 6, y)), "\(back ? "back" : "front"): left edge")
            XCTAssertTrue(near(at(b + size.width + 6, y), at(b + size.width - 6, y)), "right edge")
            XCTAssertTrue(near(at(x, b - 6), at(x, b + 6)), "top edge")
            XCTAssertTrue(near(at(x, b + size.height + 6), at(x, b + size.height - 6)), "bottom edge")
            XCTAssertTrue(near(at(2, y), at(b + 6, y)), "the bleed's outer edge is the same colour")
        }
        // The print front is the screen front with its edges changed and
        // nothing moved: the same pixel well inside both (the corner number's
        // ring, the month pill, a stat) is the same colour.
        let printed = try sampler(try XCTUnwrap(AthleteCardRenderer.printPicture(facts, back: false)))
        let shown = try sampler(try XCTUnwrap(AthleteCardRenderer.image(AthleteCardFront(card: facts), scale: 2)))
        for point in [(320.0, 19.0), (320.0, 40.0), (180.0, 60.0), (180.0, 310.0), (60.0, 380.0), (300.0, 460.0), (180.0, 150.0)] {
            XCTAssertTrue(near(printed(b + point.0, b + point.1), shown(point.0, point.1), 6), "\(point) is where it is on screen")
        }
        // The header still starts at the card's top (it once slid down when
        // its background moved out from under it). The month-number ring
        // left the top right with the new front; that corner is header colour.
        let corner = shown(320, 18)
        XCTAssertEqual(corner.a, 255)
        XCTAssertFalse(corner.r > 225 && corner.g > 225 && corner.b > 225,
                       "the top right is the header, not stock or a white ring: \(corner)")
        // THE SCREEN CARD IS THE PRINTED ONE without the bleed: square (its
        // very corner is the card's colour, not clear) and unframed (its edge
        // is the same colour as a few points in), front and back.
        for back in [false, true] {
            let side: AnyView = back ? AnyView(AthleteCardBack(card: facts)) : AnyView(AthleteCardFront(card: facts))
            let screen = try XCTUnwrap(AthleteCardRenderer.image(side, scale: 2))
            XCTAssertEqual(screen.size, size)
            let onScreen = try sampler(screen)
            let printedSide = try sampler(try XCTUnwrap(AthleteCardRenderer.printPicture(facts, back: back)))
            for corner in [(0.5, 0.5), (size.width - 1, 0.5), (0.5, size.height - 1), (size.width - 1, size.height - 1)] {
                XCTAssertEqual(onScreen(corner.0, corner.1).a, 255, "\(back ? "back" : "front") \(corner): square on screen")
                XCTAssertTrue(near(onScreen(corner.0, corner.1), printedSide(b + corner.0, b + corner.1), 6), "the same as print at \(corner)")
            }
            let y = size.height * 0.62
            XCTAssertTrue(near(onScreen(1, y), onScreen(8, y)), "no frame at the left edge")
            XCTAssertTrue(near(onScreen(size.width - 1.5, y), onScreen(size.width - 8, y)), "no frame at the right edge")
        }
    }

    /// The card's content sits in the MIDDLE of its cut: as much room left
    /// of it as right (1 Dec 2026, Luther measured a sample that was a
    /// DELIBERATE 1 mm mis-cut and read it as an offset — this pins the true
    /// position). Measured on the back's strengths table, whose rules run
    /// the content's full width.
    func testTheContentIsCentredInTheCut() throws {
        let facts = card(0, now: date(2026, 12, 1), sessions: [session(day: 7), session(day: 14), session(day: 21)])
        XCTAssertFalse(facts.strengths.isEmpty, "the table whose rules are measured")
        let size = AthleteCardLayout.size
        let b = AthleteCardRenderer.bleed * size.width / AthleteCardRenderer.printSize.width
        let picture = try XCTUnwrap(AthleteCardRenderer.printPicture(facts, back: true))
        let at = try sampler(picture)
        let stock = at(2, 2)
        func inked(_ x: CGFloat, _ y: CGFloat) -> Bool {
            let p = at(x, y)
            return abs(p.r - stock.r) > 50 || abs(p.g - stock.g) > 50 || abs(p.b - stock.b) > 50
        }
        // The widest run of ink on any row of the lower half: a table rule.
        var best: (left: CGFloat, right: CGFloat) = (0, 0)
        var y = b + size.height * 0.55
        while y < b + size.height - 30 {
            var left: CGFloat?, right: CGFloat = 0
            var x: CGFloat = 0
            // (Short of the picture's last column: the bleed's outer edge
            // ends on a part pixel there, well outside the cut.)
            while x < picture.size.width - 2 {
                if inked(x, y) { if left == nil { left = x }; right = x }
                x += 0.5
            }
            if let left, right - left > best.right - best.left { best = (left, right) }
            y += 0.5
        }
        XCTAssertGreaterThan(best.right - best.left, size.width * 0.8, "found a rule")
        let roomLeft = best.left - b, roomRight = (b + size.width) - best.right
        XCTAssertEqual(roomLeft, roomRight, accuracy: 1.5, "as much room left of the content as right: \(roomLeft) v \(roomRight)")
        XCTAssertEqual(roomLeft, AthleteCardLayout.backInset, accuracy: 1.5, "the back's side margin")
    }

    /// THE BACK KEEPS ITS MARGINS whatever it holds (2 Dec 2026: with two
    /// strengths the content ran past the top and bottom margins and the
    /// whole back sat higher than its neighbours'). Measured as the first
    /// and the last inked row inside the cut.
    func testTheBackKeepsItsMarginsWhateverItHolds() throws {
        let november = [session(day: 7), session(day: 14), session(day: 21)]
        var cards = students.indices.map { card($0, now: date(2026, 12, 1), sessions: november) }
        XCTAssertTrue(cards.contains { AthleteStrengths.lead($0.strengths).count == 2 }, "a card with two strengths")
        cards.append(AthleteCardFacts.make(
            student: students[0], players: players, programs: [program], sessions: november, drills: [],
            categoryHex: "#0A84FF", coach: "Jordan", academy: "Riverside Basketball",
            coachLine: "Works hard every class, listens, and has started to look up and find the open teammate before the defence is set.",
            now: date(2026, 12, 1), chinese: true))
        let size = AthleteCardLayout.size
        var tops: [CGFloat] = []
        for facts in cards {
            let at = try sampler(try XCTUnwrap(AthleteCardRenderer.image(AthleteCardBack(card: facts), scale: 2)))
            let stock = at(3, 3)
            func inked(_ y: CGFloat) -> Bool {
                stride(from: CGFloat(30), to: size.width - 30, by: 2).contains { x in
                    let p = at(x, y)
                    return abs(p.r - stock.r) > 40 || abs(p.g - stock.g) > 40 || abs(p.b - stock.b) > 40
                }
            }
            let top = try XCTUnwrap(stride(from: CGFloat(0), to: size.height, by: 0.5).first(where: inked))
            let bottom = try XCTUnwrap(stride(from: size.height - 0.5, to: 0, by: -0.5).first(where: inked))
            tops.append(top)
            XCTAssertGreaterThanOrEqual(top, 23, "\(facts.name): nothing above the top margin")
            XCTAssertLessThanOrEqual(bottom, size.height - 23, "\(facts.name): nothing below the foot margin (\(AthleteStrengths.lead(facts.strengths).count) strengths)")
        }
        XCTAssertEqual(tops.max() ?? 0, tops.min() ?? 0, accuracy: 1, "every back starts at the same height")
    }

    /// A page of the sheet as a picture, in page points (y down).
    private func pagePicture(_ pdf: PDFDocument, _ index: Int, mirrored: Bool = false, scale: CGFloat = 3) -> UIImage {
        let page = AthleteCardRenderer.pageSize
        let format = UIGraphicsImageRendererFormat()
        format.scale = scale
        return UIGraphicsImageRenderer(size: page, format: format).image { context in
            UIColor.white.setFill()
            context.fill(CGRect(origin: .zero, size: page))
            let cg = context.cgContext
            if mirrored { cg.translateBy(x: page.width, y: 0); cg.scaleBy(x: -1, y: 1) }
            cg.translateBy(x: 0, y: page.height)
            cg.scaleBy(x: 1, y: -1)
            pdf.page(at: index)?.draw(with: .mediaBox, to: cg)
        }
    }

    /// The PDF itself: fronts then backs, A4 pages, the cards edge to edge
    /// with one dashed cut line between them. HOOPWISE_RENDER_CARDS=1
    /// (TEST_RUNNER_HOOPWISE_RENDER_CARDS=1) writes it, each page as a
    /// picture, the two sides laid on each other as held to the light, and
    /// cut cards; prints the folder.
    func testThePrintSheetIsFrontsThenBacksOnA4() throws {
        let november = [session(day: 7), session(day: 14), session(day: 21)]
        let cards = students.indices.map { card($0, now: date(2026, 12, 1), sessions: november) }
        let previous = AreaLanguage.choice(for: .playerCard)
        AreaLanguage.set(.chinese, for: .playerCard)
        defer { AreaLanguage.set(previous, for: .playerCard) }
        let data = try XCTUnwrap(AthleteCardRenderer.printSheet(cards, flip: .shortEdge, lighten: .off, guide: .dashed,
                                                                backShift: .zero, chinese: true))
        let pdf = try XCTUnwrap(PDFDocument(data: data))
        XCTAssertEqual(pdf.pageCount, 4, "ten cards: two sheets, a front and a back each")
        for index in 0..<pdf.pageCount {
            let box = try XCTUnwrap(pdf.page(at: index)).bounds(for: .mediaBox)
            XCTAssertEqual(box.width * 25.4 / 72, 297, accuracy: 0.01, "A4")
            XCTAssertEqual(box.height * 25.4 / 72, 210, accuracy: 0.01)
        }

        let page = AthleteCardRenderer.pageSize
        let front = pagePicture(pdf, 0), back = pagePicture(pdf, 1)
        let onFront = try sampler(front), onBack = try sampler(back)
        let first = AthleteCardRenderer.frame(index: 0, back: false, flip: .shortEdge)
        let stock = onBack(first.minX + 4, first.minY + 4)
        func differs(_ p: (r: Int, g: Int, b: Int, a: Int), from q: (r: Int, g: Int, b: Int, a: Int), by amount: Int) -> Bool {
            abs(p.r - q.r) > amount || abs(p.g - q.g) > amount || abs(p.b - q.b) > amount
        }
        /// Is anything drawn on the vertical line `x`, between two heights?
        func lineDrawn(_ at: (CGFloat, CGFloat) -> (r: Int, g: Int, b: Int, a: Int), x: CGFloat, from: CGFloat, to: CGFloat, on ground: (r: Int, g: Int, b: Int, a: Int)) -> Bool {
            var y = from
            while y < to {
                for dx in [-0.3, 0, 0.3] where differs(at(x + dx, y), from: ground, by: 60) { return true }
                y += 0.25
            }
            return false
        }
        let ink = AthleteCardRenderer.inkBounds
        let white = (r: 255, g: 255, b: 255, a: 255)
        for x in AthleteCardRenderer.cutLines().x {
            // EDGE TO EDGE: every cut line is drawn in the top and the bottom margin, on both sides…
            for at in [onFront, onBack] {
                XCTAssertTrue(lineDrawn(at, x: x, from: 13, to: ink.minY - 5, on: white), "a cut line in the top margin at \(x)")
                XCTAssertTrue(lineDrawn(at, x: x, from: ink.maxY + 5, to: page.height - 13, on: white), "…and the bottom margin")
            }
        }
        for x in AthleteCardRenderer.cutLines().x.dropFirst().dropLast() {
            // …across the cards on the FRONT (looked for on the pale stock low on a first-row card)…
            let y = first.maxY - 30
            XCTAssertTrue(lineDrawn(onFront, x: x, from: y, to: y + 20, on: onFront(x + 5, y)), "the dashed line crosses the fronts at \(x)")
            // …and NEVER on a back: a line there would land inside a card.
            for y in stride(from: ink.minY + 2, to: ink.maxY - 2, by: 9) {
                XCTAssertFalse(differs(onBack(x, y), from: stock, by: 30), "nothing but stock on the back at \(x), \(y)")
            }
        }
        // FOOT TO FOOT: across the cut between the two rows the front is the
        // same stock on both cards (beside the stats, clear of the dashes).
        let middle = first.maxY
        for column in 0..<AthleteCardRenderer.columns {
            let x = first.minX + CGFloat(column) * first.width + 14
            XCTAssertTrue(near(onFront(x, middle - 4), onFront(x, middle + 4), 8), "column \(column): the same colour above and below the cut")
            XCTAssertTrue(near(onBack(x, middle - 4), onBack(x, middle + 4), 8))
        }
        // The second row really is head down: its header's colour is at the
        // sheet's bottom, and the stock at the cut.
        let below = AthleteCardRenderer.frame(index: AthleteCardRenderer.columns, back: false, flip: .shortEdge)
        XCTAssertTrue(differs(onFront(below.minX + 14, below.maxY - 6), from: onFront(below.minX + 14, below.minY + 6), by: 40))
        XCTAssertTrue(near(onFront(below.minX + 14, below.maxY - 6), onFront(first.minX + 14, first.minY + 6), 30), "its top edge is a header like the first row's")
        // Bleed round the outside: ink 2 pt inside the block's outer edge, paper just outside it.
        for at in [onFront, onBack] {
            XCTAssertTrue(differs(at(ink.minX + 2, first.midY), from: white, by: 8))
            XCTAssertTrue(differs(at(first.midX + 30, ink.maxY - 2), from: white, by: 8))
            XCTAssertFalse(differs(at(ink.minX - 6, first.midY + 20), from: white, by: 8))
        }

        // MOVING THE BACKS moves the back pages, and only those.
        let moved = try XCTUnwrap(PDFDocument(data: try XCTUnwrap(AthleteCardRenderer.printSheet(
            cards, flip: .shortEdge, lighten: .off, guide: .dashed, backShift: CGSize(width: 2, height: 0), chinese: true))))
        let movedFront = try sampler(pagePicture(moved, 0)), movedBack = try sampler(pagePicture(moved, 1))
        XCTAssertTrue(differs(movedFront(ink.minX + 2, first.midY), from: white, by: 8), "the front stays")
        XCTAssertFalse(differs(movedBack(ink.minX + 2, first.midY), from: white, by: 8), "2 mm right: the back's left edge has moved in")
        XCTAssertTrue(differs(movedBack(ink.maxX + 3, first.midY), from: white, by: 8), "…and its right edge out")

        // MARGINS ONLY: no line on a front either.
        let quiet = try XCTUnwrap(PDFDocument(data: try XCTUnwrap(AthleteCardRenderer.printSheet(
            cards, flip: .shortEdge, lighten: .off, guide: .marks, backShift: .zero, chinese: true))))
        let onQuiet = try sampler(pagePicture(quiet, 0))
        for x in AthleteCardRenderer.cutLines().x.dropFirst().dropLast() {
            let y = first.maxY - 30
            XCTAssertFalse(lineDrawn(onQuiet, x: x, from: y, to: y + 20, on: onQuiet(x + 5, y)))
            XCTAssertTrue(lineDrawn(onQuiet, x: x, from: 13, to: ink.minY - 5, on: white))
        }

        guard ProcessInfo.processInfo.environment["HOOPWISE_RENDER_CARDS"] == "1" else { return }
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("card-print", isDirectory: true)
        try? FileManager.default.removeItem(at: folder)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try data.write(to: folder.appendingPathComponent("player-cards-A4.pdf"))
        try front.pngData()?.write(to: folder.appendingPathComponent("sheet1-front.png"))
        try back.pngData()?.write(to: folder.appendingPathComponent("sheet1-back.png"))
        try pagePicture(pdf, 2).pngData()?.write(to: folder.appendingPathComponent("sheet2-front-two-cards.png"))
        try pagePicture(pdf, 3).pngData()?.write(to: folder.appendingPathComponent("sheet2-back-two-cards.png"))
        // Held to the light: the back seen through the sheet is its mirror image.
        let through = pagePicture(pdf, 1, mirrored: true)
        let light = UIGraphicsImageRenderer(size: page).image { _ in
            front.draw(in: CGRect(origin: .zero, size: page))
            through.draw(in: CGRect(origin: .zero, size: page), blendMode: .multiply, alpha: 0.6)
        }
        try light.pngData()?.write(to: folder.appendingPathComponent("sheet1-held-to-the-light.png"))
        // Cards cut exactly on the lines — one from each row, the second
        // row's turned the right way up — and the back of the first as it
        // comes out when the machine lays the back 1.5 mm off.
        func piece(_ sheet: UIImage, _ cut: CGRect, turned: Bool) -> UIImage {
            let format = UIGraphicsImageRendererFormat()
            format.scale = 3
            return UIGraphicsImageRenderer(size: cut.size, format: format).image { context in
                if turned {
                    context.cgContext.translateBy(x: cut.width, y: cut.height)
                    context.cgContext.rotate(by: .pi)
                }
                sheet.draw(in: CGRect(x: -cut.minX, y: -cut.minY, width: page.width, height: page.height))
            }
        }
        for index in [1, 5] {
            let turned = AthleteCardRenderer.isHeadDown(index: index, back: false, flip: .shortEdge)
            try piece(front, AthleteCardRenderer.frame(index: index, back: false, flip: .shortEdge), turned: turned)
                .pngData()?.write(to: folder.appendingPathComponent("card\(index + 1)-front-cut-on-the-lines.png"))
            try piece(back, AthleteCardRenderer.frame(index: index, back: true, flip: .shortEdge), turned: turned)
                .pngData()?.write(to: folder.appendingPathComponent("card\(index + 1)-back-cut-on-the-lines.png"))
        }
        let off: CGFloat = 1.5 * 72 / 25.4
        try piece(back, AthleteCardRenderer.frame(index: 1, back: true, flip: .shortEdge).offsetBy(dx: off, dy: off), turned: false)
            .pngData()?.write(to: folder.appendingPathComponent("card2-back-MACHINE-1.5mm-OFF-on-purpose.png"))
        print("CARD PRINT: \(folder.path)")
    }
}
