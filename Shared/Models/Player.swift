import Foundation

enum Handedness: String, Codable, CaseIterable {
    case right, left, ambidextrous
    var displayName: String { rawValue.capitalized }
    var shortName: String {
        switch self {
        case .right: return "R"
        case .left: return "L"
        case .ambidextrous: return "Both"
        }
    }
}

struct ParentInfo: Codable, Hashable, Sendable {
    var name: String
    var relationship: String
    var phone: String
    var email: String?
    var wechatId: String?
    
    init(name: String = "", relationship: String = "Parent", phone: String = "",
         email: String? = nil, wechatId: String? = nil) {
        self.name = name
        self.relationship = relationship
        self.phone = phone
        self.email = email
        self.wechatId = wechatId
    }
    
    // Custom decoder to handle missing keys with defaults
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        name = try container.decodeIfPresent(String.self, forKey: .name) ?? ""
        relationship = try container.decodeIfPresent(String.self, forKey: .relationship) ?? "Parent"
        phone = try container.decodeIfPresent(String.self, forKey: .phone) ?? ""
        email = try container.decodeIfPresent(String.self, forKey: .email)
        wechatId = try container.decodeIfPresent(String.self, forKey: .wechatId)
    }
}

enum ContractStatus: String, Codable, CaseIterable {
    case pending = "Pending"
    case active = "Active"
    case completed = "Completed"
    case expired = "Expired"
    case cancelled = "Cancelled"
    
    var color: String {
        switch self {
        case .pending: return "orange"
        case .active: return "green"
        case .completed: return "blue"
        case .expired: return "red"
        case .cancelled: return "gray"
        }
    }
    
    var localizedName: String {
        return rawValue
    }
    
    var localizedNameChinese: String {
        switch self {
        case .pending: return "待定"
        case .active: return "活跃"
        case .completed: return "已完成"
        case .expired: return "已过期"
        case .cancelled: return "已取消"
        }
    }
}

// MARK: - Contract Kind (the only enum that matters now)
/// Three contract kinds, each with distinct billing semantics:
/// - `.privatePayPerSession`: revenue counted per attended private session.
/// - `.privateBundle`: prepaid bundle, revenue counted in the purchase month.
/// - `.group`: company-billed; the coach only counts attendance, no revenue.
///
/// Decoder accepts the legacy `ContractType` raw values (`"Pay As You Go"`,
/// `"1x/week - 6 months"`, etc.) and maps them — PAYG → privatePayPerSession,
/// recurring weekly → group.
enum ContractKind: String, Codable, CaseIterable {
    case privatePayPerSession = "privatePayPerSession"
    case privateBundle        = "privateBundle"
    case group                = "group"

    init(from decoder: Decoder) throws {
        let raw = try decoder.singleValueContainer().decode(String.self)
        switch raw {
        case "privatePayPerSession": self = .privatePayPerSession
        case "privateBundle":        self = .privateBundle
        case "group":                self = .group
        // Legacy migration:
        case "Pay As You Go":        self = .privatePayPerSession
        case "1x/week - 6 months",
             "1x/week - 12 months",
             "2x/week - 6 months",
             "2x/week - 12 months":  self = .group
        default:                     self = .privatePayPerSession
        }
    }

    var isPrivate: Bool { self != .group }
    var isBundle: Bool { self == .privateBundle }

    var displayName: String {
        switch self {
        case .privatePayPerSession: return "Private — pay per session"
        case .privateBundle:        return "Private — bundle"
        case .group:                return "Group enrollment"
        }
    }

    var displayNameChinese: String {
        switch self {
        case .privatePayPerSession: return "私教 · 按次付费"
        case .privateBundle:        return "私教 · 套餐"
        case .group:                return "团体注册"
        }
    }

    var shortName: String {
        switch self {
        case .privatePayPerSession: return "PAYG"
        case .privateBundle:        return "Bundle"
        case .group:                return "Group"
        }
    }

    var icon: String {
        switch self {
        case .privatePayPerSession: return "person.fill.questionmark"
        case .privateBundle:        return "shippingbox.fill"
        case .group:                return "person.3.fill"
        }
    }

    var description: String {
        switch self {
        case .privatePayPerSession: return "Charged each time the student attends a private session."
        case .privateBundle:        return "Prepaid pack. Revenue counted in the month of purchase."
        case .group:                return "Group classes. With prepaid sessions, each session attended deducts one."
        }
    }
}

// MARK: - Legacy type alias
/// Old code references `ContractType` everywhere. Keep the name as an alias so
/// the 16 UI files compile while the kind layer is new.
typealias ContractType = ContractKind

extension ContractKind {
    /// Legacy field. Pay-per-session is the closest analogue to PAYG.
    var isPayAsYouGo: Bool { self == .privatePayPerSession }
    /// Legacy. Group "contracts" are open-ended; private bundles get redeemed.
    var sessionsPerWeek: Int? { nil }
    var durationMonths: Int? { nil }
    var totalSessions: Int? { nil }
}

// MARK: - Weekly Attendance Record (Legacy - kept for backward compatibility)
struct WeeklyAttendanceRecord: Codable, Hashable, Identifiable {
    var id: UUID
    var weekStartDate: Date
    var expectedSessions: Int
    var attendedSessions: Int
    var sessionDates: [Date]
    var notes: String?
    
    init(id: UUID = UUID(), weekStartDate: Date, expectedSessions: Int = 1, 
         attendedSessions: Int = 0, sessionDates: [Date] = [], notes: String? = nil) {
        self.id = id
        self.weekStartDate = weekStartDate
        self.expectedSessions = expectedSessions
        self.attendedSessions = attendedSessions
        self.sessionDates = sessionDates
        self.notes = notes
    }
    
