import XCTest
@testable import Hoopwise

/// Spotlight & Siri (12 Dec 2026): the routes every result opens, the pure
/// item builders, what never reaches the index, the drawn-face rule and the
/// sentences Siri says.
@MainActor
final class SpotlightIndexTests: XCTestCase {

    // MARK: Routes

    func testEveryRouteRoundTripsThroughItsURLAndItsSpotlightIdentifier() {
        let id = UUID()
        let routes: [AppRoute] = [
            .athlete(id), .privateClient(id), .session(id), .program(id), .team(id), .coach(id),
            .play("starter:spain"), .play("created:1790000000123"), .drill(id),
            .lexicon("0a1b2c3d4e5f6071"), .studyPlayer(id), .film(id), .reel(id),
        ]
        for route in routes {
            XCTAssertEqual(AppRoute(url: route.url), route, "\(route.url)")
            XCTAssertEqual(AppRoute(spotlightIdentifier: route.spotlightIdentifier), route)
        }
        XCTAssertEqual(AppRoute.program(id).url.absoluteString, "hoopwise://class/\(id.uuidString)")
    }

    func testOldWidgetLinksAndOddValuesStillParse() throws {
        let id = UUID()
        XCTAssertEqual(AppRoute(url: try XCTUnwrap(URL(string: "hoopwise://session/\(id.uuidString)"))), .session(id))
        XCTAssertEqual(AppRoute(url: try XCTUnwrap(URL(string: "hoopwise://athlete/\(id.uuidString.lowercased())"))), .athlete(id))
        XCTAssertEqual(AppRoute(url: try XCTUnwrap(URL(string: "hoopwise://program/\(id.uuidString)"))), .program(id))
        // A key holding a slash and a space survives the link.
        let odd = AppRoute.play("created:12/ 34")
        XCTAssertEqual(AppRoute(url: odd.url), odd)
        XCTAssertNil(AppRoute(url: try XCTUnwrap(URL(string: "hoopwise://athlete/not-a-uuid"))))
        XCTAssertNil(AppRoute(url: try XCTUnwrap(URL(string: "hoopwise://nowhere/\(id.uuidString)"))))
        XCTAssertNil(AppRoute(url: try XCTUnwrap(URL(string: "https://athlete/\(id.uuidString)"))))
        XCTAssertNil(AppRoute(spotlightIdentifier: "no colon"))
    }

    func testALexiconEntrysIdIsShortStableAndFindsItsEntry() throws {
        let item = try XCTUnwrap(Lexicon.shared.all.first)
        let id = Lexicon.stableId(item)
        XCTAssertEqual(id.count, 16)
        XCTAssertEqual(id, Lexicon.stableId(item))
        XCTAssertEqual(Lexicon.shared.located(stableId: id)?.id, item.id)
        XCTAssertEqual(Set(Lexicon.shared.all.map(Lexicon.stableId)).count, Set(Lexicon.shared.all.map(\.id)).count,
                       "no two entries share an id")
    }

    // MARK: Athletes

    func testAnAthleteIsFoundByEveryWayTheirNameIsTyped() {
        let student = Student(name: "Qí Dōng Dōng", chineseName: "齐东东")
        let item = SpotlightItems.athlete(student, className: "U10 Development", grade: "P4", level: "Better",
                                          organization: nil, photo: Data([1, 2, 3]), backdropHex: "#2FA58C",
                                          chinese: false)
        XCTAssertEqual(item.route, .athlete(student.id))
        XCTAssertEqual(item.title, "Qí Dōng Dōng")
        XCTAssertEqual(item.detail, "齐东东 · U10 Development · P4")
        for word in ["齐东东", "qi dong dong", "qidongdong", "qdd", "U10 Development", "Athlete", "学员"] {
            XCTAssertTrue(item.keywords.contains { $0.lowercased() == word.lowercased() }, "missing \(word)")
        }
        XCTAssertFalse(item.detail.contains("Better"), "a level name is never shown")
        XCTAssertEqual(item.thumbnail, .photo(Data([1, 2, 3]), backdropHex: "#2FA58C"))

        let chinese = SpotlightItems.athlete(student, className: nil, grade: nil, level: nil, organization: nil,
                                             photo: nil, backdropHex: nil, chinese: true)
        XCTAssertEqual(chinese.title, "齐东东", "in Chinese the Chinese name leads")
        XCTAssertEqual(chinese.thumbnail, .initials("东", backdropHex: nil), "no photo: initials")
        XCTAssertEqual(SpotlightItems.initials(name: "Maya Chen", chinese: nil), "MC")
    }

