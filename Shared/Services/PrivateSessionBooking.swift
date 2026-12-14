import Foundation

/// Booking a private session, or logging one that just happened — the rules
/// the iPhone's Log / Schedule sheet and the Mac's share: default times and
/// lengths, what it does to the bundle in one line, and the one write
/// (SessionCreation into the client's private group, then the one redemption
/// authority when it is marked attended; a bonus session is never charged).
enum PrivateSessionBooking {
    static let lengths = [30, 45, 60, 75, 90, 120]
    /// A BONUS SHOOTING SESSION is an hour or an hour and a half.
    static let bonusLengths = [60, 90]

    /// A start that puts the session's end at about now, on the quarter hour.
    static func endingNow(minutes: Int, now: Date = Date()) -> Date {
        let cal = Calendar.current
        let begin = cal.date(byAdding: .minute, value: -minutes, to: now) ?? now
        let minute = cal.component(.minute, from: begin)
        let rounded = cal.date(byAdding: .minute, value: -(minute % 15), to: begin) ?? begin
        // Whole minutes (date(bySetting: .second) jumps to the NEXT minute).
        return cal.date(from: cal.dateComponents([.year, .month, .day, .hour, .minute], from: rounded)) ?? rounded
    }

    /// A booking starts tomorrow at 18:30 until the client's last session says otherwise.
    static func bookingStart(now: Date = Date()) -> Date {
        let cal = Calendar.current
        let tomorrow = cal.date(byAdding: .day, value: 1, to: cal.startOfDay(for: now)) ?? now
        return cal.date(bySettingHour: 18, minute: 30, second: 0, of: tomorrow) ?? tomorrow
    }

    /// The lengths offered: bonus 60 · 90, else the usual six (plus the
    /// client's own odd length).
    static func lengthChoices(bonus: Bool, current: Int) -> [Int] {
        if bonus { return bonusLengths }
        return lengths.contains(current) ? lengths : (lengths + [current]).sorted()
    }

    /// Whether creating it charges a session now.
    static func charges(bonus: Bool, logging: Bool, isPast: Bool, markAttended: Bool) -> Bool {
        !bonus && (logging || (isPast && markAttended))
    }

    /// Two or fewer left after it — said in orange.
    static func lowAfter(contract: Contract, charges: Bool) -> Bool {
        guard charges, let left = contract.bundleRedemptionsRemaining else { return false }
        return left - 1 <= ContractStanding.lowRemaining
    }

    /// What creating this does, in one line.
    static func effectLine(contract: Contract, bonus: Bool, charges: Bool, chinese: Bool) -> String {
        let left = contract.bundleRedemptionsRemaining
        if bonus {
            if let left, contract.kind == .privateBundle {
                return chinese ? "赠送 · 不扣课 · 剩余 \(left) 节" : "Bonus · not deducted · \(left) left"
            }
            return chinese ? "赠送 · 不计费" : "Bonus · not charged"
        }
        if contract.kind == .privatePayPerSession {
            return charges ? (chinese ? "记为一节付费课" : "Counts as a paid session")
                           : (chinese ? "上课后再记考勤" : "Mark attendance after the session")
        }
        guard let left else { return "" }
        if charges {
            if left == 0 { return chinese ? "课包已用完" : "The bundle is used up" }
            return chinese ? "扣 1 节 · 剩余 \(left) → \(left - 1)" : "Uses 1 session · \(left) left → \(left - 1)"
        }
        return chinese ? "剩余 \(left) 节 · 上课后才扣" : "\(left) left · charged once attended"
    }
}

extension SwiftDataManager {
    /// The client's most recent private session — where the defaults come from.
    func lastPrivateSession(of studentId: UUID, now: Date = Date()) -> SessionEvent? {
        sessionEvents
            .filter { event in
                event.startTime < now
                    && !SessionLifecycle.didNotHappen(event)
                    && eventIsPrivate(event)
                    && (event.actualAttendeeIds.contains(studentId)
                        || AttendanceMath.expectedIds(of: event, programs: programs).contains(studentId))
            }
            .max { $0.startTime < $1.startTime }
    }

    /// THE writer of a booked or logged private session: into the client's
    /// private group (SessionCreation), marked present when `attended`, then
    /// charged by the one redemption authority (a bonus session it never
    /// charges — sessionIsBilled). The result undoes it all (undoSessionCreation).
    @discardableResult
    func bookPrivateSession(studentId: UUID, start: Date, minutes: Int, location: String?,
                            notes: String, bonus: Bool, attended: Bool) -> SessionCreationResult {
        let trimmed = notes.trimmingCharacters(in: .whitespacesAndNewlines)
        let result = createSession(SessionCreation.Intent(
            group: .privateClient(studentId),
            start: start,
            durationMinutes: minutes,
            location: location,
            notes: trimmed.isEmpty ? nil : notes,
            curriculum: bonus ? .bonusShooting(minutes: minutes) : SessionCurriculum(),
            actualAttendeeIds: attended ? [studentId] : [],
            createdByCoachId: loggedInCoachId))
        if attended {
            redeemPrivateAttendance(sessionId: result.session.id, studentId: studentId)
        }
        return result
    }
}
