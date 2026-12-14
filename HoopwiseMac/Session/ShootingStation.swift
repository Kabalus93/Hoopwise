import SwiftUI

// THE SHOOTING STATION (LEDGER SHT-*, PLN-034/036; Q20: one station driven by
// the keyboard). The athletes are rows, the drill's spots (or zones) columns;
// type a number and press Return or Tab — the next cell takes the focus, row
// by row, like a spreadsheet. Made / attempted drills (the shot chart) take
// two numbers a zone. Rounds run the drill again in the same session; a later
// round compares with the one before. Every change is written at once through
// setSessionShooting (field-level) and is one undo step.

struct ShootingStation: View {
    @EnvironmentObject private var data: DataManager
    @Environment(\.dismiss) private var dismiss
    @Environment(\.undoManager) private var undoManager
    let sessionId: UUID
    let drill: ShootingDrill

    @State private var roundIndex: Int?
    @State private var settingUp = false
    @FocusState private var focus: Cell?

    struct Cell: Hashable {
        let student: UUID
        let spot: Int
        let attempts: Bool
    }

    private var zh: Bool { LocalizationManager.shared.currentLanguage == .chinese }
    private var session: SessionEvent? { data.sessionEvents.first { $0.id == sessionId } }
    @AppStorage("shooting.sort") private var sortRaw = "roster"
    private var run: ShootingRun {
        session?.curriculum.shooting.first { $0.setup.drill == drill } ?? ShootingRun(setup: .remembered(drill))
    }
    private var round: Int { min(roundIndex ?? (run.roundCount - 1), run.roundCount - 1) }
    private var twoNumbers: Bool { run.setup.mode == .chart }

    /// Present once roll call started, else everyone expected — as on the iPhone.
    private var roster: [Student] {
        guard let session else { return [] }
        let ids = SessionRoster.ids(of: session, programs: data.programs)
        let listed = data.students.filter { ids.contains($0.id) }
        let present = listed.filter { session.actualAttendeeIds.contains($0.id) }
        return (present.isEmpty ? listed : present)
            .sorted { $0.primaryDisplayName.localizedStandardCompare($1.primaryDisplayName) == .orderedAscending }
    }

    var body: some View {
        let run = run
        let current = run.round(round)
        let roster = roster
        VStack(spacing: 0) {
            header(run)
            Divider()
            if run.setup.mode == .timed {
                SpotClock(seconds: run.setup.seconds, spots: (0..<drill.spotCount).map { drill.spotShort($0, chinese: zh) })
                    .padding(.horizontal, 16).padding(.vertical, 8)
                Divider()
            }
            if roster.isEmpty {
                ContentUnavailableView(tr("No Athletes", "没有学员"), systemImage: "person.2.slash")
                    .frame(maxHeight: .infinity)
            } else {
                HStack(spacing: 0) {
                    ScrollView([.vertical, .horizontal]) {
                        grid(roster, current: current, run: run)
                            .padding(16)
                    }
                    if drill.courtLayout != nil {
                        Divider()
                        ShotChartPanel(drill: drill, run: current,
                                       previousRound: round > 0 ? run.round(round - 1) : nil, previousRoundNumber: round,
                                       students: roster, sessionDate: session?.startTime ?? Date(),
                                       focusZone: { student, zone in focus = Cell(student: student, spot: zone, attempts: false) })
                    }
                }
            }
            Divider()
            footer(current, roster: roster)
        }
        .frame(minWidth: drill.courtLayout != nil ? 1100 : 760,
               idealWidth: 220 + CGFloat(drill.spotCount) * (twoNumbers ? 120 : 76) + 200 + (drill.courtLayout != nil ? 400 : 0),
               minHeight: 520)
        .sheet(isPresented: $settingUp) {
            ShootingSetupSheet(setup: run.setup, locked: run.hasResults) { setup in
                write(tr("Change Setup", "修改设置")) { r in r.setup = setup }
                setup.remember()
            }
        }
        .onAppear { focus = roster.first.map { Cell(student: $0.id, spot: 0, attempts: false) } }
    }

    // MARK: Header and footer

