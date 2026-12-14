import SwiftUI

// Two of the athlete card's records (LEDGER ATH-015, TEM-070, TEM-071, and the
// coach card's COA-006): SHOOTING IN GAMES (made over taken across the games
// that counted misses, the last five as bars) and TEAM PRACTICES (never
// billed — the attendance record: "N of M attended", the list by date).

// MARK: - Shooting in games

/// The games an athlete shot in, made over taken (games that counted misses).
enum GameShootingRecord {
    struct Game: Equatable { let date: Date; let made: Int; let attempts: Int }

    static func games(of id: UUID, sessions: [SessionEvent]) -> [Game] {
        GameStatsReport.playerGames(id, in: sessions).compactMap { g in
            guard let shot = g.game.shooting(for: id), shot.attempts > 0 else { return nil }
            return Game(date: g.date, made: shot.made, attempts: shot.attempts)
        }
    }
}

struct AthleteGameShootingSection: View {
    @EnvironmentObject private var data: DataManager
    let student: Student

    var body: some View {
        let games = GameShootingRecord.games(of: student.id, sessions: data.sessionEvents)
        if !games.isEmpty {
            let made = games.reduce(0) { $0 + $1.made }, attempts = games.reduce(0) { $0 + $1.attempts }
            CardSection(title: tr("Shooting in Games", "比赛投篮"), id: "athlete.gameShooting") {
                Text(tr("Only games set to count misses", "只统计开启了“记命中率”的比赛"))
                    .font(.caption).foregroundStyle(.secondary)
            } content: {
                HStack(alignment: .bottom, spacing: 28) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(Int((Double(made) / Double(attempts) * 100).rounded()))%")
                            .font(.system(size: 36, weight: .semibold, design: .rounded)).monospacedDigit()
                        Text(tr("\(made) of \(attempts) · \(plural(games.count, "game"))", "\(made)/\(attempts) · \(games.count) 场"))
                            .font(.callout).foregroundStyle(.secondary).monospacedDigit()
                    }
                    // The last five games, oldest first.
                    HStack(alignment: .bottom, spacing: 10) {
                        ForEach(Array(games.suffix(5).enumerated()), id: \.offset) { _, g in
                            let share = Double(g.made) / Double(g.attempts)
                            VStack(spacing: 3) {
                                Text("\(g.made)/\(g.attempts)").font(.caption2).monospacedDigit().foregroundStyle(.secondary)
                                RoundedRectangle(cornerRadius: 3)
                                    .fill(Color.accentColor.opacity(0.35 + 0.65 * share))
                                    .frame(width: 30, height: max(4, 48 * share))
                                Text(g.date.formatted(.dateTime.day().month(.abbreviated))).font(.caption2).foregroundStyle(.tertiary)
                            }
                            .help("\(g.date.formatted(date: .abbreviated, time: .omitted)) · \(Int((share * 100).rounded()))%")
                        }
                    }
                    .frame(height: 84, alignment: .bottom)
                    Spacer(minLength: 0)
                }
                .padding(14)
                .background(Color.secondary.opacity(0.06), in: RoundedRectangle(cornerRadius: 10))
            }
        }
    }
}

// MARK: - Team practices

/// "Team practices · 4 of 6 attended · never billed" → the list (TEM-070).
struct TeamPracticesRecordRow: View {
    @EnvironmentObject private var data: DataManager
    let memberId: UUID
    @State private var showing = false

    var body: some View {
        let practices = teamPractices(of: memberId, in: data)
        if !practices.isEmpty {
            let attended = practices.filter { $0.actualAttendeeIds.contains(memberId) }.count
            Button { showing = true } label: {
                HStack(spacing: 12) {
                    Image(systemName: SessionType.teamPractice.icon).foregroundStyle(.indigo).frame(width: 22)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(tr("Team practices", "球队训练")).fontWeight(.semibold)
                        Text(tr("\(attended) of \(practices.count) attended · never billed", "到场 \(attended) / \(practices.count) · 不计费"))
                            .font(.caption).foregroundStyle(.secondary).monospacedDigit()
                    }
                    Spacer()
                    Image(systemName: "chevron.right").font(.caption).foregroundStyle(.tertiary)
                }
                .padding(10)
                .background(Color.indigo.opacity(0.08), in: RoundedRectangle(cornerRadius: 8))
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("profile.teamPractices")
            .sheet(isPresented: $showing) { TeamPracticesRecordSheet(memberId: memberId) }
        }
    }
}

