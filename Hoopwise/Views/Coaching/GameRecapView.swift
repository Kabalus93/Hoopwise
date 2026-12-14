import SwiftUI

// THE GAME RECAP — REMODELLED (8 Dec 2026, Luther, with a sports app's
// pages as the guide for design and disposition: "a total remodel … use
// space in a smart way and not be redundant … the highlight should be each
// team's stat leader … aware of record-breaking performances … consulted
// live by athletes right after the game, or I read it out to them").
// Dark, condensed type, numbers first. In order: the SCOREBOARD (28 ◀ 22,
// each team's record today, the session's other games), the RECORDS and
// outstanding performances (milestone cards), each team's LEADERS (one card
// per player, the categories they lead in gold — never a second card), the
// TEAM COMPARISON (paired bars), and the BOX SCORE set like a standings
// table. Facts: Services/GameRecapFacts.swift.

struct GameRecapView: View {
    let game: SessionGame
    let students: [Student]
    let allGamesInSession: [SessionGame]
    @Environment(\.dismiss) var dismiss

    private var zh: Bool { AreaLanguage.isChinese(.gameRecap) }
    @State private var wide = false
    @State private var history: [SessionGame] = []
    /// The one-page stats sheet for the group chat (9 Dec 2026).
    @State private var exporting = false

    // MARK: Palette and type (the guide: deep navy panes, gold for a lead,
    // orange for a record, condensed heavy figures)

    static let page = Color(red: 0.035, green: 0.04, blue: 0.055)
    static let pane = Color(red: 0.085, green: 0.095, blue: 0.13)
    static let navy = Color(red: 0.10, green: 0.13, blue: 0.27)
    static let gold = Color(red: 0.99, green: 0.76, blue: 0.24)
    static let orange = Color(red: 1.0, green: 0.42, blue: 0.20)

    static func cond(_ size: CGFloat, _ weight: Font.Weight = .heavy) -> Font {
        .system(size: size, weight: weight).width(.condensed)
    }

    // MARK: Data

    private var teams: [GameTeam] { game.activeTeams.isEmpty ? game.teams : game.activeTeams }
    private var isTeamGame: Bool { !game.gameType.isIndividual && teams.count == 2 }
    private var lines: [SessionPlayerStats] { game.participantLines }

    private func contribution(_ s: SessionPlayerStats) -> Double { GameRecapFacts.contribution(s) }
    private var mvp: UUID? {
        game.playerStats.filter(\.hasStats).max { contribution($0) < contribution($1) }?.playerId
    }

    private func student(_ id: UUID) -> Student? { students.first { $0.id == id } }
    private func name(_ id: UUID) -> String { student(id)?.primaryName(chinese: zh) ?? (zh ? "队员" : "Player") }
    private func teamName(_ t: GameTeam) -> String { GameTeam.localizedColorName(t.name) }
    private func team(of id: UUID) -> GameTeam? {
        game.teams.first { $0.id == game.participants[id] } ?? game.teams.first { $0.playerIds.contains(id) }
    }
    private func tint(_ t: GameTeam?) -> Color { t?.displayColor(for: .dark) ?? .accentColor }

    private var groups: [(team: GameTeam?, lines: [SessionPlayerStats])] {
        let sorted = lines.sorted { contribution($0) > contribution($1) }
        guard isTeamGame else { return [(nil, sorted)] }
        return teams.map { t in (t, sorted.filter { team(of: $0.playerId)?.id == t.id }) }.filter { !$0.lines.isEmpty }
    }

    private var achievements: [GameRecapFacts.Achievement] {
        Array(GameRecapFacts.achievements(game: game, history: history, name: name, teamName: teamName, chinese: zh).prefix(6))
    }

