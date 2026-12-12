import SwiftUI

/// An athlete's attendance history — every session they were marked at, or
/// expected at and not marked, read from the SESSIONS (AthleteAttendance).
///
/// 12 Dec 2026 (Luther): it read the sessions charged to the newest contract,
/// so a group athlete with no balance showed three sessions from May while the
/// Quick Peep counted eleven. Now each row carries the roster's own control —
/// Excused · — · Present — so a mark is corrected here, and a session charged
/// to a balance can be returned.
struct AttendedSessionsListView: View {
    @EnvironmentObject var dataManager: DataManager
    let studentId: UUID

    enum Range: String, CaseIterable, Identifiable {
        case all, month, threeMonths, year
        var id: String { rawValue }
        func title(_ zh: Bool) -> String {
            switch self {
            case .all: return zh ? "全部" : "All time"
            case .month: return zh ? "本月" : "This month"
            case .threeMonths: return zh ? "近 3 个月" : "Last 3 months"
            case .year: return zh ? "今年" : "This year"
            }
        }
        func start(now: Date = Date()) -> Date? {
            let calendar = Calendar.current
            switch self {
            case .all: return nil
            case .month: return calendar.dateInterval(of: .month, for: now)?.start
            case .threeMonths: return calendar.date(byAdding: .month, value: -3, to: now)
            case .year: return calendar.dateInterval(of: .year, for: now)?.start
            }
        }
    }

    enum Show: String, CaseIterable, Identifiable {
        case all, present, excused, absent, notMarked
        var id: String { rawValue }
        func title(_ zh: Bool) -> String {
            switch self {
            case .all: return zh ? "全部" : "All"
            case .present: return zh ? "出席" : "Attended"
            case .excused: return zh ? "请假" : "Excused"
            case .absent: return zh ? "缺席" : "Absent"
            case .notMarked: return zh ? "未记录" : "Not marked"
            }
        }
        func keeps(_ entry: AthleteAttendance.Entry) -> Bool {
            switch self {
            case .all: return true
            case .present: return entry.mark == .present
            case .excused: return entry.mark == .excused
            case .absent: return entry.mark == .absent
            case .notMarked: return entry.mark == .unmarked
            }
        }
    }

    @State private var range: Range = .all
    @State private var show: Show = .all
    @State private var openedSession: SessionEvent?

    private var isChinese: Bool { LocalizationManager.shared.currentLanguage == .chinese }

    private var allEntries: [AthleteAttendance.Entry] {
        AthleteAttendance.entries(for: studentId,
                                  sessions: dataManager.sessionEvents,
                                  programs: dataManager.programs)
    }

    private var inRange: [AthleteAttendance.Entry] {
        guard let start = range.start() else { return allEntries }
        return allEntries.filter { $0.session.startTime >= start }
    }

    private var shown: [AthleteAttendance.Entry] { inRange.filter(show.keeps) }

    var body: some View {
        List {
            Section {
                AthleteAttendanceSummary(totals: AthleteAttendance.totals(inRange))
                Picker(isChinese ? "显示" : "Show", selection: $show) {
                    ForEach(Show.allCases) { Text($0.title(isChinese)).tag($0) }
                }
                .pickerStyle(.segmented)
                .accessibilityIdentifier("attendance.show")
            } footer: {
                Text(isChinese
                     ? "在此更改考勤与在课程名单中更改相同：出席和缺席会扣除预付课时，请假和未记录不扣。"
                     : "Changing a mark here is the same as on the session's roster: present and absent use a prepaid session, excused and not marked do not.")
            }

            if shown.isEmpty {
                Section {
                    Text(isChinese ? "这段时间没有记录。" : "Nothing in this period.")
                        .foregroundStyle(.secondary)
                }
            } else {
                AthleteAttendanceSections(studentId: studentId, entries: shown,
                                          onOpen: { openedSession = $0 })
            }
        }
        .listStyle(.insetGrouped)
        .filmRoomList()
        .scrollContentBackground(.hidden)
        .filmRoomPage()
        .navigationTitle(isChinese ? "出勤历史" : "Attendance History")
        #if os(iOS)
        .navigationBarTitleDisplayModeCompat(.inline)
        #endif
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Menu {
                    Picker(isChinese ? "时间" : "Period", selection: $range) {
                        ForEach(Range.allCases) { Text($0.title(isChinese)).tag($0) }
                    }
                } label: {
                    Label(range.title(isChinese), systemImage: "calendar")
                        .labelStyle(.titleAndIcon)
                }
                .accessibilityIdentifier("attendance.range")
            }
        }
        .navigationDestination(item: $openedSession) { event in
            FlightySessionPageView(session: event, accessMode: .architect)
        }
    }
}

#Preview {
    NavigationStack {
        AttendedSessionsListView(studentId: UUID())
            .environmentObject(DataManager.shared)
    }
}
