import SwiftUI

/// The coach's own tracked drill (LEDGER PLN-035, SHT-014): athletes by the
/// drill's spots (or one value each), typed and moved through with Return /
/// Tab; a time to finish takes tenths, and the stopwatch drops each stopped
/// time into the next athlete's cell. Rounds as in the shooting station. The
/// run keeps the definition it was taken with; every change is written
/// through setSessionTracking and is one undo step.
struct TrackedStation: View {
    @EnvironmentObject private var data: DataManager
    @Environment(\.dismiss) private var dismiss
    @Environment(\.undoManager) private var undoManager
    let sessionId: UUID
    let drill: DrillItem

    @State private var roundIndex: Int?
    @State private var watchStart: Date?
    @State private var now = Date()
    @FocusState private var focus: ShootingStation.Cell?

    private var zh: Bool { LocalizationManager.shared.currentLanguage == .chinese }
    private var session: SessionEvent? { data.sessionEvents.first { $0.id == sessionId } }
    private var run: TrackedRun? {
        session?.curriculum.tracked.first { $0.drillId == drill.id }
            ?? drill.tracking.map { TrackedRun(drillId: drill.id, definition: $0) }
    }
    private func round(_ run: TrackedRun) -> Int { min(roundIndex ?? (run.roundCount - 1), run.roundCount - 1) }

    private var roster: [Student] {
        guard let session else { return [] }
        let ids = SessionRoster.ids(of: session, programs: data.programs)
        let listed = data.students.filter { ids.contains($0.id) }
        let present = listed.filter { session.actualAttendeeIds.contains($0.id) }
        return (present.isEmpty ? listed : present)
            .sorted { $0.primaryDisplayName.localizedStandardCompare($1.primaryDisplayName) == .orderedAscending }
    }

