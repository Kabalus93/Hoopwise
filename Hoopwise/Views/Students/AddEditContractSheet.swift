import SwiftUI

// MARK: - Add / Edit Contract Sheet
/// A contract's TERMS (12 Dec 2026: what happened — its sessions, charges,
/// refunds and documents — is on the ContractPage every contract opens; this
/// sheet is its "Edit terms", and Add on the athlete's Contracts card).
/// Each kind exposes only its relevant fields:
/// - `.privatePayPerSession`: price, enrollment date.
/// - `.privateBundle`: price + bundle size + purchase date.
/// - `.group`: the student's classes (from rosters) + an optional prepaid
///   session balance.
struct AddEditContractSheet: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var dataManager: DataManager

    let studentId: UUID
    let existing: Contract?

    @State private var kind: ContractKind
    @State private var enrollmentDate: Date
    @State private var pricePerSession: Double
    @State private var bundleSize: Int
    @State private var bundlePurchaseDate: Date
    @State private var programId: UUID?
    @State private var notes: String
    @State private var payments: [ContractPayment]
    @State private var travelFeeAmount: Double
    @State private var travelFeeBasis: TravelFeeBasis
    /// Group only: whether this contract carries a prepaid session balance,
    /// and how many sessions are left on it.
    @State private var groupHasBalance: Bool
    @State private var groupRemaining: Int
    @State private var newPaymentAmount: Double = 0
    @State private var newPaymentDate: Date = Date()
    @State private var confirmingDelete = false

    private var isChinese: Bool {
        LocalizationManager.shared.currentLanguage == .chinese
    }

    private var groupPrograms: [Program] {
        dataManager.programs
            .filter { $0.programType != .privateSessions && $0.status != .archived }
            .sorted { $0.displayName < $1.displayName }
    }

    private var canSave: Bool {
        switch kind {
        case .privatePayPerSession:
            return pricePerSession > 0
        case .privateBundle:
            return pricePerSession > 0 && bundleSize > 0
        case .group:
            return !groupHasBalance || groupRemaining >= 0
        }
    }

    init(studentId: UUID, existing: Contract? = nil, kind: ContractKind? = nil) {
        self.studentId = studentId
        self.existing = existing
        _kind = State(initialValue: existing?.kind ?? kind ?? .privatePayPerSession)
        _enrollmentDate = State(initialValue: existing?.enrollmentDate ?? Date())
        _pricePerSession = State(initialValue: existing?.pricePerSession ?? 0)
        _bundleSize = State(initialValue: max(existing?.bundleSize ?? 10, 1))
        _bundlePurchaseDate = State(initialValue: existing?.bundlePurchaseDate ?? existing?.enrollmentDate ?? Date())
        _programId = State(initialValue: existing?.programId)
        _notes = State(initialValue: existing?.notes ?? "")
        _payments = State(initialValue: existing?.payments ?? [])
        _travelFeeAmount = State(initialValue: existing?.travelFeeAmount ?? 0)
        _travelFeeBasis = State(initialValue: existing?.travelFeeBasis ?? .perContract)
        let groupBalance = existing.flatMap { $0.kind == .group ? $0.bundleRedemptionsRemaining : nil }
        _groupHasBalance = State(initialValue: groupBalance != nil)
        _groupRemaining = State(initialValue: groupBalance ?? 10)
    }

    /// Sessions this contract has already deducted — the floor for its size.
    /// A group contract that had no balance carries only legacy entries
    /// (from a removed launch-time rewrite), which do not count.
    private var usedSessions: Int {
        guard let existing, existing.hasSessionBalance else { return 0 }
        return existing.bundleSessionIds.count
    }

    /// The classes this student is on — derived from the rosters, the same
    /// relation attendance uses.
    private var studentClasses: [Program] {
        dataManager.programs
            .filter { $0.enrolledStudentIds.contains(studentId)
                && $0.programType != .privateSessions && $0.status != .archived }
            .sorted { $0.displayName < $1.displayName }
    }

    var body: some View {
        NavigationStack {
            Form {
                kindSection
                fieldsSection
                if kind != .group {
                    paymentsSection
                    travelSection
                }
                notesSection
                if existing != nil { dangerSection }
            }
            .navigationTitle(existing == nil
                             ? (isChinese ? "新合同" : "New Contract")
                             : (isChinese ? "编辑条款" : "Edit Terms"))
            .navigationBarTitleDisplayModeCompat(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(isChinese ? "取消" : "Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(isChinese ? "保存" : "Save") { save() }
                        .fontWeight(.semibold)
                        .disabled(!canSave)
                }
            }
        }
    }

    // MARK: - Sections

    private var kindSection: some View {
        Section {
            Picker(selection: $kind) {
                ForEach(ContractKind.allCases, id: \.self) { k in
                    Label(k.displayName, systemImage: k.icon).tag(k)
                }
            } label: {
                Text(isChinese ? "类型" : "Kind")
            }

            HStack(alignment: .top, spacing: 8) {
                Image(systemName: kind.icon)
                    .foregroundStyle(.secondary)
                Text(kind.description)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
    }

    @ViewBuilder
    private var fieldsSection: some View {
        switch kind {
        case .privatePayPerSession:
            Section {
                priceRow
                DatePicker(isChinese ? "开始日期" : "Start date",
                           selection: $enrollmentDate,
                           displayedComponents: .date)
            } header: {
                Text(isChinese ? "私教 · 按次付费" : "Pay per session")
            } footer: {
                Text(isChinese
                     ? "每次出席私教课时，按上述价格计入当月收入。"
                     : "Revenue is added each time the student attends a private session.")
            }

        case .privateBundle:
            Section {
                priceRow
                Stepper(value: $bundleSize, in: 1...50) {
                    HStack {
                        Text(isChinese ? "课时数" : "Sessions in bundle")
                        Spacer()
                        Text("\(bundleSize)")
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                    }
                }
                HStack {
                    Text(isChinese ? "套餐金额" : "Bundle total")
                    Spacer()
                    Text(currencyString(pricePerSession * Double(bundleSize)))
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
                DatePicker(isChinese ? "购买日期" : "Purchase date",
                           selection: $bundlePurchaseDate,
                           displayedComponents: .date)
                    .onChange(of: bundlePurchaseDate) { _, newDate in
                        if existing == nil { enrollmentDate = newDate }
                    }
            } header: {
                Text(isChinese ? "私教 · 套餐" : "Bundle")
            } footer: {
                Text(isChinese
                     ? "套餐金额会在购买月计入收入，之后每次出席从套餐余额扣除。"
                     : "The full bundle amount is counted as revenue in the purchase month. Subsequent attendance redeems sessions without adding more revenue.")
            }

        case .group:
            Section {
                DatePicker(isChinese ? "加入日期" : "Joined date",
                           selection: $enrollmentDate,
                           displayedComponents: .date)
            } header: {
                Text(isChinese ? "报名" : "Enrolment")
            } footer: {
                Text(studentClasses.isEmpty
                     ? (isChinese ? "尚未加入任何训练班。在训练班页面中添加学员。" : "Not on any class roster yet. Add the athlete on the class's page.")
                     : (isChinese ? "训练班来自名单。在训练班页面中添加或移除学员。" : "Classes come from the rosters. Add or remove the athlete on the class's page."))
            }

            Section {
                Toggle(isChinese ? "预付课时" : "Prepaid sessions", isOn: $groupHasBalance)
                if groupHasBalance {
                    Stepper(value: $groupRemaining, in: 0...500) {
                        LabeledContent(isChinese ? "剩余课时" : "Sessions left") {
                            Text("\(groupRemaining)")
                                .monospacedDigit()
                                .font(.title3.weight(.semibold))
                                .foregroundStyle(groupRemaining <= ContractStanding.lowRemaining ? .orange : .primary)
                        }
                    }
                    if usedSessions > 0 {
                        LabeledContent(isChinese ? "已用" : "Used") {
                            Text(isChinese
                                 ? "\(usedSessions) / \(usedSessions + groupRemaining)"
                                 : "\(usedSessions) of \(usedSessions + groupRemaining)")
                                .monospacedDigit()
                        }
                    }
                    Picker(isChinese ? "适用于" : "Counts for", selection: $programId) {
                        Text(isChinese ? "所有训练班（共用）" : "All their classes (shared)").tag(UUID?.none)
                        ForEach(groupPrograms) { program in
                            Text(program.resolvedDisplayName(in: dataManager.programs)).tag(Optional(program.id))
                        }
                    }
                }
            } header: {
                Text(isChinese ? "课时余额" : "Session balance")
            } footer: {
                Text(groupHasBalance
                     ? (isChinese
                        ? "每次出席或无故缺席扣 1 课时；请假和未记录不扣。"
                        : "Each session attended, or missed without notice, deducts one. Excused and unmarked deduct nothing.")
                     : (isChinese
                        ? "无预付课时：只记录出勤。"
                        : "No prepaid balance: attendance is recorded, nothing is deducted."))
            }
        }
    }

    private var priceRow: some View {
        HStack {
            Text(isChinese ? "单价" : "Price per session")
            Spacer()
            NumberPadField(value: $pricePerSession, identifier: "contract.price")
            Text(dataManager.appSettings.currency.symbol)
                .foregroundStyle(.secondary)
        }
    }

    /// Session payments only. Travel is entered separately below and is
    /// deliberately not part of this ledger — see `Contract`'s money section.
    private var paymentsSection: some View {
        Section {
            ForEach(payments) { payment in
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(currencyString(payment.amount))
                            .monospacedDigit()
                        Text(payment.date.formatted(date: .abbreviated, time: .omitted))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                }
            }
            .onDelete { payments.remove(atOffsets: $0) }

            HStack {
                Text(isChinese ? "金额" : "Amount").foregroundStyle(.secondary)
                NumberPadField(value: $newPaymentAmount, identifier: "contract.payment")
                Spacer(minLength: 0)
                DatePicker("", selection: $newPaymentDate, displayedComponents: .date)
                    .labelsHidden()
                Button {
                    payments.append(ContractPayment(date: newPaymentDate, amount: newPaymentAmount))
                    payments.sort { $0.date < $1.date }
                    newPaymentAmount = 0
                    newPaymentDate = Date()
                } label: {
                    Image(systemName: "plus.circle.fill")
                }
                .buttonStyle(.borderless)
                .disabled(newPaymentAmount <= 0)
            }

            HStack {
                Text(isChinese ? "已付" : "Paid")
                Spacer()
                Text(currencyString(paidTotal))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
            HStack {
                Text(isChinese ? "应付" : "Owed")
                Spacer()
                Text(currencyString(owedTotal))
                    .monospacedDigit()
                    .foregroundStyle(owedTotal > 0 ? .orange : .green)
            }
        } header: {
            Text(isChinese ? "付款" : "Payments")
        } footer: {
            Text(isChinese
                 ? "可记录多笔部分付款。差旅费用不计入此处。"
                 : "Record partial or installment payments. Travel is tracked separately and is not counted here.")
        }
    }

    private var travelSection: some View {
        Section {
            HStack {
                Text(isChinese ? "差旅费" : "Travel fee")
                Spacer()
                NumberPadField(value: $travelFeeAmount, identifier: "contract.travel")
            }
            Picker(isChinese ? "计费方式" : "Basis", selection: $travelFeeBasis) {
                ForEach(TravelFeeBasis.allCases, id: \.self) { basis in
                    Text(basis.localizedDisplayName(isChinese: isChinese)).tag(basis)
                }
            }
            if travelFeeAmount != 0, travelFeeBasis == .perSession, kind == .privateBundle {
                HStack {
                    Text(isChinese ? "差旅合计" : "Travel total")
                    Spacer()
                    Text(currencyString(travelFeeAmount * Double(bundleSize)))
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                }
            }
        } header: {
            Text(isChinese ? "差旅" : "Travel")
        } footer: {
            Text(isChinese
                 ? "差旅费独立于课时收入统计，不影响已付/应付课时金额。"
                 : "Travel is tracked apart from session revenue and does not affect paid or owed session amounts.")
        }
    }

    private var paidTotal: Double {
        payments.reduce(0) { $0 + $1.amount }
    }

    private var owedTotal: Double {
        let due = kind == .privateBundle ? pricePerSession * Double(bundleSize) : 0
        return max(0, due - paidTotal)
    }

    private var notesSection: some View {
        Section {
            TextField(isChinese ? "备注（可选）" : "Notes (optional)",
                      text: $notes, axis: .vertical)
                .lineLimit(2...6)
        }
    }

    private var dangerSection: some View {
        Section {
            Button(role: .destructive) { confirmingDelete = true } label: {
                Label(isChinese ? "删除合同" : "Delete Contract", systemImage: "trash")
            }
            .accessibilityIdentifier("contract.delete")
            .confirmationDialog(isChinese ? "删除这份合同？" : "Delete this contract?",
                                isPresented: $confirmingDelete, titleVisibility: .visible) {
                Button(isChinese ? "删除" : "Delete", role: .destructive) {
                    if let existing { dataManager.deleteContract(existing) }
                    dismiss()
                }
                Button(isChinese ? "取消" : "Cancel", role: .cancel) {}
            } message: {
                Text(deleteMessage)
            }
        }
    }

    /// What goes with it, said before it goes. Attendance marks stay on the
    /// sessions; the charges and payments recorded here do not.
    private var deleteMessage: String {
        guard let existing else { return "" }
        let stored = dataManager.storedContract(existing)
        let used = stored.hasSessionBalance ? stored.bundleSessionIds.count : 0
        let paid = stored.payments.count
        var parts: [String] = []
        if used > 0 { parts.append(isChinese ? "已扣的 \(used) 节" : "the \(used) \(used == 1 ? "session" : "sessions") used") }
        if paid > 0 { parts.append(isChinese ? "\(paid) 笔付款" : "\(paid) \(paid == 1 ? "payment" : "payments") (they leave Revenue)") }
        let lost = parts.isEmpty ? "" : (isChinese ? "随之删除：" + parts.joined(separator: "、") + "。"
                                                 : "Goes with it: " + parts.joined(separator: " and ") + ". ")
        return lost + (isChinese ? "课程上的考勤记录保留。无法撤销。"
                                 : "Attendance marks stay on the sessions. This cannot be undone.")
    }

    // MARK: - Actions

    /// Edits the EXISTING contract in place. It used to rebuild a fresh
    /// Contract from the form's fields, which silently reset everything the
    /// form does not show — the signed / jersey / ball dates, the consent
    /// ledger, validity months, session length — and set a group contract's
    /// session count to zero.
    private func save() {
        let nextNumber = (dataManager.contracts.filter { $0.studentId == studentId }
                            .map(\.contractNumber).max() ?? 0) + 1
        // Over what is stored NOW (audit #1): the copy this sheet opened with
        // predates any Refund tapped here, or a charge made meanwhile.
        var contract = existing.map { dataManager.storedContract($0) } ?? Contract(
            studentId: studentId,
            contractNumber: nextNumber,
            createdByCoachId: dataManager.loggedInCoachId)

        contract.kind = kind
        contract.enrollmentDate = enrollmentDate
        contract.notes = notes.isEmpty ? nil : notes
        contract.travelFeeBasis = travelFeeBasis
        contract.updatedAt = Date()

        switch kind {
        case .privatePayPerSession:
            contract.pricePerSession = pricePerSession
            contract.bundleSize = 0
            contract.bundlePurchaseDate = nil
            contract.programId = nil
            contract.payments = payments
            contract.travelFeeAmount = travelFeeAmount
        case .privateBundle:
            contract.pricePerSession = pricePerSession
            contract.bundleSize = bundleSize
            contract.bundlePurchaseDate = bundlePurchaseDate
            contract.programId = nil
            contract.payments = payments
            contract.travelFeeAmount = travelFeeAmount
        case .group:
            contract.pricePerSession = 0
            contract.payments = []
            contract.travelFeeAmount = 0
            contract.programId = groupHasBalance ? programId : nil
            if groupHasBalance {
                if existing?.hasSessionBalance != true {
                    // Starting a balance: entries left over from before it
                    // existed are not deductions from it.
                    contract.bundleSessionIds = []
                }
                contract.bundleSize = contract.bundleSessionIds.count + groupRemaining
                contract.bundlePurchaseDate = contract.bundlePurchaseDate ?? enrollmentDate
            } else {
                contract.bundleSize = 0
                contract.bundlePurchaseDate = nil
            }
        }

        if existing == nil {
            dataManager.addContract(contract)
        } else {
            dataManager.updateContract(contract)
        }
        dismiss()
    }

    private func currencyString(_ amount: Double) -> String {
        let symbol = dataManager.appSettings.currency.symbol
        return "\(symbol)\(Int(amount))"
    }
}