    private func header(_ run: ShootingRun) -> some View {
        HStack(spacing: 12) {
            Image(systemName: drill.symbol).font(.title2).foregroundStyle(.secondary)
            VStack(alignment: .leading, spacing: 2) {
                Text(drill.title(chinese: zh)).font(.headline)
                Text(run.setup.summary(chinese: zh)).font(.callout).foregroundStyle(.secondary)
            }
            Spacer()
            Picker(tr("Order", "顺序"), selection: $sortRaw) {
                Text(tr("Roster", "名单")).tag("roster")
                Text(tr("Best First", "成绩高的在前")).tag("best")
                Text(tr("Still to Log First", "未记录的在前")).tag("toLog")
            }
            .fixedSize()
            .help(tr("The order of the athletes", "学员的排列顺序"))
            .accessibilityIdentifier("shooting.sort")
            if run.roundCount > 1 {
                Picker(tr("Round", "轮次"), selection: Binding(get: { round }, set: { roundIndex = $0 })) {
                    ForEach(0..<run.roundCount, id: \.self) { i in Text(tr("Round \(i + 1)", "第 \(i + 1) 轮")).tag(i) }
                }
                .pickerStyle(.segmented)
                .fixedSize()
            }
            Menu {
                Button(tr("New Round", "新一轮")) {
                    var next = 0
                    write(tr("New Round", "新一轮")) { r in next = r.addRound() }
                    roundIndex = next
                }
                .disabled(!run.round(run.roundCount - 1).hasResults)
                if run.roundCount > 1 {
                    Button(tr("Delete Round \(round + 1)", "删除第 \(round + 1) 轮"), role: .destructive) {
                        let i = round
                        write(tr("Delete Round", "删除轮次")) { r in r.removeRound(i) }
                        roundIndex = nil
                    }
                }
            } label: {
                Label(tr("Rounds", "轮次"), systemImage: "repeat")
            }
            .fixedSize()
            .help(tr("Run the drill again in this session; a later round compares with the one before", "这节课再练一轮；后一轮与前一轮比较"))
            Button(tr("Setup…", "设置…")) { settingUp = true }
                .help(run.hasResults ? tr("The setup is fixed once results are in", "有成绩后设置不能更改") : tr("How the drill is scored", "计分方式"))
            Button(tr("Done", "完成")) { dismiss() }.keyboardShortcut(.defaultAction)
        }
        .padding(16)
    }

    private func footer(_ current: ShootingRun, roster: [Student]) -> some View {
        let logged = roster.filter { current.result(for: $0.id) != nil }
        let values = logged.compactMap { current.result(for: $0.id)?.value }
        let avg = values.isEmpty ? nil : values.reduce(0, +) / Double(values.count)
        return HStack(spacing: 16) {
            Text(tr("Logged \(logged.count) of \(roster.count)", "已记录 \(logged.count)/\(roster.count)")).monospacedDigit()
            if let avg {
                Text(tr("Group \(ShootingResult.text(avg, mode: current.setup.mode, chinese: false))",
                        "全组 \(ShootingResult.text(avg, mode: current.setup.mode, chinese: true))"))
                    .monospacedDigit()
            }
            Spacer()
            Text(tr("Type a number · Return or Tab moves on · ⌫ then Return clears", "输入数字 · 回车或 Tab 到下一格 · 删除后回车清空"))
                .foregroundStyle(.tertiary)
        }
        .font(.callout)
        .foregroundStyle(.secondary)
        .padding(.horizontal, 16).padding(.vertical, 10)
    }

    // MARK: Grid

    /// The roster in the order chosen (SHT-004): best result first, or those
    /// still to log first; ties stay in name order.
    private func ordered(_ roster: [Student], _ current: ShootingRun) -> [Student] {
        switch sortRaw {
        case "best":
            return roster.enumerated().sorted { a, b in
                let va = current.result(for: a.element.id)?.value ?? -1, vb = current.result(for: b.element.id)?.value ?? -1
                return va != vb ? va > vb : a.offset < b.offset
            }.map(\.element)
        case "toLog":
            return roster.filter { current.result(for: $0.id) == nil } + roster.filter { current.result(for: $0.id) != nil }
        default:
            return roster
        }
    }

    private func grid(_ unordered: [Student], current: ShootingRun, run: ShootingRun) -> some View {
        let roster = ordered(unordered, current)
        let previous = round > 0 ? run.round(round - 1) : nil
        return Grid(alignment: .leading, horizontalSpacing: 10, verticalSpacing: 6) {
            GridRow {
                Text(tr("Athlete", "学员")).gridColumnAlignment(.leading)
                ForEach(0..<drill.spotCount, id: \.self) { spot in
                    Text(drill.spotShort(spot, chinese: zh)).frame(width: twoNumbers ? 110 : 66)
                        .help(drill.spotName(spot, chinese: zh))
                }
                Text(tr("Result", "成绩")).frame(width: 80, alignment: .trailing)
                Text(previous == nil ? tr("Last time", "上次") : tr("Round \(round)", "第 \(round) 轮")).frame(width: 90, alignment: .trailing)
            }
            .font(.caption.weight(.semibold))
            .foregroundStyle(.secondary)
            Divider()
            ForEach(roster) { student in
                GridRow {
                    HStack(spacing: 8) {
                        AthleteAvatar(student: student, size: 22)
                        Text(student.primaryDisplayName).lineLimit(1)
                    }
                    .frame(minWidth: 160, alignment: .leading)
                    ForEach(0..<drill.spotCount, id: \.self) { spot in
                        cell(student.id, spot: spot, current: current)
                    }
                    Text(current.result(for: student.id)?.text ?? "—")
                        .monospacedDigit().frame(width: 80, alignment: .trailing)
                    Text(compare(student.id, previous: previous))
                        .monospacedDigit().foregroundStyle(.secondary).frame(width: 90, alignment: .trailing)
                }
            }
        }
    }