    // MARK: Body

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    header
                    if wide {
                        // The score and how the teams compared | what stood
                        // out; then each team's leaders in its own column,
                        // over its own box score.
                        HStack(alignment: .top, spacing: 18) {
                            VStack(spacing: 18) {
                                scoreboard
                                if isTeamGame && !achievements.isEmpty { comparison }
                            }
                            .frame(width: 460)
                            VStack(alignment: .leading, spacing: 18) {
                                if achievements.isEmpty {
                                    if isTeamGame { comparison }
                                } else {
                                    records
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        leaders
                        boxScore
                        if game.periods != nil { QuarterStatsView(game: game, chinese: zh, name: name) }
                    } else {
                        scoreboard
                        records
                        leaders
                        if isTeamGame { comparison }
                        boxScore
                        if game.periods != nil { QuarterStatsView(game: game, chinese: zh, name: name) }
                    }
                }
                .padding(.horizontal, wide ? 24 : 16)
                .padding(.bottom, 32)
                .frame(maxWidth: 1400)
                .frame(maxWidth: .infinity)
            }
            .onGeometryChange(for: Bool.self) { $0.size.width >= 900 } action: { wide = $0 }
            .background(pageBackground.ignoresSafeArea())
            .toolbar(.hidden, for: .navigationBar)
            .environment(\.colorScheme, .dark)
            .task(id: game.id) { history = loadHistory() }
            .sheet(isPresented: $exporting) {
                GameStatsShareSheet(games: allGamesInSession.contains { $0.id == game.id } ? allGamesInSession : allGamesInSession + [game],
                                    selected: [game.id], people: students)
            }
        }
        .accessibilityIdentifier("game.recap")
    }

    private var pageBackground: some View {
        ZStack {
            Self.page
            RadialGradient(colors: [tint(winner).opacity(0.22), .clear], center: .topLeading, startRadius: 0, endRadius: 700)
            RadialGradient(colors: [Self.orange.opacity(0.10), .clear], center: .bottomTrailing, startRadius: 0, endRadius: 600)
        }
    }

    private var winner: GameTeam? {
        guard isTeamGame else { return nil }
        let a = game.score(for: teams[0].id), b = game.score(for: teams[1].id)
        return a == b ? nil : (a > b ? teams[0] : teams[1])
    }

    // MARK: Header

    private var header: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 2) {
                Text(eyebrow)
                    .font(Self.cond(13, .bold))
                    .tracking(1.2)
                    .foregroundStyle(Self.orange)
                Text(zh ? "比赛回顾" : "GAME RECAP")
                    .font(Self.cond(34))
                    .foregroundStyle(.white)
            }
            Spacer()
            Button { exporting = true } label: {
                // The word only where there is room: a phone keeps the icon.
                Group {
                    if wide { Label(zh ? "导出" : "Export", systemImage: "square.and.arrow.up") }
                    else { Image(systemName: "square.and.arrow.up") }
                }
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, wide ? 16 : 13)
                    .padding(.vertical, 9)
                    .background(Self.orange.opacity(0.9), in: Capsule())
            }
            .accessibilityLabel(zh ? "导出技术统计单" : "Export stats sheet")
            .accessibilityIdentifier("recap.export")
            Button { dismiss() } label: {
                Text(zh ? "完成" : "Done")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 18)
                    .padding(.vertical, 9)
                    .background(.white.opacity(0.12), in: Capsule())
            }
            .accessibilityLabel(zh ? "完成" : "Done")
        }
        .padding(.top, 14)
    }

    private var eyebrow: String {
        var parts = [zh ? "第\(game.gameNumber)场 · 终场" : "GAME \(game.gameNumber) · FINAL"]
        if let start = game.startedAt, let end = game.endedAt, end > start {
            parts.append(zh ? "\(max(1, Int(end.timeIntervalSince(start) / 60))) 分钟" : "\(max(1, Int(end.timeIntervalSince(start) / 60))) MIN")
        }
        return parts.joined(separator: " · ")
    }

    // MARK: Scoreboard

    private var scoreboard: some View {
        VStack(alignment: .leading, spacing: 18) {
            if isTeamGame {
                scorePill(teams[0], teams[1])
                if let line = resultLine {
                    Text(line)
                        .font(Self.cond(20, .bold))
                        .foregroundStyle(.white)
                }
                sessionStrip
            } else {
                podium
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            ZStack {
                LinearGradient(colors: [Self.navy, Self.pane], startPoint: .topLeading, endPoint: .bottomTrailing)
                RadialGradient(colors: [tint(winner).opacity(0.35), .clear], center: winner?.id == teams.last?.id ? .topTrailing : .topLeading,
                               startRadius: 0, endRadius: 320)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 26, style: .continuous).strokeBorder(.white.opacity(0.07)))
    }

    /// Side by side where it fits; on a phone each team's badge stands over its name.
    private func scorePill(_ left: GameTeam, _ right: GameTeam) -> some View {
        ViewThatFits(in: .horizontal) {
            scorePill(left, right, stacked: false)
            scorePill(left, right, stacked: true)
        }
    }

    private func stackedTag(_ t: GameTeam) -> some View {
        let record = GameRecapFacts.sessionRecord(of: t, through: game, in: allGamesInSession)
        return VStack(spacing: 3) {
            if let m = t.mascot { TeamMascotBadge(mascot: m, size: 40) } else { Circle().fill(tint(t)).frame(width: 30, height: 30) }
            Text((t.mascot?.name(chinese: zh) ?? teamName(t)).uppercased())
                .font(Self.cond(14))
                .foregroundStyle(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            if let record {
                Text("\(record.wins)-\(record.losses)")
                    .font(Self.cond(12, .semibold))
                    .foregroundStyle(.white.opacity(0.5))
            }
        }
        .frame(width: 70)
    }

    private func scorePill(_ left: GameTeam, _ right: GameTeam, stacked: Bool) -> some View {
        let l = game.score(for: left.id), r = game.score(for: right.id)
        return HStack(spacing: 10) {
            if stacked { stackedTag(left) } else { teamTag(left, alignment: .leading) }
            Spacer(minLength: 4)
            HStack(spacing: 10) {
                Text("\(l)").foregroundStyle(.white.opacity(l >= r ? 1 : 0.42))
                Image(systemName: l >= r ? "arrowtriangle.left.fill" : "arrowtriangle.right.fill")
                    .font(.system(size: 14))
                    .foregroundStyle(.white.opacity(l == r ? 0 : 0.85))
                Text("\(r)").foregroundStyle(.white.opacity(r >= l ? 1 : 0.42))
            }
            .font(Self.cond(stacked ? 54 : 60))
            .monospacedDigit()
            .lineLimit(1)
            .modifier(ScoreSizing(fixed: !stacked))
            Spacer(minLength: 4)
            if stacked { stackedTag(right) } else { teamTag(right, alignment: .trailing) }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: stacked ? 24 : 40, style: .continuous))
    }

    private func teamTag(_ t: GameTeam, alignment: HorizontalAlignment) -> some View {
        let record = GameRecapFacts.sessionRecord(of: t, through: game, in: allGamesInSession)
        let badge = Group {
            if let m = t.mascot { TeamMascotBadge(mascot: m, size: 42) } else { Circle().fill(tint(t)).frame(width: 30, height: 30) }
        }
        return HStack(spacing: 8) {
            if alignment == .leading { badge }
            VStack(alignment: alignment, spacing: 0) {
                Text(teamName(t).uppercased())
                    .font(Self.cond(17))
                    .foregroundStyle(.white)
                    .lineLimit(2)
                    .multilineTextAlignment(alignment == .leading ? .leading : .trailing)
                    .frame(minWidth: 70, alignment: alignment == .leading ? .leading : .trailing)
                if let record {
                    Text(zh ? "今日 \(record.wins)胜\(record.losses)负" : "\(record.wins)-\(record.losses) TODAY")
                        .font(Self.cond(13, .semibold))
                        .foregroundStyle(.white.opacity(0.5))
                }
            }
            if alignment == .trailing { badge }
        }
        .frame(maxWidth: 150, alignment: alignment == .leading ? .leading : .trailing)
    }

    private var resultLine: String? {
        guard isTeamGame else { return nil }
        let a = game.score(for: teams[0].id), b = game.score(for: teams[1].id)
        if a == b { return zh ? "\(a) 平" : "Tied at \(a)" }
        guard let w = winner else { return nil }
        return zh ? "\(teamName(w)) \(abs(a - b)) 分胜出" : "\(teamName(w)) won by \(abs(a - b))"
    }

    /// The session's games, this one marked — like the guide's schedule strip.
    @ViewBuilder
    private var sessionStrip: some View {
        let played = allGamesInSession.filter { GameStatsReport.played($0) && !$0.gameType.isIndividual }
            .sorted { $0.gameNumber < $1.gameNumber }
        if played.count > 1 {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 14) {
                    ForEach(played, id: \.id) { g in
                        let ts = g.activeTeams.isEmpty ? g.teams : g.activeTeams
                        HStack(spacing: 8) {
                            Rectangle().fill(g.id == game.id ? Self.orange : Color.white.opacity(0.25)).frame(width: 2)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(zh ? "第\(g.gameNumber)场" : "GAME \(g.gameNumber)")
                                    .font(Self.cond(13, .bold))
                                    .foregroundStyle(g.id == game.id ? Self.orange : .white.opacity(0.55))
                                if ts.count == 2 {
                                    let a = g.score(for: ts[0].id), b = g.score(for: ts[1].id)
                                    stripLine(ts[0], a, won: a > b)
                                    stripLine(ts[1], b, won: b > a)
                                }
                            }
                        }
                        .fixedSize()
                    }
                }
            }
        }
    }

    private func stripLine(_ t: GameTeam, _ score: Int, won: Bool) -> some View {
        HStack(spacing: 6) {
            Text((t.mascot?.name(chinese: zh) ?? teamName(t)).uppercased()).lineLimit(1)
            Text("\(score)").monospacedDigit()
        }
        .font(Self.cond(14, won ? .heavy : .medium))
        .foregroundStyle(.white.opacity(won ? 1 : 0.5))
    }

    private var podium: some View {
        let top = Array(game.individualLeaderboard.prefix(5))
        return VStack(alignment: .leading, spacing: 10) {
            Text(zh ? "得分榜" : "POINTS").font(Self.cond(30)).foregroundStyle(.white)
            ForEach(Array(top.enumerated()), id: \.element.playerId) { i, entry in
                rankedRow(rank: i + 1, id: entry.playerId, value: "\(entry.points)", highlight: i == 0)
            }
        }
    }

    // MARK: Records and outstanding performances

    @ViewBuilder
    private var records: some View {
        let list = achievements
        if !list.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                sectionTitle(zh ? "纪录与亮点" : "RECORDS & STANDOUTS")
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 270), spacing: 12)], spacing: 12) {
                    ForEach(list) { a in milestoneCard(a) }
                }
            }
            .accessibilityIdentifier("recap.records")
        }
    }

    private func milestoneCard(_ a: GameRecapFacts.Achievement) -> some View {
        let t = a.playerId.flatMap(team(of:)) ?? a.teamId.flatMap { id in game.teams.first { $0.id == id } }
        let isRecord = a.kind == .classRecord || a.kind == .teamRecord
        return HStack(spacing: 0) {
            ZStack(alignment: .bottom) {
                if let id = a.playerId, let s = student(id) {
                    portrait(s, size: CGSize(width: 116, height: 132), fadeLeading: false)
                } else if let t, let m = t.mascot {
                    TeamMascotBadge(mascot: m, size: 76).padding(.bottom, 28)
                }
            }
            .frame(width: 116, height: 132)
            VStack(alignment: .trailing, spacing: 2) {
                Text(a.playerId.map(name) ?? t.map(teamName) ?? "")
                    .font(Self.cond(14, .semibold))
                    .foregroundStyle(.white.opacity(0.7))
                    .lineLimit(1)
                HStack(alignment: .firstTextBaseline, spacing: 5) {
                    Text(a.figure)
                        .font(Self.cond(a.figure.count > 5 ? 34 : 50))
                        .foregroundStyle(.white)
                        .monospacedDigit()
                    Text(a.unit)
                        .font(Self.cond(13, .bold))
                        .foregroundStyle(.white.opacity(0.6))
                }
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                Text(a.title)
                    .font(Self.cond(15))
                    .foregroundStyle(isRecord ? Self.orange : Self.gold)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Text(a.detail)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.white.opacity(0.62))
                    .multilineTextAlignment(.trailing)
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
            }
            .frame(maxWidth: .infinity, alignment: .trailing)
            .padding(.trailing, 16)
            .padding(.vertical, 12)
        }
        .frame(height: 132)
        .background {
            ZStack {
                Self.pane
                RadialGradient(colors: [tint(t).opacity(0.32), .clear], center: .leading, startRadius: 0, endRadius: 220)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(.white.opacity(0.06)))
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("recap.record")
    }

    // MARK: Leaders

    @ViewBuilder
    private var leaders: some View {
        if wide && groups.count == 2 {
            HStack(alignment: .top, spacing: 14) {
                ForEach(Array(groups.enumerated()), id: \.offset) { _, group in
                    teamLeaders(group, columns: [GridItem(.flexible())])
                        .frame(maxWidth: .infinity, alignment: .topLeading)
                }
            }
            .accessibilityIdentifier("recap.leaders")
        } else {
            VStack(alignment: .leading, spacing: 18) {
                ForEach(Array(groups.enumerated()), id: \.offset) { _, group in
                    teamLeaders(group, columns: [GridItem(.adaptive(minimum: 290), spacing: 12)])
                }
            }
            .accessibilityIdentifier("recap.leaders")
        }
    }

    @ViewBuilder
    private func teamLeaders(_ group: (team: GameTeam?, lines: [SessionPlayerStats]), columns: [GridItem]) -> some View {
        let list = leaderList(group.lines)
        VStack(alignment: .leading, spacing: 18) {
                if !list.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack(spacing: 8) {
                            if let t = group.team, let m = t.mascot { TeamMascotBadge(mascot: m, size: 24) }
                            sectionTitle(group.team.map { zh ? "\(teamName($0)) · 领袖" : "\(teamName($0).uppercased()) LEADERS" }
                                         ?? (zh ? "本场领袖" : "GAME LEADERS"))
                        }
                        LazyVGrid(columns: columns, spacing: 12) {
                            ForEach(list, id: \.playerId) { leader in
                                if let line = group.lines.first(where: { $0.playerId == leader.playerId }) {
                                    leaderCard(line, leader: leader, team: group.team)
                                }
                            }
                        }
                    }
                }
        }
    }

    /// The team's leaders, with the player of the game added when they lead nothing.
    private func leaderList(_ lines: [SessionPlayerStats]) -> [GameRecapFacts.Leader] {
        var list = GameRecapFacts.leaders(of: lines)
        if let mvp, lines.contains(where: { $0.playerId == mvp }), !list.contains(where: { $0.playerId == mvp }) {
            list.insert(.init(playerId: mvp, leads: [], shared: []), at: 0)
        }
        return list
    }

    /// The guide's player card: the name over "leads in …", PTS · REB · AST
    /// big and STL · BLK smaller, each with its place in the game ("#1");
    /// a category they lead in gold; the photo on the right in the team's light.
    private func leaderCard(_ line: SessionPlayerStats, leader: GameRecapFacts.Leader, team t: GameTeam?) -> some View {
        let isMVP = line.playerId == mvp
        let height: CGFloat = 186
        return ZStack(alignment: .topLeading) {
            ZStack {
                LinearGradient(colors: [Self.navy.opacity(0.9), Self.pane], startPoint: .topLeading, endPoint: .bottomTrailing)
                RadialGradient(colors: [tint(t).opacity(0.42), .clear], center: .trailing, startRadius: 0, endRadius: 240)
                if let art = t?.mascot?.artName {
                    Image(art).resizable().scaledToFit().frame(width: 200).opacity(0.07)
                        .frame(maxWidth: .infinity, alignment: .trailing).offset(x: 40)
                }
            }
            HStack(spacing: 0) {
                Spacer(minLength: 0)
                if let s = student(line.playerId) {
                    portrait(s, size: CGSize(width: height * 0.8, height: height), fadeLeading: true)
                }
            }
            VStack(alignment: .leading, spacing: 8) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(name(line.playerId))
                        .font(Self.cond(20))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    leadsLine(leader, isMVP: isMVP)
                }
                figureRow(line, stats: [.points, .rebounds, .assists], leads: leader.leads, size: 34)
                figureRow(line, stats: [.steals, .blocks], leads: leader.leads, size: 22, shooting: game.shooting(for: line.playerId))
            }
            .padding(16)
            .padding(.trailing, height * 0.5)
        }
        .frame(height: height)
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous)
            .strokeBorder(isMVP ? Self.gold.opacity(0.55) : .white.opacity(0.06), lineWidth: isMVP ? 1.5 : 1))
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("recap.leader")
    }

    private func leadsLine(_ leader: GameRecapFacts.Leader, isMVP: Bool) -> some View {
        let names = leader.leads.map { stat in
            stat.short(chinese: zh) + (leader.shared.contains(stat) ? (zh ? "(并列)" : " (TIED)") : "")
        }.joined(separator: " · ")
        return VStack(alignment: .leading, spacing: 1) {
            if isMVP {
                Label(zh ? "本场最佳" : "PLAYER OF THE GAME", systemImage: "crown.fill").foregroundStyle(Self.gold)
            }
            if !leader.leads.isEmpty {
                Text(zh ? "队内最多 \(names)" : "LEADS IN \(names)").foregroundStyle(.white.opacity(0.6))
            }
        }
        .font(Self.cond(12, .bold))
        .tracking(0.4)
        .lineLimit(1)
        .minimumScaleFactor(0.7)
    }

    private func figureRow(_ line: SessionPlayerStats, stats: [RecapStat], leads: [RecapStat], size: CGFloat,
                           shooting: (made: Int, attempts: Int)? = nil) -> some View {
        HStack(alignment: .top, spacing: size * 0.7) {
            ForEach(stats, id: \.self) { stat in
                let v = stat.value(line)
                let leading = leads.contains(stat)
                let place = GameRecapFacts.rank(stat, v, in: lines)
                VStack(alignment: .leading, spacing: 0) {
                    Text("\(v)")
                        .font(Self.cond(size))
                        .monospacedDigit()
                        .foregroundStyle(leading ? Self.gold : .white.opacity(v > 0 ? 1 : 0.4))
                    HStack(spacing: 3) {
                        Text(stat.short(chinese: zh)).foregroundStyle(.white.opacity(0.7))
                        if v > 0 { Text("#\(place)").foregroundStyle(leading ? Self.gold : .white.opacity(0.45)) }
                    }
                    .font(Self.cond(max(11, size * 0.36), .semibold))
                }
            }
            if let s = shooting, s.attempts > 0 {
                VStack(alignment: .leading, spacing: 0) {
                    Text("\(s.made)/\(s.attempts)").font(Self.cond(size)).monospacedDigit().foregroundStyle(.white)
                    Text("FG \(Int((Double(s.made) / Double(s.attempts) * 100).rounded()))%")
                        .font(Self.cond(max(11, size * 0.36), .semibold)).foregroundStyle(.white.opacity(0.7))
                }
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.7)
    }

    // MARK: Team comparison

    private var comparison: some View {
        let rows = GameRecapFacts.comparison(game: game, left: teams[0], right: teams[1], chinese: zh)
        let lc = tint(teams[0]), rc = tint(teams[1])
        return VStack(alignment: .leading, spacing: 14) {
            HStack {
                compareTeam(teams[0], alignment: .leading)
                Spacer()
                Text(zh ? "球队对比" : "Team Comparison")
                    .font(Self.cond(14, .semibold))
                    .foregroundStyle(.white.opacity(0.55))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                Spacer()
                compareTeam(teams[1], alignment: .trailing)
            }
            ForEach(rows) { row in
                let leftBetter = row.lowerIsBetter ? row.left < row.right : row.left > row.right
                let rightBetter = row.lowerIsBetter ? row.right < row.left : row.right > row.left
                VStack(spacing: 5) {
                    HStack(alignment: .lastTextBaseline) {
                        Text(row.text.left).font(Self.cond(22)).foregroundStyle(.white.opacity(leftBetter || row.left == row.right ? 1 : 0.5))
                        Spacer()
                        Text(row.label).font(Self.cond(13, .medium)).foregroundStyle(.white.opacity(0.55))
                        Spacer()
                        Text(row.text.right).font(Self.cond(22)).foregroundStyle(.white.opacity(rightBetter || row.left == row.right ? 1 : 0.5))
                    }
                    .monospacedDigit()
                    GeometryReader { geo in
                        let total = max(row.left + row.right, 0.0001)
                        let lw = (geo.size.width - 4) * (row.left + row.right == 0 ? 0.5 : row.left / total)
                        HStack(spacing: 4) {
                            Capsule().fill(lc.opacity(leftBetter ? 1 : 0.35)).frame(width: lw)
                            Capsule().fill(rc.opacity(rightBetter ? 1 : 0.35))
                        }
                    }
                    .frame(height: 4)
                }
            }
        }
        .padding(18)
        .background(Self.pane, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(.white.opacity(0.06)))
        .accessibilityIdentifier("recap.comparison")
    }

    private func compareTeam(_ t: GameTeam, alignment: HorizontalAlignment) -> some View {
        HStack(spacing: 6) {
            if alignment == .trailing { Text((t.mascot?.name(chinese: zh) ?? teamName(t)).uppercased()).font(Self.cond(14)) }
            if let m = t.mascot { TeamMascotBadge(mascot: m, size: 22) }
            if alignment == .leading { Text((t.mascot?.name(chinese: zh) ?? teamName(t)).uppercased()).font(Self.cond(14)) }
        }
        .foregroundStyle(.white)
        .lineLimit(1)
        .minimumScaleFactor(0.6)
    }

    // MARK: Box score

    private var columns: [String] {
        RecapStat.allCases.map { $0.short(chinese: zh) }
            + (game.tracksShots == true ? [zh ? "投篮" : "FG"] : [])
            + (showsThrees ? [zh ? "三分" : "3PT"] : [])
            + (showsFreeThrows ? [zh ? "罚球" : "FT"] : [])
            + (game.countsTurnovers ? [zh ? "失误" : "TO"] : [])
            + (game.countsFouls ? [zh ? "犯规" : "PF"] : [])
    }

    /// By kind of shot (13 Dec 2026): a column only when someone took one.
    private var showsThrees: Bool { game.tracksShots == true && game.anyoneShot(3) }
    private var showsFreeThrows: Bool { game.tracksShots == true && game.oneIsFreeThrow && game.anyoneShot(1) }

    private static let shotColumns: Set<String> = ["FG", "投篮", "3PT", "三分", "FT", "罚球"]

    private var boxScore: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionTitle(zh ? "技术统计" : "BOX SCORE")
            if wide && groups.count == 2 {
                HStack(alignment: .top, spacing: 14) {
                    ForEach(Array(groups.enumerated()), id: \.offset) { _, g in boxTable(g.team, g.lines) }
                }
            } else {
                VStack(spacing: 14) {
                    ForEach(Array(groups.enumerated()), id: \.offset) { _, g in boxTable(g.team, g.lines) }
                }
            }
        }
        .accessibilityIdentifier("recap.box")
    }

    /// The full table where it fits; on a phone the five counting columns,
    /// with FG · TO · PF under the name.
    private func boxTable(_ t: GameTeam?, _ rows: [SessionPlayerStats]) -> some View {
        ViewThatFits(in: .horizontal) {
            boxTable(t, rows, narrow: false)
            boxTable(t, rows, narrow: true)
        }
    }

    private func shotCell(_ t: ShotTally?) -> some View {
        let t = t ?? ShotTally()
        return Text(t.attempts > 0 ? t.text : "–")
            .font(Self.cond(15, .semibold)).foregroundStyle(.white.opacity(t.attempts > 0 ? 0.9 : 0.3)).frame(width: 40)
    }

    private func extrasLine(_ line: SessionPlayerStats) -> String? {
        var parts: [String] = []
        if game.tracksShots == true, let s = game.shooting(for: line.playerId), s.attempts > 0 { parts.append("FG \(s.made)/\(s.attempts)") }
        if let t = game.threes(for: line.playerId), t.attempts > 0 { parts.append("\(zh ? "三分" : "3PT") \(t.text)") }
        if let f = game.freeThrows(for: line.playerId), f.attempts > 0 { parts.append("\(zh ? "罚球" : "FT") \(f.text)") }
        if game.countsTurnovers { parts.append("\(zh ? "失误" : "TO") \(line.turnovers)") }
        if game.countsFouls { parts.append("\(zh ? "犯规" : "PF") \(line.fouls)") }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    private func boxTable(_ t: GameTeam?, _ rows: [SessionPlayerStats], narrow: Bool) -> some View {
        let shown = narrow ? Array(columns.prefix(5)) : columns
        let teamLeads = Set(GameRecapFacts.leaders(of: rows).flatMap { l in l.leads.map { "\(l.playerId)\($0)" } })
        return VStack(spacing: 0) {
            HStack(spacing: 8) {
                if let t, let m = t.mascot { TeamMascotBadge(mascot: m, size: 26) }
                Text((t.map(teamName) ?? (zh ? "球员" : "Players")).uppercased())
                    .font(Self.cond(18))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                if let t {
                    Text("\(game.score(for: t.id))").font(Self.cond(18)).foregroundStyle(.white.opacity(0.5)).monospacedDigit()
                }
                Spacer(minLength: 6)
                ForEach(shown, id: \.self) { c in
                    Text(c).font(Self.cond(12, .semibold)).foregroundStyle(.white.opacity(0.5)).frame(width: Self.shotColumns.contains(c) ? 40 : 30)
                }
            }
            .padding(.bottom, 8)
            ForEach(Array(rows.enumerated()), id: \.element.playerId) { i, line in
                HStack(spacing: 8) {
                    if !narrow { Text("\(i + 1)").font(Self.cond(13, .semibold)).foregroundStyle(.white.opacity(0.35)).frame(width: 14) }
                    avatar(line.playerId, narrow ? 26 : 30)
                    VStack(alignment: .leading, spacing: 0) {
                        HStack(spacing: 4) {
                            Text(name(line.playerId))
                                .font(Self.cond(16, line.playerId == mvp ? .heavy : .semibold))
                                .foregroundStyle(.white)
                                .lineLimit(1)
                                .minimumScaleFactor(0.75)
                            if line.playerId == mvp { Image(systemName: "crown.fill").font(.system(size: 10)).foregroundStyle(Self.gold) }
                        }
                        if narrow, let extras = extrasLine(line) {
                            Text(extras).font(Self.cond(12, .medium)).foregroundStyle(.white.opacity(0.5)).lineLimit(1)
                        }
                    }
                    .frame(minWidth: narrow ? 0 : 130, alignment: .leading)
                    Spacer(minLength: 6)
                    ForEach(RecapStat.allCases, id: \.self) { stat in
                        let v = stat.value(line)
                        Text("\(v)")
                            .font(Self.cond(17, v > 0 ? .bold : .regular))
                            .foregroundStyle(teamLeads.contains("\(line.playerId)\(stat)") ? Self.gold : .white.opacity(v > 0 ? 1 : 0.3))
                            .frame(width: 30)
                    }
                    if !narrow && game.tracksShots == true {
                        let s = game.shooting(for: line.playerId) ?? (0, 0)
                        Text(s.attempts > 0 ? "\(s.made)/\(s.attempts)" : "–")
                            .font(Self.cond(15, .semibold)).foregroundStyle(.white.opacity(s.attempts > 0 ? 0.9 : 0.3)).frame(width: 40)
                            .accessibilityIdentifier("recap.shooting")
                    }
                    if !narrow && showsThrees { shotCell(game.threes(for: line.playerId)) }
                    if !narrow && showsFreeThrows { shotCell(game.freeThrows(for: line.playerId)) }
                    if !narrow && game.countsTurnovers {
                        Text("\(line.turnovers)").font(Self.cond(17, .regular)).foregroundStyle(.white.opacity(line.turnovers > 0 ? 0.85 : 0.3)).frame(width: 30)
                    }
                    if !narrow && game.countsFouls {
                        Text("\(line.fouls)").font(Self.cond(17, .regular)).foregroundStyle(.white.opacity(line.fouls > 0 ? 0.85 : 0.3)).frame(width: 30)
                    }
                }
                .monospacedDigit()
                .padding(.vertical, 7)
                .overlay(alignment: .top) { Rectangle().fill(.white.opacity(0.06)).frame(height: 1) }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity)
        .background(Self.pane, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(.white.opacity(0.06)))
    }

    // MARK: Pieces

    private func sectionTitle(_ text: String) -> some View {
        Text(text)
            .font(Self.cond(18))
            .tracking(0.6)
            .foregroundStyle(Self.orange)
    }

    private func rankedRow(rank: Int, id: UUID, value: String, highlight: Bool) -> some View {
        HStack(spacing: 10) {
            Text("\(rank)").font(Self.cond(18)).foregroundStyle(.white.opacity(0.6)).frame(width: 18)
            Rectangle().fill(highlight ? Self.orange : .clear).frame(width: 2, height: 30)
            avatar(id, 34)
            Text(name(id)).font(Self.cond(18, .semibold)).foregroundStyle(.white).lineLimit(1)
            Spacer()
            Text(value).font(Self.cond(26)).foregroundStyle(.white).monospacedDigit()
        }
    }

    @ViewBuilder
    private func portrait(_ s: Student, size: CGSize, fadeLeading: Bool) -> some View {
        if s.photoData(for: .appPhotos) != nil || s.thumbnailData(for: .appPhotos) != nil {
            CourtCardPhoto(student: s, ink: .white, size: size, fadeLeading: fadeLeading)
                .frame(width: size.width, height: size.height)
        } else {
            avatar(s.id, min(size.width, size.height) * 0.62)
                .frame(width: size.width, height: size.height)
        }
    }

    @ViewBuilder
    private func avatar(_ id: UUID, _ size: CGFloat) -> some View {
        if let s = student(id) {
            StudentAvatarView(student: s, size: size)
                .environment(\.photoBackdropOverride, GameTeamBackdrop.hex(for: team(of: id), on: true))
        } else {
            Circle().fill(Color.white.opacity(0.12)).frame(width: size, height: size)
        }
    }

    // MARK: History (records and career highs)

    /// The class's played games before this one: earlier sessions of the
    /// same class (sessions that did not happen left out, staff coaches'
    /// lines stripped) and this session's earlier games.
    private func loadHistory() -> [SessionGame] {
        let dm = SwiftDataManager.shared
        let earlierHere = allGamesInSession.filter { $0.id != game.id && $0.gameNumber < game.gameNumber && GameStatsReport.played($0) }
        guard let me = dm.sessionEvents.first(where: { $0.id == game.sessionId }), let pid = me.programId else { return earlierHere }
        let coachIds = Set(dm.staffCoaches.map(\.id))
        let earlier = dm.sessionEvents.filter { $0.programId == pid && $0.id != me.id && $0.startTime < me.startTime && !SessionLifecycle.didNotHappen($0) }
        return earlier.flatMap { GameStatsReport.withoutPlayers(coachIds, in: $0).games.filter(GameStatsReport.played) } + earlierHere
    }
}

/// The side-by-side score keeps its size (so the layout is rejected when it
/// does not fit); the stacked one shrinks to the room it has.
private struct ScoreSizing: ViewModifier {
    let fixed: Bool
    func body(content: Content) -> some View {
        if fixed { content.fixedSize() } else { content.minimumScaleFactor(0.5) }
    }
}