    func testADrawnFaceInTheAppsPhotosOrWidgetsIsWhatSpotlightShows() {
        let photo = Data(repeating: 7, count: 32)
        var kid = Student(name: "Maya Chen", profileImageData: photo, thumbnailImageData: photo)
        XCTAssertEqual(SpotlightItems.photo(of: kid), photo, "no drawn face: the photo")

        kid.mediaAssets.drawnFacePlaces = [DrawnFacePlace.report.rawValue]
        XCTAssertEqual(SpotlightItems.photo(of: kid), photo, "a drawn face on the report only: still the photo")

        for place in [DrawnFacePlace.appPhotos, .widgets] {
            kid.mediaAssets.drawnFacePlaces = [place.rawValue]
            let shown = SpotlightItems.photo(of: kid)
            XCTAssertNotNil(shown)
            XCTAssertNotEqual(shown, photo, "a drawn face in \(place) replaces the photo")
            XCTAssertEqual(shown, DrawnFace.cachedPNG(kid.drawnFace, side: 240))
        }
    }

    func testThePhotoThumbnailIsASquareJPEG() throws {
        let image = UIGraphicsImageRenderer(size: CGSize(width: 40, height: 80)).image { ctx in
            UIColor.red.setFill(); ctx.fill(CGRect(x: 0, y: 0, width: 40, height: 80))
        }
        let data = try XCTUnwrap(SpotlightIndex.thumbnail(photo: try XCTUnwrap(image.pngData()), backdropHex: "#3D9BE9"))
        let decoded = try XCTUnwrap(UIImage(data: data))
        XCTAssertEqual(decoded.size.width, decoded.size.height)
        XCTAssertEqual(data.prefix(2), Data([0xFF, 0xD8]), "JPEG")
    }

    // MARK: What never reaches the index

    func testGuardiansMoneyMedicalNotesAndCoachNotesNeverReachTheIndex() throws {
        let dm = SwiftDataManager.inMemoryForTesting()
        let student = Student(name: "Private Kid", chineseName: "私教娃")
        var player = Player(id: UUID(), studentId: student.id)
        player.parentInfo = ParentInfo(name: "Guardian Wang", relationship: "Mother", phone: "13800138000",
                                       email: "mum@example.com", wechatId: "wangwechat")
        player.secondaryParentInfo = ParentInfo(name: "Uncle Li", relationship: "Uncle", phone: "13900139000")
        player.medicalNotes = "Peanut allergy"
        player.coachNotes = "Struggles at home"
        dm.addStudent(student, player: player)
        dm.addContract(Contract(studentId: student.id, kind: .privateBundle, pricePerSession: 377, bundleSize: 10))

        let start = Date().addingTimeInterval(3600)
        var session = SessionEvent(programId: nil, title: "Private · Kid", date: start, startTime: start,
                                   endTime: start.addingTimeInterval(3600))
        session.notes = "Coach note: watch the left knee"
        session.coachNotes = "Reflection about the kid"
        dm.addSessionEvent(session)

        let items = SpotlightIndex.items(dataManager: dm)
        let text = items.map(\.allText).joined(separator: "\n")
        for secret in ["13800138000", "13900139000", "mum@example.com", "wangwechat", "Guardian Wang", "Uncle Li",
                       "Peanut", "allergy", "Struggles", "377", "¥", "CN", "left knee", "Reflection"] {
            XCTAssertFalse(text.contains(secret), "\(secret) reached the index")
        }
        let client = try XCTUnwrap(items.first { $0.kind == .privateClient })
        XCTAssertTrue(client.detail.contains("10 sessions left"), client.detail)
        XCTAssertTrue(items.contains { $0.route == .athlete(student.id) })
        XCTAssertTrue(items.contains { $0.route == .session(session.id) })
        XCTAssertEqual(Set(items.map(\.id)).count, items.count, "one item an id")
    }

