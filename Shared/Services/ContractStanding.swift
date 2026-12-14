import Foundation

/// WHERE AN ATHLETE STANDS ON THEIR CONTRACTS — the one reading every screen
/// shows (12 Dec 2026, Luther: "contracts data should show in a consistent way
/// and have a solid build behind").
///
/// Before this, six screens each picked "the" contract their own way — the
/// profile the highest contract number, the Quick Peep the first active one
/// (a client's group balance beside their private bundle: "11 remaining" on
/// one screen, "3 left" on the other), the Athletes list whichever came first
/// in the store — and called a bundle low at three, two or one session left.
///
/// Pure. Nothing here charges or refunds: the one redemption authority
/// (`redeemPrivateAttendance`) does that, and `headlineContract` follows its
/// order — the balance shown is the balance the next session will use.
enum ContractStanding {

    /// A balance at or below this many sessions is LOW (orange) everywhere:
    /// the Hub, Revenue, the profile, the contract page, the widget.
    static var lowRemaining: Int { AttentionRules.bundleLowRemaining }

    /// A used-up private bundle stays among the private clients (dimmed,
    /// "Renew?") this many days after its last session.
    static let usedUpWindowDays = 30

    enum State: Equatable {
        /// A balance with more than `lowRemaining` sessions left.
        case running
        /// A balance with 1…`lowRemaining` left.
        case low
        /// A balance with none left.
        case usedUp
        /// Pay as you go: nothing to run out.
        case open
        /// A group enrolment with no prepaid balance: attendance only.
        case enrolled
        /// Marked completed, expired or cancelled by hand.
        case closed
    }

    struct Balance: Equatable {
        let used: Int
        let total: Int
        var left: Int { max(0, total - used) }
    }

    /// One contract (or a class enrolment nobody wrote a contract for) as
    /// every screen shows it.
    struct Line: Identifiable, Equatable {
        /// The contract's id; for an enrolment with no contract, the student's.
        let id: UUID
        let studentId: UUID
        let contract: Contract?
        let kind: ContractKind
        let balance: Balance?
        let state: State
        /// Pay as you go: the private sessions they came to (what is billed).
        let paidSessions: Int
        /// Group: the classes they are on (from the rosters).
        let classNames: [String]
        /// A group balance that counts for ONE class (nil = shared, or none).
        let balanceClass: String?
        /// The newest session charged to the balance.
        let lastCharged: Date?
        /// Charges naming a session no longer on the calendar — still counted
        /// in `used`, shown so they can be returned.
        let unresolvedCharges: [UUID]
        let expiresOn: Date?
        let isExpired: Bool

        var isPrivate: Bool { kind.isPrivate }
        var hasBalance: Bool { balance != nil }
        var left: Int? { balance?.left }
        var isLow: Bool { state == .low }
        var isUsedUp: Bool { state == .usedUp }
        /// Needs the coach's eye: low or used up.
        var needsRenewal: Bool { state == .low || state == .usedUp }
    }

    // MARK: - Reading

