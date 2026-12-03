import SwiftUI

// MARK: - The class page's SCHEDULE card (4 Dec 2026, Luther's class-page audit)
//
// "A place to visit and interact with frequently." What a coach opens a class
// for most is its next session, and the page had no way to it (the Sessions
// number in the header was a hidden button to a list starting a year back).
// This card: the next session (one tap), how many are ahead and until when,
// and MORE WEEKS when the calendar is running out — a class made without an
// end date got twelve weeks and nothing said they were ending; a class on the
// Guide needs 80 held sessions and was only told "the phase needs N more".
// A class with its own phases adds sessions by planning its next cycle (the
// button under its phases), so it gets no second way here.
struct ClassScheduleCard: View {
    @EnvironmentObject private var dataManager: DataManager
    let program: Program
    var onAllSessions: () -> Void

    @State private var message: String?
    @State private var addingOne = false

    private var zh: Bool { LocalizationManager.shared.currentLanguage == .chinese }
    private var followsGuide: Bool { program.skillTargets?.guide != nil }
    private var hasPhases: Bool { dataManager.microCycles.contains { $0.programId == program.id } }
    /// More weeks from here: the class has weekdays, and no phases of its own
    /// to plan a cycle with.
    private var canExtend: Bool { !program.recurringDays.isEmpty && (followsGuide || !hasPhases) }

    var body: some View {
        let summary = ClassSchedule.summary(programId: program.id, sessions: dataManager.sessionEvents)
        let needed = followsGuide ? dataManager.guideSessionsNeeded(programId: program.id) : 0
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(zh ? "日程" : "SCHEDULE")
                    .font(.caption.weight(.bold)).monospaced().foregroundStyle(.tertiary)
                Spacer()
                Button(action: onAllSessions) {
                    HStack(spacing: 3) {
                        Text(zh ? "全部课程" : "All sessions")
                        Image(systemName: "chevron.right").font(.caption2.weight(.semibold))
                    }
                    .font(.caption.weight(.semibold))
                }
                .buttonStyle(.plain)
                .foregroundStyle(Color.accentColor)
                .accessibilityIdentifier("program.schedule.all")
            }

            if let next = summary.next {
                NavigationLink(destination: FlightySessionPageView(session: next, accessMode: .architect)) {
                    nextRow(next)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("program.schedule.next")
            } else {
                Label(zh ? "日历上没有接下来的课" : "No sessions ahead on the calendar", systemImage: "calendar.badge.exclamationmark")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.orange)
                    .accessibilityIdentifier("program.schedule.none")
            }

            if let last = summary.last {
                let soon = last.timeIntervalSinceNow < 21 * 86_400 && canExtend
                Text(zh ? "接下来 \(summary.upcoming) 节 · 排到 \(day(last))"
                        : "\(summary.upcoming) ahead · scheduled through \(day(last))")
                    .font(.footnote)
                    .foregroundStyle(soon ? Color.orange : Color.secondary)
                    .accessibilityIdentifier("program.schedule.through")
            }