    func testSessionsAreTheOnesAheadAndTheLastSixtyDays() {
        let now = Date(timeIntervalSince1970: 1_790_000_000)
        func at(_ days: Double) -> SessionEvent {
            let start = now.addingTimeInterval(days * 86_400)
            return SessionEvent(programId: nil, title: "S\(days)", date: start, startTime: start,
                                endTime: start.addingTimeInterval(3600))
        }
        var skipped = at(3)
        skipped.status = .skipped
        let kept = SpotlightItems.sessionsToIndex([at(-61), at(-59), at(0.5), at(90), skipped], now: now)
        XCTAssertEqual(kept.map(\.title), ["S-59.0", "S0.5", "S90.0"])
    }

    func testTheDigestFollowsWhatSpotlightShows() {
        let student = Student(name: "Digest Kid")
        func make(_ cls: String?, photo: Data?) -> SpotlightItem {
            SpotlightItems.athlete(student, className: cls, grade: nil, level: nil, organization: nil,
                                   photo: photo, backdropHex: nil, chinese: false)
        }
        XCTAssertEqual(make("A", photo: Data([1])).digest, make("A", photo: Data([1])).digest)
        XCTAssertNotEqual(make("A", photo: Data([1])).digest, make("B", photo: Data([1])).digest)
        XCTAssertNotEqual(make("A", photo: Data([1])).digest, make("A", photo: Data([2])).digest)
    }

    // MARK: Siri

    func testNextClassAndTodaysSessionAreChosenAndSaid() {
        let calendar = Calendar(identifier: .gregorian)
        let now = calendar.date(from: DateComponents(year: 2026, month: 12, day: 12, hour: 10))!
        func session(_ hour: Int, day: Int = 12, title: String) -> SessionEvent {
            let start = calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour))!
            return SessionEvent(programId: nil, title: title, date: start,
                                startTime: start, endTime: start.addingTimeInterval(3600), location: "Riverside Court")
        }
        let morning = session(8, title: "Morning")
        let evening = session(17, title: "Evening")
        var cancelled = session(15, title: "Cancelled")
        cancelled.status = .cancelled
        let tomorrow = session(9, day: 13, title: "Tomorrow")
        let all = [morning, evening, cancelled, tomorrow]

        XCTAssertEqual(SessionAnswers.next(all, now: now)?.title, "Evening", "never one that did not happen")
        XCTAssertEqual(SessionAnswers.today(all, now: now, calendar: calendar)?.title, "Evening")
        XCTAssertEqual(SessionAnswers.today([morning], now: now, calendar: calendar)?.title, "Morning",
                       "the last that ran today when nothing is ahead")
        XCTAssertNil(SessionAnswers.today([tomorrow], now: now, calendar: calendar))

        let said = SessionAnswers.sentence(next: evening, className: "U10 Development", now: now, chinese: false,
                                           calendar: calendar)
        XCTAssertTrue(said.hasPrefix("Your next class is U10 Development, today at"), said)
        XCTAssertTrue(said.hasSuffix("at Riverside Court."), said)
        XCTAssertTrue(SessionAnswers.sentence(next: tomorrow, className: nil, now: now, chinese: false,
                                              calendar: calendar).contains("tomorrow"))
        XCTAssertTrue(SessionAnswers.sentence(next: tomorrow, className: nil, now: now, chinese: true,
                                              calendar: calendar).contains("明天"))
        XCTAssertEqual(SessionAnswers.sentence(next: nil, className: nil, now: now, chinese: false),
                       "You have no sessions scheduled.")
        let live = session(10, title: "Live")
        XCTAssertEqual(SessionAnswers.next([live, evening], now: now)?.title, "Live", "the one under way first")
        XCTAssertTrue(SessionAnswers.sentence(next: live, className: nil, now: now, chinese: false,
                                              calendar: calendar).contains("is on now"))
    }
}
