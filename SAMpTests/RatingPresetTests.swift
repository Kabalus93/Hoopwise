import XCTest
@testable import Hoopwise

/// Rating presets (5 Dec 2026, Luther, phase 4): three named profiles built
/// from the same evidence model — Coach's eye (data holds 25 % at most),
/// Balanced (50 %, the model as built), Evidence-led (75 %, games weigh
/// highest) — one per organization; switching re-reads everything.
final class RatingPresetTests: XCTestCase {

    private func id(_ n: Int) -> UUID { UUID(uuidString: String(format: "00000000-0000-0000-0000-%012d", n))! }
    private let day0 = Date(timeIntervalSince1970: 1_780_000_000)
    private var now: Date { day0.addingTimeInterval(40 * 86_400) }
    private var eight: [UUID] { (1...8).map(id) }

    override func tearDown() {
        OrganizationStore.set(OrganizationIdentity(), logo: nil)
        super.tearDown()
    }

    private func rated(_ ids: [UUID], _ rating: Int = 5) -> [UUID: SkillsEvaluation] {
        var out: [UUID: SkillsEvaluation] = [:]
        for id in ids {
            var e = SkillsEvaluation()
            for axis in DrillAttribute.allCases { e.setRating(rating, for: axis) }
            out[id] = e
        }
        return out
    }

    private func session(day: Int) -> SessionEvent {
        let start = day0.addingTimeInterval(Double(day) * 86_400)
        return SessionEvent(programId: id(900), title: "U10", date: start, startTime: start,
                            endTime: start.addingTimeInterval(3600), status: .completed, attendeeIds: [])
    }

    /// Free throws: the first athlete makes 18 of 20, the others 8.
    private func freeThrows(sessions n: Int) -> [SessionEvent] {
        (1...n).map { day in
            var s = session(day: day)
            var run = ShootingRun(setup: ShootingSetup(drill: .freeThrows, mode: .attempts, shots: 20))
            for member in eight { run.entries.append(ShootingEntry(studentId: member, makes: [member == eight[0] ? 18 : 8])) }
            s.curriculum.shooting = [run]
            return s
        }
    }

    /// Games: the first athlete takes five rebounds and makes three assists,
    /// the others one rebound.
    private func games(_ n: Int) -> [SessionEvent] {
        (1...n).map { day in
            var s = session(day: day)
            var a = GameTeam(id: id(1000), name: "Black", colorHex: "#000000", playerIds: Array(eight.prefix(4)))
            a.starters = 4
            var b = GameTeam(id: id(1001), name: "White", colorHex: "#FFFFFF", playerIds: Array(eight.dropFirst(4)))
            b.starters = 4
            var g = SessionGame(sessionId: s.id, gameType: .twoTeam, teams: [a, b], durationMinutes: 4, status: .completed)
            g.activeTeamIds = [a.id, b.id]
            for member in eight {
                g.playerStats.append(SessionPlayerStats(playerId: member, gameId: g.id,
                                                        teamId: a.playerIds.contains(member) ? a.id : b.id,
                                                        rebounds: member == eight[0] ? 5 : 1,
                                                        assists: member == eight[0] ? 3 : 0))
            }
            s.games = [g]
            return s
        }
    }

    func testThreePresetsAndNoOthers() {
        XCTAssertEqual(SkillBlend.Preset.allCases, [.coachsEye, .balanced, .evidenceLed])
        XCTAssertEqual(SkillBlend.Preset.coachsEye.rules.ceiling, 0.25)
        XCTAssertEqual(SkillBlend.Preset.balanced.rules, SkillBlend.Rules(), "Balanced is the model as it was built")
        XCTAssertEqual(SkillBlend.Preset.evidenceLed.rules.ceiling, 0.75)
        // Evidence-led: games weigh highest.
        XCTAssertEqual(SkillBlend.Preset.evidenceLed.rules.gameSample, 2 * SkillBlend.Preset.balanced.rules.gameSample)
        XCTAssertEqual(SkillBlend.Preset.evidenceLed.rules.gameShotSample, 2 * SkillBlend.Preset.balanced.rules.gameShotSample)
        XCTAssertEqual(SkillBlend.Preset.evidenceLed.rules.finishingShares[.games], 0.5)
        XCTAssertEqual(SkillBlend.Preset.evidenceLed.title(chinese: false), "Evidence-led")
        XCTAssertEqual(SkillBlend.Preset.coachsEye.title(chinese: true), "教练视角")
    }

