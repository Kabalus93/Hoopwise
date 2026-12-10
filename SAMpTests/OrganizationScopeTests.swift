import XCTest
import SwiftData
@testable import Hoopwise

/// ORGANIZATIONS.md, phases 2 and 3: the one authority, the list of
/// organizations, the census, and the proof that showing one organization
/// changes nothing any writer or background job does.
@MainActor
final class OrganizationScopeTests: XCTestCase {

    private let home = OrganizationStore.recordId
    private let other = UUID(uuidString: "0B0B0B0B-0000-4000-8000-00000000000B")!

    override func tearDown() {
        // The store's list is process-wide (renderers read it): leave home alone.
        OrganizationStore.setAll([OrganizationEntry(id: OrganizationStore.recordId, identity: OrganizationIdentity())])
        OrganizationSelection.store(.all)
        super.tearDown()
    }

    // MARK: - The precedence table

    func testEverythingFollowsWhereItShould() {
        var kidB = Student(name: "B Kid"); kidB.organizationId = other
        let kidA = Student(name: "A Kid")
        var classB = Program(name: "B Class", ageGroup: .u10); classB.organizationId = other
        let classA = Program(name: "A Class", ageGroup: .u10)
        var teamB = Team(name: "B Team", shortName: "BT"); teamB.organizationId = other
        let t0 = Date()
        let classSession = SessionEvent(programId: classB.id, title: "x", date: t0, startTime: t0, endTime: t0)
        var teamSession = SessionEvent(title: "practice", date: t0, startTime: t0, endTime: t0)
        teamSession.curriculum.teamId = teamB.id
        var oneOff = SessionEvent(title: "one-off", date: t0, startTime: t0, endTime: t0)
        oneOff.organizationId = other
        let homeOneOff = SessionEvent(title: "home one-off", date: t0, startTime: t0, endTime: t0)
        // A class session that also carries a stray own value: the class wins.
        var classWins = SessionEvent(programId: classA.id, title: "y", date: t0, startTime: t0, endTime: t0)
        classWins.organizationId = other

        let scope = OrganizationScope(known: [home, other], students: [kidA, kidB], programs: [classA, classB],
                                      teams: [teamB], sessions: [classSession, teamSession, oneOff, homeOneOff, classWins])
        XCTAssertEqual(scope.of(kidA), home)
        XCTAssertEqual(scope.of(kidB), other)
        XCTAssertEqual(scope.of(classSession), other, "a class's session follows the class")
        XCTAssertEqual(scope.of(teamSession), other, "a team's session follows the team")
        XCTAssertEqual(scope.of(oneOff), other, "a one-off carries its own")
        XCTAssertEqual(scope.of(homeOneOff), home)
        XCTAssertEqual(scope.of(classWins), home, "the class decides, not a stray value on the session")

        let groupContract = Contract(studentId: kidA.id, programId: classB.id)
        let privateContract = Contract(studentId: kidB.id)
        XCTAssertEqual(scope.of(groupContract), other, "a contract follows its class")
        XCTAssertEqual(scope.of(privateContract), other, "else its athlete")
    }

    func testAnUnknownOrganizationReadsAsHome() {
        var kid = Student(name: "Unknown")
        kid.organizationId = UUID()
        let scope = OrganizationScope(known: [home, other], students: [kid])
        XCTAssertEqual(scope.of(kid), home, "never hidden because of a value nobody can choose")
    }

    func testYouBelongToBothAndOthersToOne() {
        let me = StaffCoach(name: "Luther")
        var coachB = StaffCoach(name: "B Coach"); coachB.organizationId = other
        let scope = OrganizationScope(known: [home, other], ownStaffIds: [me.id])
        XCTAssertNil(scope.of(me), "your own row is in every organization")
        XCTAssertEqual(scope.of(coachB), other)
    }

