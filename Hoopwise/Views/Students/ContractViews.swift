import SwiftUI

// MARK: - CONTRACTS, ONE WAY EVERYWHERE (12 Dec 2026, Luther)
//
// "Unify the logic … the visual language … a unified mechanism so that one
// always knows how they work." Every screen that shows a contract reads
// ContractStanding and draws it with these pieces:
//   • ContractDial — the balance as a ring with the number inside (or the
//     kind's icon when there is no balance), orange when low or used up;
//   • ContractLineRow — dial, kind, the one number in words, what it is made
//     of (the profile, the Quick Peep);
//   • ContractClientRow — the same with the athlete's photo in the ring
//     (Revenue, the Sessions tab's private clients);
//   • AthleteContractsCard — an athlete's contracts (the profile AND the
//     Quick Peep — they showed different contracts before);
//   • ContractPage — the ONE page every contract opens: where it stands, its
//     sessions with the roster's own control (charged · Refund), its
//     documents, and Edit terms → AddEditContractSheet (the terms alone).

// MARK: - Screen helpers

extension DataManager {
    /// An athlete's contracts as every screen lists them.
    func contractLines(for studentId: UUID) -> [ContractStanding.Line] {
        ContractStanding.lines(for: studentId, contracts: contracts,
                               sessions: sessionEvents, programs: programs)
    }

    /// The contract that speaks for an athlete where one number is shown.
    func headlineContract(for studentId: UUID) -> Contract? {
        contractsByStudentId[studentId]
    }

    func headlineLine(for studentId: UUID) -> ContractStanding.Line? {
        headlineContract(for: studentId).map(contractLine(for:))
    }

    /// One contract as it stands now (the stored copy when there is one).
    func contractLine(for contract: Contract) -> ContractStanding.Line {
        ContractStanding.line(for: storedContract(contract), sessions: sessionEvents,
                              programs: programs, contracts: contracts)
    }

    /// The private clients of the organization shown — the Hub, Revenue and
    /// the Sessions tab read this one list.
    func privateClientLines() -> [ContractStanding.Line] {
        ContractStanding.privateClients(contracts: scoped.contracts,
                                        sessions: sessionEvents, programs: programs)
    }
}

extension ContractStanding.Line {
    /// Orange when the coach should look (low or used up), red when expired.
    var tint: Color {
        if isExpired { return .red }
        return needsRenewal ? .orange : .accentColor
    }
}

// MARK: - The ring

/// A balance as a ring: a segment a session (one arc beyond 24), the
/// sessions left in colour.
struct BundleRing: View {
    let left: Int
    let total: Int
    let tint: Color
    let lineWidth: CGFloat

    var body: some View {
        let style = StrokeStyle(lineWidth: lineWidth, lineCap: .round)
        let share = CGFloat(min(left, total)) / CGFloat(max(1, total))
        ZStack {
            if total <= 24 {
                // A gap between segments the size of the round caps plus air.
                let gap = min(0.02, 0.3 / CGFloat(total))
                ForEach(0..<total, id: \.self) { i in
                    Circle()
                        .trim(from: CGFloat(i) / CGFloat(total) + gap,
                              to: CGFloat(i + 1) / CGFloat(total) - gap)
                        .stroke(i < left ? tint : Color.primary.opacity(0.12), style: style)
                }
            } else {
                Circle().stroke(Color.primary.opacity(0.12), style: style)
                Circle().trim(from: 0, to: share).stroke(tint, style: style)
            }
        }
        .rotationEffect(.degrees(-90))
        .padding(lineWidth / 2)
        .accessibilityHidden(true)
    }
}

/// The balance with its number inside — or, with no balance, the kind's
/// icon in a quiet circle. One look for every contract.
struct ContractDial: View {
    let line: ContractStanding.Line
    var size: CGFloat = 44

