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

    // MARK: The sheet

    func testTheSheetIsA4WithBleedRoundEveryCard() {
        let page = AthleteCardRenderer.pageSize
        XCTAssertEqual(page.width, 841.89, accuracy: 0.01, "A4 landscape")
        XCTAssertEqual(page.height, 595.28, accuracy: 0.01)
        XCTAssertEqual(AthleteCardRenderer.columns, 4)
        XCTAssertEqual(AthleteCardRenderer.rows, 2)
        XCTAssertEqual(AthleteCardRenderer.bleed, 8.504, accuracy: 0.01, "3 mm")
        XCTAssertEqual(AthleteCardRenderer.printSize, CGSize(width: 180, height: 252), "2.5 × 3.5 in at the cut")

        let count = AthleteCardRenderer.perPage
        let bleeds = (0..<count).map { AthleteCardRenderer.bleedFrame(index: $0, back: false, flip: .shortEdge) }
        let cuts = (0..<count).map { AthleteCardRenderer.frame(index: $0, back: false, flip: .shortEdge) }
        // Room for the cut marks outside the bleed, inside what a laser prints (4.2 mm ≈ 12 pt).
        let needed = AthleteCardRenderer.markGap + AthleteCardRenderer.markLength
        let printable = CGRect(origin: .zero, size: page).insetBy(dx: 12, dy: 12)
        for (i, bleed) in bleeds.enumerated() {
            XCTAssertTrue(printable.insetBy(dx: needed, dy: needed).contains(bleed), "card \(i): bleed and cut marks are on the printable sheet")
            for (j, other) in cuts.enumerated() where j != i {
                let overlap = bleed.intersection(other)
                XCTAssertTrue(overlap.isNull || overlap.width < 0.01 || overlap.height < 0.01, "card \(i)'s bleed never runs onto card \(j)")
            }
        }
        // Neighbours: one card's bleed ends where the next one's begins.
        XCTAssertEqual(bleeds[0].maxX, bleeds[1].minX, accuracy: 0.01)
        XCTAssertEqual(bleeds[0].maxY, bleeds[AthleteCardRenderer.columns].minY, accuracy: 0.01)
        XCTAssertEqual(AthleteCardRenderer.cutLines.x.count, 8)
        XCTAssertEqual(AthleteCardRenderer.cutLines.y.count, 4)

        // Each back — bleed and all — lies behind its own front, either way.
        for index in 0..<count {
            let front = AthleteCardRenderer.bleedFrame(index: index, back: false, flip: .shortEdge)
            let short = AthleteCardRenderer.bleedFrame(index: index, back: true, flip: .shortEdge)
            XCTAssertEqual(short.minX, page.width - front.maxX, accuracy: 0.01)
            XCTAssertEqual(short.minY, front.minY, accuracy: 0.01)
            let long = AthleteCardRenderer.bleedFrame(index: index, back: true, flip: .longEdge)
            XCTAssertEqual(long.minX, front.minX, accuracy: 0.01)
            XCTAssertEqual(long.minY, page.height - front.maxY, accuracy: 0.01)
        }
        // The cut lines themselves mirror onto each other, so one set of
        // marks serves both sides.
        let xs = AthleteCardRenderer.cutLines.x, ys = AthleteCardRenderer.cutLines.y
        for x in xs { XCTAssertTrue(xs.contains { abs($0 - (page.width - x)) < 0.01 }) }
        for y in ys { XCTAssertTrue(ys.contains { abs($0 - (page.height - y)) < 0.01 }) }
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
        // …and where it always was: the corner number's ring starts 18 points
        // down, 18 in from the right (the header once slid down the card
        // when its background moved out from under it).
        let ring = shown(320, 18)
        XCTAssertTrue(ring.r > 225 && ring.g > 225 && ring.b > 225, "the corner ring's top is at the card's top right: \(ring)")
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
        XCTAssertEqual(roomLeft, 20, accuracy: 1.5, "the back's 20-point margin")
    }

    /// The PDF itself: fronts then backs, A4 pages. HOOPWISE_RENDER_CARDS=1
    /// (TEST_RUNNER_HOOPWISE_RENDER_CARDS=1) writes it, each page as a
    /// picture, the two sides laid on each other as held to the light, and a
    /// card cut 1 mm off; prints the folder.
    func testThePrintSheetIsFrontsThenBacksOnA4() throws {
        let november = [session(day: 7), session(day: 14), session(day: 21)]
        let cards = students.indices.map { card($0, now: date(2026, 12, 1), sessions: november) }
        let previous = AreaLanguage.choice(for: .playerCard)
        AreaLanguage.set(.chinese, for: .playerCard)
        defer { AreaLanguage.set(previous, for: .playerCard) }
        let data = try XCTUnwrap(AthleteCardRenderer.printSheet(cards, flip: .shortEdge, lighten: .off, chinese: true))
        let pdf = try XCTUnwrap(PDFDocument(data: data))
        XCTAssertEqual(pdf.pageCount, 4, "ten cards: two sheets, a front and a back each")
        for index in 0..<pdf.pageCount {
            let box = try XCTUnwrap(pdf.page(at: index)).bounds(for: .mediaBox)
            XCTAssertEqual(box.width, 841.89, accuracy: 0.5)
            XCTAssertEqual(box.height, 595.28, accuracy: 0.5)
        }

        guard ProcessInfo.processInfo.environment["HOOPWISE_RENDER_CARDS"] == "1" else { return }
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("card-print", isDirectory: true)
        try? FileManager.default.removeItem(at: folder)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try data.write(to: folder.appendingPathComponent("player-cards-A4.pdf"))
        let page = AthleteCardRenderer.pageSize
        func picture(_ index: Int, mirrored: Bool = false) -> UIImage {
            let format = UIGraphicsImageRendererFormat()
            format.scale = 3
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
        let front = picture(0), back = picture(1)
        try front.pngData()?.write(to: folder.appendingPathComponent("sheet1-front.png"))
        try back.pngData()?.write(to: folder.appendingPathComponent("sheet1-back.png"))
        // Held to the light: the back seen through the sheet is its mirror image.
        let through = picture(1, mirrored: true)
        let light = UIGraphicsImageRenderer(size: page).image { _ in
            front.draw(in: CGRect(origin: .zero, size: page))
            through.draw(in: CGRect(origin: .zero, size: page), blendMode: .multiply, alpha: 0.6)
            UIColor.red.setStroke()
            for index in 0..<min(cards.count, AthleteCardRenderer.perPage) {
                let path = UIBezierPath(rect: AthleteCardRenderer.frame(index: index, back: false, flip: .shortEdge))
                path.lineWidth = 0.5
                path.stroke()
            }
        }
        try light.pngData()?.write(to: folder.appendingPathComponent("sheet1-held-to-the-light.png"))
        // The second card cut exactly on its marks, and — to show what the
        // bleed is for — cut 1 mm to the right and 1 mm low, front and back.
        let off: CGFloat = 72 / 25.4
        for (name, sheet, isBack) in [("front", front, false), ("back", back, true)] {
            for (label, shift) in [("cut-on-the-marks", CGFloat(0)), ("MISCUT-1mm-on-purpose", off)] {
                let cut = AthleteCardRenderer.frame(index: 1, back: isBack, flip: .shortEdge).offsetBy(dx: shift, dy: shift)
                let format = UIGraphicsImageRendererFormat()
                format.scale = 3
                let piece = UIGraphicsImageRenderer(size: cut.size, format: format).image { _ in
                    sheet.draw(in: CGRect(x: -cut.minX, y: -cut.minY, width: page.width, height: page.height))
                }
                try piece.pngData()?.write(to: folder.appendingPathComponent("card2-\(name)-\(label).png"))
            }
        }
        print("CARD PRINT: \(folder.path)")
    }
}