/// Every team practice the person was expected at or marked at: date, team,
/// time, the mark (TEM-071). Double-click opens the session.
struct TeamPracticesRecordSheet: View {
    @EnvironmentObject private var data: DataManager
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openWindow) private var openWindow
    let memberId: UUID
    @State private var selection: UUID?

    struct Row: Identifiable {
        let id: UUID
        let date: Date
        let team: String
        let mark: String
        let tone: Int // 0 present, 1 excused, 2 absent
    }

    static func rows(_ memberId: UUID, in data: DataManager) -> [Row] {
        teamPractices(of: memberId, in: data).map { s in
            let team = s.curriculum.teamId.flatMap { id in data.teams.first { $0.id == id }?.name } ?? "—"
            if s.actualAttendeeIds.contains(memberId) { return Row(id: s.id, date: s.startTime, team: team, mark: tr("Present", "到场"), tone: 0) }
            if s.excusedAbsences.contains(memberId) { return Row(id: s.id, date: s.startTime, team: team, mark: tr("Excused", "请假"), tone: 1) }
            return Row(id: s.id, date: s.startTime, team: team, mark: tr("Absent", "缺席"), tone: 2)
        }
    }

    var body: some View {
        let rows = Self.rows(memberId, in: data)
        let name = data.gamePerson(memberId)?.primaryDisplayName ?? ""
        VStack(spacing: 0) {
            HStack {
                Text(tr("Team Practices · \(name)", "球队训练 · \(name)")).font(.headline)
                Spacer()
                Text(tr("Never billed — this is the attendance record.", "不计费——这是出勤记录。")).font(.caption).foregroundStyle(.secondary)
            }
            .padding(.horizontal, 20).padding(.vertical, 12)
            Divider()
            Table(rows, selection: $selection) {
                TableColumn(tr("Date", "日期")) { r in Text(r.date.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated).year())) }
                TableColumn(tr("Team", "球队")) { r in Text(r.team) }
                TableColumn(tr("Time", "时间")) { r in Text(r.date.formatted(date: .omitted, time: .shortened)).monospacedDigit() }
                    .width(70)
                TableColumn(tr("Mark", "考勤")) { r in
                    Text(r.mark).fontWeight(.semibold)
                        .foregroundStyle(r.tone == 0 ? Color.green : r.tone == 1 ? Color.orange : Color.secondary)
                }
                .width(80)
            }
            .contextMenu(forSelectionType: UUID.self) { ids in
                if let id = ids.first { Button(tr("Open Session", "打开课程")) { openWindow(value: MacRoute.session(id)) } }
            } primaryAction: { ids in
                if let id = ids.first { openWindow(value: MacRoute.session(id)) }
            }
            .accessibilityIdentifier("teamPractices.table")
            Divider()
            HStack { Spacer(); Button(tr("Done", "完成")) { dismiss() }.keyboardShortcut(.defaultAction) }.padding(12)
        }
        .frame(width: 560, height: 460)
    }
}

/// The coach card's Teams section (COA-006): team practices "N of M", and a
/// workout for each team they play a role in (→ the team player page).
struct CoachTeamsSection: View {
    @EnvironmentObject private var data: DataManager
    let coachId: UUID
    @State private var workout: TeamTarget?

    struct TeamTarget: Identifiable { let id: UUID }

    var body: some View {
        let practices = teamPractices(of: coachId, in: data)
        let teams = data.teams.filter { !$0.playbook.workout(for: coachId).isEmpty }
        if !practices.isEmpty || !teams.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Text(tr("Teams", "球队")).font(.mac(.title3))
                VStack(alignment: .leading, spacing: 6) {
                    TeamPracticesRecordRow(memberId: coachId)
                    ForEach(teams) { team in
                        Button { workout = TeamTarget(id: team.id) } label: {
                            HStack {
                                Circle().fill(Color(hex: team.colorHex)).frame(width: 9, height: 9)
                                Text(tr("\(team.name) workout", "\(team.name) 个人训练"))
                                Spacer()
                                Text(tr(plural(team.playbook.workout(for: coachId).count, "drill"), "\(team.playbook.workout(for: coachId).count) 个练习"))
                                    .foregroundStyle(.secondary)
                                Image(systemName: "chevron.right").font(.caption).foregroundStyle(.tertiary)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("coach.teamWorkout")
                    }
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.secondary.opacity(0.06), in: RoundedRectangle(cornerRadius: 10))
            }
            .accessibilityIdentifier("coach.teams")
            .sheet(item: $workout) { t in TeamPlayerPage(teamId: t.id, playerId: coachId) }
        }
    }
}