    var weekEndDate: Date {
        Calendar.current.date(byAdding: .day, value: 6, to: weekStartDate) ?? weekStartDate
    }
    
    var weekLabel: String {
        let formatter = DateFormatter()
        formatter.dateFormat = "MMM d"
        return "\(formatter.string(from: weekStartDate)) - \(formatter.string(from: weekEndDate))"
    }
    
    var isComplete: Bool { attendedSessions >= expectedSessions }
    var missedSessions: Int { max(0, expectedSessions - attendedSessions) }
}

// MARK: - Attended Session Record
/// Links a contract to a specific session that was attended
struct AttendedSessionRecord: Codable, Hashable, Identifiable {
    let id: UUID
    var sessionEventId: UUID
    var sessionDate: Date
    var sessionTitle: String
    var programName: String?
    
    init(id: UUID = UUID(), sessionEventId: UUID, sessionDate: Date, 
         sessionTitle: String, programName: String? = nil) {
        self.id = id
        self.sessionEventId = sessionEventId
        self.sessionDate = sessionDate
        self.sessionTitle = sessionTitle
        self.programName = programName
    }
}

// MARK: - Contract
/// Three-kind contract model. See `ContractKind` for the rules.
/// Legacy fields exist only as Codable migration sinks and computed shims so
/// older UI keeps compiling while it's migrated kind by kind.
/// A single payment against a contract. Contracts hold a ledger of these
/// rather than one `amountPaid` figure so partial and installment payments
/// are representable.
///
/// Session money only. Travel money is tracked separately on the contract via
/// `travelFeeAmount` — mixing the two corrupts the paid-sessions arithmetic,
/// because a lump travel stipend paid alongside a bundle prepayment would
/// otherwise read as extra sessions purchased.
struct ContractPayment: Identifiable, Codable, Hashable {
    let id: UUID
    var date: Date
    var amount: Double
    var method: String?
    var note: String?

    init(id: UUID = UUID(), date: Date = Date(), amount: Double,
         method: String? = nil, note: String? = nil) {
        self.id = id
        self.date = date
        self.amount = amount
        self.method = method
        self.note = note
    }
}

/// What a media consent covers. Clause 8 of the training agreement requires
/// the two purposes to be authorised separately.
enum MediaConsentPurpose: String, Codable, CaseIterable, Hashable {
    /// Coaching analysis, used only between coach and client.
    case coachingAnalysis
    /// Public publication — social media, instructional content.
    case publicPublication

    var displayName: String {
        switch self {
        case .coachingAnalysis:   return "Coaching analysis"
        case .publicPublication:  return "Public publication"
        }
    }

    var displayNameChinese: String {
        switch self {
        case .coachingAnalysis:   return "教学分析"
        case .publicPublication:  return "公开发布"
        }
    }
}

/// One consent decision, at a point in time.
///
/// A ledger rather than a pair of booleans. Clause 8 grants the client the
/// right to withdraw either consent in writing at any time, and a bare Bool
/// loses both the date and the fact that a withdrawal happened — which is
/// precisely the evidence that matters if a guardian later objects to a
/// published clip. Entries are append-only in practice; the current state is
/// the most recent entry per purpose.
struct MediaConsentEntry: Identifiable, Codable, Hashable {
    let id: UUID
    var purpose: MediaConsentPurpose
    var granted: Bool
    var date: Date
    var note: String?

    init(id: UUID = UUID(),
         purpose: MediaConsentPurpose,
         granted: Bool,
         date: Date = Date(),
         note: String? = nil) {
        self.id = id
        self.purpose = purpose
        self.granted = granted
        self.date = date
        self.note = note
    }
}

/// How a contract's travel fee is charged.
enum TravelFeeBasis: String, Codable, CaseIterable {
    /// One lump sum for the whole contract — e.g. a travel stipend paid
    /// alongside a bundle prepayment.
    case perContract
    /// Charged again for each session, for venues with a real per-trip cost.
    case perSession

    var displayName: String {
        switch self {
        case .perContract: return "Per contract"
        case .perSession:  return "Per session"
        }
    }

    func localizedDisplayName(isChinese: Bool) -> String {
        switch self {
        case .perContract: return isChinese ? "每份合同" : "Per contract"
        case .perSession:  return isChinese ? "每节课"   : "Per session"
        }
    }
}

struct Contract: Identifiable, Codable, Hashable {
    let id: UUID
    var studentId: UUID
    var contractNumber: Int

    // MARK: - Canonical fields
    /// The kind of contract. Persisted under `contractType` for back-compat
    /// with old payloads.
    var kind: ContractKind
    var enrollmentDate: Date

    /// Per-session price, in the coach's currency.
    /// - `.privatePayPerSession`: charged per attended session.
    /// - `.privateBundle`: bundle price = `pricePerSession × bundleSize`.
    /// - `.group`: ignored.
    var pricePerSession: Double

    /// `.privateBundle` only — defaults to 10. 0 for other kinds.
    var bundleSize: Int

    /// `.privateBundle` only — month containing this date counts the bundle
    /// purchase revenue. Defaults to enrollmentDate when nil.
    var bundlePurchaseDate: Date?

    /// `.privateBundle` only — sessions redeemed against this bundle, FIFO.
    var bundleSessionIds: [UUID]

    /// `.group` only — the program this enrollment is for. Required for
    /// attendance counting. Nil for private kinds (any private session counts).
    var programId: UUID?

    /// Session payments, oldest first. Sum is `amountPaid`. Excludes travel.
    var payments: [ContractPayment]

