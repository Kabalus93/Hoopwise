import SwiftUI

// EDIT TERMS (iOS AddEditContractSheet): a contract's kind, price, bundle,
// purchase date, the group balance and what it counts for, payments, travel,
// notes, Delete. Written through ContractTerms / saveContractTerms — the
// stored contract edited in place (a refund made meanwhile stays). One undo
// step: Edit ▸ Undo puts the contract back as it was.

struct ContractTermsSheet: View {
    @EnvironmentObject private var data: DataManager
    @Environment(\.dismiss) private var dismiss
    @Environment(\.undoManager) private var undoManager
    let studentId: UUID
    let existing: Contract?
    @State private var terms: ContractTerms
    @State private var newPayment: Double = 0
    @State private var newPaymentDate = Date()
    @State private var confirmingDelete = false

    init(studentId: UUID, existing: Contract?, kind: ContractKind? = nil) {
        self.studentId = studentId
        self.existing = existing
        _terms = State(initialValue: ContractTerms(existing: existing, kind: kind))
    }

    private var zh: Bool { LocalizationManager.shared.currentLanguage == .chinese }
    private var symbol: String { data.appSettings.currency.symbol }
    private var used: Int { ContractTerms.usedSessions(of: existing.map { data.storedContract($0) }) }
    private var student: Student? { data.students.first { $0.id == studentId } }

    private var classes: [Program] {
        data.programs
            .filter { $0.enrolledStudentIds.contains(studentId) && $0.programType != .privateSessions && $0.status != .archived }
            .sorted { $0.displayName < $1.displayName }
    }
    private var groupPrograms: [Program] {
        data.programs.filter { $0.programType != .privateSessions && $0.status != .archived }
            .sorted { $0.displayName < $1.displayName }
    }

    var body: some View {
        VStack(spacing: 0) {
            Form {
                Section {
                    Picker(tr("Kind", "类型"), selection: $terms.kind) {
                        ForEach(ContractKind.allCases, id: \.self) { k in Text(zh ? k.displayNameChinese : k.displayName).tag(k) }
                    }
                    .accessibilityIdentifier("terms.kind")
                    Text(kindNote).font(.caption).foregroundStyle(.secondary)
                } header: {
                    Text(existing == nil ? tr("New Contract", "新合同") : tr("Edit Terms", "编辑条款"))
                    + Text(student.map { " · " + $0.primaryDisplayName } ?? "")
                }
                fields
                if terms.kind != .group {
                    payments
                    travel
                }
                Section(tr("Notes", "备注")) {
                    TextField(tr("Notes (optional)", "备注（可选）"), text: $terms.notes, axis: .vertical)
                        .lineLimit(2...6)
                }
            }
            .formStyle(.grouped)
            Divider()
            HStack {
                if existing != nil {
                    Button(tr("Delete Contract…", "删除合同…"), role: .destructive) { confirmingDelete = true }
                        .accessibilityIdentifier("terms.delete")
                }
                Spacer()
                Button(tr("Cancel", "取消"), role: .cancel) { dismiss() }.keyboardShortcut(.cancelAction)
                Button(existing == nil ? tr("Create", "创建") : tr("Save", "保存")) { save() }
                    .keyboardShortcut(.defaultAction)
                    .disabled(!terms.canSave)
                    .accessibilityIdentifier("terms.save")
            }
            .padding(14)
        }
        .frame(width: 520, height: 640)
        .confirmationDialog(tr("Delete this contract?", "删除这份合同？"), isPresented: $confirmingDelete, titleVisibility: .visible) {
            Button(tr("Delete", "删除"), role: .destructive) {
                if let existing { data.deleteContract(existing) }
                dismiss()
            }
        } message: {
            if let existing { Text(data.contractDeleteMessage(existing, chinese: zh)) }
        }
    }

    // MARK: - By kind

