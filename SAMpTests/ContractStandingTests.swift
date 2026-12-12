import XCTest
@testable import Hoopwise

/// CONTRACTS, ONE WAY EVERYWHERE (12 Dec 2026, Luther: "contracts data should
/// show in a consistent way and have a solid build behind"). Before this the
/// profile and the Quick Peep showed different contracts for one client, and
/// "low" was 3, 2 or 1 depending on the screen.
@MainActor
final class ContractStandingTests: XCTestCase {

    private let bought = Date(timeIntervalSince1970: 1_600_000_000)

    private func bundle(_ student: UUID, number: Int, size: Int, used: Int,
                        bought: Date? = nil, kind: ContractKind = .privateBundle,
                        program: UUID? = nil) -> Contract {
        Contract(studentId: student, contractNumber: number, kind: kind, bundleSize: size,
                 bundlePurchaseDate: bought ?? self.bought,
                 bundleSessionIds: (0..<used).map { _ in UUID() }, programId: program)
    }

    private func line(_ c: Contract) -> ContractStanding.Line {
        ContractStanding.line(for: c, sessions: [], programs: [], contracts: [c])
    }

    // MARK: - Which contract speaks for an athlete

    func testTheHeadlineIsTheBalanceTheNextSessionUses() {
        let kid = UUID()
        // Contract 1: a group balance with 11 left; contract 2: a private
        // bundle with 3 left. The Quick Peep showed the first, the profile the
        // second.
        let group = bundle(kid, number: 1, size: 12, used: 1, kind: .group)
        let priv = bundle(kid, number: 2, size: 10, used: 7)
        XCTAssertEqual(ContractStanding.headlineContract([group, priv])?.id, priv.id)

        // Two private bundles: the older purchase first, as redemption goes.
        let newer = bundle(kid, number: 3, size: 10, used: 0, bought: bought.addingTimeInterval(86_400 * 30))
        XCTAssertEqual(ContractStanding.headlineContract([newer, priv, group])?.id, priv.id)

        // A used-up bundle gives way to a group balance with sessions left.
        let usedUp = bundle(kid, number: 4, size: 8, used: 8)
        XCTAssertEqual(ContractStanding.headlineContract([usedUp, group])?.id, group.id)

        // Pay as you go before a plain enrolment.
        let payg = Contract(studentId: kid, contractNumber: 5, kind: .privatePayPerSession, pricePerSession: 300)
        let enrolment = Contract(studentId: kid, contractNumber: 6, kind: .group)
        XCTAssertEqual(ContractStanding.headlineContract([enrolment, payg])?.id, payg.id)
    }

    func testEveryScreenReadsTheSameHeadline() {
        let dm = SwiftDataManager.inMemoryForTesting()
        let kid = Student(name: "Headline Kid")
        dm.addStudent(kid)
        let group = bundle(kid.id, number: 1, size: 12, used: 1, kind: .group)
        let priv = bundle(kid.id, number: 2, size: 10, used: 7)
        dm.addContract(group)
        dm.addContract(priv)
        // The per-athlete lookup (Athletes list), the profile / Quick Peep
        // accessor and the first listed line all agree.
        XCTAssertEqual(dm.contractsByStudentId[kid.id]?.id, priv.id)
        XCTAssertEqual(dm.headlineContract(for: kid.id)?.id, priv.id)
        XCTAssertEqual(dm.contractLines(for: kid.id).first?.id, priv.id)
        XCTAssertEqual(dm.headlineLine(for: kid.id)?.left, 3)
    }

    // MARK: - One rule for low

    func testLowAndUsedUpAreOneRule() {
        XCTAssertEqual(ContractStanding.lowRemaining, AttentionRules.bundleLowRemaining)
        XCTAssertEqual(ContractStanding.lowRemaining, 2)
        let kid = UUID()
        XCTAssertEqual(line(bundle(kid, number: 1, size: 10, used: 7)).state, .running)  // 3 left
        XCTAssertEqual(line(bundle(kid, number: 1, size: 10, used: 8)).state, .low)      // 2 left
        XCTAssertEqual(line(bundle(kid, number: 1, size: 10, used: 10)).state, .usedUp)
        // A group balance is read the same way.
        XCTAssertEqual(line(bundle(kid, number: 1, size: 12, used: 11, kind: .group)).state, .low)
        XCTAssertEqual(line(bundle(kid, number: 1, size: 12, used: 12, kind: .group)).state, .usedUp)
        XCTAssertEqual(line(Contract(studentId: kid, kind: .group)).state, .enrolled)
        XCTAssertEqual(line(Contract(studentId: kid, kind: .privatePayPerSession, pricePerSession: 100)).state, .open)
        var cancelled = bundle(kid, number: 1, size: 10, used: 2)
        cancelled.manualStatus = .cancelled
        XCTAssertEqual(line(cancelled).state, .closed)
        XCTAssertTrue(line(bundle(kid, number: 1, size: 10, used: 9)).needsRenewal)
        XCTAssertFalse(line(bundle(kid, number: 1, size: 10, used: 5)).needsRenewal)
    }