    func testRemindersFollowTheirContext() {
        var kidB = Student(name: "B Kid"); kidB.organizationId = other
        let scope = OrganizationScope(known: [home, other], students: [kidB])
        let tagged = Reminder(title: "Call", dueDate: Date(), taggedStudentIds: [kidB.id])
        let loose = Reminder(title: "Buy balls", dueDate: Date())
        XCTAssertEqual(scope.of(tagged), [other])
        XCTAssertEqual(scope.of(loose), [], "a reminder tied to nothing shows in both")
        XCTAssertTrue(OrganizationSelection.only(home).includes(any: scope.of(loose)))
    }

    // MARK: - The selection and the projection

    func testTheProjectionHidesOnlyAndBothShowsEverything() {
        var kidB = Student(name: "B Kid"); kidB.organizationId = other
        let kidA = Student(name: "A Kid")
        let scope = OrganizationScope(known: [home, other], students: [kidA, kidB])
        func view(_ s: OrganizationSelection) -> OrganizationProjection {
            .make(selection: s, scope: scope, students: [kidA, kidB], programs: [], sessionEvents: [], contracts: [],
                  microCycles: [], staffCoaches: [], locations: [], teams: [], reminders: [])
        }
        XCTAssertEqual(view(.all).students.count, 2)
        XCTAssertEqual(view(.only(home)).students.map(\.name), ["A Kid"])
        XCTAssertEqual(view(.only(other)).students.map(\.name), ["B Kid"])
        XCTAssertEqual(view(.only(UUID())).students.count, 2, "an organization deleted elsewhere shows everything")
    }

    func testOneOrganizationLooksExactlyLikeBefore() {
        let dm = SwiftDataManager.inMemoryForTesting()
        dm.addStudent(Student(name: "Only Home"))
        XCTAssertFalse(OrganizationStore.hasSeveral)
        XCTAssertTrue(dm.scoped.showsAll)
        XCTAssertEqual(dm.scoped.students.count, dm.students.count)
        XCTAssertEqual(dm.organizationForNewRecords, home)
    }

    // MARK: - Adding and removing organizations

    func testAnOrganizationGoesOnlyWhenEmptyAndHomeNever() {
        let dm = SwiftDataManager.inMemoryForTesting()
        var identity = OrganizationIdentity(); identity.name = "Second Club"
        let id = dm.addOrganization(identity)
        XCTAssertTrue(OrganizationStore.hasSeveral)
        XCTAssertEqual(OrganizationStore.identity(for: id).name, "Second Club")
        XCTAssertNil(dm.organizationForNewRecords, "with Both shown and two organizations, a new record must ask")

        let kid = Student(name: "Moves Over")
        dm.addStudent(kid)
        dm.setOrganization(id, of: .student(kid.id))
        XCTAssertEqual(dm.organizationMemberCount(id), 1)
        XCTAssertFalse(dm.deleteOrganization(id), "something belongs to it")
        XCTAssertFalse(dm.deleteOrganization(home), "never the home organization")

        dm.setOrganizationSelection(.only(id))
        XCTAssertEqual(dm.scoped.students.map(\.name), ["Moves Over"])

        dm.setOrganization(nil, of: .student(kid.id))
        XCTAssertTrue(dm.deleteOrganization(id))
        XCTAssertFalse(OrganizationStore.hasSeveral)
        XCTAssertEqual(dm.organizationSelection, .all, "the selection falls back to everything")
        XCTAssertEqual(dm.students.count, 1, "deleting an organization deletes no athlete")
    }

    // MARK: - The census

    func testTheCensusCountsAndReportsCrossLinks() {
        var kidB = Student(name: "B Kid"); kidB.organizationId = other
        let kidA = Student(name: "A Kid")
        var classB = Program(name: "B Class", ageGroup: .u10); classB.organizationId = other
        classB.enrolledStudentIds = [kidA.id, kidB.id]
        let scope = OrganizationScope(known: [home, other], students: [kidA, kidB], programs: [classB])
        let census = OrganizationIntegrity.census(scope: scope, students: [kidA, kidB], programs: [classB],
                                                  sessions: [], contracts: [Contract(studentId: kidA.id, programId: classB.id)],
                                                  teams: [], locations: [], coaches: [])
        XCTAssertEqual(census.counts[home]?.athletes, 1)
        XCTAssertEqual(census.counts[other]?.athletes, 1)
        XCTAssertEqual(census.athletesInOtherOrganizationsClasses, ["A Kid on B Class"])
        XCTAssertEqual(census.contractsAcrossOrganizations.count, 1)
        XCTAssertFalse(census.isClean)
    }