    @ViewBuilder
    private var fields: some View {
        switch terms.kind {
        case .privatePayPerSession:
            Section {
                price
                DatePicker(tr("Start date", "开始日期"), selection: $terms.enrollmentDate, displayedComponents: .date)
            } header: {
                Text(tr("Pay Per Session", "私教 · 按次付费"))
            } footer: {
                Text(tr("Revenue is added each time the athlete attends a private session.",
                        "每次出席私教课时，按上述价格计入当月收入。")).font(.caption).foregroundStyle(.secondary)
            }
        case .privateBundle:
            Section {
                price
                LabeledContent(tr("Sessions in bundle", "课时数")) {
                    HStack(spacing: 6) {
                        Text("\(terms.bundleSize)").monospacedDigit()
                        Stepper("", value: $terms.bundleSize, in: max(1, used)...50).labelsHidden()
                    }
                }
                .accessibilityIdentifier("terms.bundleSize")
                if used > 0 {
                    LabeledContent(tr("Used", "已用")) { Text("\(used)").monospacedDigit() }
                }
                LabeledContent(tr("Bundle total", "套餐金额")) {
                    Text(money(terms.pricePerSession * Double(terms.bundleSize))).monospacedDigit()
                }
                DatePicker(tr("Purchase date", "购买日期"), selection: $terms.bundlePurchaseDate, displayedComponents: .date)
                    .onChange(of: terms.bundlePurchaseDate) { _, new in if existing == nil { terms.enrollmentDate = new } }
            } header: {
                Text(tr("Bundle", "私教 · 套餐"))
            } footer: {
                Text(tr("The full bundle amount is counted as revenue in the purchase month; attendance then redeems sessions without adding more.",
                        "套餐金额会在购买月计入收入，之后每次出席从套餐余额扣除。")).font(.caption).foregroundStyle(.secondary)
            }
        case .group:
            Section {
                DatePicker(tr("Joined date", "加入日期"), selection: $terms.enrollmentDate, displayedComponents: .date)
                if classes.isEmpty {
                    Text(tr("Not on any class roster yet. Add the athlete on the class's page.",
                            "尚未加入任何训练班。在训练班页面中添加学员。")).foregroundStyle(.secondary)
                } else {
                    LabeledContent(tr("Classes", "训练班")) {
                        Text(classes.map { $0.resolvedDisplayName(in: data.programs) }.joined(separator: ", "))
                            .multilineTextAlignment(.trailing)
                    }
                }
            } header: {
                Text(tr("Enrolment", "报名"))
            } footer: {
                Text(tr("Classes come from the rosters.", "训练班来自名单。")).font(.caption).foregroundStyle(.secondary)
            }
            Section {
                Toggle(tr("Prepaid sessions", "预付课时"), isOn: $terms.groupHasBalance)
                    .accessibilityIdentifier("terms.balance")
                if terms.groupHasBalance {
                    LabeledContent(tr("Sessions left", "剩余课时")) {
                        HStack(spacing: 6) {
                            Text("\(terms.groupRemaining)").monospacedDigit().font(.title3.weight(.semibold))
                                .foregroundStyle(terms.groupRemaining <= ContractStanding.lowRemaining ? .orange : .primary)
                            Stepper("", value: $terms.groupRemaining, in: 0...500).labelsHidden()
                        }
                    }
                    .accessibilityIdentifier("terms.remaining")
                    if used > 0 {
                        LabeledContent(tr("Used", "已用")) {
                            Text(tr("\(used) of \(used + terms.groupRemaining)", "\(used) / \(used + terms.groupRemaining)")).monospacedDigit()
                        }
                    }
                    Picker(tr("Counts for", "适用于"), selection: $terms.programId) {
                        Text(tr("All their classes (shared)", "所有训练班（共用）")).tag(UUID?.none)
                        ForEach(groupPrograms) { p in Text(p.resolvedDisplayName(in: data.programs)).tag(Optional(p.id)) }
                    }
                }
            } header: {
                Text(tr("Session Balance", "课时余额"))
            } footer: {
                Text(terms.groupHasBalance
                     ? tr("Each session attended, or missed without notice, deducts one. Excused and unmarked deduct nothing.",
                          "每次出席或无故缺席扣 1 课时；请假和未记录不扣。")
                     : tr("No prepaid balance: attendance is recorded, nothing is deducted.", "无预付课时：只记录出勤。"))
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    private var price: some View {
        LabeledContent(tr("Price per session", "单价")) {
            HStack(spacing: 4) {
                TextField("", value: $terms.pricePerSession, format: .number).textFieldStyle(.roundedBorder)
                    .multilineTextAlignment(.trailing).frame(width: 90)
                    .accessibilityIdentifier("terms.price")
                Text(symbol).foregroundStyle(.secondary)
            }
        }
    }

    private var payments: some View {
        Section {
            ForEach(terms.payments) { p in
                HStack {
                    Text(money(p.amount)).monospacedDigit()
                    Spacer()
                    Text(p.date.formatted(date: .abbreviated, time: .omitted)).foregroundStyle(.secondary)
                    Button { terms.payments.removeAll { $0.id == p.id } } label: { Image(systemName: "minus.circle") }
                        .buttonStyle(.borderless)
                        .help(tr("Remove this payment", "删除这笔付款"))
                }
            }
            HStack {
                Text(tr("Amount", "金额")).fixedSize()
                TextField("", value: $newPayment, format: .number).labelsHidden().textFieldStyle(.roundedBorder).frame(width: 90)
                    .accessibilityIdentifier("terms.payment")
                DatePicker("", selection: $newPaymentDate, displayedComponents: .date).labelsHidden()
                Spacer()
                Button(tr("Add Payment", "添加付款")) {
                    terms.payments.append(ContractPayment(date: newPaymentDate, amount: newPayment))
                    terms.payments.sort { $0.date < $1.date }
                    newPayment = 0
                    newPaymentDate = Date()
                }
                .disabled(newPayment <= 0)
                .accessibilityIdentifier("terms.addPayment")
            }
            LabeledContent(tr("Paid", "已付")) { Text(money(paid)).monospacedDigit() }
            LabeledContent(tr("Owed", "应付")) { Text(money(owed)).monospacedDigit().foregroundStyle(owed > 0 ? .orange : .green) }
        } header: {
            Text(tr("Payments", "付款"))
        } footer: {
            Text(tr("Partial or installment payments. Travel is tracked separately and is not counted here.",
                    "可记录多笔部分付款。差旅费用不计入此处。")).font(.caption).foregroundStyle(.secondary)
        }
    }

    private var travel: some View {
        Section {
            LabeledContent(tr("Travel fee", "差旅费")) {
                TextField("", value: $terms.travelFeeAmount, format: .number).textFieldStyle(.roundedBorder)
                    .multilineTextAlignment(.trailing).frame(width: 90)
            }
            Picker(tr("Basis", "计费方式"), selection: $terms.travelFeeBasis) {
                ForEach(TravelFeeBasis.allCases, id: \.self) { b in Text(b.localizedDisplayName(isChinese: zh)).tag(b) }
            }
            if terms.travelFeeAmount != 0, terms.travelFeeBasis == .perSession, terms.kind == .privateBundle {
                LabeledContent(tr("Travel total", "差旅合计")) {
                    Text(money(terms.travelFeeAmount * Double(terms.bundleSize))).monospacedDigit()
                }
            }
        } header: {
            Text(tr("Travel", "差旅"))
        } footer: {
            Text(tr("Travel is tracked apart from session revenue.", "差旅费独立于课时收入统计。")).font(.caption).foregroundStyle(.secondary)
        }
    }

    private var kindNote: String {
        guard zh else { return terms.kind.description }
        switch terms.kind {
        case .privatePayPerSession: return "每次出席私教课时计费。"
        case .privateBundle: return "预付套餐，收入计入购买当月。"
        case .group: return "团体训练班。有预付课时时，每次出席扣 1 课时。"
        }
    }

    private var paid: Double { terms.payments.reduce(0) { $0 + $1.amount } }
    private var owed: Double { max(0, (terms.kind == .privateBundle ? terms.pricePerSession * Double(terms.bundleSize) : 0) - paid) }
    private func money(_ v: Double) -> String { "\(symbol)\(Int(v.rounded()))" }

    private func save() {
        let before = existing.map { data.storedContract($0) }
        let saved = data.saveContractTerms(terms, studentId: studentId, existing: existing)
        if let before {
            undoManager?.registerUndo(withTarget: data) { dm in dm.updateContract(before) }
            undoManager?.setActionName(tr("Edit Terms", "编辑条款"))
        } else {
            undoManager?.registerUndo(withTarget: data) { dm in
                if let c = dm.contracts.first(where: { $0.id == saved.id }) { dm.deleteContract(c) }
            }
            undoManager?.setActionName(tr("New Contract", "新合同"))
        }
        dismiss()
    }
}

extension ContractKind: Identifiable {
    var id: String { rawValue }
}