    func testTheWordsAreTheSameEverywhere() {
        let kid = UUID()
        let l = line(bundle(kid, number: 1, size: 10, used: 7))
        XCTAssertEqual(l.headline(chinese: false), "3 sessions left")
        XCTAssertEqual(l.headline(chinese: true), "剩余 3 节")
        XCTAssertEqual(l.title(chinese: false), "Private bundle")
        XCTAssertTrue(l.detail(chinese: false, currencySymbol: "¥").hasPrefix("7 of 10 used · bought "))
        XCTAssertEqual(line(bundle(kid, number: 1, size: 10, used: 9)).headline(chinese: false), "1 session left")
        XCTAssertEqual(line(bundle(kid, number: 1, size: 10, used: 10)).headline(chinese: false), "Used up")
        XCTAssertEqual(line(Contract(studentId: kid, kind: .group)).headline(chinese: false), "Attendance only")
        XCTAssertEqual(line(bundle(kid, number: 1, size: 12, used: 1, kind: .group)).title(chinese: false), "Group sessions")
    }

    // MARK: - Private clients: one list, one order

    func testPrivateClientsAreOneListInOneOrder() {
        let dm = SwiftDataManager.inMemoryForTesting()
        let names = ["Ten Left", "Two Left", "Payg", "Used Up Recently", "Used Up Long Ago", "Group Only"]
        let kids = names.map { Student(name: $0) }
        kids.forEach { dm.addStudent($0) }

        dm.addContract(bundle(kids[0].id, number: 1, size: 10, used: 0))
        dm.addContract(bundle(kids[1].id, number: 1, size: 10, used: 8))
        dm.addContract(Contract(studentId: kids[2].id, kind: .privatePayPerSession, pricePerSession: 300))
        dm.addContract(Contract(studentId: kids[5].id, contractNumber: 1, kind: .group, bundleSize: 10))

        // Two used-up bundles: one whose last session was last week, one
        // whose last was two months ago.
        for (index, daysAgo) in [(3, 7.0), (4, 60.0)] {
            let kid = kids[index]
            let session = dm.createSession(SessionCreation.Intent(
                group: .privateClient(kid.id), start: Date().addingTimeInterval(-daysAgo * 86_400),
                durationMinutes: 60)).session
            dm.addContract(Contract(studentId: kid.id, contractNumber: 1, kind: .privateBundle, bundleSize: 1,
                                    bundlePurchaseDate: bought, bundleSessionIds: [session.id]))
        }

        let lines = ContractStanding.privateClients(contracts: dm.contracts, sessions: dm.sessionEvents,
                                                    programs: dm.programs)
        let order = lines.map { line in names[kids.firstIndex { $0.id == line.studentId }!] }
        XCTAssertEqual(order, ["Two Left", "Ten Left", "Payg", "Used Up Recently"],
                       "nearest renewal first, then pay as you go, then used up within 30 days; never a group contract")
    }

    // MARK: - What a contract's page covers

