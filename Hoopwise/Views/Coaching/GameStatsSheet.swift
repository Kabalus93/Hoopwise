import SwiftUI
import ImageIO

// THE GAME STATS SHEET (9 Dec 2026, Luther, after a 3v3 to 100 between the
// coaches: "I'd like a way to export stats in a sheet post games … just one
// page export that can be shared in the group chat. clean with each's stats.
// today I had to take these screenshots and share it with them").
//
// ONE A4 page for the people who played: the score, who led what, how the two
// teams compared (when there is room), and every player's line — the counted
// stats and, beside them, a few numbers worked out from those (points per
// shot, usage, assists per turnover, efficiency, plus-minus). A column shows
// only when the game recorded it. One game, or several games of the session
// added up. Light or dark. The page is a SwiftUI view drawn by ImageRenderer
// into the PDF context (text stays text); the picture is the same page.
// The numbers: Services/GameBox.swift. Language: Languages by Area → Game recap.

/// Everything the page prints, as plain values.
struct GameStatsSheetFacts {
    var sheet = GameBox.Sheet()
    var names: [UUID: String] = [:]
    var faces: [UUID: UIImage] = [:]
    /// The session's name — the page's title when there is no score to lead with.
    var title = ""
    var whenLine = ""
    var academy = ""
    /// The session's organization (ORGANIZATIONS.md) — its logo on the page.
    var organizationId: UUID?
    /// One game between two teams: the recap's paired rows.
    var comparison: [GameRecapFacts.Comparison] = []
    var chinese = false
    var dark = false
    /// One game played in quarters, with its stats logged by quarter: the
    /// score line on the first page and a second page, quarter by quarter.
    var split: QuarterSplit?

    /// A game split by quarter, as the sheet prints it (GameQuarters).
    struct QuarterSplit {
        struct Team: Identifiable {
            let id: UUID
            var name: String
            var colorHex: String
            var total: Int
            /// Points in each quarter, in `quarters` order.
            var byQuarter: [Int]
            /// The players, in the first page's order (empty = a score pad).
            var players: [UUID]
        }
        var quarters: [GameQuarters.Quarter]
        var teams: [Team]
        var turnovers = false
        var fouls = false
        var shots = false
        var freeThrows = false
    }

    func name(_ id: UUID) -> String { names[id] ?? (chinese ? "队员" : "Player") }

    static func teamName(_ raw: String, chinese: Bool) -> String {
        TeamMascot(colorName: raw)?.name(chinese: chinese) ?? raw
    }

    /// `session` nil = a scratch game (the gallery): nothing but the games is read.
    @MainActor
    static func make(games: [SessionGame], session: SessionEvent?, name: (UUID) -> String?,
                     faces: [UUID: UIImage] = [:], advanced: Bool = true, byQuarter: Bool = true,
                     chinese: Bool, dark: Bool = false, organization: UUID? = nil) -> GameStatsSheetFacts {
        let now = Date()
        let host = session ?? SessionEvent(programId: nil, title: "", date: now, startTime: now,
                                           endTime: now.addingTimeInterval(3600), status: .completed, attendeeIds: [])
        var f = GameStatsSheetFacts()
        f.chinese = chinese
        f.dark = dark
        f.sheet = GameBox.sheet(games: games, in: host, advanced: advanced)
        for id in f.sheet.groups.flatMap(\.lines).map(\.playerId) {
            if let n = name(id), !n.isEmpty { f.names[id] = n }
        }
        f.faces = faces
        f.academy = ProgramGuideStore.academyName(for: organization)
        f.organizationId = organization
        f.title = (session?.title ?? "").trimmingCharacters(in: .whitespacesAndNewlines)

        var parts: [String] = []
        if let session {
            parts.append(session.startTime.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated).year()
                .locale(Locale(identifier: chinese ? "zh_CN" : "en_GB"))))
            let place = (session.location ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            if !place.isEmpty { parts.append(place) }
        }
        if let side = f.sheet.side { parts.append(GameBox.formatLabel(side)) }
        if f.sheet.gameNumbers.count == 1, let n = f.sheet.gameNumbers.first {
            parts.append(chinese ? "第 \(n) 场" : "Game \(n)")
            if let minutes = f.sheet.lengthMinutes { parts.append(chinese ? "\(minutes) 分钟" : "\(minutes) min") }
        } else if f.sheet.gameNumbers.count > 1 {
            parts.append(chinese ? "\(f.sheet.gameNumbers.count) 场比赛" : "\(f.sheet.gameNumbers.count) games")
        }
        f.whenLine = parts.joined(separator: "  ·  ")

        // The paired rows, for one game between two teams that both have
        // players (against a score pad every row of theirs would read 0).
        if f.sheet.gameIds.count == 1, f.sheet.groups.count == 2,
           f.sheet.groups.allSatisfy({ !$0.lines.isEmpty }),
           let game = games.first(where: { $0.id == f.sheet.gameIds[0] }) {
            let teams = game.activeTeams.isEmpty ? game.teams : game.activeTeams
            if teams.count == 2 {
                // A row where neither team has anything says nothing.
                f.comparison = GameRecapFacts.comparison(game: game, left: teams[0], right: teams[1], chinese: chinese)
                    .filter { $0.left != 0 || $0.right != 0 }
            }
        }

        // By quarter: one game whose stats know their quarter.
        if byQuarter, f.sheet.gameIds.count == 1,
           let game = games.first(where: { $0.id == f.sheet.gameIds[0] }) {
            f.split = quarterSplit(game, sheet: f.sheet)
        }
        return f
    }

    static func quarterSplit(_ game: SessionGame, sheet: GameBox.Sheet) -> QuarterSplit? {
        guard GameQuarters.isSplit(game) else { return nil }
        let quarters = GameQuarters.quarters(of: game)
        guard !quarters.isEmpty else { return nil }
        let order = sheet.groups.flatMap(\.lines).map(\.playerId)
        let court = game.activeTeams.isEmpty ? game.teams : game.activeTeams
        let teams: [QuarterSplit.Team] = court.map { team in
            // Everyone the first page lists for this team, then anyone who
            // only shows up in a quarter.
            var players = order.filter { id in
                sheet.groups.first { $0.teamId == team.id }?.lines.contains { $0.playerId == id }
                    ?? (game.team(of: id) == team.id)
            }
            for q in quarters {
                for (id, teamId) in q.teams where teamId == team.id && !players.contains(id) { players.append(id) }
            }
            return QuarterSplit.Team(id: team.id, name: team.name, colorHex: team.colorHex,
                                     total: game.score(for: team.id),
                                     byQuarter: quarters.map { $0.teamPoints[team.id] ?? 0 },
                                     players: players)
        }
        return QuarterSplit(quarters: quarters, teams: teams,
                            turnovers: game.countsTurnovers, fouls: game.countsFouls,
                            shots: game.tracksShots == true,
                            freeThrows: game.oneIsFreeThrow && quarters.contains { q in q.lines.values.contains { $0.freeThrows.attempts > 0 } })
    }

    var fileStem: String {
        let teams = sheet.groups.compactMap { $0.teamId == nil ? nil : $0.name }.joined(separator: "-")
        let raw = "GameStats_" + (teams.isEmpty ? title : teams)
        let bad = CharacterSet(charactersIn: "/\\:?%*|\"<>").union(.newlines).union(.controlCharacters)
        let clean = raw.components(separatedBy: bad).joined().replacingOccurrences(of: " ", with: "_")
        return String(clean.prefix(80)).trimmingCharacters(in: CharacterSet(charactersIn: "_"))
    }
}