    var body: some View {
        if let run {
            let r = round(run)
            let current = run.round(r)
            let def = run.definition
            VStack(spacing: 0) {
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(drill.localizedName).font(.headline)
                        Text(def.summary(chinese: zh)).font(.callout).foregroundStyle(.secondary)
                    }
                    Spacer()
                    if run.roundCount > 1 {
                        Picker(tr("Round", "轮次"), selection: Binding(get: { r }, set: { roundIndex = $0 })) {
                            ForEach(0..<run.roundCount, id: \.self) { i in Text(tr("Round \(i + 1)", "第 \(i + 1) 轮")).tag(i) }
                        }
                        .pickerStyle(.segmented).fixedSize()
                    }
                    Button(tr("New Round", "新一轮")) {
                        var next = 0
                        write(tr("New Round", "新一轮")) { $0 = $0 ?? TrackedRun(drillId: drill.id, definition: def); next = $0!.addRound() }
                        roundIndex = next
                    }
                    .disabled(!run.round(run.roundCount - 1).hasResults)
                    Button(tr("Done", "完成")) { dismiss() }.keyboardShortcut(.defaultAction)
                }
                .padding(16)
                Divider()
                if def.measure == .timeToFinish { stopwatch }
                ScrollView([.vertical, .horizontal]) {
                    Grid(alignment: .leading, horizontalSpacing: 10, verticalSpacing: 6) {
                        GridRow {
                            Text(tr("Athlete", "学员"))
                            ForEach(0..<def.spotCount, id: \.self) { i in
                                Text(def.spotCount > 1 ? def.spotName(i, chinese: zh) : def.unitWord(chinese: zh).capitalized)
                                    .frame(width: 80)
                            }
                            Text(tr("Result", "成绩")).frame(width: 90, alignment: .trailing)
                        }
                        .font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                        Divider()
                        ForEach(roster) { student in
                            GridRow {
                                HStack(spacing: 8) {
                                    AthleteAvatar(student: student, size: 22)
                                    Text(student.primaryDisplayName).lineLimit(1)
                                }
                                .frame(minWidth: 160, alignment: .leading)
                                ForEach(0..<def.spotCount, id: \.self) { spot in
                                    DecimalCell(value: current.value(for: student.id, spot: spot), focus: $focus,
                                                cell: .init(student: student.id, spot: spot, attempts: false),
                                                format: { def.entryText($0) }) { v in
                                        set(v, student: student.id, spot: spot, round: r, def: def)
                                    }
                                    .frame(width: 80)
                                }
                                Text(current.result(for: student.id).map { def.text($0, chinese: zh) } ?? "—")
                                    .monospacedDigit().frame(width: 90, alignment: .trailing)
                            }
                        }
                    }
                    .padding(16)
                }
                Divider()
                HStack {
                    let logged = roster.filter { current.result(for: $0.id) != nil }.count
                    Text(tr("Logged \(logged) of \(roster.count)", "已记录 \(logged)/\(roster.count)")).monospacedDigit()
                    Spacer()
                    Text(def.measure == .timeToFinish ? tr("Seconds with tenths, e.g. 14.2", "秒，可带一位小数，如 14.2")
                                                      : tr("Type a number · Return or Tab moves on", "输入数字 · 回车或 Tab 到下一格"))
                        .foregroundStyle(.tertiary)
                }
                .font(.callout).foregroundStyle(.secondary)
                .padding(.horizontal, 16).padding(.vertical, 10)
            }
            .frame(minWidth: 640, minHeight: 480)
            .onAppear { focus = roster.first.map { .init(student: $0.id, spot: 0, attempts: false) } }
        } else {
            ContentUnavailableView(tr("Not a Tracked Drill", "这不是可记录的训练"), systemImage: "chart.bar")
                .frame(width: 420, height: 300)
        }
    }

    /// Start / Stop: the stopped time goes into the focused athlete's cell (or
    /// the first empty one) and the focus moves on.
    private var stopwatch: some View {
        TimelineView(.periodic(from: .now, by: 0.1)) { context in
            HStack(spacing: 12) {
                let elapsed = watchStart.map { context.date.timeIntervalSince($0) } ?? 0
                Text(TrackDefinition.seconds(elapsed))
                    .font(.system(size: 26, weight: .semibold, design: .rounded)).monospacedDigit()
                Button(watchStart == nil ? tr("Start", "开始") : tr("Stop", "停止")) {
                    if let started = watchStart {
                        let time = (Date().timeIntervalSince(started) * 10).rounded() / 10
                        watchStart = nil
                        if let cell = focus ?? firstEmpty() {
                            set(time, student: cell.student, spot: cell.spot, round: run.map(round) ?? 0, def: run!.definition)
                        }
                    } else {
                        watchStart = Date()
                    }
                }
                Text(focus.flatMap { f in data.students.first { $0.id == f.student }?.primaryDisplayName }.map { tr("Next: \($0)", "下一位：\($0)") } ?? "")
                    .foregroundStyle(.secondary)
                Spacer()
            }
            .padding(.horizontal, 16).padding(.vertical, 8)
        }
    }

    private func firstEmpty() -> ShootingStation.Cell? {
        guard let run else { return nil }
        let current = run.round(round(run))
        for s in roster where current.value(for: s.id, spot: 0) == nil { return .init(student: s.id, spot: 0, attempts: false) }
        return nil
    }

    private func set(_ value: Double?, student: UUID, spot: Int, round r: Int, def: TrackDefinition) {
        let v = value.map { min(max(0, $0), Double(def.maxEntry)) }
        write(tr("Log", "记录")) { whole in
            var run = whole ?? TrackedRun(drillId: drill.id, definition: def)
            var one = run.round(r)
            one.set(v, for: student, spot: spot)
            run.setRound(r, entries: one.entries)
            whole = run
        }
        // Next cell, row by row.
        let ids = roster.map(\.id)
        if spot + 1 < def.spotCount { focus = .init(student: student, spot: spot + 1, attempts: false) }
        else if let i = ids.firstIndex(of: student), i + 1 < ids.count { focus = .init(student: ids[i + 1], spot: 0, attempts: false) }
        else { focus = nil }
    }

    private func write(_ action: String, _ body: (inout TrackedRun?) -> Void) {
        guard let session else { return }
        var runs = session.curriculum.tracked
        let before = runs
        var run: TrackedRun? = runs.first { $0.drillId == drill.id }
        body(&run)
        guard let run else { return }
        if let i = runs.firstIndex(where: { $0.drillId == drill.id }) { runs[i] = run } else { runs.append(run) }
        guard runs != before else { return }
        data.setSessionTracking(sessionId: sessionId, runs: runs)
        let id = sessionId
        undoManager?.registerUndo(withTarget: data) { dm in dm.setSessionTracking(sessionId: id, runs: before) }
        undoManager?.setActionName(action)
    }
}

/// A decimal value cell (counts, makes, seconds with tenths).
private struct DecimalCell: View {
    let value: Double?
    var focus: FocusState<ShootingStation.Cell?>.Binding
    let cell: ShootingStation.Cell
    let format: (Double) -> String
    let commit: (Double?) -> Void
    @State private var text = ""

    var body: some View {
        TextField("", text: $text)
            .textFieldStyle(.roundedBorder)
            .multilineTextAlignment(.center)
            .monospacedDigit()
            .focused(focus, equals: cell)
            .onAppear { text = value.map { plain($0) } ?? "" }
            .onChange(of: value) { _, new in if focus.wrappedValue != cell { text = new.map { plain($0) } ?? "" } }
            .onSubmit { send() }
            .onChange(of: focus.wrappedValue) { old, new in if old == cell, new != cell { send() } }
            .help(value.map(format) ?? "")
    }

    private func plain(_ v: Double) -> String { v == v.rounded() ? "\(Int(v))" : String(format: "%.1f", v) }

    private func send() {
        let trimmed = text.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: ".")
        let new = Double(trimmed)
        if trimmed.isEmpty || new != nil {
            if new != value { commit(new) }
        } else {
            text = value.map { plain($0) } ?? ""
        }
    }
}