    /// Travel fee / stipend for this contract, in the coach's currency.
    /// Interpreted per `travelFeeBasis`. Deliberately excluded from
    /// `amountPaid` and from session revenue.
    var travelFeeAmount: Double

    var travelFeeBasis: TravelFeeBasis

    /// Media consent decisions, oldest first. Current state per purpose is the
    /// most recent entry — see `consentState(for:)`.
    var consents: [MediaConsentEntry]

    /// Length of one session in minutes, for the agreement's clause 2.
    var sessionMinutes: Int

    /// How long the agreement remains valid, for clause 3. Zero means unset and
    /// prints as a fill-in rule rather than a fabricated term.
    var validityMonths: Int

    // MARK: - Handover facts — STORED ONLY (25 Nov 2026, Luther: no toggles)
    //
    // Nothing in the app sets or shows these. The columns exist in the
    // CloudKit schema and cannot be removed, so the values are carried
    // through every save untouched.
    var signedDate: Date?
    var jerseyGivenDate: Date?
    var ballGivenDate: Date?

    var notes: String?
    var createdByCoachId: UUID?
    var manualStatus: ContractStatus?
    var createdAt: Date
    var updatedAt: Date

    // MARK: - Init
    init(
        id: UUID = UUID(),
        studentId: UUID,
        contractNumber: Int = 1,
        kind: ContractKind = .privatePayPerSession,
        enrollmentDate: Date = Date(),
        pricePerSession: Double = 0,
        bundleSize: Int = 0,
        bundlePurchaseDate: Date? = nil,
        bundleSessionIds: [UUID] = [],
        payments: [ContractPayment] = [],
        travelFeeAmount: Double = 0,
        travelFeeBasis: TravelFeeBasis = .perContract,
        consents: [MediaConsentEntry] = [],
        sessionMinutes: Int = 90,
        validityMonths: Int = 0,
        programId: UUID? = nil,
        signedDate: Date? = nil,
        jerseyGivenDate: Date? = nil,
        ballGivenDate: Date? = nil,
        notes: String? = nil,
        createdByCoachId: UUID? = nil,
        manualStatus: ContractStatus? = nil,
        createdAt: Date = Date(),
        updatedAt: Date = Date()
    ) {
        self.id = id
        self.studentId = studentId
        self.contractNumber = contractNumber
        self.kind = kind
        self.enrollmentDate = enrollmentDate
        self.pricePerSession = pricePerSession
        self.bundleSize = bundleSize
        self.bundlePurchaseDate = bundlePurchaseDate
        self.bundleSessionIds = bundleSessionIds
        self.payments = payments
        self.travelFeeAmount = travelFeeAmount
        self.travelFeeBasis = travelFeeBasis
        self.consents = consents
        self.sessionMinutes = sessionMinutes
        self.validityMonths = validityMonths
        self.programId = programId
        self.signedDate = signedDate
        self.jerseyGivenDate = jerseyGivenDate
        self.ballGivenDate = ballGivenDate
        self.notes = notes
        self.createdByCoachId = createdByCoachId
        self.manualStatus = manualStatus
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }

    // MARK: - Codable migration
    /// Decodes both the new shape and the legacy shape (which had
    /// `contractType`, `pricePerSession`, `totalAmount`, etc.).
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        studentId = try c.decode(UUID.self, forKey: .studentId)
        contractNumber = try c.decodeIfPresent(Int.self, forKey: .contractNumber) ?? 1
        kind = (try? c.decodeIfPresent(ContractKind.self, forKey: .kind))
            ?? (try? c.decodeIfPresent(ContractKind.self, forKey: .contractType))
            ?? .privatePayPerSession
        enrollmentDate = try c.decodeIfPresent(Date.self, forKey: .enrollmentDate)
            ?? c.decodeIfPresent(Date.self, forKey: .startDate)
            ?? Date()
        pricePerSession = try c.decodeIfPresent(Double.self, forKey: .pricePerSession) ?? 0
        bundleSize = try c.decodeIfPresent(Int.self, forKey: .bundleSize) ?? (kind == .privateBundle ? 10 : 0)
        bundlePurchaseDate = try c.decodeIfPresent(Date.self, forKey: .bundlePurchaseDate)
        bundleSessionIds = try c.decodeIfPresent([UUID].self, forKey: .bundleSessionIds)
            ?? c.decodeIfPresent([UUID].self, forKey: .attendedSessionIds)
            ?? []
        programId = try c.decodeIfPresent(UUID.self, forKey: .programId)
            ?? (try c.decodeIfPresent([UUID].self, forKey: .programAssignments))?.first
        payments = try c.decodeIfPresent([ContractPayment].self, forKey: .payments) ?? []
        travelFeeAmount = try c.decodeIfPresent(Double.self, forKey: .travelFeeAmount) ?? 0
        travelFeeBasis = try c.decodeIfPresent(TravelFeeBasis.self, forKey: .travelFeeBasis) ?? .perContract
        consents = try c.decodeIfPresent([MediaConsentEntry].self, forKey: .consents) ?? []
        sessionMinutes = try c.decodeIfPresent(Int.self, forKey: .sessionMinutes) ?? 90
        validityMonths = try c.decodeIfPresent(Int.self, forKey: .validityMonths) ?? 0
        signedDate = try c.decodeIfPresent(Date.self, forKey: .signedDate)
        jerseyGivenDate = try c.decodeIfPresent(Date.self, forKey: .jerseyGivenDate)
        ballGivenDate = try c.decodeIfPresent(Date.self, forKey: .ballGivenDate)
        notes = try c.decodeIfPresent(String.self, forKey: .notes)
        createdByCoachId = try c.decodeIfPresent(UUID.self, forKey: .createdByCoachId)
        manualStatus = try c.decodeIfPresent(ContractStatus.self, forKey: .manualStatus)
        createdAt = try c.decodeIfPresent(Date.self, forKey: .createdAt) ?? Date()
        updatedAt = try c.decodeIfPresent(Date.self, forKey: .updatedAt) ?? Date()
    }

    enum CodingKeys: String, CodingKey {
        case id, studentId, contractNumber, kind, enrollmentDate, pricePerSession
        case bundleSize, bundlePurchaseDate, bundleSessionIds
        case payments, travelFeeAmount, travelFeeBasis
        case consents, sessionMinutes, validityMonths
        case programId, notes, createdByCoachId, manualStatus, createdAt, updatedAt
        case signedDate, jerseyGivenDate, ballGivenDate
        // Legacy
        case contractType, startDate, attendedSessionIds, programAssignments
    }

    /// Encode only the canonical shape. Legacy keys are dropped on write —
    /// the next decode of any older payload still works because the decoder
    /// understands the legacy keys.
    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(studentId, forKey: .studentId)
        try c.encode(contractNumber, forKey: .contractNumber)
        try c.encode(kind, forKey: .kind)
        try c.encode(enrollmentDate, forKey: .enrollmentDate)
        try c.encode(pricePerSession, forKey: .pricePerSession)
        try c.encode(bundleSize, forKey: .bundleSize)
        try c.encodeIfPresent(bundlePurchaseDate, forKey: .bundlePurchaseDate)
        try c.encode(bundleSessionIds, forKey: .bundleSessionIds)
        try c.encode(payments, forKey: .payments)
        try c.encode(travelFeeAmount, forKey: .travelFeeAmount)
        try c.encode(travelFeeBasis, forKey: .travelFeeBasis)
        try c.encode(consents, forKey: .consents)
        try c.encode(sessionMinutes, forKey: .sessionMinutes)
        try c.encode(validityMonths, forKey: .validityMonths)
        try c.encodeIfPresent(programId, forKey: .programId)
        try c.encodeIfPresent(signedDate, forKey: .signedDate)
        try c.encodeIfPresent(jerseyGivenDate, forKey: .jerseyGivenDate)
        try c.encodeIfPresent(ballGivenDate, forKey: .ballGivenDate)
        try c.encodeIfPresent(notes, forKey: .notes)
        try c.encodeIfPresent(createdByCoachId, forKey: .createdByCoachId)
        try c.encodeIfPresent(manualStatus, forKey: .manualStatus)
        try c.encode(createdAt, forKey: .createdAt)
        try c.encode(updatedAt, forKey: .updatedAt)
    }

    // MARK: - Derived

    /// Total bundle price for `.privateBundle`.
    var bundleAmount: Double {
        kind.isBundle ? pricePerSession * Double(bundleSize) : 0
    }

    /// A prepaid SESSION BALANCE that attendance deducts from: a private
    /// bundle, or (October 2026) a group contract carrying a prepaid count —
    /// how academies sell group classes ("剩余课时"). A group contract with
    /// `bundleSize == 0` is an enrollment with no balance, as before.
    /// Months-based balances are converted to sessions at 4 a month (one
    /// class a week) when they are entered.
    var hasSessionBalance: Bool {
        kind == .privateBundle || (kind == .group && bundleSize > 0)
    }

    /// Sessions left on a balance, or nil when the contract has none.
    var bundleRedemptionsRemaining: Int? {
        guard hasSessionBalance else { return nil }
        return max(0, bundleSize - bundleSessionIds.count)
    }

    /// The date used for revenue attribution of a bundle purchase.
    var effectiveBundlePurchaseDate: Date {
        bundlePurchaseDate ?? enrollmentDate
    }

    // MARK: - Money
    //
    // Session money and travel money are kept strictly apart. `amountPaid`,
    // `sessionAmountDue` and `sessionAmountOwed` are session-only; travel is
    // reported by `travelFeeTotal(sessionCount:)`. Folding travel into either
    // side would make a lump stipend read as extra sessions purchased.

    /// Sum of the payment ledger. Session money only.
    var amountPaid: Double {
        payments.reduce(0) { $0 + $1.amount }
    }

    /// What the sessions themselves cost.
    ///
    /// - `.privateBundle`: the whole bundle is owed on purchase.
    /// - `.privatePayPerSession`: depends on sessions attended, which lives
    ///   outside this struct — pass a count to `sessionAmountDue(sessionCount:)`.
    /// - `.group`: priced by the program, not per session.
    var sessionAmountDue: Double {
        kind.isBundle ? bundleAmount : 0
    }

    /// Session cost for a known number of attended sessions. Bundles ignore
    /// the count — the bundle is owed in full regardless of redemptions.
    func sessionAmountDue(sessionCount: Int) -> Double {
        switch kind {
        case .privateBundle:        return bundleAmount
        case .privatePayPerSession: return pricePerSession * Double(max(0, sessionCount))
        case .group:                return 0
        }
    }

    /// Outstanding session money. Negative means paid ahead / credit.
    var sessionAmountOwed: Double {
        sessionAmountDue - amountPaid
    }

    func sessionAmountOwed(sessionCount: Int) -> Double {
        sessionAmountDue(sessionCount: sessionCount) - amountPaid
    }

    /// Travel money for this contract. `.perContract` ignores the count;
    /// `.perSession` multiplies by it. For bundles, `bundleSize` is the
    /// natural count to pass.
    func travelFeeTotal(sessionCount: Int) -> Double {
        switch travelFeeBasis {
        case .perContract: return travelFeeAmount
        case .perSession:  return travelFeeAmount * Double(max(0, sessionCount))
        }
    }

    /// Travel total using the contract's own session basis where one exists.
    /// Bundles use `bundleSize`; other kinds have no intrinsic count, so a
    /// `.perSession` fee reports as the single-session rate.
    var travelFeeTotalForContract: Double {
        travelFeeTotal(sessionCount: kind.isBundle ? bundleSize : 1)
    }

    var hasTravelFee: Bool { travelFeeAmount != 0 }

    // MARK: - Media Consent

    /// Current consent for a purpose: the most recent entry, or nil when the
    /// client has never been asked.
    ///
    /// Nil is meaningfully different from false. Unasked prints empty boxes on
    /// a fresh agreement; declined must block publication.
    func consentState(for purpose: MediaConsentPurpose) -> Bool? {
        consents
            .filter { $0.purpose == purpose }
            .max(by: { $0.date < $1.date })?
            .granted
    }

    /// Full history for a purpose, oldest first — including withdrawals.
    func consentHistory(for purpose: MediaConsentPurpose) -> [MediaConsentEntry] {
        consents.filter { $0.purpose == purpose }.sorted { $0.date < $1.date }
    }

    /// True only when publication was explicitly granted. Unasked and declined
    /// both return false, so the safe answer is the default.
    var allowsPublicPublication: Bool {
        consentState(for: .publicPublication) == true
    }

    /// Records a decision. Append-only: withdrawing consent adds an entry
    /// rather than editing or removing the grant, so the history survives.
    mutating func recordConsent(_ purpose: MediaConsentPurpose,
                                granted: Bool,
                                date: Date = Date(),
                                note: String? = nil) {
        consents.append(MediaConsentEntry(purpose: purpose, granted: granted,
                                          date: date, note: note))
        updatedAt = Date()
    }

    var contractLabel: String {
        let suffix: String
        switch contractNumber {
        case 1: suffix = "st"
        case 2: suffix = "nd"
        case 3: suffix = "rd"
        default: suffix = "th"
        }
        return "\(contractNumber)\(suffix) Contract"
    }

    func localizedContractLabel(isChinese: Bool) -> String {
        isChinese ? "第\(contractNumber)份合同" : contractLabel
    }

    var status: ContractStatus {
        if let manual = manualStatus { return manual }
        if kind == .privateBundle, bundleRedemptionsRemaining == 0 { return .completed }
        return .active
    }

    // MARK: - Legacy compile-time shims (read-only)
    /// These return derived/safe values so the existing UI keeps building
    /// without changes. They will be removed view by view as screens are
    /// migrated to read `kind` / `pricePerSession` / `bundleSize` directly.
    var contractType: ContractKind {
        get { kind }
        set { kind = newValue }
    }
    var startDate: Date? {
        get { enrollmentDate }
        set { if let v = newValue { enrollmentDate = v } }
    }
    /// The DERIVED expiry — see `expiresOn`. This is not a revival of the dead
    /// `expiryDate` column, which stays dead: the value comes from
    /// validityMonths, so there is still exactly one source of truth. Leaving
    /// it nil while `isExpired` says "expired" would have put a contract on
    /// screen that is expired with no expiry date.
    var expiryDate: Date? { expiresOn }
    var totalSessions: Int { bundleSize }
    var attendedSessions: Int { bundleSessionIds.count }
    var attendedSessionIds: [UUID] {
        get { bundleSessionIds }
        set { bundleSessionIds = newValue }
    }
    var weeklyAttendance: [WeeklyAttendanceRecord] {
        get { [] }
        set { _ = newValue }
    }
    var totalAmount: Double { sessionAmountDue }
    // `amountPaid` used to assume every bundle was paid in full up front, and
    // `outstandingBalance`/`isFullyPaid` were hardcoded to 0 and true. The UI
    // rendered those fabricated figures as though they were real. They now read
    // from the payment ledger. Travel is excluded — see the money section.
    var outstandingBalance: Double { max(0, sessionAmountOwed) }
    var isFullyPaid: Bool { sessionAmountOwed <= 0 }
    /// Still not stored, and now honest about it: nothing ever wrote a jersey
    /// number or size to a CONTRACT (Player.jerseyNumber is the real one), so
    /// there is no value to recover. The two read sites are guarded on nil.
    var jerseyNumber: Int? { nil }
    var jerseySize: String? { nil }
    var programAssignments: [UUID] {
        get { programId.map { [$0] } ?? [] }
        set { programId = newValue.first }
    }
    var sessionCount: Int { bundleSessionIds.count }
    var calculatedAttendedSessions: Int { sessionCount }
    var isPayAsYouGo: Bool { kind == .privatePayPerSession }
    var sessionsPerWeek: Int? { nil }
    var remainingSessions: Int? { bundleRedemptionsRemaining }
    var remainingSessionsDisplay: Int { bundleRedemptionsRemaining ?? 0 }
    var progressPercentage: Double {
        guard kind.isBundle, bundleSize > 0 else { return 0 }
        return Double(bundleSessionIds.count) / Double(bundleSize)
    }
    /// A bundle's agreement runs for `validityMonths` from the day it was
    /// bought (clause 3). Zero means the coach never set a term, and a term
    /// nobody agreed cannot expire.
    ///
    /// Derived, not stored: the dead `expiryDate` column stays dead, because a
    /// second source of truth drifts from the first.
    ///
    /// This used to return `false` unconditionally, behind a red warning in
    /// four screens that could therefore never fire.
    var expiresOn: Date? {
        guard validityMonths > 0 else { return nil }
        return Calendar.current.date(byAdding: .month, value: validityMonths,
                                     to: effectiveBundlePurchaseDate)
    }

    func isExpired(asOf now: Date = Date()) -> Bool {
        guard let expiresOn else { return false }
        return expiresOn < now
    }

    var isExpired: Bool { isExpired() }
    var typeLabel: String { kind.shortName }
    var typeLabelChinese: String { kind.displayNameChinese }

    mutating func recordAttendance(sessionEventId: UUID) {
        guard kind.isBundle, !bundleSessionIds.contains(sessionEventId) else { return }
        bundleSessionIds.append(sessionEventId)
        updatedAt = Date()
    }

    mutating func removeAttendance(sessionEventId: UUID) {
        bundleSessionIds.removeAll { $0 == sessionEventId }
        updatedAt = Date()
    }

    mutating func generateWeeklyRecords() { /* no-op */ }

    static let sample = Contract(
        studentId: UUID(),
        kind: .privateBundle,
        pricePerSession: 100,
        bundleSize: 10
    )
}

