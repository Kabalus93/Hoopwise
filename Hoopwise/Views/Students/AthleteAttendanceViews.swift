import SwiftUI

// MARK: - The shared pieces of an athlete's attendance
//
// Used by the Attendance History page and the contract page (ContractViews).
// Every mark goes through `setStudentAttendanceState` — the same writer the
// session roster uses, so the one redemption authority charges or not — and
// the control is the roster's own (Excused · — · Present).

/// Attended · Excused · Absent · Not marked, and the rate.
struct AthleteAttendanceSummary: View {
    let totals: AthleteAttendance.Totals
    private var isChinese: Bool { LocalizationManager.shared.currentLanguage == .chinese }

    var body: some View {
        VStack(spacing: 10) {
            HStack(spacing: 0) {
                tile(totals.present, isChinese ? "出席" : "Attended", .green)
                tile(totals.excused, isChinese ? "请假" : "Excused", .orange)
                tile(totals.absent, isChinese ? "缺席" : "Absent", .red)
                tile(totals.notMarked, isChinese ? "未记录" : "Not marked",
                     totals.notMarked > 0 ? .orange : .secondary)
            }
            if let rate = totals.rate {
                HStack(spacing: 6) {
                    Text(isChinese ? "出勤率" : "Attendance rate")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text("\(rate)%")
                        .font(.caption.weight(.bold))
                        .monospacedDigit()
                    Text(isChinese ? "· 已记录的课" : "· of sessions marked")
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                }
            }
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("attendance.summary")
    }

    private func tile(_ value: Int, _ label: String, _ color: Color) -> some View {
        VStack(spacing: 2) {
            Text("\(value)")
                .font(.system(.title2, design: .rounded).weight(.bold))
                .monospacedDigit()
                .foregroundStyle(value == 0 ? Color.secondary : color)
            Text(label)
                .font(.caption2)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity)
    }
}

/// One session: when, which class, the mark in words, and the control.
struct AthleteAttendanceRow: View {
    let entry: AthleteAttendance.Entry
    let className: String
    /// The session took one of the athlete's prepaid sessions.
    var isCharged = false
    var onChange: (AttendanceMark) -> Void
    var onRefund: (() -> Void)? = nil
    var onOpen: (() -> Void)? = nil

    private var isChinese: Bool { LocalizationManager.shared.currentLanguage == .chinese }

    var body: some View {
        HStack(spacing: 12) {
            // A tap on the words opens the session; not a Button, whose
            // tint would draw the row in the link colour.
            HStack(spacing: 12) {
                    VStack(spacing: 0) {
                        Text(entry.session.startTime.formatted(.dateTime.month(.abbreviated)))
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(.secondary)
                        Text("\(Calendar.current.component(.day, from: entry.session.startTime))")
                            .font(.title3.weight(.bold))
                            .monospacedDigit()
                            .foregroundStyle(.primary)
                    }
                    .frame(width: 38)
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 6) {
                            Text(className)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.primary)
                                .lineLimit(1)
                            // A bonus session is never charged — say so where it is listed.
                            if entry.session.curriculum.bonus { BonusBadge() }
                        }
                        Text(when)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                        status
                    }
                    Spacer(minLength: 4)
            }
            .contentShape(Rectangle())
            .onTapGesture { onOpen?() }