    @ViewBuilder
    private func cell(_ student: UUID, spot: Int, current: ShootingRun) -> some View {
        if twoNumbers {
            HStack(spacing: 4) {
                NumberCell(value: current.makes(student, spot: spot), focus: $focus,
                           cell: Cell(student: student, spot: spot, attempts: false)) { v in
                    set(v, student: student, spot: spot, attempts: false)
                }
                Text("/").foregroundStyle(.tertiary)
                NumberCell(value: current.attempts(student, spot: spot), focus: $focus,
                           cell: Cell(student: student, spot: spot, attempts: true)) { v in
                    set(v, student: student, spot: spot, attempts: true)
                }
            }
            .frame(width: 110)
        } else {
            NumberCell(value: current.logged(student, spot: spot), focus: $focus,
                       cell: Cell(student: student, spot: spot, attempts: false)) { v in
                set(v, student: student, spot: spot, attempts: false)
            }
            .frame(width: 66)
        }
    }

    /// Against the round before (or the athlete's last result in this test).
    private func compare(_ student: UUID, previous: ShootingRun?) -> String {
        if let previous { return previous.result(for: student)?.text ?? "—" }
        guard let session else { return "—" }
        return ShootingHistory.previous(student, setup: run.setup, before: session.startTime, sessions: data.sessionEvents)?.text ?? "—"
    }

    // MARK: Writes

    private func set(_ value: Int?, student: UUID, spot: Int, attempts: Bool) {
        let r = round
        // Made of N: never more makes than shots.
        let limit: Int? = run.setup.mode == .attempts && !attempts ? run.setup.shots : nil
        let v: Int? = value.map { typed in limit.map { min(typed, $0) } ?? typed }
        write(tr("Log", "记录")) { whole in
            var one = whole.round(r)
            if attempts { one.setAttempts(v, for: student, spot: spot) } else { one.setLogged(v, for: student, spot: spot) }
            whole.setRound(r, entries: one.entries)
        }
        advance(from: Cell(student: student, spot: spot, attempts: attempts))
    }

    /// Return / Tab: the next cell, row by row.
    private func advance(from cell: Cell) {
        let ids = roster.map(\.id)
        if twoNumbers, !cell.attempts { focus = Cell(student: cell.student, spot: cell.spot, attempts: true); return }
        if cell.spot + 1 < drill.spotCount { focus = Cell(student: cell.student, spot: cell.spot + 1, attempts: false); return }
        if let i = ids.firstIndex(of: cell.student), i + 1 < ids.count {
            focus = Cell(student: ids[i + 1], spot: 0, attempts: false)
        } else {
            focus = nil
        }
    }

    private func write(_ action: String, _ body: (inout ShootingRun) -> Void) {
        guard let session else { return }
        var runs = session.curriculum.shooting
        let before = runs
        var run = runs.first { $0.setup.drill == drill } ?? ShootingRun(setup: .remembered(drill))
        body(&run)
        if let i = runs.firstIndex(where: { $0.setup.drill == drill }) { runs[i] = run } else { runs.append(run) }
        guard runs != before else { return }
        data.setSessionShooting(sessionId: sessionId, runs: runs)
        let id = sessionId
        undoManager?.registerUndo(withTarget: data) { dm in dm.setSessionShooting(sessionId: id, runs: before) }
        undoManager?.setActionName(action)
    }
}

/// One number: shows the stored value, takes typing, writes on Return or when
/// the focus leaves (an emptied cell clears its number).
private struct NumberCell: View {
    let value: Int?
    var focus: FocusState<ShootingStation.Cell?>.Binding
    let cell: ShootingStation.Cell
    let commit: (Int?) -> Void
    @State private var text = ""

    var body: some View {
        TextField("", text: $text)
            .textFieldStyle(.roundedBorder)
            .multilineTextAlignment(.center)
            .monospacedDigit()
            .focused(focus, equals: cell)
            .onAppear { text = value.map(String.init) ?? "" }
            .onChange(of: value) { _, new in if focus.wrappedValue != cell { text = new.map(String.init) ?? "" } }
            .onSubmit { send() }
            .onChange(of: focus.wrappedValue) { old, new in
                if old == cell, new != cell { send(advance: false) }
            }
    }