            if canExtend {
                if needed > 0 {
                    let perWeek = max(1, program.recurringDays.count)
                    let weeks = Int((Double(needed) / Double(perWeek)).rounded(.up))
                    Text(zh ? "训练指南剩下的阶段还需要 \(needed) 节课（约 \(weeks) 周）。"
                            : "The Guide's remaining phases need \(needed) more sessions (about \(weeks) weeks).")
                        .font(.footnote).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                HStack(spacing: 8) {
                    if needed > 0 {
                        Button { add(sessions: needed) } label: {
                            Label(zh ? "添加这 \(needed) 节" : "Add the \(needed)", systemImage: "calendar.badge.plus")
                        }
                        .buttonStyle(.borderedProminent)
                        .accessibilityIdentifier("program.schedule.addGuide")
                    }
                    Menu {
                        ForEach([4, 8, 12], id: \.self) { n in
                            Button(zh ? "\(n) 周" : "\(n) weeks") { add(weeks: n) }
                        }
                        Divider()
                        Button(zh ? "只加一节…" : "One session…") { addingOne = true }
                    } label: {
                        Label(zh ? "加几周" : "Add weeks", systemImage: "plus")
                    }
                    .buttonStyle(.bordered)
                    .accessibilityIdentifier("program.schedule.addWeeks")
                }
                .font(.caption.weight(.semibold))
                .controlSize(.small)
            } else if program.recurringDays.isEmpty, summary.next == nil {
                Text(SessionPrivacy.isPrivate(program)
                     ? (zh ? "私教课一节一节约：在日历里或学员的合同里添加。" : "Private lessons are booked one at a time, from the calendar or the client's contract.")
                     : (zh ? "这个班没有固定上课日：在日历里添加课程。" : "This class has no fixed day: add its sessions from the calendar."))
                    .font(.footnote).foregroundStyle(.secondary)
            }

            if let message {
                Label(message, systemImage: "checkmark.circle.fill")
                    .font(.caption).foregroundStyle(.green)
                    .accessibilityIdentifier("program.schedule.message")
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .filmGlass(.regular, in: .rect(cornerRadius: 16))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("program.schedule")
        .sheet(isPresented: $addingOne) {
            AddClassSessionSheet(program: program).environmentObject(dataManager)
        }
    }

    private func nextRow(_ session: SessionEvent) -> some View {
        let live = session.status == .inProgress || session.startTime <= Date()
        return HStack(spacing: 12) {
            VStack(spacing: 0) {
                Text(session.startTime.formatted(.dateTime.month(.abbreviated)).uppercased())
                    .font(.caption2.weight(.bold)).foregroundStyle(Color.accentColor)
                Text(session.startTime.formatted(.dateTime.day()))
                    .font(.title3.weight(.bold).monospacedDigit())
            }
            .frame(width: 46, height: 46)
            .background(Color.accentColor.opacity(0.12), in: .rect(cornerRadius: 10))

            VStack(alignment: .leading, spacing: 2) {
                Text(live ? (zh ? "正在上课" : "On now")
                          : (zh ? "下一节 · " : "Next · ") + session.startTime.formatted(.dateTime.weekday(.wide).hour().minute()))
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(live ? Color.green : Color.primary)
                Text(planLine(session))
                    .font(.caption)
                    .foregroundStyle(session.curriculum.totalDrillCount == 0 ? Color.orange : Color.secondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 4)
            Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(.tertiary)
        }
        .padding(10)
        .background(.quaternary, in: .rect(cornerRadius: 12))
        .contentShape(Rectangle())
    }

    /// What the session is, in one line: its place in the Guide, else its
    /// phase, and whether it has a plan.
    private func planLine(_ session: SessionEvent) -> String {
        let count = session.curriculum.totalDrillCount
        if let ref = session.curriculum.guide {
            let total = Guide.shared.ages.sessionsPerPhase
            return zh ? "训练指南 · 第 \(ref.phase) 阶段 · 第 \(ref.session)/\(total) 节"
                      : "Guide · Phase \(ref.phase) · Session \(ref.session) of \(total)"
        }
        let phase = session.microCycleId.flatMap { id in dataManager.microCycles.first { $0.id == id } }?.title
        let plan = count == 0 ? (zh ? "还没有计划" : "No plan yet") : (zh ? "\(count) 个训练" : "\(count) drill\(count == 1 ? "" : "s") planned")
        return [phase, plan].compactMap { $0 }.joined(separator: " · ")
    }

    private func day(_ date: Date) -> String {
        date.formatted(.dateTime.day().month(.abbreviated).year())
    }

    private func add(weeks: Int? = nil, sessions: Int? = nil) {
        let n = dataManager.extendSchedule(programId: program.id, weeks: weeks, sessions: sessions)
        if n > 0 { HapticFeedback.notification(.success) }
        let through = ClassSchedule.summary(programId: program.id, sessions: dataManager.sessionEvents).last
        message = n == 0
            ? (zh ? "没有可添加的日期" : "Nothing to add")
            : (zh ? "已添加 \(n) 节课" + (through.map { " · 排到 \(day($0))" } ?? "")
                  : "Added \(n) session\(n == 1 ? "" : "s")" + (through.map { " · through \(day($0))" } ?? ""))
    }
}

// MARK: - One more session for a class
/// One session added to a class by hand: its day, start and length, opened on
/// the class's own time and length and its next free class day. It replaced
/// "New Session" on the phase page (4 Dec 2026, the audit): that sheet asked
/// for a title no screen showed, offered Team Practice and Game as types (a
/// class's session made with either was never charged), opened on 18:30 today
/// whatever the class's time, and carried a second, older drill picker. The
/// plan is made on the session itself; the phase comes from the date.
struct AddClassSessionSheet: View {
    @EnvironmentObject private var dataManager: DataManager
    @Environment(\.dismiss) private var dismiss
    let program: Program
    /// Open on a day inside this phase, when there is one ahead.
    var phase: MicroCycle? = nil

    @State private var day = Date()
    @State private var time = Date()
    @State private var minutes = 90
    @State private var loaded = false

    private var zh: Bool { LocalizationManager.shared.currentLanguage == .chinese }
    private var start: Date { EditSessionDetailsView.moved(time, to: day) }
    private var taken: Bool {
        dataManager.sessionEvents.contains {
            $0.programId == program.id && !SessionLifecycle.didNotHappen($0) && abs($0.startTime.timeIntervalSince(start)) < 60
        }
    }
    /// The phase the session will be filed in: the one whose dates hold it.
    private var landsIn: MicroCycle? {
        dataManager.microCycles.first { p in
            guard p.programId == program.id, let a = p.startDate, let b = p.endDate else { return false }
            return SessionIntegrity.phaseWindow(start: a, end: b, contains: start, calendar: .current)
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    DatePicker(zh ? "日期" : "Date", selection: $day, displayedComponents: .date)
                    DatePicker(zh ? "开始" : "Starts", selection: $time, displayedComponents: .hourAndMinute)
                    Stepper(value: $minutes, in: 15...240, step: 15) {
                        HStack {
                            Text(zh ? "时长" : "Length")
                            Spacer()
                            Text(zh ? "\(minutes) 分钟" : "\(minutes) min").foregroundStyle(.secondary).monospacedDigit()
                        }
                    }
                } footer: {
                    VStack(alignment: .leading, spacing: 4) {
                        if taken {
                            Text(zh ? "这个班在这个时间已经有一节课。" : "The class already has a session at that time.")
                                .foregroundStyle(.orange)
                        } else if start <= Date() {
                            Text(zh ? "这个时间已经过去：这节课会作为已上的课记录，考勤照常计费。"
                                    : "That time has passed: the session is recorded as one already held, and its attendance is charged as usual.")
                                .foregroundStyle(.orange)
                        }
                        if let phase = landsIn {
                            Text((zh ? "会归入阶段：" : "It is filed in the phase: ") + phase.title)
                        } else if dataManager.microCycles.contains(where: { $0.programId == program.id }) {
                            Text(zh ? "这一天不在任何阶段的日期内，不归入阶段。" : "That day is outside every phase's dates, so it is filed in none.")
                        }
                        Text(zh ? "场地和学员取自训练班；计划在这节课里安排。" : "Venue and athletes come from the class; plan it on the session itself.")
                    }
                }
            }
            .navigationTitle(zh ? "添加一节课" : "Add a Session")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(zh ? "取消" : "Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(zh ? "添加" : "Add") { add() }
                        .disabled(taken)
                        .accessibilityIdentifier("classSession.add")
                }
            }
            .onAppear(perform: load)
        }
    }

    private func load() {
        guard !loaded else { return }
        loaded = true
        let cal = Calendar.current
        let now = Date()
        minutes = max(15, program.defaultSessionDurationMinutes)
        let t = program.defaultSessionTime.map { cal.dateComponents([.hour, .minute], from: $0) }
        let hour = t?.hour ?? 18, minute = t?.minute ?? 30
        time = cal.date(bySettingHour: hour, minute: minute, second: 0, of: now) ?? now
        let from = max(cal.startOfDay(for: phase?.startDate ?? now), cal.startOfDay(for: now))
        let mine = dataManager.sessionEvents.filter { $0.programId == program.id }
        let next = ClassSchedule.newStarts(weekdays: program.recurringDays, hour: hour, minute: minute, count: 1, from: from,
                                           taken: Set(mine.map { cal.startOfDay(for: $0.startTime) }), now: now, calendar: cal).first
        day = next ?? from
    }

    private func add() {
        dataManager.createSession(SessionCreation.Intent(
            group: .program(program.id), start: start, durationMinutes: minutes,
            createdByCoachId: program.coachId ?? dataManager.loggedInCoachId))
        dataManager.guideFollowsScheduleChange(programId: program.id)
        HapticFeedback.notification(.success)
        dismiss()
    }
}