    var body: some View {
        let width = max(3, size / 13)
        ZStack {
            if let balance = line.balance {
                BundleRing(left: balance.left, total: max(1, balance.total),
                           tint: line.tint, lineWidth: width)
                Text("\(balance.left)")
                    .font(.system(size: size * 0.38, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .minimumScaleFactor(0.6)
                    .foregroundStyle(line.needsRenewal ? line.tint : .primary)
            } else {
                Circle().stroke(Color.primary.opacity(0.12), lineWidth: width).padding(width / 2)
                Image(systemName: line.kind.icon)
                    .font(.system(size: size * 0.34, weight: .semibold))
                    .foregroundStyle(Color.accentColor)
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

// MARK: - Rows

/// Dial · kind · the number in words · what it is made of.
struct ContractLineRow: View {
    @EnvironmentObject var dataManager: DataManager
    let line: ContractStanding.Line
    private var isChinese: Bool { LocalizationManager.shared.currentLanguage == .chinese }

    var body: some View {
        HStack(spacing: 12) {
            ContractDial(line: line, size: 44)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(line.title(chinese: isChinese))
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .textCase(.uppercase)
                    if line.isExpired { ExpiredTag() }
                }
                Text(line.headline(chinese: isChinese))
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(line.needsRenewal ? line.tint : .primary)
                Text(line.detail(chinese: isChinese, currencySymbol: dataManager.appSettings.currency.symbol))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
            Spacer(minLength: 8)
            Image(systemName: "chevron.right")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.tertiary)
        }
        .padding(12)
        .background(Color(.tertiarySystemGroupedBackground), in: .rect(cornerRadius: 12))
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("contract.row")
    }
}

/// The athlete's photo inside the balance ring, their name, the number in
/// words and what it is made of — a client in a list.
struct ContractClientRow: View {
    @EnvironmentObject var dataManager: DataManager
    let line: ContractStanding.Line
    var photo: CGFloat = 36
    private var isChinese: Bool { LocalizationManager.shared.currentLanguage == .chinese }

    var body: some View {
        let student = dataManager.students.first { $0.id == line.studentId }
        let dimmed = line.isUsedUp || line.state == .closed
        HStack(spacing: 12) {
            ContractPhotoRing(line: line, student: student, photo: photo)
            VStack(alignment: .leading, spacing: 2) {
                Text(student?.primaryDisplayName ?? "—")
                    .font(.body.weight(.medium))
                    .foregroundStyle(dimmed ? .secondary : .primary)
                    .lineLimit(1)
                Text(line.detail(chinese: isChinese, currencySymbol: dataManager.appSettings.currency.symbol))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 2) {
                Text(line.headline(chinese: isChinese))
                    .font(.subheadline.weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(line.needsRenewal ? line.tint : .primary)
                if line.isUsedUp {
                    Text(isChinese ? "续费？" : "Renew?")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.orange)
                } else {
                    Text(line.title(chinese: isChinese))
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                }
            }
        }
        .padding(.vertical, 2)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("contract.client")
    }
}

/// A photo in its contract's ring (no ring without a balance).
struct ContractPhotoRing: View {
    let line: ContractStanding.Line
    let student: Student?
    var photo: CGFloat = 36

    var body: some View {
        let width = max(3, photo / 13)
        let dimmed = line.isUsedUp || line.state == .closed
        ZStack {
            if let balance = line.balance {
                BundleRing(left: dimmed ? 0 : balance.left, total: max(1, balance.total),
                           tint: line.tint, lineWidth: width)
            }
            Group {
                if let student {
                    StudentAvatarView(student: student, size: photo)
                } else {
                    Circle().fill(Color.primary.opacity(0.1)).frame(width: photo, height: photo)
                }
            }
            .opacity(dimmed ? 0.55 : 1)
        }
        .frame(width: photo + width * 4, height: photo + width * 4)
    }
}

struct ExpiredTag: View {
    private var isChinese: Bool { LocalizationManager.shared.currentLanguage == .chinese }
    var body: some View {
        Text(isChinese ? "已过期" : "Expired")
            .font(.caption2.weight(.bold))
            .foregroundStyle(.red)
            .padding(.horizontal, 6)
            .padding(.vertical, 1)
            .background(Color.red.opacity(0.14), in: Capsule())
    }
}

// MARK: - The athlete's contracts

/// An athlete's contracts — the profile and the Quick Peep show this same
/// card. A row opens the contract page; Add starts a new contract.
struct AthleteContractsCard: View {
    @EnvironmentObject var dataManager: DataManager
    let student: Student
    /// The profile links the attendance history (and team practices) here;
    /// the Quick Peep has no navigation stack for it.
    var showsHistory = true

    @State private var opened: ContractStanding.Line?
    @State private var adding = false
    private var isChinese: Bool { LocalizationManager.shared.currentLanguage == .chinese }

    var body: some View {
        let lines = dataManager.contractLines(for: student.id)
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                HStack(spacing: 6) {
                    Image(systemName: "doc.text.fill").foregroundStyle(.green)
                    Text(isChinese ? "合同" : "Contracts").font(.headline)
                }
                Spacer()
                Button { adding = true } label: {
                    Label(isChinese ? "添加" : "Add", systemImage: "plus")
                        .font(.subheadline.weight(.semibold))
                        .labelStyle(.titleAndIcon)
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .accessibilityIdentifier("contracts.add")
            }

            if lines.isEmpty {
                Button { adding = true } label: {
                    HStack {
                        Image(systemName: "plus.circle.fill")
                        Text(isChinese ? "添加第一份合同" : "Add the first contract")
                            .font(.subheadline.weight(.medium))
                        Spacer()
                    }
                    .foregroundStyle(Color.accentColor)
                    .padding(12)
                    .background(Color.accentColor.opacity(0.08), in: .rect(cornerRadius: 12))
                }
                .buttonStyle(.plain)
            } else {
                VStack(spacing: 8) {
                    ForEach(lines) { line in
                        Button { opened = line } label: { ContractLineRow(line: line) }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier(line.contract == nil ? "athlete.groupEnrollment" : "contract.row")
                    }
                }
            }

            if showsHistory {
                // Team practices are never billed; their record sits here too.
                TeamPracticeRecordRow(memberId: student.id)
                NavigationLink(destination: AttendedSessionsListView(studentId: student.id)) {
                    HStack {
                        Image(systemName: "list.bullet.rectangle").font(.caption)
                        Text(isChinese ? "查看出勤记录" : "View attendance history")
                            .font(.footnote.weight(.medium))
                        Spacer()
                        Image(systemName: "chevron.right").font(.caption2)
                    }
                    .foregroundStyle(Color.accentColor)
                    .padding(12)
                    .background(Color.accentColor.opacity(0.08), in: .rect(cornerRadius: 12))
                }
                .accessibilityIdentifier("athlete.attendanceHistory")
            }
        }
        .padding(16)
        .background(Color.filmCard, in: .rect(cornerRadius: 16))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("athlete.contracts")
        // Sheets opened from inside a sheet (the Quick Peep) need the store
        // handed on explicitly.
        .sheet(item: $opened) { line in
            ContractPage(line: line).environmentObject(dataManager)
        }
        .sheet(isPresented: $adding) {
            AddEditContractSheet(studentId: student.id).environmentObject(dataManager)
        }
    }
}

// MARK: - The contract page

/// THE page a contract opens — from the profile, the Quick Peep, the Hub,
/// Revenue, search and the Sessions tab alike. Where it stands; the sessions
/// it covers with the roster's own control (a mark goes through
/// `setStudentAttendanceState`, so the one redemption authority charges or
/// not) and Refund on a charged one; schedule and documents; Edit terms.
struct ContractPage: View {
    @EnvironmentObject var dataManager: DataManager
    @Environment(\.dismiss) private var dismiss

    private let contractId: UUID?
    private let studentId: UUID
    /// The contract as handed in — used when it is not in the store (the
    /// gallery's scratch contract).
    private let fallback: Contract?

    @State private var editing = false
    @State private var addingBalance = false
    @State private var scheduling = false
    @State private var shareURL: URL?
    @State private var openedSession: SessionEvent?
    @State private var showsAll = false

    init(contract: Contract) {
        contractId = contract.id
        studentId = contract.studentId
        fallback = contract
    }

    init(line: ContractStanding.Line) {
        contractId = line.contract?.id
        studentId = line.studentId
        fallback = line.contract
    }

    private var isChinese: Bool { LocalizationManager.shared.currentLanguage == .chinese }

    private var contract: Contract? {
        guard let contractId else { return nil }
        return dataManager.contracts.first { $0.id == contractId } ?? fallback
    }

    private var line: ContractStanding.Line? {
        if let contract {
            return ContractStanding.line(for: contract, sessions: dataManager.sessionEvents,
                                         programs: dataManager.programs, contracts: dataManager.contracts)
        }
        return ContractStanding.enrolment(studentId: studentId, programs: dataManager.programs)
    }

    private var student: Student? { dataManager.students.first { $0.id == studentId } }

    private func entries(_ line: ContractStanding.Line) -> [AthleteAttendance.Entry] {
        AthleteAttendance.entries(for: studentId,
                                  sessions: dataManager.sessionEvents,
                                  programs: dataManager.programs,
                                  include: { ContractStanding.covers($0, line: line,
                                                                     programs: dataManager.programs,
                                                                     contracts: dataManager.contracts) })
    }

    var body: some View {
        NavigationStack {
            Group {
                if let line {
                    content(line)
                } else {
                    ContentUnavailableView(isChinese ? "没有合同" : "No contract",
                                           systemImage: "doc.text")
                }
            }
            .navigationTitle(student?.primaryDisplayName ?? (isChinese ? "合同" : "Contract"))
            .navigationBarTitleDisplayModeCompat(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(isChinese ? "完成" : "Done") { dismiss() }
                        .fontWeight(.semibold)
                }
            }
            .navigationDestination(item: $openedSession) { event in
                FlightySessionPageView(session: event, accessMode: .architect)
            }
            .sheet(isPresented: $editing) {
                if let contract {
                    AddEditContractSheet(studentId: studentId, existing: contract)
                        .environmentObject(dataManager)
                }
            }
            .sheet(isPresented: $addingBalance) {
                AddEditContractSheet(studentId: studentId, kind: .group)
                    .environmentObject(dataManager)
            }
            .sheet(isPresented: $scheduling) {
                if let student, let contract {
                    SchedulePrivateSessionSheet(student: student, contract: contract)
                        .environmentObject(dataManager)
                }
            }
            .sheet(item: $shareURL) { url in DocumentShareSheet(url: url) }
            // Deleted from Edit terms: the page closes once the editor has.
            .onAppear { wasStored = isStored }
            .onChange(of: isStored) { _, stored in
                if wasStored && !stored { dismiss() }
            }
        }
    }

    @State private var wasStored = false
    private var isStored: Bool {
        guard let contractId else { return false }
        return dataManager.contracts.contains { $0.id == contractId }
    }

    @ViewBuilder
    private func content(_ line: ContractStanding.Line) -> some View {
        let all = entries(line)
        let unmarked = all.filter(\.needsMark)
        let marked = all.filter { !$0.needsMark }
        let shown = showsAll ? marked : Array(marked.prefix(12))
        List {
            standingSection(line, totals: AthleteAttendance.totals(all))
            actionsSection(line)
            if !unmarked.isEmpty {
                Section {
                    ForEach(unmarked) { row($0, line: line) }
                } header: {
                    Text(isChinese ? "未记考勤 · \(unmarked.count)" : "Not marked · \(unmarked.count)")
                } footer: {
                    Text(isChinese ? "这些课已结束，但没有为该学员记录考勤。"
                                   : "These sessions have ended with no mark for this athlete.")
                }
                .accessibilityIdentifier("contract.unmarked")
            }
            Section {
                if shown.isEmpty {
                    Text(isChinese ? "还没有考勤记录。" : "No attendance recorded yet.")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(shown) { row($0, line: line) }
                    if marked.count > shown.count {
                        Button(isChinese ? "显示全部 \(marked.count) 节" : "Show all \(marked.count) sessions") {
                            showsAll = true
                        }
                        .accessibilityIdentifier("contract.showAll")
                    }
                }
            } header: {
                Text(isChinese ? "考勤 · \(marked.count)" : "Attendance · \(marked.count)")
            } footer: {
                Text(line.rule(chinese: isChinese))
            }
            .accessibilityIdentifier("contract.history")
            if !line.unresolvedCharges.isEmpty { unresolvedSection(line) }
        }
        .listStyle(.insetGrouped)
        .filmRoomList()
    }

    // MARK: Where it stands

    private func standingSection(_ line: ContractStanding.Line, totals: AthleteAttendance.Totals) -> some View {
        Section {
            HStack(spacing: 18) {
                ContractDial(line: line, size: 76)
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        Text(line.title(chinese: isChinese))
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                            .textCase(.uppercase)
                        if line.isExpired { ExpiredTag() }
                    }
                    Text(line.headline(chinese: isChinese))
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(line.needsRenewal ? line.tint : .primary)
                    Text(line.detail(chinese: isChinese, currencySymbol: dataManager.appSettings.currency.symbol))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
            }
            .padding(.vertical, 6)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("contract.balance")
            AthleteAttendanceSummary(totals: totals)
        }
    }

    // MARK: Actions

    @ViewBuilder
    private func actionsSection(_ line: ContractStanding.Line) -> some View {
        Section {
            if line.isPrivate, contract != nil {
                Button { scheduling = true } label: {
                    actionLabel(isChinese ? "安排课程" : "Schedule a session", "calendar.badge.plus",
                                detail: nextSession.map { (isChinese ? "下一节 " : "Next: ") + Self.dayTime($0.startTime) })
                }
                .accessibilityIdentifier("contract.schedule")
            }
            if let contract, line.kind != .group || line.hasBalance {
                Button { shareStatement(contract) } label: {
                    actionLabel(isChinese ? "分享对账单" : "Share statement", "square.and.arrow.up")
                }
                .accessibilityIdentifier("contract.statement")
            }
            if let contract {
                Menu {
                    Button { shareAgreement(contract, blank: false) } label: {
                        Label(isChinese ? "协议（含已存授权）" : "From the contract", systemImage: "doc.badge.gearshape")
                    }
                    Button { shareAgreement(contract, blank: true) } label: {
                        Label(isChinese ? "协议（空白待签）" : "Blank, for signing", systemImage: "signature")
                    }
                } label: {
                    actionLabel(isChinese ? "训练协议" : "Training agreement", "doc.text")
                }
                .accessibilityIdentifier("contract.agreement")
                Button { editing = true } label: {
                    actionLabel(isChinese ? "编辑条款" : "Edit terms", "slider.horizontal.3",
                                detail: isChinese ? "类型、价格、课时、付款、差旅、备注" : "Kind, price, sessions, payments, travel, notes")
                }
                .accessibilityIdentifier("contract.edit")
            } else {
                Button { addingBalance = true } label: {
                    actionLabel(isChinese ? "添加预付课时" : "Add a prepaid balance", "plus.circle",
                                detail: isChinese ? "目前只记录出勤" : "Attendance is recorded, nothing is used")
                }
                .accessibilityIdentifier("contract.addBalance")
            }
        }
    }

    private func actionLabel(_ title: String, _ icon: String, detail: String? = nil) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.body.weight(.semibold))
                .frame(width: 28)
                .foregroundStyle(Color.accentColor)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).foregroundStyle(Color.accentColor)
                if let detail {
                    Text(detail).font(.caption).foregroundStyle(.secondary)
                }
            }
        }
    }

    private var nextSession: SessionEvent? {
        let now = Date()
        return dataManager.sessionEvents
            .filter { event in
                event.startTime > now
                    && !SessionLifecycle.didNotHappen(event)
                    && dataManager.eventIsPrivate(event)
                    && AttendanceMath.expectedIds(of: event, programs: dataManager.programs).contains(studentId)
            }
            .min { $0.startTime < $1.startTime }
    }

    // MARK: Rows

    private func row(_ entry: AthleteAttendance.Entry, line: ContractStanding.Line) -> some View {
        let charged = line.contract?.bundleSessionIds.contains(entry.session.id) == true && line.hasBalance
        return AthleteAttendanceRow(
            entry: entry,
            className: name(of: entry.session, line: line),
            isCharged: charged,
            onChange: { mark in
                dataManager.setStudentAttendanceState(sessionId: entry.session.id,
                                                      studentId: studentId, state: mark.triState)
            },
            onRefund: charged ? {
                dataManager.refundAndRemember(sessionId: entry.session.id, studentId: studentId)
            } : nil,
            onOpen: { openedSession = entry.session })
    }

    /// A private lesson is named by its day (its title repeats the client's
    /// name); a class session by its class.
    private func name(of session: SessionEvent, line: ContractStanding.Line) -> String {
        if line.isPrivate {
            return session.startTime.formatted(.dateTime.weekday(.wide))
        }
        if let pid = session.programId, let program = dataManager.programs.first(where: { $0.id == pid }) {
            return program.resolvedDisplayName(in: dataManager.programs)
        }
        return session.title
    }

    /// Charges whose session is no longer on the calendar: counted in "used",
    /// so they are listed — each can be returned to the balance.
    private func unresolvedSection(_ line: ContractStanding.Line) -> some View {
        Section {
            ForEach(line.unresolvedCharges, id: \.self) { id in
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(isChinese ? "已扣 1 节" : "1 session used")
                            .font(.subheadline)
                        Text(isChinese ? "这节课已不在日历上" : "The session is no longer on the calendar")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button(isChinese ? "退回" : "Refund") {
                        dataManager.refundSessionToBundle(sessionId: id, studentId: studentId)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .accessibilityIdentifier("contract.unresolved.refund")
                }
            }
        } header: {
            Text(isChinese ? "无记录的扣课 · \(line.unresolvedCharges.count)"
                           : "Used, with no session on record · \(line.unresolvedCharges.count)")
        }
        .accessibilityIdentifier("contract.unresolved")
    }

    // MARK: Documents

    private func shareStatement(_ contract: Contract) {
        guard let input = AttendanceStatementDocument.makeInput(
            studentId: studentId, contract: contract, dataManager: dataManager) else { return }
        do { shareURL = try AttendanceStatementDocument.render(input) }
        catch { debugLog("❌ statement export failed: \(error)") }
    }

    private func shareAgreement(_ contract: Contract, blank: Bool) {
        var fields = TrainingAgreementDocument.makeFields(
            studentId: studentId, contract: contract, dataManager: dataManager)
        if blank {
            // Never hand someone a pre-ticked consent form.
            fields.consentCoachingAnalysis = nil
            fields.consentPublicPublication = nil
        }
        do {
            shareURL = try TrainingAgreementDocument.render(fields, contractNumber: contract.contractNumber)
        } catch { debugLog("❌ agreement export failed: \(error)") }
    }

    private static func dayTime(_ date: Date) -> String {
        date.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day().hour().minute())
    }
}