/// The page: A4 portrait.
struct GameStatsSheetPage: View {
    let facts: GameStatsSheetFacts
    static let size = CGSize(width: 595, height: 842)
    private static let margin: CGFloat = 30
    private static var contentWidth: CGFloat { size.width - 2 * margin }

    private var zh: Bool { facts.chinese }
    private var dark: Bool { facts.dark }
    private var sheet: GameBox.Sheet { facts.sheet }

    // MARK: Palette

    private var c: GameStatsInk { GameStatsInk(dark: dark) }
    private var ink: Color { c.ink }
    private var paper: Color { c.paper }
    private var soft: Color { c.soft }
    private var faint: Color { c.faint }
    private var hair: Color { c.hair }
    private var band: Color { c.band }
    private var accent: Color { c.accent }
    private var lead: Color { c.lead }
    private func cond(_ size: CGFloat, _ weight: Font.Weight = .heavy) -> Font { c.cond(size, weight) }
    private func teamColor(_ hex: String) -> Color { c.teamColor(hex) }

    // MARK: How much fits

    private enum Compare { case none, compact, tall }

    private var hasScoreboard: Bool { sheet.groups.count == 2 && sheet.groups.allSatisfy { $0.score != nil } }

    /// The tables printed: a team without players (a Game Day's score pad)
    /// has its score in the scoreboard and no empty table.
    private var shownGroups: [GameBox.Group] { sheet.groups.filter { !$0.lines.isEmpty } }

    /// The room the players' rows share, once everything else is counted.
    private var roomForRows: CGFloat {
        let header: CGFloat = (hasScoreboard ? 118 : 74 + (sheet.results.isEmpty ? 0 : 26))
            + (facts.split == nil ? 0 : 16 + CGFloat(facts.split?.teams.count ?? 0) * 15)
        let leaders: CGFloat = sheet.leaders.isEmpty ? 0 : 82
        let groups = CGFloat(shownGroups.count) * 66
        let notes: CGFloat = 44
        return Self.size.height - 52 - header - leaders - groups - notes
    }

    private var compare: Compare {
        guard !facts.comparison.isEmpty else { return .none }
        let rows = CGFloat(max(1, sheet.players))
        if roomForRows - tallCompareHeight >= rows * 26 { return .tall }
        if roomForRows - compactCompareHeight >= rows * 19 { return .compact }
        return .none
    }

    private var tallCompareHeight: CGFloat { 44 + CGFloat(facts.comparison.count) * 21 }
    private var compactCompareHeight: CGFloat { 44 + CGFloat((facts.comparison.count + 1) / 2) * 21 }

    private var rowHeight: CGFloat {
        let rows = CGFloat(max(1, sheet.players))
        let taken: CGFloat = switch compare {
        case .none: 0
        case .compact: compactCompareHeight
        case .tall: tallCompareHeight
        }
        return min(34, max(10.5, (roomForRows - taken) / rows))
    }

    // MARK: Columns

    private func weight(_ c: GameBox.Column) -> CGFloat {
        switch c {
        case .games: 0.8
        case .minutes, .points, .rebounds: 0.9
        case .fieldGoals, .threes, .freeThrows: 1.3
        case .fieldGoalShare, .pointsPerShot: 1.1
        case .reboundKinds, .assistTurnover: 1.15
        case .assists, .steals, .blocks: 0.85
        case .turnovers, .fouls: 0.8
        case .usage: 1.05
        case .efficiency, .plusMinus: 0.95
        }
    }

    /// A weight of one, in points: what the columns leave the names.
    private var unit: CGFloat {
        let total = sheet.columns.reduce(0) { $0 + weight($1) }
        guard total > 0 else { return 30 }
        return min(40, (Self.contentWidth - 128) / total)
    }

    private func width(_ c: GameBox.Column) -> CGFloat { (weight(c) * unit).rounded(.down) }
    private var figure: CGFloat { min(12.5, max(7, min(rowHeight * 0.44, unit * 0.43))) }

