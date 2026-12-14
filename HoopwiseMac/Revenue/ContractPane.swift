import SwiftUI
import PDFKit
import UniformTypeIdentifiers

// THE CONTRACT PAGE on the Mac (LEDGER ATH-011, REV-008; iOS ContractPage):
// where it stands (dial, kind, headline, detail, Expired), the attendance
// totals, what can be done with it (Log / Schedule a session for a private
// client, the statement, the training agreement, Edit Terms — or Add a Prepaid
// Balance for a class enrolment with no contract), NOT MARKED, ATTENDANCE
// (the roster's control, "charged · Refund"), charges with no session on
// record, and the charging rule. The same page sits in Revenue's inspector and
// in a sheet from the athlete's contracts.

struct ContractPane: View {
    @EnvironmentObject private var data: DataManager
    @Environment(\.undoManager) private var undoManager
    @Environment(\.openWindow) private var openWindow
    let contractId: UUID?
    let studentId: UUID
    /// The page's own title row (the athlete) — off when the host shows it.
    var showsName = true

    @State private var editing = false
    @State private var addingBalance = false
    @State private var booking: Bool?          // true = log, false = schedule
    @State private var document: ContractDocument?
    @State private var refunding: RefundAsk?
    @State private var showsAll = false

    init(line: ContractStanding.Line, showsName: Bool = true) {
        contractId = line.contract?.id
        studentId = line.studentId
        self.showsName = showsName
    }

    init(contract: Contract, showsName: Bool = true) {
        contractId = contract.id
        studentId = contract.studentId
        self.showsName = showsName
    }

    private var zh: Bool { LocalizationManager.shared.currentLanguage == .chinese }
    private var contract: Contract? { contractId.flatMap { id in data.contracts.first { $0.id == id } } }
    private var student: Student? { data.students.first { $0.id == studentId } }

    private var line: ContractStanding.Line? {
        if let contract { return data.contractLine(for: contract) }
        if contractId != nil { return nil }        // deleted meanwhile
        return ContractStanding.enrolment(studentId: studentId, programs: data.programs)
    }

    private func entries(_ line: ContractStanding.Line) -> [AthleteAttendance.Entry] {
        AthleteAttendance.entries(for: studentId, sessions: data.sessionEvents, programs: data.programs,
                                  include: { ContractStanding.covers($0, line: line, programs: data.programs,
                                                                     contracts: data.contracts) })
    }

    var body: some View {
        Group {
            if let line {
                content(line)
            } else {
                ContentUnavailableView(tr("No Contract", "没有合同"), systemImage: "doc.text",
                                       description: Text(tr("It was deleted.", "它已被删除。")))
            }
        }
        .focusedSceneValue(\.contractCommands, line.map { commands($0) })
        .onAppear {
            #if DEBUG
            // HOOPWISE_MAC_CONTRACT_SHEET=terms|log|schedule opens that sheet.
            switch ProcessInfo.processInfo.environment["HOOPWISE_MAC_CONTRACT_SHEET"] {
            case "terms": editing = contract != nil
            case "log": booking = true
            case "schedule": booking = false
            default: break
            }
            #endif
        }
        .sheet(isPresented: $editing) {
            if let contract { ContractTermsSheet(studentId: studentId, existing: contract) }
        }
        .sheet(isPresented: $addingBalance) {
            ContractTermsSheet(studentId: studentId, existing: nil, kind: .group)
        }
        .sheet(item: Binding(get: { booking.map(BookingAsk.init) }, set: { booking = $0?.logging })) { ask in
            if let student, let contract {
                LogSessionSheet(student: student, contract: contract, logging: ask.logging)
            }
        }
        .sheet(item: $document) { doc in ContractDocumentSheet(document: doc) }
        .confirmationDialog(tr("Return this session to the balance?", "把这节课退回课时？"),
                            isPresented: Binding(get: { refunding != nil }, set: { if !$0 { refunding = nil } }),
                            titleVisibility: .visible, presenting: refunding) { ask in
            Button(tr("Refund", "退回")) {
                if ask.known {
                    data.refundAndRemember(sessionId: ask.sessionId, studentId: studentId)
                } else {
                    data.refundSessionToBundle(sessionId: ask.sessionId, studentId: studentId)
                }
            }
            .accessibilityIdentifier("contract.refund.confirm")
            Button(tr("Cancel", "取消"), role: .cancel) {}
        } message: { ask in
            Text(ask.known
                 ? tr("One session goes back to the balance, and this session will not charge them again. The attendance mark stays.",
                      "退回 1 节课时，这节课不会再为该学员扣课。考勤记录保留。")
                 : tr("One session goes back to the balance.", "退回 1 节课时。"))
        }
    }

