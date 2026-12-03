import Foundation

// MARK: - Session lifecycle
//
// THE session state machine, shared by both platforms. iOS's coaching flow
// defined these semantics; they were extracted verbatim from
// FlightySessionPageView so Mac editing enforces the identical rules — same
// inputs, same outputs, one implementation. Platform-only side effects
// (Live Activities, haptics, live-session engine) remain with each platform;
// everything that touches the RECORD lives here.
//
// Data semantics preserved exactly:
//   - skip appends "Skipped: <reason>" to notes
//   - resetToScheduled PRESERVES attendance — only the status flips
//   - complete/cancel change status only (consumption derives from records)
enum SessionLifecycle {

    enum Transition: Equatable {
        case start
        case complete
        case cancel
        case skip(SkipReason)
        case resetToScheduled
        /// System-closed after the 12h grace: the session ended and nobody
        /// completed it. Distinct from a coach's .complete via the notes
        /// marker, so it can be listed, recovered, and reopened. Attendance
        /// stays exactly as it was (usually unmarked — and unmarked is NOT
        /// absent, so auto-close never consumes anyone's bundle).
        case autoClose
    }

    /// THE skip rule (Phase 2.6).
    ///
    /// A skipped session and a cancelled one are the same fact to every
    /// consumer: it did not take place and it will not. The app said so in
    /// exactly two places — the Phase 0 refund and the redemption gate — and
    /// everywhere else asked "did this happen?" by testing `.cancelled`
    /// ALONE. So a session skipped for a holiday still counted as a real one:
    /// it sat in today's list, it could be the next session on the home
    /// screen, and if it had been marked before being skipped its attendance
    /// still weighed on a student's rate — after its money had been refunded.
    ///
    /// Money and statistics have to agree, and they agree here.
    ///
    /// This is NOT a visibility rule. A skipped session stays in the calendar
    /// and in history, carrying its "Skipped: <reason>" note — that record is
    /// the reason the coach can explain the gap later.
    static func didNotHappen(_ session: SessionEvent) -> Bool {
        didNotHappen(session.status)
    }

    static func didNotHappen(_ status: SessionEventStatus) -> Bool {
        status == .cancelled || status == .skipped
    }

    /// AUTO-START (October 2026, Luther): a scheduled session starts by itself
    /// once its start time arrives, while it has not yet ended, unless it was
    /// skipped or cancelled. Status only — nothing about attendance. There is
    /// no auto-complete: that stays the coach's Complete Session, or the
    /// marked auto-close 12 hours after the end.
    static func shouldAutoStart(_ session: SessionEvent, at now: Date) -> Bool {
        session.status == .scheduled
            && session.startTime <= now && now < session.endTime
            && !didNotHappen(session)
    }

    /// Stable machine-readable marker `autoClose` appends to notes —
    /// the same mechanism as "Skipped: …". Never localized: detection
    /// depends on the prefix.
    static let autoCloseMarkerPrefix = "Auto-closed: "

    /// Whether this session was closed by the system rather than the coach.
    static func wasAutoClosed(_ session: SessionEvent) -> Bool {
        session.status == .completed
            && session.notes?.contains(autoCloseMarkerPrefix) == true
    }

    /// Strips the auto-close marker line — used by reopen, so a session the
    /// coach takes back does not keep claiming it was system-closed.
    static func strippingAutoCloseMarker(_ notes: String?) -> String? {
        guard let notes else { return nil }
        let kept = notes.split(separator: "\n", omittingEmptySubsequences: false)
            .filter { !$0.hasPrefix(autoCloseMarkerPrefix) }
            .joined(separator: "\n")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return kept.isEmpty ? nil : kept
    }

    /// Allowed transitions per state — the union both UIs must obey.
    /// Mirrors the actions iOS actually offers: a scheduled session can
    /// start, cancel or skip; a running one can complete or cancel; any
    /// non-scheduled state can be reset back to scheduled (the undo path,
    /// attendance intact).
    static func isAllowed(_ transition: Transition,
                          from status: SessionEventStatus) -> Bool {
        switch transition {
        case .start:
            return status == .scheduled
        case .complete:
            return status == .inProgress
        case .cancel:
            return status == .scheduled || status == .inProgress
        case .skip:
            // Also from a running or completed session (4 Dec 2026): a
            // session marked completed — or closed by itself — that never
            // took place can be put right; it refunds and leaves the
            // statistics like any skip. A cancelled one already did not
            // happen.
            return status == .scheduled || status == .inProgress || status == .completed
        case .resetToScheduled:
            return status != .scheduled
        case .autoClose:
            // The states the close-out backlog accumulates in. The TIME gate
            // (end + grace) belongs to the caller — the machine gates state.
            return status == .scheduled || status == .inProgress
        }
    }

    /// Applies the transition's DATA effects. Returns false (unchanged) for
    /// a disallowed transition, so callers cannot skip the gate.
    @discardableResult
    static func apply(_ transition: Transition,
                      to session: inout SessionEvent) -> Bool {
        guard isAllowed(transition, from: session.status) else { return false }
        switch transition {
        case .start:
            session.status = .inProgress
        case .complete:
            session.status = .completed
        case .cancel:
            session.status = .cancelled
        case .skip(let reason):
            session.status = .skipped
            session.notes = (session.notes ?? "")
                + (session.notes?.isEmpty == false ? "\n" : "")
                + "Skipped: \(reason.displayName)"
        case .resetToScheduled:
            // Attendance is preserved deliberately — only the status flips.
            // If the session was auto-closed, reopening also withdraws the
            // marker — the coach has taken it back.
            session.status = .scheduled
            session.notes = strippingAutoCloseMarker(session.notes)
        case .autoClose:
            session.status = .completed
            let formatter = DateFormatter()
            formatter.dateFormat = "yyyy-MM-dd HH:mm"
            formatter.locale = Locale(identifier: "en_US_POSIX")
            session.notes = (session.notes ?? "")
                + (session.notes?.isEmpty == false ? "\n" : "")
                + autoCloseMarkerPrefix + formatter.string(from: Date())
        }
        session.updatedAt = Date()
        return true
    }
}

// MARK: - Skip reasons
//
// Moved verbatim from FlightySessionPageView (iOS) — the reason vocabulary
// is part of the record's note text, so it is model vocabulary, not view
// decoration.
enum SkipReason: String, CaseIterable, Identifiable {
    case holiday = "holiday"
    case internalReason = "internal"
    case weather = "weather"
    case venueUnavailable = "venue"
    case coachUnavailable = "coach"
    case other = "other"

    var id: String { rawValue }

    var displayName: String {
        let isChinese = LocalizationManager.shared.currentLanguage == .chinese
        switch self {
        case .holiday: return isChinese ? "假期" : "Holiday"
        case .internalReason: return isChinese ? "内部原因" : "Internal Reason"
        case .weather: return isChinese ? "天气原因" : "Weather"
        case .venueUnavailable: return isChinese ? "场地不可用" : "Venue Unavailable"
        case .coachUnavailable: return isChinese ? "教练不可用" : "Coach Unavailable"
        case .other: return isChinese ? "其他" : "Other"
        }
    }

    var icon: String {
        switch self {
        case .holiday: return "gift.fill"
        case .internalReason: return "building.2.fill"
        case .weather: return "cloud.rain.fill"
        case .venueUnavailable: return "mappin.slash"
        case .coachUnavailable: return "person.fill.xmark"
        case .other: return "ellipsis.circle.fill"
        }
    }
}