    /// The preset page says in words what the data is — and the words follow
    /// the rules (a game weighs 6 drill shots under Balanced, 12 under
    /// Evidence-led).
    func testThePageSaysWhatTheDataIs() {
        let balanced = SkillBlend.sources(.balanced, chinese: false)
        XCTAssertEqual(balanced.map(\.id), ["games", "gameShots", "shooting", "tracked", "guide"])
        XCTAssertTrue(balanced[0].detail.contains("A game weighs 6 drill shots"), balanced[0].detail)
        XCTAssertTrue(balanced[1].detail.contains("weighs 2 drill shots"), balanced[1].detail)
        let led = SkillBlend.sources(.evidenceLed, chinese: false)
        XCTAssertTrue(led[0].detail.contains("A game weighs 12 drill shots"), led[0].detail)
        XCTAssertTrue(led[1].detail.contains("weighs 4 drill shots"), led[1].detail)
        // Every skill says what speaks for it, in both languages.
        for axis in DrillAttribute.allCases {
            XCTAssertFalse(SkillBlend.feeds(axis, chinese: false).isEmpty)
            XCTAssertFalse(SkillBlend.feeds(axis, chinese: true).isEmpty)
        }
        XCTAssertTrue(SkillBlend.feeds(.defense, chinese: false).contains("rebounds"))
        XCTAssertTrue(SkillBlend.feeds(.ballHandling, chinese: false).contains("Turnovers"))
        // The floors name the model's own numbers.
        let floors = SkillBlend.floors(chinese: false).joined(separator: " ")
        XCTAssertTrue(floors.contains("last 8 weeks") && floors.contains("5 games") && floors.contains("needs 4 of them"), floors)
        XCTAssertTrue(SkillBlend.notUsed(chinese: false).contains("attendance"))
    }

    func testTheCapIsThePresets() {
        // 400 free throws each: far past any cap. The data points two
        // spreads up (7 on ratings of 5); the preset says how much of it counts.
        let sessions = freeThrows(sessions: 20)
        func value(_ preset: SkillBlend.Preset) -> Double {
            SkillBlend.make(members: eight, evaluations: rated(eight), sessions: sessions, now: now, preset: preset)
                .value(eight[0], .shooting) ?? 0
        }
        XCTAssertEqual(value(.coachsEye), 5 + 0.25 * 2, accuracy: 0.0001)
        XCTAssertEqual(value(.balanced), 5 + 0.5 * 2, accuracy: 0.0001)
        XCTAssertEqual(value(.evidenceLed), 5 + 0.75 * 2, accuracy: 0.0001)
        // Under the cap a preset changes nothing for drills: 40 shots weigh the same.
        let few = freeThrows(sessions: 2)
        let a = SkillBlend.make(members: eight, evaluations: rated(eight), sessions: few, now: now, preset: .balanced).value(eight[0], .shooting)
        let b = SkillBlend.make(members: eight, evaluations: rated(eight), sessions: few, now: now, preset: .evidenceLed).value(eight[0], .shooting)
        XCTAssertEqual(a ?? 0, b ?? 1, accuracy: 0.0001)
        XCTAssertEqual(a ?? 0, 5 + (40.0 / 140) * 2, accuracy: 0.0001)
    }

    func testEvidenceLedWeighsGamesDouble() {
        let five = games(5)
        let balanced = SkillBlend.make(members: eight, evaluations: rated(eight), sessions: five, now: now, preset: .balanced)
        let led = SkillBlend.make(members: eight, evaluations: rated(eight), sessions: five, now: now, preset: .evidenceLed)
        let rebounds = SkillBlend.Measure.game(.rebounds, .perGame)
        XCTAssertEqual(balanced.skill(eight[0], .defense)?.signals.first { $0.measure == rebounds }?.sample ?? 0, 30, accuracy: 0.0001)
        XCTAssertEqual(led.skill(eight[0], .defense)?.signals.first { $0.measure == rebounds }?.sample ?? 0, 60, accuracy: 0.0001)
        XCTAssertGreaterThan(led.value(eight[0], .defense) ?? 0, balanced.value(eight[0], .defense) ?? 9)
    }