    // MARK: Body

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            topLine
            if sheet.isEmpty {
                Text(zh ? "还没有比赛数据" : "No game has been played yet")
                    .font(cond(18, .semibold)).foregroundStyle(soft).padding(.top, 40)
            } else {
                if hasScoreboard { scoreboard } else { titleBlock }
                if !sheet.leaders.isEmpty { leaders.padding(.top, 14) }
                if compare != .none { comparison.padding(.top, 14) }
                ForEach(shownGroups) { table($0).padding(.top, 14) }
            }
            Spacer(minLength: 0)
            notes
        }
        .foregroundStyle(ink)
        .padding(.horizontal, Self.margin).padding(.top, 26).padding(.bottom, 22)
        .frame(width: Self.size.width, height: Self.size.height, alignment: .topLeading)
        .background(paper)
        .environment(\.colorScheme, dark ? .dark : .light)
    }

    private var topLine: some View {
        GameStatsTopLine(facts: facts, ink: c)
    }

    // MARK: Score

    private var scoreboard: some View {
        let l = sheet.groups[0], r = sheet.groups[1]
        let ls = l.score ?? 0, rs = r.score ?? 0
        return VStack(spacing: 8) {
            HStack(spacing: 10) {
                scoreTeam(l, leading: true)
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text("\(ls)").foregroundStyle(ink.opacity(ls >= rs ? 1 : 0.4))
                    Text("–").font(cond(26, .medium)).foregroundStyle(faint)
                    Text("\(rs)").foregroundStyle(ink.opacity(rs >= ls ? 1 : 0.4))
                }
                .font(cond(50)).monospacedDigit().lineLimit(1).fixedSize()
                scoreTeam(r, leading: false)
            }
            Text(facts.whenLine).font(.system(size: 9.5, weight: .medium)).foregroundStyle(soft).lineLimit(1)
            if let split = facts.split {
                GameStatsQuarterLine(split: split, ink: c, chinese: zh, size: 10).padding(.top, 2)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 10).padding(.horizontal, 12)
        .background(band, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .padding(.top, 10)
    }

    private func scoreTeam(_ g: GameBox.Group, leading: Bool) -> some View {
        let name = Text(GameStatsSheetFacts.teamName(g.name, chinese: zh).uppercased())
            .font(cond(17)).lineLimit(2).minimumScaleFactor(0.7)
            .multilineTextAlignment(leading ? .leading : .trailing)
        return HStack(spacing: 8) {
            if leading { mark(g.name, g.colorHex, 36) }
            VStack(alignment: leading ? .leading : .trailing, spacing: 1) {
                name
                if g.won == true {
                    Text(zh ? "胜" : "WIN").font(cond(9)).kerning(1).foregroundStyle(accent)
                }
            }
            if !leading { mark(g.name, g.colorHex, 36) }
        }
        .frame(maxWidth: .infinity, alignment: leading ? .leading : .trailing)
    }

    private func mark(_ rawName: String, _ hex: String, _ size: CGFloat) -> some View {
        c.mark(rawName, hex, size)
    }

    /// No single score to lead with: the session's name, then each game's result.
    private var titleBlock: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(facts.title.isEmpty ? (zh ? "比赛数据" : "Game stats") : facts.title)
                .font(cond(24)).lineLimit(1).minimumScaleFactor(0.6)
            Text(facts.whenLine).font(.system(size: 9.5, weight: .medium)).foregroundStyle(soft).lineLimit(1)
            if let split = facts.split {
                GameStatsQuarterLine(split: split, ink: c, chinese: zh, size: 10).padding(.top, 2)
            }
            if !sheet.results.isEmpty {
                HStack(spacing: 6) {
                    ForEach(sheet.results.prefix(8)) { result in
                        // The teams as their marks: names here ran out of room.
                        HStack(spacing: 4) {
                            Text(zh ? "第\(result.number)场" : "G\(result.number)").foregroundStyle(soft)
                            mark(result.left.name, result.left.colorHex, 13)
                            Text("\(result.left.score)").foregroundStyle(ink.opacity(result.left.score >= result.right.score ? 1 : 0.45))
                            Text("–").foregroundStyle(faint)
                            Text("\(result.right.score)").foregroundStyle(ink.opacity(result.right.score >= result.left.score ? 1 : 0.45))
                            mark(result.right.name, result.right.colorHex, 13)
                        }
                        .font(cond(10.5, .bold)).monospacedDigit().lineLimit(1).fixedSize()
                        .padding(.horizontal, 8).padding(.vertical, 4)
                        .background(band, in: Capsule())
                    }
                    if sheet.results.count > 8 {
                        Text("+\(sheet.results.count - 8)").font(cond(9.5, .semibold)).foregroundStyle(soft)
                    }
                }
                .padding(.top, 4)
            }
        }
        .padding(.top, 10)
    }

    // MARK: Leaders

    private var leaders: some View {
        VStack(alignment: .leading, spacing: 6) {
            sectionTitle(zh ? "数据王" : "LEADERS")
            HStack(spacing: 6) {
                ForEach(sheet.leaders) { leader in
                    VStack(alignment: .leading, spacing: 1) {
                        HStack(alignment: .firstTextBaseline, spacing: 3) {
                            Text("\(leader.value)").font(cond(24)).monospacedDigit()
                            Text(leader.stat.short(chinese: zh)).font(cond(9)).foregroundStyle(accent)
                        }
                        HStack(spacing: 4) {
                            face(leader.playerId, 15)
                            Text(facts.name(leader.playerId) + (leader.tied ? (zh ? "（并列）" : " (tied)") : ""))
                                .font(cond(10, .semibold)).foregroundStyle(soft).lineLimit(1).minimumScaleFactor(0.7)
                        }
                    }
                    .padding(.horizontal, 9).padding(.vertical, 6)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(band, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                }
            }
        }
    }

    private func sectionTitle(_ text: String) -> some View {
        Text(text).font(cond(9.5)).kerning(1.3).foregroundStyle(accent)
    }

    // MARK: Team comparison

    private var comparison: some View {
        let l = sheet.groups[0], r = sheet.groups[1]
        let rows = facts.comparison
        return VStack(alignment: .leading, spacing: 6) {
            HStack {
                sectionTitle(GameStatsSheetFacts.teamName(l.name, chinese: zh).uppercased())
                Spacer()
                sectionTitle(zh ? "球队对比" : "TEAM COMPARISON").opacity(0.75)
                Spacer()
                sectionTitle(GameStatsSheetFacts.teamName(r.name, chinese: zh).uppercased())
            }
            if compare == .tall {
                VStack(spacing: 0) { ForEach(rows) { compareRow($0, l, r) } }
            } else {
                let half = (rows.count + 1) / 2
                HStack(alignment: .top, spacing: 18) {
                    VStack(spacing: 0) { ForEach(rows.prefix(half)) { compareRow($0, l, r) } }
                    VStack(spacing: 0) { ForEach(rows.dropFirst(half)) { compareRow($0, l, r) } }
                }
            }
        }
        .padding(.horizontal, 12).padding(.vertical, 9)
        .background(band, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private func compareRow(_ row: GameRecapFacts.Comparison, _ l: GameBox.Group, _ r: GameBox.Group) -> some View {
        let leftBetter = row.lowerIsBetter ? row.left < row.right : row.left > row.right
        let rightBetter = row.lowerIsBetter ? row.right < row.left : row.right > row.left
        let even = row.left == row.right
        return VStack(spacing: 2) {
            HStack(alignment: .firstTextBaseline) {
                Text(row.text.left).font(cond(12.5)).foregroundStyle(ink.opacity(leftBetter || even ? 1 : 0.5))
                Spacer()
                Text(row.label).font(cond(8.5, .medium)).foregroundStyle(soft)
                Spacer()
                Text(row.text.right).font(cond(12.5)).foregroundStyle(ink.opacity(rightBetter || even ? 1 : 0.5))
            }
            .monospacedDigit().lineLimit(1)
            GeometryReader { geo in
                let total = max(row.left + row.right, 0.0001)
                let share = row.left + row.right == 0 ? 0.5 : row.left / total
                HStack(spacing: 3) {
                    Capsule().fill(teamColor(l.colorHex).opacity(leftBetter || even ? 1 : 0.35))
                        .frame(width: max(2, (geo.size.width - 3) * share))
                    Capsule().fill(teamColor(r.colorHex).opacity(rightBetter || even ? 1 : 0.35))
                }
            }
            .frame(height: 2.5)
        }
        .frame(height: 21)
    }

    // MARK: Box score

    private func table(_ group: GameBox.Group) -> some View {
        let bests = best(in: group)
        return VStack(spacing: 0) {
            HStack(spacing: 0) {
                groupTitle(group)
                Spacer(minLength: 4)
                ForEach(sheet.columns) { column in
                    Text(column.header(chinese: zh))
                        .font(cond(min(8.5, unit * 0.3), .bold))
                        .foregroundStyle(column.isAdvanced ? accent : soft)
                        .lineLimit(1).minimumScaleFactor(0.6)
                        .frame(width: width(column), height: 22, alignment: .bottom)
                        .padding(.bottom, 3)
                        .background(column.isAdvanced ? band : .clear)
                }
            }
            ForEach(group.lines) { line in
                row(line, bests: bests)
            }
            if group.teamId != nil, group.lines.count > 1 {
                totalRow(group)
            }
        }
        .overlay(alignment: .bottom) { Rectangle().fill(hair).frame(height: 0.5) }
    }

    private func groupTitle(_ g: GameBox.Group) -> some View {
        HStack(spacing: 6) {
            if g.teamId != nil {
                RoundedRectangle(cornerRadius: 1.5).fill(teamColor(g.colorHex)).frame(width: 3, height: 16)
                mark(g.name, g.colorHex, 20)
                Text(GameStatsSheetFacts.teamName(g.name, chinese: zh).uppercased()).font(cond(14)).lineLimit(1).minimumScaleFactor(0.6)
                if let score = g.score {
                    Text("\(score)").font(cond(14)).foregroundStyle(soft).monospacedDigit()
                } else if g.wins + g.losses > 0 {
                    Text(zh ? "\(g.wins)胜\(g.losses)负" : "\(g.wins)–\(g.losses)").font(cond(12, .semibold)).foregroundStyle(soft)
                }
            } else {
                Text(zh ? "球员" : "PLAYERS").font(cond(14))
            }
        }
        .frame(height: 25, alignment: .bottom)
    }

    /// The most of each counted stat in this table (above zero).
    private func best(in group: GameBox.Group) -> [GameBox.Column: Int] {
        var out: [GameBox.Column: Int] = [:]
        let pairs: [(GameBox.Column, RecapStat)] = [(.points, .points), (.rebounds, .rebounds), (.assists, .assists),
                                                    (.steals, .steals), (.blocks, .blocks)]
        for (column, stat) in pairs {
            if let top = group.lines.map({ $0.value(stat) }).max(), top > 0 { out[column] = top }
        }
        return out
    }

    private func value(_ column: GameBox.Column, _ line: GameBox.Line) -> Int? {
        switch column {
        case .points: line.points
        case .rebounds: line.rebounds
        case .assists: line.assists
        case .steals: line.steals
        case .blocks: line.blocks
        default: nil
        }
    }

    private func row(_ line: GameBox.Line, bests: [GameBox.Column: Int]) -> some View {
        let h = rowHeight
        let nameSize = min(13, max(7.5, h * 0.46))
        return HStack(spacing: 0) {
            HStack(spacing: 5) {
                if h >= 15 { face(line.playerId, min(22, h - 7)) }
                Text(facts.name(line.playerId))
                    .font(cond(nameSize, line.playerId == sheet.mvp ? .heavy : .semibold))
                    .foregroundStyle(line.hasStats ? ink : soft)
                    .lineLimit(1).minimumScaleFactor(0.65)
                if line.playerId == sheet.mvp {
                    Image(systemName: "crown.fill").font(.system(size: nameSize * 0.62)).foregroundStyle(lead)
                }
            }
            Spacer(minLength: 4)
            ForEach(sheet.columns) { column in
                let leads = value(column, line).map { $0 > 0 && $0 == bests[column] } ?? false
                let quiet = GameBox.isQuiet(column, line)
                Text(GameBox.text(column, line))
                    .font(cond(figure, quiet ? .regular : (column == .points || leads ? .heavy : .semibold)))
                    .foregroundStyle(leads ? lead : (quiet ? faint : ink))
                    .monospacedDigit().lineLimit(1).minimumScaleFactor(0.6)
                    .frame(width: width(column), height: h)
                    .background(column.isAdvanced ? band : .clear)
            }
        }
        .frame(height: h)
        .overlay(alignment: .top) { Rectangle().fill(hair).frame(height: 0.5) }
    }

    private func totalRow(_ group: GameBox.Group) -> some View {
        HStack(spacing: 0) {
            Text(zh ? "全队" : "TEAM").font(cond(min(10, figure), .heavy)).kerning(0.8).foregroundStyle(soft)
            Spacer(minLength: 4)
            ForEach(sheet.columns) { column in
                Text(GameBox.text(column, group.total, total: true))
                    .font(cond(figure, .heavy))
                    .monospacedDigit().lineLimit(1).minimumScaleFactor(0.6)
                    .frame(width: width(column), height: 19)
                    .background(column.isAdvanced ? band : .clear)
            }
        }
        .frame(height: 19)
        .overlay(alignment: .top) { Rectangle().fill(ink.opacity(0.45)).frame(height: 0.75) }
    }

    // MARK: Pieces

    @ViewBuilder
    private func face(_ id: UUID, _ size: CGFloat) -> some View {
        if let image = facts.faces[id] {
            Image(uiImage: image).resizable().interpolation(.high).scaledToFill()
                .frame(width: size, height: size).clipShape(Circle())
                .overlay(Circle().strokeBorder(hair, lineWidth: 0.5))
        }
    }

    /// What the worked-out columns mean, for whoever reads the sheet.
    private var notes: some View {
        let lines = sheet.columns.compactMap { $0.note(chinese: zh) }
        return VStack(alignment: .leading, spacing: 3) {
            if !lines.isEmpty {
                Text(lines.joined(separator: "   ·   "))
                    .font(.system(size: 7, weight: .regular)).foregroundStyle(soft)
                    .lineLimit(3).fixedSize(horizontal: false, vertical: true)
            }
            if sheet.columns.contains(.fieldGoals) == false, !sheet.isEmpty {
                Text(zh ? "本场只记进球，没有记投丢：没有命中率和效率。" : "This game counted makes only — no shooting percentage or efficiency.")
                    .font(.system(size: 7, weight: .regular)).foregroundStyle(soft)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, 8)
    }
}

/// The sheet's colours and type, shared by its pages.
struct GameStatsInk {
    let dark: Bool

    var ink: Color { dark ? .white : .black }
    var paper: Color { dark ? Color(red: 0.045, green: 0.05, blue: 0.07) : .white }
    var soft: Color { ink.opacity(dark ? 0.62 : 0.56) }
    var faint: Color { ink.opacity(dark ? 0.30 : 0.26) }
    var hair: Color { ink.opacity(dark ? 0.13 : 0.14) }
    var band: Color { ink.opacity(dark ? 0.065 : 0.04) }
    var accent: Color { dark ? GameRecapView.orange : Color(red: 0.85, green: 0.32, blue: 0.08) }
    var lead: Color { dark ? GameRecapView.gold : accent }

    func cond(_ size: CGFloat, _ weight: Font.Weight = .heavy) -> Font {
        .system(size: size, weight: weight).width(.condensed)
    }

    func teamColor(_ hex: String) -> Color {
        GameTeam(name: "", colorHex: hex).displayColor(for: dark ? .dark : .light)
    }

    /// The team's animal, else its colour.
    @ViewBuilder
    func mark(_ rawName: String, _ hex: String, _ size: CGFloat) -> some View {
        if let mascot = TeamMascot(colorName: rawName) {
            TeamMascotBadge(mascot: mascot, size: size)
        } else if !hex.isEmpty {
            Circle().fill(teamColor(hex)).frame(width: size * 0.5, height: size * 0.5)
                .overlay(Circle().strokeBorder(hair, lineWidth: 0.5))
                .frame(width: size * 0.7, height: size)
        }
    }
}

/// The academy on the left, what the page is on the right.
struct GameStatsTopLine: View {
    let facts: GameStatsSheetFacts
    let ink: GameStatsInk
    var label: String?

    var body: some View {
        HStack(alignment: .center) {
            Text(facts.academy).withAcademyLogo(16, spacing: 5).environment(\.academyOrganization, facts.organizationId)
                .font(ink.cond(11, .semibold)).foregroundStyle(ink.soft).lineLimit(1)
            Spacer(minLength: 8)
            Text(label ?? (facts.chinese ? "技术统计" : "GAME STATS"))
                .font(ink.cond(11)).kerning(1.6).foregroundStyle(ink.accent)
        }
        .frame(height: 18)
    }
}

/// The score quarter by quarter: Q1 Q2 Q3 Q4 · T, the quarter's better
/// team in full ink.
struct GameStatsQuarterLine: View {
    let split: GameStatsSheetFacts.QuarterSplit
    let ink: GameStatsInk
    let chinese: Bool
    var size: CGFloat = 10

    var body: some View {
        let best = split.quarters.indices.map { i in split.teams.map { $0.byQuarter[i] }.max() ?? 0 }
        let top = split.teams.map(\.total).max() ?? 0
        Grid(alignment: .trailing, horizontalSpacing: size * 1.5, verticalSpacing: size * 0.3) {
            GridRow {
                Text("").gridColumnAlignment(.leading)
                ForEach(split.quarters, id: \.number) { q in
                    Text(GamePeriods.label(q.number, chinese: chinese))
                }
                Text(chinese ? "总分" : "T")
            }
            .font(ink.cond(size * 0.8, .bold)).foregroundStyle(ink.soft)
            ForEach(split.teams) { team in
                GridRow {
                    HStack(spacing: 5) {
                        ink.mark(team.name, team.colorHex, size * 1.4)
                        Text(GameStatsSheetFacts.teamName(team.name, chinese: chinese).uppercased())
                            .font(ink.cond(size, .bold)).lineLimit(1)
                    }
                    .gridColumnAlignment(.leading)
                    ForEach(Array(team.byQuarter.enumerated()), id: \.offset) { i, points in
                        Text("\(points)")
                            .foregroundStyle(points == best[i] && points > 0 ? ink.ink : ink.soft)
                    }
                    Text("\(team.total)")
                        .font(ink.cond(size * 1.1, .heavy))
                        .foregroundStyle(team.total == top ? ink.ink : ink.soft)
                }
                .font(ink.cond(size, .semibold)).monospacedDigit()
            }
        }
        .fixedSize()
    }
}

/// THE SECOND PAGE (14 Dec 2026, Luther: "the coach's game sheet … also
/// show stats per quarter"): the game quarter by quarter — each quarter's
/// score, then every player's line in it, team beside team. Only for one game
/// whose stats were logged by quarter (GameQuarters).
struct GameStatsQuarterPage: View {
    let facts: GameStatsSheetFacts
    let split: GameStatsSheetFacts.QuarterSplit

    private static let margin: CGFloat = 30
    private static let teamGap: CGFloat = 18
    private var zh: Bool { facts.chinese }
    private var c: GameStatsInk { GameStatsInk(dark: facts.dark) }

    private struct Column: Identifiable {
        let id: String
        let title: String
        let weight: CGFloat
        let value: (GameQuarters.Line) -> String
    }

    private var columns: [Column] {
        var out = [
            Column(id: "pts", title: zh ? "得分" : "PTS", weight: 1) { "\($0.points)" },
            Column(id: "reb", title: zh ? "篮板" : "REB", weight: 1) { "\($0.rebounds)" },
            Column(id: "ast", title: zh ? "助攻" : "AST", weight: 1) { "\($0.assists)" },
            Column(id: "stl", title: zh ? "抢断" : "STL", weight: 1) { "\($0.steals)" },
            Column(id: "blk", title: zh ? "盖帽" : "BLK", weight: 1) { "\($0.blocks)" },
        ]
        if split.turnovers { out.append(Column(id: "to", title: zh ? "失误" : "TO", weight: 0.9) { "\($0.turnovers)" }) }
        if split.fouls { out.append(Column(id: "pf", title: zh ? "犯规" : "PF", weight: 0.9) { "\($0.fouls)" }) }
        if split.shots {
            out.append(Column(id: "fg", title: zh ? "投篮" : "FG", weight: 1.35) { $0.fieldGoals.attempts > 0 ? $0.fieldGoals.text : "–" })
        }
        if split.freeThrows {
            out.append(Column(id: "ft", title: zh ? "罚球" : "FT", weight: 1.35) { $0.freeThrows.attempts > 0 ? $0.freeThrows.text : "–" })
        }
        return out
    }

    /// Teams with players get a table; a score pad only its points.
    private var tableTeams: [GameStatsSheetFacts.QuarterSplit.Team] { split.teams.filter { !$0.players.isEmpty } }

    private var rowHeight: CGFloat {
        let n = CGFloat(split.quarters.count)
        let rows = CGFloat(max(1, tableTeams.map(\.players.count).max() ?? 1))
        let header: CGFloat = 92 + CGFloat(split.teams.count) * 18
        let room = GameStatsSheetPage.size.height - 48 - 18 - header - 30 - n * 52
        return min(17, max(8, room / (n * rows)))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            GameStatsTopLine(facts: facts, ink: c, label: zh ? "分节数据" : "BY QUARTER")
            heading.padding(.top, 12)
            ForEach(split.quarters, id: \.number) { quarter($0).padding(.top, 14) }
            Spacer(minLength: 0)
            footnote
        }
        .foregroundStyle(c.ink)
        .padding(.horizontal, Self.margin).padding(.top, 26).padding(.bottom, 22)
        .frame(width: GameStatsSheetPage.size.width, height: GameStatsSheetPage.size.height, alignment: .topLeading)
        .background(c.paper)
        .environment(\.colorScheme, facts.dark ? .dark : .light)
    }

    private var heading: some View {
        HStack(alignment: .center, spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text(zh ? "分节数据" : "Quarter by quarter").font(c.cond(24)).lineLimit(1).minimumScaleFactor(0.7)
                // Beside the score line: the details wrap rather than run out.
                Text(facts.whenLine.components(separatedBy: "  ·  ")
                        .map { $0.replacingOccurrences(of: " ", with: "\u{00A0}") }.joined(separator: " · "))
                    .font(.system(size: 9.5, weight: .medium)).foregroundStyle(c.soft)
                    .lineLimit(3).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            GameStatsQuarterLine(split: split, ink: c, chinese: zh, size: 12)
        }
        .padding(.vertical, 10).padding(.horizontal, 14)
        .background(c.band, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private func quarter(_ q: GameQuarters.Quarter) -> some View {
        let index = split.quarters.firstIndex { $0.number == q.number } ?? 0
        return VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text(GamePeriods.label(q.number, chinese: zh)).font(c.cond(15)).foregroundStyle(c.accent)
                ForEach(Array(split.teams.enumerated()), id: \.element.id) { i, team in
                    if i > 0 { Text("–").font(c.cond(12, .medium)).foregroundStyle(c.faint) }
                    HStack(spacing: 4) {
                        c.mark(team.name, team.colorHex, 15)
                        Text(GameStatsSheetFacts.teamName(team.name, chinese: zh)).font(c.cond(11, .semibold)).foregroundStyle(c.soft)
                        Text("\(team.byQuarter[index])").font(c.cond(14)).monospacedDigit()
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(.bottom, 2)
            .overlay(alignment: .bottom) { Rectangle().fill(c.ink.opacity(0.4)).frame(height: 0.75) }
            HStack(alignment: .top, spacing: Self.teamGap) {
                ForEach(tableTeams) { team in
                    table(team, q).frame(maxWidth: .infinity, alignment: .topLeading)
                }
            }
        }
    }

    private func table(_ team: GameStatsSheetFacts.QuarterSplit.Team, _ q: GameQuarters.Quarter) -> some View {
        let tables = CGFloat(max(1, tableTeams.count))
        let width = (GameStatsSheetPage.size.width - 2 * Self.margin - (tables - 1) * Self.teamGap) / tables
        let total = columns.reduce(0) { $0 + $1.weight }
        let unit = min(30, (width - 78) / max(1, total))
        let h = rowHeight
        let figure = min(10.5, max(6.5, min(h * 0.62, unit * 0.48)))
        let best = q.lines.filter { team.players.contains($0.key) }.map(\.value.points).max() ?? 0
        return VStack(spacing: 0) {
            HStack(spacing: 0) {
                HStack(spacing: 4) {
                    RoundedRectangle(cornerRadius: 1).fill(c.teamColor(team.colorHex)).frame(width: 2.5, height: 9)
                    Text(GameStatsSheetFacts.teamName(team.name, chinese: zh).uppercased())
                        .font(c.cond(8.5, .bold)).kerning(0.6).foregroundStyle(c.soft).lineLimit(1)
                }
                Spacer(minLength: 2)
                ForEach(columns) { col in
                    Text(col.title).font(c.cond(min(8, unit * 0.32), .bold)).foregroundStyle(c.soft)
                        .lineLimit(1).minimumScaleFactor(0.6)
                        .frame(width: (col.weight * unit).rounded(.down))
                }
            }
            .frame(height: 13)
            ForEach(team.players, id: \.self) { id in
                let line = q.lines[id] ?? GameQuarters.Line()
                HStack(spacing: 0) {
                    Text(facts.name(id))
                        .font(c.cond(min(11, max(7, h * 0.62)), .semibold))
                        .foregroundStyle(line.isEmpty ? c.soft : c.ink)
                        .lineLimit(1).minimumScaleFactor(0.65)
                    Spacer(minLength: 2)
                    ForEach(columns) { col in
                        let v = col.value(line)
                        let quiet = v == "0" || v == "–"
                        let leads = col.id == "pts" && line.points > 0 && line.points == best
                        Text(v)
                            .font(c.cond(figure, quiet ? .regular : (col.id == "pts" ? .heavy : .semibold)))
                            .foregroundStyle(leads ? c.lead : (quiet ? c.faint : c.ink))
                            .monospacedDigit().lineLimit(1).minimumScaleFactor(0.6)
                            .frame(width: (col.weight * unit).rounded(.down), height: h)
                    }
                }
                .frame(height: h)
                .overlay(alignment: .top) { Rectangle().fill(c.hair).frame(height: 0.5) }
            }
        }
    }

    /// Whether the quarters add up to the game: stats logged before quarters
    /// were recorded are on the first page only.
    private var footnote: some View {
        let splitAll = split.teams.allSatisfy { $0.byQuarter.reduce(0, +) == $0.total }
        return Text(splitAll
                    ? (zh ? "每节数据按比赛中记录时所在的节次统计。" : "Each stat counts in the quarter it was logged in on the live screen.")
                    : (zh ? "有些数据在开始记录节次之前录入，只计入第一页的总数。"
                          : "Some stats were logged before quarters were recorded; they count in the first page's totals only."))
            .font(.system(size: 7)).foregroundStyle(c.soft)
            .padding(.top, 8)
    }
}

@MainActor
enum GameStatsSheetDocument {
    /// The pages: the game, then — for one game logged by quarter — the
    /// quarters.
    static func pages(_ facts: GameStatsSheetFacts) -> [AnyView] {
        var out = [AnyView(GameStatsSheetPage(facts: facts))]
        if let split = facts.split { out.append(AnyView(GameStatsQuarterPage(facts: facts, split: split))) }
        return out
    }

    /// Vector A4 pages.
    static func pdf(_ facts: GameStatsSheetFacts) -> Data {
        let bounds = CGRect(origin: .zero, size: GameStatsSheetPage.size)
        let renderers = pages(facts).map { page in
            let renderer = ImageRenderer(content: page)
            renderer.proposedSize = ProposedViewSize(GameStatsSheetPage.size)
            return renderer
        }
        return UIGraphicsPDFRenderer(bounds: bounds).pdfData { ctx in
            for renderer in renderers {
                ctx.beginPage()
                let cg = ctx.cgContext
                renderer.render { size, draw in
                    cg.saveGState()
                    // ImageRenderer draws y-up; the UIKit page is y-down.
                    cg.translateBy(x: 0, y: size.height)
                    cg.scaleBy(x: 1, y: -1)
                    draw(cg)
                    cg.restoreGState()
                }
            }
        }
    }

    /// The pages as one picture, one under the other (for the group chat).
    static func image(_ facts: GameStatsSheetFacts, scale: CGFloat = 3) -> UIImage? {
        let pages = pages(facts)
        let ink = GameStatsInk(dark: facts.dark)
        let height = CGFloat(pages.count) * GameStatsSheetPage.size.height + CGFloat(pages.count - 1)
        let content = VStack(spacing: 0) {
            ForEach(Array(pages.enumerated()), id: \.offset) { i, page in
                if i > 0 { Rectangle().fill(ink.hair).frame(height: 1) }
                page
            }
        }
        .frame(width: GameStatsSheetPage.size.width, height: height)
        .background(ink.paper)
        let renderer = ImageRenderer(content: content)
        renderer.proposedSize = ProposedViewSize(width: GameStatsSheetPage.size.width, height: height)
        renderer.scale = scale
        return renderer.uiImage
    }

    /// A small face for the sheet, decoded at the size it is printed.
    static func face(from data: Data, side: CGFloat = 132) -> UIImage? {
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: side,
        ]
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }
        return UIImage(cgImage: image)
    }
}

/// Preview, then picture / PDF / print. `games` = the session's games; the
/// coach picks which of them the sheet adds up.
struct GameStatsShareSheet: View {
    let games: [SessionGame]
    /// Everyone who can be named: the class's athletes and any coach who played.
    let people: [Student]
    @Environment(\.dismiss) private var dismiss
    @State private var chosen: Set<UUID>
    @State private var faces: [UUID: UIImage] = [:]
    /// The page as last worked out — the preview reads it, never the
    /// games directly (it was rebuilt on every redraw).
    @State private var built: GameStatsSheetFacts?
    /// The export being made: one at a time, the button showing it.
    @State private var working: ExportKind?
    @State private var shareItem: ShareItem?
    @State private var failure: String?

    private enum ExportKind { case image, pdf, print }
    private struct ShareItem: Identifiable { let id = UUID(); let url: URL }
    /// What the page depends on: a change works it out again.
    private struct Inputs: Hashable {
        var chosen: Set<UUID>; var dark: Bool; var photos: Bool; var advanced: Bool; var byQuarter: Bool; var faces: Int
    }
    @AppStorage("gameStats.sheet.dark") private var dark = false
    @AppStorage("gameStats.sheet.photos") private var showsPhotos = true
    @AppStorage("gameStats.sheet.advanced") private var advanced = true
    @AppStorage("gameStats.sheet.quarters") private var byQuarter = true

    private var isChinese: Bool { LocalizationManager.shared.currentLanguage == .chinese }
    private var played: [SessionGame] {
        games.filter(GameStatsReport.played).sorted { $0.gameNumber < $1.gameNumber }
    }

    /// `selected` empty = every game with something recorded.
    init(games: [SessionGame], selected: Set<UUID> = [], people: [Student]) {
        self.games = games
        self.people = people
        let played = games.filter(GameStatsReport.played)
        var start = selected.intersection(Set(played.map(\.id)))
        if start.isEmpty {
            let scored = played.filter { g in g.playerStats.contains(where: \.hasStats) || g.teamScores.values.contains { $0 > 0 } }
            start = Set((scored.isEmpty ? played : scored).map(\.id))
        }
        _chosen = State(initialValue: start)
    }

    private var session: SessionEvent? {
        guard let id = games.first?.sessionId else { return nil }
        return SwiftDataManager.shared.sessionEvents.first { $0.id == id }
    }

    private func name(_ id: UUID, chinese: Bool) -> String? {
        if let s = people.first(where: { $0.id == id }) { return s.primaryName(chinese: chinese) }
        let dm = SwiftDataManager.shared
        if let s = dm.students.first(where: { $0.id == id }) { return s.primaryName(chinese: chinese) }
        if let c = dm.staffCoaches.first(where: { $0.id == id }) {
            return c.asGuestPlayer(dataManager: dm).primaryName(chinese: chinese)
        }
        return nil
    }

    private var facts: GameStatsSheetFacts {
        let zh = AreaLanguage.isChinese(.gameRecap)
        return GameStatsSheetFacts.make(games: played.filter { chosen.contains($0.id) }, session: session,
                                        name: { name($0, chinese: zh) }, faces: showsPhotos ? faces : [:],
                                        advanced: advanced, byQuarter: byQuarter, chinese: zh, dark: dark,
                                        organization: session.map { SwiftDataManager.shared.organizationScope.of($0) })
    }

    private var inputs: Inputs {
        Inputs(chosen: chosen, dark: dark, photos: showsPhotos, advanced: advanced, byQuarter: byQuarter, faces: faces.count)
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                if played.count > 1 { gamePicker }
                preview
            }
            .filmRoomPage()
            .safeAreaInset(edge: .bottom) {
                HStack(spacing: 10) {
                    action(isChinese ? "图片" : "Image", "photo", kind: .image, id: "gameStats.image")
                    action("PDF", "doc.richtext", kind: .pdf, id: "gameStats.pdf")
                    action(isChinese ? "打印" : "Print", "printer", kind: .print, id: "gameStats.print")
                }
                .disabled(built?.sheet.isEmpty ?? true)
                .padding(.horizontal, 16).padding(.vertical, 10)
                .background(.filmBar)
            }
            .navigationTitle(isChinese ? "技术统计单" : "Game stats sheet")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { options }
                ToolbarItem(placement: .confirmationAction) {
                    Button(isChinese ? "完成" : "Done") { dismiss() }
                }
            }
            .sheet(item: $shareItem) { item in
                ShareSheet(items: [item.url])
            }
            .alert(isChinese ? "无法导出" : "Couldn't export the sheet",
                   isPresented: Binding(get: { failure != nil }, set: { if !$0 { failure = nil } })) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(failure ?? "")
            }
            .task { loadFaces() }
            .task(id: inputs) { built = facts }
        }
    }

    @ViewBuilder
    private var preview: some View {
        if let built {
            GeometryReader { geo in
                let scale = max(0.1, min((geo.size.width - 32) / GameStatsSheetPage.size.width,
                                         (geo.size.height - 24) / GameStatsSheetPage.size.height))
                ScrollView(.vertical) {
                    VStack(spacing: 18) {
                        ForEach(Array(GameStatsSheetDocument.pages(built).enumerated()), id: \.offset) { _, page in
                            page
                                .compositingGroup()
                                .scaleEffect(scale)
                                .frame(width: GameStatsSheetPage.size.width * scale,
                                       height: GameStatsSheetPage.size.height * scale)
                                .shadow(color: .black.opacity(0.22), radius: 10, y: 4)
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                }
                .scrollBounceBehavior(.basedOnSize)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(isChinese ? "技术统计单预览" : "Game stats sheet preview")
                .accessibilityIdentifier("gameStats.preview")
            }
        } else {
            ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    /// Makes the file (on the main actor — ImageRenderer needs it), after
    /// the button has had a frame to show it is working; one at a time.
    private func export(_ kind: ExportKind) {
        guard working == nil, let facts = built, !facts.sheet.isEmpty else { return }
        working = kind
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(80))
            defer { working = nil }
            switch kind {
            case .image:
                guard let data = GameStatsSheetDocument.image(facts)?.jpegData(compressionQuality: 0.92), !data.isEmpty else {
                    failure = isChinese ? "图片没有生成。" : "The picture could not be drawn."
                    return
                }
                share(data, name: facts.fileStem + ".jpg")
            case .pdf:
                let data = GameStatsSheetDocument.pdf(facts)
                guard !data.isEmpty else {
                    failure = isChinese ? "PDF 没有生成。" : "The PDF could not be drawn."
                    return
                }
                share(data, name: facts.fileStem + ".pdf")
            case .print:
                let controller = UIPrintInteractionController.shared
                let info = UIPrintInfo(dictionary: nil)
                info.outputType = .general
                info.jobName = facts.fileStem
                controller.printInfo = info
                controller.printingItem = GameStatsSheetDocument.pdf(facts)
                controller.present(animated: true)
            }
        }
    }

    /// A fresh folder for every export: a file still being read by the
    /// last share is never written over.
    private func share(_ data: Data, name: String) {
        do {
            let dir = FileManager.default.temporaryDirectory
                .appendingPathComponent("GameStats", isDirectory: true)
                .appendingPathComponent(UUID().uuidString, isDirectory: true)
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            let url = dir.appendingPathComponent(name)
            try data.write(to: url, options: .atomic)
            shareItem = ShareItem(url: url)
        } catch {
            failure = error.localizedDescription
        }
    }

    /// Which games the sheet adds up: tap to take one out or put it back.
    private var gamePicker: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(played) { game in
                    let on = chosen.contains(game.id)
                    Button {
                        if on { if chosen.count > 1 { chosen.remove(game.id) } } else { chosen.insert(game.id) }
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: on ? "checkmark.circle.fill" : "circle")
                            Text(label(game)).lineLimit(1)
                        }
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(on ? Color.accentColor : Color.secondary)
                        .padding(.horizontal, 11).padding(.vertical, 7)
                        .background(on ? Color.accentColor.opacity(0.14) : Color(.tertiarySystemFill), in: .capsule)
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("gameStats.game.\(game.gameNumber)")
                    .accessibilityAddTraits(on ? .isSelected : [])
                }
            }
            .padding(.horizontal, 16).padding(.vertical, 10)
        }
    }

    private func label(_ game: SessionGame) -> String {
        let teams = game.activeTeams.isEmpty ? game.teams : game.activeTeams
        let head = isChinese ? "第\(game.gameNumber)场" : "Game \(game.gameNumber)"
        guard !game.gameType.isIndividual, teams.count == 2 else { return head }
        return "\(head) · \(game.score(for: teams[0].id))–\(game.score(for: teams[1].id))"
    }

    private var options: some View {
        Menu {
            Toggle(isOn: $advanced) { Label(isChinese ? "进阶数据" : "Advanced stats", systemImage: "function") }
            if chosen.count == 1, played.contains(where: { chosen.contains($0.id) && GameQuarters.isSplit($0) }) {
                Toggle(isOn: $byQuarter) { Label(isChinese ? "分节数据" : "Stats by quarter", systemImage: "square.split.2x2") }
            }
            Toggle(isOn: $showsPhotos) { Label(isChinese ? "照片" : "Photos", systemImage: "person.crop.circle") }
            Toggle(isOn: $dark) { Label(isChinese ? "深色" : "Dark page", systemImage: "moon") }
        } label: {
            Label(isChinese ? "选项" : "Options", systemImage: "slider.horizontal.3")
        }
        .accessibilityIdentifier("gameStats.options")
    }

    private func loadFaces() {
        var out: [UUID: UIImage] = [:]
        let ids = Set(played.flatMap { $0.participants.keys })
        let dm = SwiftDataManager.shared
        for id in ids {
            let person = people.first { $0.id == id } ?? dm.students.first { $0.id == id }
                ?? dm.staffCoaches.first { $0.id == id }?.asGuestPlayer(dataManager: dm)
            guard let data = person?.thumbnailData(for: .report),
                  let image = GameStatsSheetDocument.face(from: data) else { continue }
            out[id] = image
        }
        faces = out
    }

    private func action(_ title: String, _ symbol: String, kind: ExportKind, id: String) -> some View {
        Button { export(kind) } label: {
            HStack(spacing: 8) {
                if working == kind {
                    ProgressView().tint(.white)
                } else {
                    Image(systemName: symbol)
                }
                Text(working == kind ? (isChinese ? "正在生成…" : "Preparing…") : title)
            }
            .font(.body.weight(.semibold))
            .frame(maxWidth: .infinity, minHeight: 30)
        }
        .buttonStyle(.borderedProminent)
        .disabled(working != nil && working != kind)
        .accessibilityIdentifier(id)
    }
}