// Legacy support - maps to current contract
struct ContractInfo: Codable, Hashable, Sendable {
    var totalSessions: Int
    var completedSessions: Int
    var startDate: Date?
    var expiryDate: Date?
    var pricePerSession: Double
    var totalPaid: Double
    var notes: String?
    
    init(totalSessions: Int = 0, completedSessions: Int = 0, startDate: Date? = nil,
         expiryDate: Date? = nil, pricePerSession: Double = 0, totalPaid: Double = 0, notes: String? = nil) {
        self.totalSessions = totalSessions
        self.completedSessions = completedSessions
        self.startDate = startDate
        self.expiryDate = expiryDate
        self.pricePerSession = pricePerSession
        self.totalPaid = totalPaid
        self.notes = notes
    }
    
    // Custom decoder to handle missing keys with defaults
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        totalSessions = try container.decodeIfPresent(Int.self, forKey: .totalSessions) ?? 0
        completedSessions = try container.decodeIfPresent(Int.self, forKey: .completedSessions) ?? 0
        startDate = try container.decodeIfPresent(Date.self, forKey: .startDate)
        expiryDate = try container.decodeIfPresent(Date.self, forKey: .expiryDate)
        pricePerSession = try container.decodeIfPresent(Double.self, forKey: .pricePerSession) ?? 0
        totalPaid = try container.decodeIfPresent(Double.self, forKey: .totalPaid) ?? 0
        notes = try container.decodeIfPresent(String.self, forKey: .notes)
    }
    
    var remainingSessions: Int { max(0, totalSessions - completedSessions) }
    var progressPercentage: Double {
        guard totalSessions > 0 else { return 0 }
        return Double(completedSessions) / Double(totalSessions)
    }
    var isExpired: Bool {
        guard let expiryDate else { return false }
        return Date() > expiryDate
    }
}