            AttendanceMarkControl(mark: entry.mark, onChange: onChange)
        }
        .padding(.vertical, 2)
        .contextMenu {
            AttendanceMarkMenu(mark: entry.mark, onChange: onChange)
            if isCharged, let onRefund {
                Divider()
                Button(role: .destructive, action: onRefund) {
                    Label(isChinese ? "退回该课时" : "Return the session to the balance",
                          systemImage: "arrow.uturn.backward")
                }
            }
        }
        .accessibilityIdentifier("attendance.row")
    }

    private var when: String {
        var parts = [entry.session.startTime.formatted(.dateTime.weekday(.abbreviated)),
                     entry.session.startTime.formatted(date: .omitted, time: .shortened)]
        if let location = entry.session.location, !location.isEmpty { parts.append(location) }
        return parts.joined(separator: " · ")
    }

    private var status: some View {
        HStack(spacing: 4) {
            Text(entry.mark.label(isChinese: isChinese))
                .foregroundStyle(entry.mark.tint)
                .fontWeight(.semibold)
                .fixedSize()
            if entry.isInferred {
                Text(isChinese ? "· 点名时未到" : "· not marked at roll call")
                    .foregroundStyle(.secondary)
            }
            if isCharged {
                // The word goes first when the row is narrow — Refund
                // already says the session was charged.
                ViewThatFits(in: .horizontal) {
                    Text(isChinese ? "· 已扣课时" : "· charged").fixedSize()
                    Text("·")
                }
                .foregroundStyle(.secondary)
                if let onRefund {
                    Button(isChinese ? "退回" : "Refund", action: onRefund)
                        .buttonStyle(.borderless)
                        .font(.caption2.weight(.semibold))
                        .fixedSize()
                        .accessibilityIdentifier("attendance.refund")
                }
            }
        }
        .font(.caption2)
        .lineLimit(1)
    }
}

/// The entries as month sections, with the shared row. Writes go straight to
/// the store.
struct AthleteAttendanceSections: View {
    @EnvironmentObject var dataManager: DataManager
    let studentId: UUID
    let entries: [AthleteAttendance.Entry]
    /// The contract whose charges are shown (a group balance); nil shows any.
    var chargedTo: Contract? = nil
    var onOpen: ((SessionEvent) -> Void)? = nil

    private var isChinese: Bool { LocalizationManager.shared.currentLanguage == .chinese }

    private var months: [(start: Date, entries: [AthleteAttendance.Entry])] {
        let calendar = Calendar.current
        let grouped = Dictionary(grouping: entries) {
            calendar.dateInterval(of: .month, for: $0.session.startTime)?.start ?? $0.session.startTime
        }
        return grouped.keys.sorted(by: >).map { ($0, grouped[$0] ?? []) }
    }

    var body: some View {
        ForEach(months, id: \.start) { month in
            Section {
                ForEach(month.entries) { entry in
                    AthleteAttendanceRow(
                        entry: entry,
                        className: className(of: entry.session),
                        isCharged: isCharged(entry.session),
                        onChange: { mark(entry.session, $0) },
                        onRefund: isCharged(entry.session) ? { refund(entry.session) } : nil,
                        onOpen: onOpen.map { open in { open(entry.session) } })
                }
            } header: {
                Text(monthTitle(month.start, entries: month.entries))
            }
        }
    }

    private func className(of session: SessionEvent) -> String {
        if let pid = session.programId, let program = dataManager.programs.first(where: { $0.id == pid }) {
            return program.resolvedDisplayName(in: dataManager.programs)
        }
        return session.title
    }

    private func isCharged(_ session: SessionEvent) -> Bool {
        if let contract = chargedTo {
            guard contract.hasSessionBalance else { return false }
            return dataManager.storedContract(contract).bundleSessionIds.contains(session.id)
        }
        // Any contract — but a no-balance group contract's list is legacy, not a charge.
        return dataManager.contracts.contains {
            $0.studentId == studentId && $0.hasSessionBalance && $0.bundleSessionIds.contains(session.id)
        }
    }

    private func mark(_ session: SessionEvent, _ mark: AttendanceMark) {
        dataManager.setStudentAttendanceState(sessionId: session.id, studentId: studentId, state: mark.triState)
    }

    private func refund(_ session: SessionEvent) {
        dataManager.refundAndRemember(sessionId: session.id, studentId: studentId)
    }

    private func monthTitle(_ start: Date, entries: [AthleteAttendance.Entry]) -> String {
        let month = start.formatted(.dateTime.year().month(.wide))
        let present = entries.filter { $0.mark == .present }.count
        return isChinese ? "\(month) · 出席 \(present)/\(entries.count)" : "\(month) · \(present) of \(entries.count) attended"
    }
}