    static func line(for contract: Contract,
                     sessions: [SessionEvent],
                     programs: [Program],
                     contracts: [Contract],
                     now: Date = Date()) -> Line {
        let balance: Balance? = contract.hasSessionBalance
            ? Balance(used: contract.bundleSessionIds.count, total: contract.bundleSize)
            : nil
        let state: State = {
            if let manual = contract.manualStatus, manual != .active, manual != .pending { return .closed }
            if let balance {
                if balance.left == 0 { return .usedUp }
                return balance.left <= lowRemaining ? .low : .running
            }
            return contract.kind == .group ? .enrolled : .open
        }()

        var charged: [Date] = []
        var unresolved: [UUID] = []
        if balance != nil {
            let byId = Dictionary(sessions.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
            for id in contract.bundleSessionIds {
                if let s = byId[id] { charged.append(s.startTime) } else { unresolved.append(id) }
            }
        }

        let paid = contract.kind == .privatePayPerSession
            ? paygSessions(studentId: contract.studentId, sessions: sessions,
                           programs: programs, contracts: contracts).count
            : 0

        return Line(id: contract.id,
                    studentId: contract.studentId,
                    contract: contract,
                    kind: contract.kind,
                    balance: balance,
                    state: state,
                    paidSessions: paid,
                    classNames: contract.kind == .group ? classNames(of: contract.studentId, programs: programs) : [],
                    balanceClass: contract.kind == .group && balance != nil
                        ? contract.programId.flatMap { pid in programs.first { $0.id == pid } }
                            .map { $0.resolvedDisplayName(in: programs) }
                        : nil,
                    lastCharged: charged.max(),
                    unresolvedCharges: unresolved,
                    expiresOn: contract.expiresOn,
                    isExpired: contract.isExpired(asOf: now))
    }

    /// The line for a class enrolment nobody wrote a contract for.
    static func enrolment(studentId: UUID, programs: [Program]) -> Line? {
        let names = classNames(of: studentId, programs: programs)
        guard !names.isEmpty else { return nil }
        return Line(id: studentId, studentId: studentId, contract: nil, kind: .group,
                    balance: nil, state: .enrolled, paidSessions: 0, classNames: names,
                    balanceClass: nil, lastCharged: nil, unresolvedCharges: [],
                    expiresOn: nil, isExpired: false)
    }

    /// Every contract of an athlete, in the order every screen lists them:
    /// the headline first, then balances, pay as you go, enrolments, and
    /// what is used up or closed last. A class enrolment with no group
    /// contract is listed too.
    static func lines(for studentId: UUID,
                      contracts: [Contract],
                      sessions: [SessionEvent],
                      programs: [Program],
                      now: Date = Date()) -> [Line] {
        let own = ordered(contracts.filter { $0.studentId == studentId })
        var result = own.map { line(for: $0, sessions: sessions, programs: programs,
                                    contracts: contracts, now: now) }
        if !own.contains(where: { $0.kind == .group }),
           let enrolment = enrolment(studentId: studentId, programs: programs) {
            result.append(enrolment)
        }
        return result
    }

    /// THE contract that speaks for an athlete where one number is shown (the
    /// profile's "Left", Home, the Athletes list, the Quick Peep): the one the
    /// next session will charge — a private bundle with sessions left (oldest
    /// first, as redemption goes), else a group balance with sessions left,
    /// else pay as you go, else the newest of the rest.
    static func headlineContract(_ contracts: [Contract]) -> Contract? {
        ordered(contracts).first
    }

    /// Contracts in headline order.
    static func ordered(_ contracts: [Contract]) -> [Contract] {
        func rank(_ c: Contract) -> Int {
            let closed = c.manualStatus.map { $0 != .active && $0 != .pending } ?? false
            if closed { return 6 }
            let left = c.bundleRedemptionsRemaining
            switch c.kind {
            case .privateBundle:        return (left ?? 0) > 0 ? 0 : 4
            case .group where c.hasSessionBalance: return (left ?? 0) > 0 ? 1 : 5
            case .privatePayPerSession: return 2
            case .group:                return 3
            }
        }
        return contracts.sorted { a, b in
            let ra = rank(a), rb = rank(b)
            if ra != rb { return ra < rb }
            // Running balances: the one redemption charges first.
            if ra <= 1 { return a.effectiveBundlePurchaseDate < b.effectiveBundlePurchaseDate }
            return a.contractNumber > b.contractNumber
        }
    }

    /// The private clients the Hub, Revenue and the Sessions tab list — one
    /// list, one order: bundles running (nearest renewal first), pay as you
    /// go, then bundles used up within `usedUpWindowDays` of their last
    /// session (most recent first).
    static func privateClients(contracts: [Contract],
                               sessions: [SessionEvent],
                               programs: [Program],
                               now: Date = Date()) -> [Line] {
        let cutoff = Calendar.current.date(byAdding: .day, value: -usedUpWindowDays, to: now) ?? now
        let lines = contracts
            .filter { $0.kind.isPrivate }
            .map { line(for: $0, sessions: sessions, programs: programs, contracts: contracts, now: now) }
        let running = lines.filter { $0.state == .running || $0.state == .low }
            .sorted { ($0.left ?? 0, $0.id.uuidString) < ($1.left ?? 0, $1.id.uuidString) }
        let payg = lines.filter { $0.state == .open }
        let usedUp = lines.filter { $0.state == .usedUp && ($0.lastCharged ?? .distantPast) >= cutoff }
            .sorted { ($0.lastCharged ?? .distantPast) > ($1.lastCharged ?? .distantPast) }
        return running + payg + usedUp
    }

    // MARK: - The sessions a contract covers

    /// Whether a session belongs on this contract's page: private sessions
    /// for a private contract (a bundle's from its purchase day, and any
    /// charged to it), group sessions for a group one (a balance kept to one
    /// class, that class's). Bonus sessions are shown on private contracts,
    /// tagged — never charged.
    static func covers(_ session: SessionEvent, line: Line,
                       programs: [Program], contracts: [Contract]) -> Bool {
        if let c = line.contract, c.bundleSessionIds.contains(session.id) { return true }
        let isPrivate = SessionPrivacy.isPrivate(session, programs: programs, contracts: contracts)
        if line.isPrivate {
            guard isPrivate else { return false }
            if line.kind == .privateBundle, let c = line.contract {
                return session.startTime >= Calendar.current.startOfDay(for: c.effectiveBundlePurchaseDate)
            }
            return true
        }
        guard !isPrivate, session.sessionType != .teamPractice, session.sessionType != .game else { return false }
        if line.hasBalance, let pid = line.contract?.programId { return session.programId == pid }
        return true
    }

    /// A pay-as-you-go client's paid sessions: private, happened, marked
    /// present, not a bonus — what pay-per-session revenue counts.
    static func paygSessions(studentId: UUID, sessions: [SessionEvent],
                             programs: [Program], contracts: [Contract]) -> [SessionEvent] {
        sessions
            .filter { event in
                event.actualAttendeeIds.contains(studentId)
                    && !event.curriculum.bonus
                    && !SessionLifecycle.didNotHappen(event)
                    && SessionPrivacy.isPrivate(event, programs: programs, contracts: contracts)
            }
            .sorted { $0.startTime > $1.startTime }
    }

    private static func classNames(of studentId: UUID, programs: [Program]) -> [String] {
        programs
            .filter { $0.enrolledStudentIds.contains(studentId)
                && $0.programType != .privateSessions && $0.status != .archived }
            .map { $0.resolvedDisplayName(in: programs) }
            .sorted()
    }
}

// MARK: - Words

extension ContractStanding.Line {