    private func send(advance: Bool = true) {
        let trimmed = text.trimmingCharacters(in: .whitespaces)
        let new = Int(trimmed).map { max(0, $0) }
        if trimmed.isEmpty || new != nil {
            if new != value { commit(new) }
        } else {
            text = value.map(String.init) ?? ""
        }
    }
}

/// The per-spot clock of a drill scored as makes in a time: pick the spot,
/// Start / Stop, Reset; a sound at zero.
struct SpotClock: View {
    let seconds: Int
    let spots: [String]
    @State private var spot = 0
    @State private var left: Int = 0
    @State private var running = false
    @State private var ticker: Task<Void, Never>?

    var body: some View {
        HStack(spacing: 12) {
            if spots.count > 1 {
                Picker(tr("Spot", "点位"), selection: $spot) {
                    ForEach(spots.indices, id: \.self) { Text(spots[$0]).tag($0) }
                }
                .fixedSize()
            }
            Text(String(format: "%d:%02d", left / 60, left % 60))
                .font(.system(size: 26, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(left == 0 && !running ? Color.secondary : (left <= 5 ? Color.orange : Color.primary))
            Button(running ? tr("Stop", "停止") : tr("Start", "开始")) { running ? stop() : start() }
            Button(tr("Reset", "重置")) { stop(); left = seconds }
            Spacer()
        }
        .onAppear { left = seconds }
        .onChange(of: spot) { _, _ in stop(); left = seconds }
        .onDisappear { stop() }
    }

    private func start() {
        if left == 0 { left = seconds }
        running = true
        ticker = Task { @MainActor in
            while !Task.isCancelled, left > 0 {
                try? await Task.sleep(for: .seconds(1))
                guard !Task.isCancelled else { return }
                left -= 1
            }
            if left == 0 { NSSound(named: "Glass")?.play() }
            running = false
        }
    }

    private func stop() {
        ticker?.cancel(); ticker = nil
        running = false
    }
}

/// How the drill is scored this time (SHT-008): the mode, shots or seconds a
/// spot, the twos' range, how far to dribble. Fixed once results are in.
struct ShootingSetupSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State var setup: ShootingSetup
    let locked: Bool
    let onSave: (ShootingSetup) -> Void
    private var zh: Bool { LocalizationManager.shared.currentLanguage == .chinese }

    var body: some View {
        VStack(spacing: 0) {
            Form {
                Section {
                    Text(setup.summary(chinese: zh)).foregroundStyle(.secondary)
                }
                Picker(tr("Scoring", "计分方式"), selection: $setup.mode) {
                    ForEach(ShootingMode.choices(for: setup.drill), id: \.self) { m in
                        Text(m.title(chinese: zh, drill: setup.drill)).tag(m)
                    }
                }
                Text(setup.mode.explanation(chinese: zh, perSpot: setup.drill.spotCount > 1))
                    .font(.callout).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                if setup.mode == .timed {
                    Stepper(value: $setup.seconds, in: 5...1200, step: setup.seconds < 60 ? 5 : 15) {
                        LabeledContent(tr("Time", "时间"), value: ShootingSetup.time(setup.seconds, chinese: zh))
                    }
                } else if setup.mode != .chart {
                    Stepper(value: $setup.shots, in: 1...500) {
                        LabeledContent(setup.mode == .target ? tr("Makes to reach", "目标命中") : tr("Shots", "出手"),
                                       value: "\(setup.shots)")
                    }
                }
                if setup.drill == .twos {
                    Picker(tr("Range", "距离"), selection: $setup.range) {
                        ForEach(TwosRange.allCases, id: \.self) { r in Text(r.title(chinese: zh)).tag(Optional(r)) }
                    }
                }
                if setup.drill == .dribbleShoot {
                    Picker(tr("Dribble to", "运球到"), selection: $setup.court) {
                        ForEach(CourtLength.allCases, id: \.self) { c in Text(c.title(chinese: zh)).tag(Optional(c)) }
                    }
                }
            }
            .formStyle(.grouped)
            .disabled(locked)
            Divider()
            HStack {
                if locked {
                    Text(tr("The setup is fixed once results are in.", "有成绩后设置不能更改。")).font(.callout).foregroundStyle(.secondary)
                }
                Spacer()
                Button(tr("Cancel", "取消"), role: .cancel) { dismiss() }.keyboardShortcut(.cancelAction)
                Button(tr("Save", "保存")) { onSave(setup); dismiss() }
                    .keyboardShortcut(.defaultAction)
                    .disabled(locked)
            }
            .padding(14)
        }
        .frame(width: 460, height: 440)
    }
}