/// One evaluation as it stood on a day.
nonisolated struct EvaluationSnapshot: Codable, Hashable, Sendable {
    var date: Date
    /// DrillAttribute raw value → 1–10.
    var axes: [String: Int]
}

/// 6-axis skills evaluation matching the performance radar diagram
/// Each skill is rated 1-10 by the coach. These blend with game stats for final radar values.
struct SkillsEvaluation: Codable, Hashable, Sendable {
    // 6 skills matching radar axes (1-10 scale)
    var scoring: Int        // Shooting ability, shot selection, finishing
    var playmaking: Int     // Passing, vision, basketball IQ
    var rebounding: Int     // Boxing out, positioning, effort on boards
    var defense: Int        // On-ball defense, help defense, communication
    var athleticism: Int    // Speed, agility, vertical, endurance
    var intangibles: Int    // Teamwork, coachability, attitude, hustle
    
    var lastEvaluatedDate: Date?
    // (Evaluation notes are gone — 26 Nov 2026: no screen wrote or showed
    // them. An old `notes` key in the JSON is ignored.)

    /// THE EVALUATION (17 November 2026, Luther: "make sure it reflects what
    /// the engine uses … keep 1–10 … start fresh"): the coach's 1–10 on the
    /// eight octagon skills (DrillAttribute raw value → rating), the same
    /// axes as drills, plans and the player card. Empty = not evaluated yet;
    /// a skill missing from it is UNKNOWN, never 0. The six fields above are
    /// the retired evaluation, still decoded so old data round-trips, no
    /// longer shown or used by the planner.
    var axes: [String: Int] = [:]

    /// EVALUATION HISTORY (25 Nov 2026, Luther, after the audit: a new
    /// evaluation overwrote the old one, so the app could not say "passing
    /// went from 4 to 6 since September"). Every evaluation as it stood,
    /// oldest first, the last one equal to `axes`. Inside the same skills
    /// JSON (no schema change), written only when it has entries.
    var history: [EvaluationSnapshot] = []
    /// What this athlete is working on: the coach's pick of one or two
    /// skills (DrillAttribute raw values). Empty = not picked — the app
    /// suggests (AthleteFocus). In the same JSON, written only when set.
    var focus: [String] = []
    /// THE COACH'S PICK OF A BADGE (PlayerArchetype raw value; 8 Dec 2026).
    /// Nil = not picked — the app gives one from the blended skills
    /// (PlayerBadges). In the same JSON, written only when set.
    var badge: String?
    var earnedBadges: Set<PlayerArchetype> = []
    // String keys preserve awards introduced by a newer client. Old core
    // unlocks may have no stamp because the old format kept no date.
    var badgeStamps: [String: BadgeStamp] = [:]
    /// True once this evaluation holds only ratings the coach set skill by
    /// skill (26 Nov 2026). Until then Edit filled every unrated skill with
    /// a 5 and Save stored all eight; `sweepUnsetRatings` clears those once
    /// and sets this. In the same JSON, written only when true.
    var swept = false