    /// "Private bundle" · "Pay as you go" · "Group enrollment".
    func title(chinese: Bool) -> String {
        switch kind {
        case .privateBundle:        return chinese ? "私教课包" : "Private bundle"
        case .privatePayPerSession: return chinese ? "私教 · 按次付费" : "Pay as you go"
        case .group:                return hasBalance ? (chinese ? "训练班课时" : "Group sessions")
                                                      : (chinese ? "训练班报名" : "Group enrollment")
        }
    }

    /// The one number, in words: "3 sessions left", "Used up", "8 paid
    /// sessions", "Attendance only".
    func headline(chinese: Bool) -> String {
        if state == .closed {
            let status = contract?.manualStatus
            return chinese ? (status?.localizedNameChinese ?? "已结束") : (status?.localizedName ?? "Closed")
        }
        if let left {
            if left == 0 { return chinese ? "已用完" : "Used up" }
            return chinese ? "剩余 \(left) 节" : "\(left) \(left == 1 ? "session" : "sessions") left"
        }
        if kind == .privatePayPerSession {
            return chinese ? "已上 \(paidSessions) 节" : "\(paidSessions) paid \(paidSessions == 1 ? "session" : "sessions")"
        }
        return chinese ? "只记出勤" : "Attendance only"
    }

    /// What it is made of: "7 of 10 used · bought Nov 22", "¥300 a session",
    /// "U10 Development".
    func detail(chinese: Bool, currencySymbol: String) -> String {
        var parts: [String] = []
        switch kind {
        case .privateBundle:
            if state == .usedUp, let balance, let last = lastCharged {
                // Used up: when it ran out is what matters ("Renew?").
                let day = last.formatted(.dateTime.month(.abbreviated).day())
                parts.append(chinese ? "\(balance.total) 节课包" : "\(balance.total)-pack")
                parts.append(chinese ? "最后一节 \(day)" : "last session \(day)")
            } else {
                if let balance {
                    parts.append(chinese ? "已用 \(balance.used)/\(balance.total)" : "\(balance.used) of \(balance.total) used")
                }
                if let c = contract {
                    let day = c.effectiveBundlePurchaseDate.formatted(.dateTime.month(.abbreviated).day())
                    parts.append(chinese ? "\(day) 购买" : "bought \(day)")
                }
            }
        case .privatePayPerSession:
            if let c = contract, c.pricePerSession > 0 {
                parts.append(chinese ? "每节 \(currencySymbol)\(Int(c.pricePerSession))"
                                     : "\(currencySymbol)\(Int(c.pricePerSession)) a session")
            }
        case .group:
            if let balance {
                parts.append(chinese ? "已用 \(balance.used)/\(balance.total)" : "\(balance.used) of \(balance.total) used")
                parts.append(balanceClass ?? (chinese ? "各班共用" : "shared by their classes"))
            } else if !classNames.isEmpty {
                parts.append(classNames.joined(separator: chinese ? "、" : ", "))
            } else {
                parts.append(chinese ? "未加入训练班" : "No class")
            }
        }
        if let expiresOn {
            let day = expiresOn.formatted(.dateTime.year().month(.abbreviated).day())
            parts.append(isExpired ? (chinese ? "\(day) 已过期" : "expired \(day)")
                                   : (chinese ? "\(day) 到期" : "expires \(day)"))
        }
        return parts.joined(separator: " · ")
    }

    /// The rule, once, under the attendance on the contract page.
    func rule(chinese: Bool) -> String {
        switch kind {
        case .privateBundle:
            return chinese ? "到场和无故缺席各用 1 节；请假、未记录和赠送课不扣。改为请假不会退回已扣的课，点“退回”。"
                           : "Present and absent each use a session; excused, not marked and bonus sessions do not. Changing a charged session to excused does not return it — tap Refund."
        case .privatePayPerSession:
            return chinese ? "每节到场的私教课计为一节付费课；请假、缺席和赠送课不计。"
                           : "Each private session attended counts as a paid session; excused, absent and bonus sessions do not."
        case .group:
            return hasBalance
                ? (chinese ? "到场和无故缺席各用 1 节；请假和未记录不扣。改为请假不会退回已扣的课，点“退回”。"
                           : "Present and absent each use a session; excused and not marked do not. Changing a charged session to excused does not return it — tap Refund.")
                : (chinese ? "无预付课时：只记录出勤。" : "No prepaid balance: attendance is recorded, nothing is used.")
        }
    }
}