    // MARK: - Phase 3: showing one organization changes no write

    /// The background jobs run over BOTH organizations whatever is shown:
    /// the home class's session is auto-closed and its unmarked athlete
    /// charged absent while only the other organization is on screen.
    func testBackgroundJobsIgnoreTheSelection() throws {
        let dm = SwiftDataManager.inMemoryForTesting()
        var identity = OrganizationIdentity(); identity.name = "Second Club"
        let second = dm.addOrganization(identity)

        let present = Student(name: "Present Kid")
        let missing = Student(name: "Missing Kid")
        dm.addStudent(present)
        dm.addStudent(missing)
        var homeClass = Program(name: "Home Class", ageGroup: .u10)
        homeClass.enrolledStudentIds = [present.id, missing.id]
        dm.addProgram(homeClass)
        let otherClass = Program(name: "Other Class", ageGroup: .u10)
        dm.addProgram(otherClass)
        dm.setOrganization(second, of: .program(otherClass.id))

        let start = Date().addingTimeInterval(-30 * 3600)
        let homeSession = SessionEvent(programId: homeClass.id, title: "Home", date: start, startTime: start,
                                       endTime: start.addingTimeInterval(5400),
                                       attendeeIds: [present.id, missing.id])
        let otherSession = SessionEvent(programId: otherClass.id, title: "Other", date: start, startTime: start,
                                        endTime: start.addingTimeInterval(5400))
        dm.addSessionEvent(homeSession)
        dm.addSessionEvent(otherSession)
        dm.setStudentAttendanceStates(sessionId: homeSession.id, states: [present.id: .present])

        dm.setOrganizationSelection(.only(second))
        XCTAssertFalse(dm.scoped.sessionEvents.contains { $0.id == homeSession.id }, "the home session is hidden")

        AttentionEngine.runAutomation(dataManager: dm, force: true)

        let id = homeSession.id
        let stored = try XCTUnwrap(dm.modelContext.fetch(FetchDescriptor<SDSessionEvent>(predicate: #Predicate { $0.id == id })).first)
        XCTAssertEqual(stored.status, .completed, "a hidden session is still closed")
        XCTAssertTrue(stored.unexcusedAbsences.contains(missing.id), "a hidden athlete is still charged absent")
        let otherId = otherSession.id
        let otherStored = try XCTUnwrap(dm.modelContext.fetch(FetchDescriptor<SDSessionEvent>(predicate: #Predicate { $0.id == otherId })).first)
        XCTAssertEqual(otherStored.status, .completed)
    }

    /// The enrolment writer reads every class, shown or not: moving an athlete
    /// clears the home class's roster while only the other organization shows.
    func testWritersReadEveryClass() {
        let dm = SwiftDataManager.inMemoryForTesting()
        var identity = OrganizationIdentity(); identity.name = "Second Club"
        let second = dm.addOrganization(identity)
        let kid = Student(name: "Mover")
        dm.addStudent(kid)
        let homeClass = Program(name: "Home Class", ageGroup: .u10)
        let homeClass2 = Program(name: "Home Class 2", ageGroup: .u10)
        dm.addProgram(homeClass)
        dm.addProgram(homeClass2)
        dm.setStudentEnrollment(studentId: kid.id, programId: homeClass.id)

        dm.setOrganizationSelection(.only(second))
        dm.setStudentEnrollment(studentId: kid.id, programId: homeClass2.id)

        XCTAssertFalse(dm.programs.first { $0.id == homeClass.id }!.enrolledStudentIds.contains(kid.id))
        XCTAssertTrue(dm.programs.first { $0.id == homeClass2.id }!.enrolledStudentIds.contains(kid.id))
    }

    // MARK: - Creation lands in the right organization

    func testOneOffsAndPrivateClassesLandInTheirOrganization() {
        let dm = SwiftDataManager.inMemoryForTesting()
        var identity = OrganizationIdentity(); identity.name = "Second Club"
        let second = dm.addOrganization(identity)
        let start = Date().addingTimeInterval(86_400)

        // A one-off made while the second organization is chosen.
        let oneOff = dm.createSession(.init(group: .unassigned, start: start, durationMinutes: 60,
                                            title: "Scrimmage", organization: second)).session
        XCTAssertEqual(dm.organizationScope.of(oneOff), second)
        // A home one-off stores nothing.
        let homeOneOff = dm.createSession(.init(group: .unassigned, start: start, durationMinutes: 60,
                                                title: "Home scrimmage", organization: OrganizationStore.recordId)).session
        XCTAssertNil(dm.sessionEvents.first { $0.id == homeOneOff.id }?.organizationId)

        // A private client of the second organization gets a private class there.
        let client = Student(name: "Second Client")
        dm.addStudent(client)
        dm.setOrganization(second, of: .student(client.id))
        let lesson = dm.createSession(.init(group: .privateClient(client.id), start: start, durationMinutes: 60)).session
        let program = dm.programs.first { $0.id == lesson.programId }
        XCTAssertNotNil(program)
        XCTAssertEqual(program.map { dm.organizationScope.of($0) }, second, "the client's own class is in the client's organization")
        XCTAssertEqual(dm.organizationScope.of(lesson), second)

        // A home client's private class stays home, whatever is shown.
        dm.setOrganizationSelection(.only(second))
        let homeClient = Student(name: "Home Client")
        dm.addStudent(homeClient)
        let homeLesson = dm.createSession(.init(group: .privateClient(homeClient.id), start: start, durationMinutes: 60)).session
        XCTAssertEqual(dm.organizationScope.of(homeLesson), OrganizationStore.recordId)
    }

    func testRevenueCountsPerOrganization() {
        let dm = SwiftDataManager.inMemoryForTesting()
        var identity = OrganizationIdentity(); identity.name = "Second Club"
        let second = dm.addOrganization(identity)
        let homeKid = Student(name: "Home Payer")
        let otherKid = Student(name: "Other Payer")
        dm.addStudent(homeKid)
        dm.addStudent(otherKid)
        dm.setOrganization(second, of: .student(otherKid.id))
        let homeContract = Contract(studentId: homeKid.id, kind: .privateBundle, pricePerSession: 100, bundleSize: 10, bundlePurchaseDate: Date())
        let otherContract = Contract(studentId: otherKid.id, kind: .privateBundle, pricePerSession: 50, bundleSize: 10, bundlePurchaseDate: Date())
        dm.addContract(homeContract)
        dm.addContract(otherContract)
        let all = dm.coachRevenue(in: Date())
        let home = dm.coachRevenue(in: Date(), organization: OrganizationStore.recordId)
        let other = dm.coachRevenue(in: Date(), organization: second)
        XCTAssertGreaterThan(all, 0)
        XCTAssertEqual(home + other, all, accuracy: 0.001, "the two organizations add up to the total")
        XCTAssertGreaterThan(home, other)
    }

    // MARK: - From the independent review

    func testASelectionOfADeletedOrganizationGoesBackToBoth() {
        let dm = SwiftDataManager.inMemoryForTesting()
        let ghost = UUID()
        OrganizationSelection.store(.only(ghost))
        dm.organizationSelection = .only(ghost)
        dm.loadOrganization()
        XCTAssertEqual(dm.organizationSelection, .all)
        XCTAssertEqual(dm.organizationForNewRecords, OrganizationStore.recordId, "never a dead id for new records")
    }

    func testMovingAPrivateClientTakesTheirOwnClassAlong() {
        let dm = SwiftDataManager.inMemoryForTesting()
        var identity = OrganizationIdentity(); identity.name = "Second Club"
        let second = dm.addOrganization(identity)
        let client = Student(name: "Mover Client")
        dm.addStudent(client)
        let lesson = dm.createSession(.init(group: .privateClient(client.id), start: Date().addingTimeInterval(86_400),
                                            durationMinutes: 60)).session
        let plan = dm.organizationMovePlan(forStudent: dm.students.first { $0.id == client.id }!)
        dm.setOrganization(second, of: plan.members)
        XCTAssertEqual(dm.organizationScope.of(lesson), second, "their private lessons follow them")
    }

    // MARK: - Phase 5: what leaves the app

    func testABundleCarriesOneOrganizationOnly() {
        let dm = SwiftDataManager.inMemoryForTesting()
        var identity = OrganizationIdentity(); identity.name = "Second Club"
        let second = dm.addOrganization(identity)
        let homeKid = Student(name: "Home Kid")
        let otherKid = Student(name: "Other Kid")
        dm.addStudent(homeKid)
        dm.addStudent(otherKid)
        dm.setOrganization(second, of: .student(otherKid.id))
        XCTAssertEqual(HoopwiseBundleExporter(dataManager: dm, organization: OrganizationStore.recordId).previewStats().studentCount, 1)
        XCTAssertEqual(HoopwiseBundleExporter(dataManager: dm, organization: second).previewStats().studentCount, 1)
        XCTAssertEqual(HoopwiseBundleExporter(dataManager: dm).previewStats().studentCount, 2)
    }

    func testEachOrganizationPrintsItsOwnName() {
        let dm = SwiftDataManager.inMemoryForTesting()
        let before = OrganizationStore.homeIdentity
        defer { dm.saveOrganization(before, logo: nil) }
        var homeIdentity = OrganizationIdentity(); homeIdentity.name = "Home Academy"
        dm.saveOrganization(homeIdentity, logo: nil)
        var identity = OrganizationIdentity(); identity.name = "Second Club"
        let second = dm.addOrganization(identity)
        XCTAssertEqual(ProgramGuideStore.academyName(for: second), "Second Club")
        XCTAssertEqual(ProgramGuideStore.academyName(for: OrganizationStore.recordId), "Home Academy")
        XCTAssertEqual(OrganizationStore.printing(for: second) { OrganizationStore.identity.name }, "Second Club")
        XCTAssertEqual(OrganizationStore.identity.name, "Home Academy", "outside printing, home")

        let kid = Student(name: "Card Kid")
        dm.addStudent(kid)
        dm.setOrganization(second, of: .student(kid.id))
        let card = dm.athleteCard(for: dm.students.first { $0.id == kid.id }!)
        XCTAssertEqual(card.academy, "Second Club")
        XCTAssertEqual(card.organizationId, second)
    }

    // MARK: - The lint: writers never read the screens' projection

    func testNoWriterOrServiceReadsTheScreensProjection() throws {
        let repo = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        let fm = FileManager.default
        var offenders: [String] = []
        for folder in ["Hoopwise/Managers", "Hoopwise/Services"] {
            let root = repo.appendingPathComponent(folder)
            guard let walker = fm.enumerator(at: root, includingPropertiesForKeys: nil) else {
                return XCTFail("cannot read \(root.path)")
            }
            for case let url as URL in walker where url.pathExtension == "swift" {
                let text = try String(contentsOf: url, encoding: .utf8)
                for (n, line) in text.components(separatedBy: "\n").enumerated() {
                    let code = line.components(separatedBy: "//").first ?? ""
                    // The one place allowed to build it.
                    if url.lastPathComponent == "SwiftDataManager+Organization.swift" { continue }
                    if code.range(of: #"\.scoped\b"#, options: .regularExpression) != nil
                        || code.range(of: #"(^|[^A-Za-z_])scoped\."#, options: .regularExpression) != nil {
                        offenders.append("\(folder)/\(url.lastPathComponent):\(n + 1)")
                    }
                }
            }
        }
        XCTAssertTrue(offenders.isEmpty, "Writers and services must read the complete lists, never `scoped`: \(offenders)")
    }
}