    func testAPageCoversItsOwnSessions() {
        let dm = SwiftDataManager.inMemoryForTesting()
        let kid = Student(name: "Covered Kid")
        dm.addStudent(kid)
        let u10 = Program(name: "U10 Cover", ageGroup: .u10)
        let u12 = Program(name: "U12 Cover", ageGroup: .u12)
        dm.addProgram(u10)
        dm.addProgram(u12)
        dm.addStudentEnrollment(studentId: kid.id, programId: u10.id)
        dm.addStudentEnrollment(studentId: kid.id, programId: u12.id)

        let purchase = Date().addingTimeInterval(-10 * 86_400)
        let before = dm.createSession(SessionCreation.Intent(
            group: .privateClient(kid.id), start: purchase.addingTimeInterval(-5 * 86_400), durationMinutes: 60)).session
        let after = dm.createSession(SessionCreation.Intent(
            group: .privateClient(kid.id), start: purchase.addingTimeInterval(2 * 86_400), durationMinutes: 60)).session
        let classU10 = dm.createSession(SessionCreation.Intent(
            group: .program(u10.id), start: purchase.addingTimeInterval(3 * 86_400), durationMinutes: 90)).session
        let classU12 = dm.createSession(SessionCreation.Intent(
            group: .program(u12.id), start: purchase.addingTimeInterval(4 * 86_400), durationMinutes: 90)).session

        let priv = Contract(studentId: kid.id, contractNumber: 1, kind: .privateBundle, bundleSize: 10,
                            bundlePurchaseDate: purchase)
        let scoped = Contract(studentId: kid.id, contractNumber: 2, kind: .group, bundleSize: 10,
                              bundlePurchaseDate: purchase, programId: u10.id)
        let enrolment = Contract(studentId: kid.id, contractNumber: 3, kind: .group)
        dm.addContract(priv); dm.addContract(scoped); dm.addContract(enrolment)

        func covers(_ c: Contract, _ s: SessionEvent) -> Bool {
            ContractStanding.covers(s, line: dm.contractLine(for: c), programs: dm.programs, contracts: dm.contracts)
        }
        XCTAssertTrue(covers(priv, after))
        XCTAssertFalse(covers(priv, before), "a bundle covers private sessions from its purchase day")
        XCTAssertFalse(covers(priv, classU10), "a private contract never covers a class session")
        XCTAssertTrue(covers(scoped, classU10))
        XCTAssertFalse(covers(scoped, classU12), "a balance kept to one class covers that class only")
        XCTAssertFalse(covers(scoped, after))
        XCTAssertTrue(covers(enrolment, classU10))
        XCTAssertTrue(covers(enrolment, classU12))

        // A session charged to a contract is always on its page.
        var charged = dm.storedContract(priv)
        charged.bundleSessionIds = [before.id]
        dm.updateContract(charged)
        XCTAssertTrue(covers(priv, before))
    }

    func testChargesWithNoSessionAreListedSoTheyCanBeReturned() {
        let dm = SwiftDataManager.inMemoryForTesting()
        let kid = Student(name: "Orphan Charge Kid")
        dm.addStudent(kid)
        let real = dm.createSession(SessionCreation.Intent(
            group: .privateClient(kid.id), start: Date().addingTimeInterval(-86_400), durationMinutes: 60)).session
        let ghost = UUID()
        let c = Contract(studentId: kid.id, contractNumber: 1, kind: .privateBundle, bundleSize: 10,
                         bundlePurchaseDate: bought, bundleSessionIds: [real.id, ghost])
        dm.addContract(c)
        let l = dm.contractLine(for: c)
        XCTAssertEqual(l.balance?.used, 2, "a charge counts whether or not its session is on the calendar")
        XCTAssertEqual(l.unresolvedCharges, [ghost])

        dm.refundSessionToBundle(sessionId: ghost, studentId: kid.id)
        XCTAssertEqual(dm.contractLine(for: c).unresolvedCharges, [])
        XCTAssertEqual(dm.contractLine(for: c).left, 9)
    }

    func testAClassEnrolmentWithNoContractIsListed() {
        let dm = SwiftDataManager.inMemoryForTesting()
        let kid = Student(name: "Roster Only Kid")
        dm.addStudent(kid)
        let u8 = Program(name: "U8 Roster", ageGroup: .u8)
        dm.addProgram(u8)
        dm.addStudentEnrollment(studentId: kid.id, programId: u8.id)
        let lines = dm.contractLines(for: kid.id)
        XCTAssertEqual(lines.count, 1)
        XCTAssertNil(lines.first?.contract)
        XCTAssertEqual(lines.first?.state, .enrolled)
        XCTAssertEqual(lines.first?.classNames, ["U8 Roster"])
    }

    func testPayAsYouGoCountsPaidSessionsOnly() {
        let dm = SwiftDataManager.inMemoryForTesting()
        let kid = Student(name: "Paid Kid")
        dm.addStudent(kid)
        let c = Contract(studentId: kid.id, contractNumber: 1, kind: .privatePayPerSession, pricePerSession: 300)
        dm.addContract(c)
        let start = Date().addingTimeInterval(-3 * 86_400)
        _ = dm.createSession(SessionCreation.Intent(group: .privateClient(kid.id), start: start,
                                                    durationMinutes: 60, actualAttendeeIds: [kid.id]))
        _ = dm.createSession(SessionCreation.Intent(group: .privateClient(kid.id), start: start.addingTimeInterval(86_400),
                                                    durationMinutes: 60, curriculum: .bonusShooting(minutes: 60),
                                                    actualAttendeeIds: [kid.id]))
        let l = dm.contractLine(for: c)
        XCTAssertEqual(l.paidSessions, 1, "a bonus session is not a paid one")
        XCTAssertEqual(l.headline(chinese: false), "1 paid session")
        XCTAssertEqual(AttendanceStatementDocument.paygSessions(studentId: kid.id, dataManager: dm).count, 1,
                       "the statement counts the same list")
    }
}