    private struct BookingAsk: Identifiable { let logging: Bool; var id: Bool { logging } }
    struct RefundAsk: Identifiable { let sessionId: UUID; let known: Bool; var id: UUID { sessionId } }

    // MARK: - The page

    private func content(_ line: ContractStanding.Line) -> some View {
        let all = entries(line)
        let unmarked = all.filter(\.needsMark)
        let marked = all.filter { !$0.needsMark }
        let shown = showsAll ? marked : Array(marked.prefix(12))
        return ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                standing(line)
                totals(AthleteAttendance.totals(all))
                actions(line)
                if !unmarked.isEmpty {
                    section(tr("Not Marked · \(unmarked.count)", "未记考勤 · \(unmarked.count)"),
                            footer: tr("These sessions have ended with no mark for this athlete.",
                                       "这些课已结束，但没有为该学员记录考勤。"), id: "contract.unmarked") {
                        rows(unmarked, line: line)
                    }
                }
                section(tr("Attendance · \(marked.count)", "考勤 · \(marked.count)"),
                        footer: line.rule(chinese: zh), id: "contract.history") {
                    if shown.isEmpty {
                        Text(tr("No attendance recorded yet.", "还没有考勤记录。")).foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 8)
                    } else {
                        rows(shown, line: line)
                        if marked.count > shown.count {
                            Button(tr("Show All \(marked.count) Sessions", "显示全部 \(marked.count) 节")) { showsAll = true }
                                .buttonStyle(.link)
                                .padding(.vertical, 6)
                                .accessibilityIdentifier("contract.showAll")
                        }
                    }
                }
                if !line.unresolvedCharges.isEmpty { unresolved(line) }
            }
            .padding(18)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityIdentifier("contract.page")
    }

    private func standing(_ line: ContractStanding.Line) -> some View {
        HStack(spacing: 16) {
            ContractRing(line: line, size: 64)
            VStack(alignment: .leading, spacing: 3) {
                if showsName, let student {
                    Text(student.primaryDisplayName).font(.mac(.title2))
                }
                HStack(spacing: 6) {
                    Text(line.title(chinese: zh).uppercased())
                        .font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                    if line.isExpired {
                        Text(tr("Expired", "已过期")).font(.caption.weight(.semibold)).foregroundStyle(.red)
                    }
                }
                Text(line.headline(chinese: zh)).font(.title3.weight(.semibold))
                    .foregroundStyle(line.needsRenewal ? line.tint : .primary)
                Text(line.detail(chinese: zh, currencySymbol: data.appSettings.currency.symbol))
                    .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("contract.balance")
    }

    private func totals(_ t: AthleteAttendance.Totals) -> some View {
        HStack(spacing: 0) {
            figure("\(t.present)", tr("Attended", "出席"), .green)
            figure("\(t.excused)", tr("Excused", "请假"), .blue)
            figure("\(t.absent)", tr("Absent", "缺席"), .red)
            figure("\(t.notMarked)", tr("Not marked", "未记"), .secondary)
            figure(t.rate.map { "\($0)%" } ?? "—", tr("Rate", "出勤率"), .primary)
        }
        .padding(.vertical, 10)
        .background(Color.secondary.opacity(0.07), in: RoundedRectangle(cornerRadius: 10))
        .accessibilityIdentifier("contract.totals")
    }

    private func figure(_ value: String, _ label: String, _ tint: Color) -> some View {
        VStack(spacing: 2) {
            Text(value).font(.title3.weight(.semibold)).monospacedDigit().foregroundStyle(tint)
            Text(label).font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private func actions(_ line: ContractStanding.Line) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), alignment: .leading)], alignment: .leading, spacing: 8) {
                actionButtons(line)
            }
            if line.isPrivate, let next = nextSession {
                Text(tr("Next: ", "下一节 ") + next.startTime.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day().hour().minute()))
                    .font(.caption).foregroundStyle(.secondary)
                    .accessibilityIdentifier("contract.next")
            }
        }
    }

    @ViewBuilder
    private func actionButtons(_ line: ContractStanding.Line) -> some View {
        if let contract {
            if line.isPrivate {
                Button { booking = true } label: { Label(tr("Log Session…", "记录课时…"), systemImage: "checkmark.circle") }
                    .help(tr("A session that just happened, marked attended", "刚上完的一节课，记为出席") + "  ⇧⌘L")
                    .accessibilityIdentifier("contract.log")
                Button { booking = false } label: { Label(tr("Schedule…", "安排…"), systemImage: "calendar.badge.plus") }
                    .accessibilityIdentifier("contract.schedule")
            }
            Menu {
                if line.kind != .group || line.hasBalance {
                    Button(tr("Attendance Statement", "对账单")) { makeStatement(contract) }
                        .accessibilityIdentifier("contract.statement")
                }
                Button(tr("Training Agreement — From the Contract", "训练协议（含已存授权）")) { makeAgreement(contract, blank: false) }
                Button(tr("Training Agreement — Blank, for Signing", "训练协议（空白待签）")) { makeAgreement(contract, blank: true) }
            } label: {
                Label(tr("Documents", "文件"), systemImage: "doc.text")
            }
            .fixedSize()
            .accessibilityIdentifier("contract.documents")
            Button { editing = true } label: { Label(tr("Edit Terms…", "编辑条款…"), systemImage: "slider.horizontal.3") }
                .help(tr("Kind, price, sessions, payments, travel, notes", "类型、价格、课时、付款、差旅、备注"))
                .accessibilityIdentifier("contract.edit")
        } else {
            Button { addingBalance = true } label: { Label(tr("Add a Prepaid Balance…", "添加预付课时…"), systemImage: "plus.circle") }
                .help(tr("Attendance is recorded; nothing is used", "目前只记录出勤"))
                .accessibilityIdentifier("contract.addBalance")
        }
    }

    private var nextSession: SessionEvent? {
        let now = Date()
        return data.sessionEvents
            .filter { event in
                event.startTime > now && !SessionLifecycle.didNotHappen(event) && data.eventIsPrivate(event)
                    && AttendanceMath.expectedIds(of: event, programs: data.programs).contains(studentId)
            }
            .min { $0.startTime < $1.startTime }
    }

    // MARK: - Rows

    private func section<C: View>(_ title: String, footer: String, id: String, @ViewBuilder content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.headline)
            VStack(spacing: 0) { content() }
                .padding(.horizontal, 12)
                .background(Color.secondary.opacity(0.07), in: RoundedRectangle(cornerRadius: 10))
            Text(footer).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(id)
    }

    @ViewBuilder
    private func rows(_ list: [AthleteAttendance.Entry], line: ContractStanding.Line) -> some View {
        ForEach(list) { entry in
            row(entry, line: line)
            if entry.id != list.last?.id { Divider() }
        }
    }

    private func row(_ entry: AthleteAttendance.Entry, line: ContractStanding.Line) -> some View {
        let charged = line.hasBalance && line.contract?.bundleSessionIds.contains(entry.session.id) == true
        return HStack(spacing: 10) {
            Image(systemName: entry.mark.icon).foregroundStyle(entry.mark.tint).frame(width: 18)
            VStack(alignment: .leading, spacing: 1) {
                Text(entry.session.startTime.formatted(.dateTime.day().month(.abbreviated).year()))
                    .monospacedDigit()
                Text(name(of: entry.session, line: line)).font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            if entry.session.curriculum.bonus == true {
                Text(tr("Bonus", "赠送")).font(.caption.weight(.semibold)).foregroundStyle(.pink)
            }
            Spacer(minLength: 6)
            if charged {
                Text(tr("1 used", "扣 1 节")).font(.caption).foregroundStyle(.secondary)
                Button(tr("Refund…", "退回…")) { refunding = RefundAsk(sessionId: entry.session.id, known: true) }
                    .controlSize(.small)
                    .accessibilityIdentifier("contract.refund")
            }
            Picker("", selection: Binding(get: { entry.recorded }, set: { mark(entry, $0) })) {
                Text(tr("Present", "出席")).tag(AttendanceMark.present)
                Text(tr("Excused", "请假")).tag(AttendanceMark.excused)
                Text(entry.isInferred ? tr("— (absent)", "—（缺席）") : "—").tag(AttendanceMark.unmarked)
                if entry.recorded == .absent { Text(tr("Absent", "缺席")).tag(AttendanceMark.absent) }
            }
            .labelsHidden()
            .fixedSize()
            .controlSize(.small)
            .accessibilityIdentifier("contract.mark")
        }
        .padding(.vertical, 6)
        .contentShape(Rectangle())
        .onTapGesture(count: 2) { openWindow(value: MacRoute.session(entry.session.id)) }
        .contextMenu {
            Button(tr("Open Session", "打开课程")) { openWindow(value: MacRoute.session(entry.session.id)) }
            if charged {
                Button(tr("Refund…", "退回…")) { refunding = RefundAsk(sessionId: entry.session.id, known: true) }
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("contract.row")
    }

    /// A private lesson is named by its day (its title repeats the client's
    /// name); a class session by its class.
    private func name(of session: SessionEvent, line: ContractStanding.Line) -> String {
        if line.isPrivate { return session.startTime.formatted(.dateTime.weekday(.wide).hour().minute()) }
        if let pid = session.programId, let program = data.programs.first(where: { $0.id == pid }) {
            return program.resolvedDisplayName(in: data.programs)
        }
        return session.title
    }

    private func mark(_ entry: AthleteAttendance.Entry, _ mark: AttendanceMark) {
        let before = entry.recorded
        guard mark != before else { return }
        let sessionId = entry.session.id, sid = studentId
        data.setStudentAttendanceState(sessionId: sessionId, studentId: sid, state: mark.triState)
        undoManager?.registerUndo(withTarget: data) { dm in
            dm.setStudentAttendanceState(sessionId: sessionId, studentId: sid, state: before.triState)
        }
        undoManager?.setActionName(tr("Mark Attendance", "记录考勤"))
    }

    private func unresolved(_ line: ContractStanding.Line) -> some View {
        section(tr("Used, With No Session on Record · \(line.unresolvedCharges.count)",
                   "无记录的扣课 · \(line.unresolvedCharges.count)"),
                footer: tr("These charges name sessions no longer on the calendar; each can go back to the balance.",
                           "这些扣课对应的课已不在日历上，可逐一退回。"), id: "contract.unresolved") {
            ForEach(line.unresolvedCharges, id: \.self) { id in
                HStack {
                    Text(tr("1 session used", "已扣 1 节"))
                    Spacer()
                    Button(tr("Refund…", "退回…")) { refunding = RefundAsk(sessionId: id, known: false) }
                        .controlSize(.small)
                        .accessibilityIdentifier("contract.unresolved.refund")
                }
                .padding(.vertical, 6)
            }
        }
    }

    // MARK: - Documents

    private func makeStatement(_ contract: Contract) {
        guard let input = AttendanceStatementDocument.makeInput(studentId: studentId, contract: contract, dataManager: data),
              let url = try? AttendanceStatementDocument.render(input) else { return }
        document = ContractDocument(url: url, title: tr("Attendance Statement", "对账单"))
    }

    private func makeAgreement(_ contract: Contract, blank: Bool) {
        var fields = TrainingAgreementDocument.makeFields(studentId: studentId, contract: contract, dataManager: data)
        if blank {
            // Never hand someone a pre-ticked consent form.
            fields.consentCoachingAnalysis = nil
            fields.consentPublicPublication = nil
        }
        guard let url = try? TrainingAgreementDocument.render(fields, contractNumber: contract.contractNumber) else { return }
        document = ContractDocument(url: url, title: tr("Training Agreement", "训练协议"))
    }

    // MARK: - Menu

    private func commands(_ line: ContractStanding.Line) -> ContractCommands {
        let hasContract = contract != nil
        return ContractCommands(
            log: line.isPrivate && hasContract ? { booking = true } : nil,
            schedule: line.isPrivate && hasContract ? { booking = false } : nil,
            statement: hasContract && (line.kind != .group || line.hasBalance) ? { if let contract { makeStatement(contract) } } : nil,
            editTerms: hasContract ? { editing = true } : { addingBalance = true })
    }
}

// MARK: - The ring

/// The balance as a ring with the number left inside; the kind's icon when
/// there is no balance.
struct ContractRing: View {
    let line: ContractStanding.Line
    var size: CGFloat = 34

    var body: some View {
        ZStack {
            if let b = line.balance, b.total > 0 {
                Circle().stroke(Color.secondary.opacity(0.2), lineWidth: size / 9)
                Circle().trim(from: 0, to: CGFloat(b.left) / CGFloat(b.total))
                    .stroke(line.tint, style: StrokeStyle(lineWidth: size / 9, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                Text("\(b.left)").font(.system(size: size * 0.36, weight: .semibold)).monospacedDigit()
            } else {
                Circle().fill(Color.secondary.opacity(0.1))
                Image(systemName: line.kind == .privatePayPerSession ? "creditcard" : (line.isPrivate ? "person.fill" : "person.3.fill"))
                    .font(.system(size: size * 0.34)).foregroundStyle(.secondary)
            }
        }
        .frame(width: size, height: size)
        .accessibilityLabel(line.balance.map { tr("\($0.left) left", "剩余 \($0.left)") } ?? line.title(chinese: false))
    }
}

// MARK: - Documents

struct ContractDocument: Identifiable {
    let url: URL
    let title: String
    var id: URL { url }
}

/// A rendered PDF: the pages, Save PDF…, Print…, Share.
struct ContractDocumentSheet: View {
    @Environment(\.dismiss) private var dismiss
    let document: ContractDocument
    @State private var saving = false
    @State private var failed = false

    var body: some View {
        VStack(spacing: 0) {
            PDFPreview(url: document.url)
                .accessibilityIdentifier("contract.document.preview")
            Divider()
            HStack {
                Text(document.url.lastPathComponent).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                Spacer()
                ShareLink(item: document.url) { Label(tr("Share…", "分享…"), systemImage: "square.and.arrow.up") }
                Button(tr("Print…", "打印…")) { print() }.keyboardShortcut("p")
                Button(tr("Save PDF…", "存储 PDF…")) { saving = true }.keyboardShortcut("s")
                    .accessibilityIdentifier("contract.document.save")
                Button(tr("Done", "完成")) { dismiss() }.keyboardShortcut(.defaultAction)
            }
            .padding(12)
        }
        .frame(width: 720, height: 820)
        .navigationTitle(document.title)
        .fileExporter(isPresented: $saving,
                      document: DataDocument(data: (try? Data(contentsOf: document.url)) ?? Data()),
                      contentType: .pdf, defaultFilename: document.url.lastPathComponent) { result in
            if case .failure = result { failed = true }
        }
        .alert(tr("The file could not be saved", "无法存储这个文件"), isPresented: $failed) { Button(tr("OK", "好")) {} }
    }

    private func print() {
        guard let pdf = PDFDocument(url: document.url),
              let operation = pdf.printOperation(for: NSPrintInfo.shared, scalingMode: .pageScaleToFit, autoRotate: false) else {
            failed = true; return
        }
        operation.runModal(for: NSApp.keyWindow ?? NSWindow(), delegate: nil, didRun: nil, contextInfo: nil)
    }
}

struct PDFPreview: NSViewRepresentable {
    let url: URL

    func makeNSView(context: Context) -> PDFView {
        let view = PDFView()
        view.autoScales = true
        view.displayMode = .singlePageContinuous
        view.backgroundColor = .windowBackgroundColor
        view.document = PDFDocument(url: url)
        return view
    }

    func updateNSView(_ view: PDFView, context: Context) {
        if view.document?.documentURL != url { view.document = PDFDocument(url: url) }
    }
}

// MARK: - Menu

struct ContractCommands {
    var log: (() -> Void)?
    var schedule: (() -> Void)?
    var statement: (() -> Void)?
    var editTerms: (() -> Void)?
}

extension FocusedValues {
    @Entry var contractCommands: ContractCommands?
}

/// Client ▸ Log Session ⇧⌘L · Schedule Session · Attendance Statement · Edit
/// Terms — for the contract page in front.
struct ClientMenu: Commands {
    @FocusedValue(\.contractCommands) private var commands

    var body: some Commands {
        CommandMenu(tr("Client", "私教")) {
            Button(tr("Log Session…", "记录课时…")) { commands?.log?() }
                .keyboardShortcut("l", modifiers: [.command, .shift])
                .disabled(commands?.log == nil)
            Button(tr("Schedule Session…", "安排课程…")) { commands?.schedule?() }
                .disabled(commands?.schedule == nil)
            Divider()
            Button(tr("Attendance Statement", "对账单")) { commands?.statement?() }
                .disabled(commands?.statement == nil)
            Button(tr("Edit Terms…", "编辑条款…")) { commands?.editTerms?() }
                .disabled(commands?.editTerms == nil)
        }
    }
}
