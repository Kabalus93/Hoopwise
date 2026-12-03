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
                    } label: {
                        Label(zh ? "加几周" : "Add weeks", systemImage: "plus")
                    }
                    .buttonStyle(.bordered)
                    .accessibilityIdentifier("program.schedule.addWeeks")
                }
                .font(.caption.weight(.semibold))
                .controlSize(.small)
            } else if program.recurringDays.isEmpty, summary.next == nil {
                Text(zh ? "这个班没有固定上课日：在日历里添加课程。" : "This class has no fixed day: add its sessions from the calendar.")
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