    /// Call on the NEW evaluation before saving it. The evaluation it
    /// replaces is kept first when there is no history yet; two evaluations
    /// on one day are one (the later replaces the earlier); an unchanged
    /// evaluation adds nothing.
    mutating func recordEvaluation(replacing previous: SkillsEvaluation, at date: Date = Date(),
                                   calendar: Calendar = .current) {
        lastEvaluatedDate = date
        guard !axes.isEmpty else { return }
        var seeded = false
        if history.isEmpty, previous.isEvaluated, previous.axes != axes {
            history.append(EvaluationSnapshot(date: previous.lastEvaluatedDate ?? date, axes: previous.axes))
            seeded = true
        }
        if let last = history.last, last.axes == axes { return }
        let now = EvaluationSnapshot(date: date, axes: axes)
        if !seeded, let last = history.last, calendar.isDate(last.date, inSameDayAs: date) {
            history[history.count - 1] = now
        } else {
            history.append(now)
        }
        if history.count > 60 { history.removeFirst(history.count - 60) }
    }

    /// The first evaluation on record — what growth is measured from. Nil
    /// until there are two.
    var baseline: EvaluationSnapshot? { history.count >= 2 ? history.first : nil }
    /// Points gained or lost on a skill since the baseline (nil when either
    /// side was not rated).
    func change(_ axis: DrillAttribute) -> Int? {
        guard let then = baseline?.axes[axis.rawValue], let now = rating(axis) else { return nil }
        return now - then
    }
    /// A skill's rating at each evaluation, oldest first.
    func series(_ axis: DrillAttribute) -> [(date: Date, rating: Int)] {
        history.compactMap { snap in snap.axes[axis.rawValue].map { (snap.date, $0) } }
    }
    /// The skill's rating at or before a date (the evaluation in force then).
    func rating(_ axis: DrillAttribute, asOf date: Date) -> Int? {
        history.last { $0.date <= date }?.axes[axis.rawValue]
    }

    func rating(_ axis: DrillAttribute) -> Int? { axes[axis.rawValue] }
    mutating func setRating(_ value: Int, for axis: DrillAttribute) {
        axes[axis.rawValue] = min(10, max(1, value))
    }
    /// How many skills must be rated before the evaluation says anything
    /// about the athlete as a whole — THE rule for the level, the focus
    /// suggestion, the plan engine's level and the program's average.
    static let minimumRated = 4
    /// The average of the rated skills once enough are rated; nil before.
    var ratedAverage: Double? {
        let values = DrillAttribute.allCases.compactMap { rating($0) }
        guard values.count >= Self.minimumRated else { return nil }
        return Double(values.reduce(0, +)) / Double(values.count)
    }

    /// ONE-TIME CLEAN-UP (26 Nov 2026, Luther: "clear any rating that was
    /// never individually set"). A skill that reads 5 now and in every
    /// evaluation on record was most likely filled in by Edit, not rated: it
    /// goes back to unrated, here and in the history. A skill that was ever
    /// anything but 5 is kept as it is. Returns true when something changed.
    /// A 5 the coach truly meant is cleared too — it cannot be told apart.
    @discardableResult
    mutating func sweepUnsetRatings() -> Bool {
        guard !swept else { return false }
        swept = true
        guard !axes.isEmpty else { return true }
        let filled = axes.filter { key, value in
            value == 5 && history.allSatisfy { ($0.axes[key] ?? 5) == 5 }
        }.map(\.key)
        for key in filled {
            axes[key] = nil
            for i in history.indices { history[i].axes[key] = nil }
        }
        // Snapshots left empty, or equal to the one before, say nothing.
        var kept: [EvaluationSnapshot] = []
        for snap in history where !snap.axes.isEmpty && kept.last?.axes != snap.axes { kept.append(snap) }
        history = kept
        return true
    }

    /// Evaluated on the eight skills at least once.
    var isEvaluated: Bool { !axes.isEmpty }
    /// The average of the rated skills (nil when none).
    var axisAverage: Double? {
        let values = DrillAttribute.allCases.compactMap { rating($0) }
        return values.isEmpty ? nil : Double(values.reduce(0, +)) / Double(values.count)
    }
    /// Each rated skill as 0…1 (rating ÷ 10) — the octagon's scale.
    var axisShares: [DrillAttribute: Double] {
        var out: [DrillAttribute: Double] = [:]
        for axis in DrillAttribute.allCases { if let r = rating(axis) { out[axis] = Double(r) / 10 } }
        return out
    }
    
    // MARK: - Legacy properties (computed for backward compatibility)
    var shooting: Int { scoring }
    var ballHandling: Int { playmaking }
    var basketballIQ: Int { playmaking }
    var teamwork: Int { intangibles }
    var coachability: Int { intangibles }
    
    init(scoring: Int = 5, playmaking: Int = 5, rebounding: Int = 5, defense: Int = 5,
         athleticism: Int = 5, intangibles: Int = 5,
         lastEvaluatedDate: Date? = nil) {
        self.scoring = scoring
        self.playmaking = playmaking
        self.rebounding = rebounding
        self.defense = defense
        self.athleticism = athleticism
        self.intangibles = intangibles
        self.lastEvaluatedDate = lastEvaluatedDate
    }
    