    func testTheOrganizationCarriesTheChoice() throws {
        XCTAssertEqual(SkillBlend.Preset.current, .balanced, "Balanced until a choice is made")
        var identity = OrganizationIdentity()
        XCTAssertTrue(identity.isEmpty)
        identity.ratingPreset = SkillBlend.Preset.evidenceLed.rawValue
        XCTAssertTrue(identity.isEmpty, "a setting is not part of who the organization is")
        // It rides in the stored record and comes back.
        let back = try XCTUnwrap(OrganizationIdentity.decode(caption: identity.storedCaption))
        XCTAssertEqual(back.ratingPreset, "evidenceLed")
        // A record written before presets reads as Balanced.
        var old = OrganizationIdentity(); old.name = "Riverside"
        let json = try JSONSerialization.jsonObject(with: JSONEncoder().encode(old)) as? [String: Any]
        var stripped = try XCTUnwrap(json); stripped["ratingPreset"] = nil
        let decoded = try JSONDecoder().decode(OrganizationIdentity.self, from: JSONSerialization.data(withJSONObject: stripped))
        XCTAssertEqual(decoded.ratingPreset, "")
        // Every reader follows the store with no preset passed.
        OrganizationStore.set(identity, logo: nil)
        XCTAssertEqual(SkillBlend.Preset.current, .evidenceLed)
        let sessions = freeThrows(sessions: 20)
        XCTAssertEqual(SkillBlend.make(members: eight, evaluations: rated(eight), sessions: sessions, now: now).value(eight[0], .shooting) ?? 0,
                       5 + 0.75 * 2, accuracy: 0.0001)
        // An unknown value (a newer build's preset) reads as Balanced.
        identity.ratingPreset = "somethingNew"
        OrganizationStore.set(identity, logo: nil)
        XCTAssertEqual(SkillBlend.Preset.current, .balanced)
    }

    func testThePreviewNamesWhoChangesLevel() {
        var program = Program(id: id(900), name: "U10", ageGroup: .u10)
        program.enrolledStudentIds = eight
        // Rated alike on four skills. The first athlete out-shoots and
        // out-passes the class by far: under Coach's eye a little of it
        // counts (Average), under Evidence-led most of it (a level up).
        var evaluations: [UUID: SkillsEvaluation] = [:]
        for member in eight {
            var e = SkillsEvaluation()
            for axis in [DrillAttribute.ballHandling, .passing, .shooting, .finishing] { e.setRating(5, for: axis) }
            evaluations[member] = e
        }
        let sessions = freeThrows(sessions: 20) + games(10).map { s in
            var later = s; later.startTime = s.startTime.addingTimeInterval(21 * 86_400); later.date = later.startTime
            return later
        }
        let changes = SkillLevel.levelChanges(programs: [program], evaluations: evaluations, sessions: sessions,
                                              from: .coachsEye, to: .evidenceLed, now: now)
        XCTAssertEqual(changes.first { $0.studentId == eight[0] }?.from, .average)
        let mine = changes.first { $0.studentId == eight[0] }
        XCTAssertNotNil(mine, "the athlete the data lifts changes level")
        XCTAssertGreaterThan(mine?.valueTo ?? 0, mine?.valueFrom ?? 9)
        XCTAssertNotEqual(mine?.from, mine?.to)
        XCTAssertEqual(mine?.programId, program.id)
        // The same preset changes nobody, and a private class is not ranked.
        XCTAssertTrue(SkillLevel.levelChanges(programs: [program], evaluations: rated(eight), sessions: sessions,
                                              from: .balanced, to: .balanced, now: now).isEmpty)
        var lessons = program; lessons.programType = .privateSessions
        XCTAssertTrue(SkillLevel.levelChanges(programs: [lessons], evaluations: rated(eight), sessions: sessions,
                                              from: .coachsEye, to: .evidenceLed, now: now).isEmpty)
    }

    func testTheCardSaysWhichPresetItsGraphWasReadUnder() {
        let students = (0..<5).map { Student(name: "Athlete \($0)") }
        var program = Program(name: "U10", ageGroup: .u10)
        program.enrolledStudentIds = students.map(\.id)
        let players = students.map { s -> Player in
            var p = Player(studentId: s.id)
            for axis in DrillAttribute.allCases { p.skills.setRating(6, for: axis) }
            return p
        }
        func card(_ student: Student, _ programs: [Program]) -> AthleteCardFacts {
            AthleteCardFacts.make(student: student, players: players, programs: programs, sessions: [], drills: [],
                                  categoryHex: "#007AFF", coach: "Jordan", academy: "Riverside", now: now, chinese: false)
        }
        XCTAssertEqual(card(students[0], [program]).ratingPreset, .balanced)
        var identity = OrganizationIdentity(); identity.ratingPreset = "coachsEye"
        OrganizationStore.set(identity, logo: nil)
        XCTAssertEqual(card(students[0], [program]).ratingPreset, .coachsEye)
        // A private client's graph is the ratings alone: no preset was used.
        var lessons = program; lessons.programType = .privateSessions
        XCTAssertNil(card(students[0], [lessons]).ratingPreset)
    }

    func testTheClasssCommonFocusFollowsEachAthletesFocus() {
        let five = Array(eight.prefix(5))
        let focus: [UUID: [DrillAttribute]] = [five[0]: [.passing], five[1]: [.passing, .defense], five[2]: [.shooting]]
        let common = AthleteFocus.common(among: five) { focus[$0] ?? [] }
        XCTAssertEqual(common.map(\.axis), [.passing])
        XCTAssertEqual(common.first?.athletes, 2)
    }
}