    // Custom decoder to handle both old 7-skill and new 6-skill formats
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        
        // Try new 6-skill format first
        if let s = try container.decodeIfPresent(Int.self, forKey: .scoring) {
            scoring = s
            playmaking = try container.decodeIfPresent(Int.self, forKey: .playmaking) ?? 5
            rebounding = try container.decodeIfPresent(Int.self, forKey: .rebounding) ?? 5
            intangibles = try container.decodeIfPresent(Int.self, forKey: .intangibles) ?? 5
        } else {
            // Migrate from old 7-skill format
            let oldShooting = try container.decodeIfPresent(Int.self, forKey: .shooting) ?? 5
            let oldBallHandling = try container.decodeIfPresent(Int.self, forKey: .ballHandling) ?? 5
            let oldBasketballIQ = try container.decodeIfPresent(Int.self, forKey: .basketballIQ) ?? 5
            let oldTeamwork = try container.decodeIfPresent(Int.self, forKey: .teamwork) ?? 5
            let oldCoachability = try container.decodeIfPresent(Int.self, forKey: .coachability) ?? 5
            
            // Map old skills to new
            scoring = oldShooting
            playmaking = (oldBallHandling + oldBasketballIQ) / 2
            rebounding = 5  // No direct mapping, use default
            intangibles = (oldTeamwork + oldCoachability) / 2
        }
        
        defense = try container.decodeIfPresent(Int.self, forKey: .defense) ?? 5
        athleticism = try container.decodeIfPresent(Int.self, forKey: .athleticism) ?? 5
        lastEvaluatedDate = try container.decodeIfPresent(Date.self, forKey: .lastEvaluatedDate)
        axes = try container.decodeIfPresent([String: Int].self, forKey: .axes) ?? [:]
        history = (try? container.decodeIfPresent([EvaluationSnapshot].self, forKey: .history)) ?? []
        focus = (try? container.decodeIfPresent([String].self, forKey: .focus)) ?? []
        badgeStamps = (try? container.decode([String: BadgeStamp].self, forKey: .badgeStamps)) ?? [:]
        earnedBadges = (try? container.decode(Set<PlayerArchetype>.self, forKey: .earnedBadges)) ?? []
        badge = try? container.decodeIfPresent(String.self, forKey: .badge)
        swept = (try? container.decodeIfPresent(Bool.self, forKey: .swept)) ?? false
    }
    
    private enum CodingKeys: String, CodingKey {
        // New 6-skill keys only for encoding
        case scoring, playmaking, rebounding, defense, athleticism, intangibles
        // Legacy 7-skill keys for decoding migration
        case shooting, ballHandling, basketballIQ, teamwork, coachability
        // Common
        case lastEvaluatedDate
        // The eight-skill evaluation (17 Nov 2026)
        case axes
        // Every evaluation as it stood (25 Nov 2026)
        case history
        case focus
        case badge, earnedBadges, badgeStamps
        case swept
    }
    
    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(scoring, forKey: .scoring)
        try container.encode(playmaking, forKey: .playmaking)
        try container.encode(rebounding, forKey: .rebounding)
        try container.encode(defense, forKey: .defense)
        try container.encode(athleticism, forKey: .athleticism)
        try container.encode(intangibles, forKey: .intangibles)
        try container.encodeIfPresent(lastEvaluatedDate, forKey: .lastEvaluatedDate)
        if !axes.isEmpty { try container.encode(axes, forKey: .axes) }
        if !history.isEmpty { try container.encode(history, forKey: .history) }
        if !focus.isEmpty { try container.encode(focus, forKey: .focus) }
        if !badgeStamps.isEmpty { try container.encode(badgeStamps, forKey: .badgeStamps) }
        if !earnedBadges.isEmpty { try container.encode(earnedBadges.sorted { $0.rawValue < $1.rawValue }, forKey: .earnedBadges) }
        if let badge { try container.encode(badge, forKey: .badge) }
        if swept { try container.encode(true, forKey: .swept) }
    }
    
    var overallRating: Double {
        Double(scoring + playmaking + rebounding + defense + athleticism + intangibles) / 6.0
    }
    
    /// Returns array of values in radar order (0-10 scale)
    var radarValues: [Double] {
        [Double(scoring), Double(playmaking), Double(rebounding), 
         Double(defense), Double(athleticism), Double(intangibles)]
    }
}

struct Player: Identifiable, Codable, Hashable {
    let id: UUID
    var studentId: UUID
    // MEASUREMENTS ARE GONE from the app (26 Nov 2026, Luther: "remove data
    // nothing reads and stop collecting"): height, weight, wingspan and
    // handedness had no screen. The SDPlayer columns stay (a CloudKit column
    // cannot be removed) and keep whatever they hold; nothing reads or
    // writes them, and bundles still carry them from the store.
    var position: String?
    var jerseyNumber: Int?
    var parentInfo: ParentInfo
    var secondaryParentInfo: ParentInfo?
    var contractInfo: ContractInfo
    var skills: SkillsEvaluation
    var coachNotes: String?
    var medicalNotes: String?
    var profileImageData: Data?  // Profile picture stored as Data
    var headerImageURL: String?   // Background image URL for profile card
    var createdAt: Date
    var updatedAt: Date
    
    init(id: UUID = UUID(), studentId: UUID, position: String? = nil,
         jerseyNumber: Int? = nil, parentInfo: ParentInfo = ParentInfo(),
         secondaryParentInfo: ParentInfo? = nil, contractInfo: ContractInfo = ContractInfo(),
         skills: SkillsEvaluation = SkillsEvaluation(), coachNotes: String? = nil,
         medicalNotes: String? = nil, profileImageData: Data? = nil,
         headerImageURL: String? = nil,
         createdAt: Date = Date(), updatedAt: Date = Date()) {
        self.id = id
        self.studentId = studentId
        self.position = position
        self.jerseyNumber = jerseyNumber
        self.parentInfo = parentInfo
        self.secondaryParentInfo = secondaryParentInfo
        self.contractInfo = contractInfo
        self.skills = skills
        self.coachNotes = coachNotes
        self.medicalNotes = medicalNotes
        self.profileImageData = profileImageData
        self.headerImageURL = headerImageURL
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }
}
