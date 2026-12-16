import SwiftUI

// A PLAYER'S STAT CARD (16 Dec 2026, Luther: "every coach to also have their
// own stats cards … keeps the competitiveness … a difference between an
// individual's stat in a 3v3 vs a 5v5. it should tell"). The recap's
// language: a dark pane that stays dark in a light theme, condensed heavy
// figures, gold = they lead the group in it, orange = they hold the record.
// Every number is inside the format named on the card; the player's other
// formats sit under it as rows (Services/SquadStats.swift).
//
// The photo comes from the page (StudentAvatarView on the iPhone and iPad,
// AthleteAvatar on the Mac), so this view stays shared.

enum StatCardInk {
    static let pane = Color(red: 0.085, green: 0.095, blue: 0.13)
    static let navy = Color(red: 0.10, green: 0.13, blue: 0.27)
    static var gold: Color { GameStatsInk.recapGold }
    static var orange: Color { GameStatsInk.recapOrange }
    static func cond(_ size: CGFloat, _ weight: Font.Weight = .heavy) -> Font {
        .system(size: size, weight: weight).width(.condensed)
    }

    /// The pane: navy into near-black, a wash of the team's colour at the top.
    static func pane(accent: Color, radius: CGFloat = 20) -> some View {
        ZStack {
            LinearGradient(colors: [navy.opacity(0.8), pane], startPoint: .topLeading, endPoint: .bottomTrailing)
            RadialGradient(colors: [accent.opacity(0.38), .clear], center: .topLeading, startRadius: 0, endRadius: 220)
        }
        .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: radius, style: .continuous).strokeBorder(.white.opacity(0.08)))
    }

    /// An orange condensed title in caps, as the recap heads a section.
    static func title(_ text: String) -> some View {
        Text(text.uppercased()).font(cond(15)).tracking(0.6).foregroundStyle(orange)
    }
}

/// What one card says.
struct MemberCardFacts: Identifiable, Equatable {
    let id: UUID
    var first: String
    var last: String
    var isCoach = false
    /// Their place in the order the page is sorted by.
    var rank: Int?
    /// The format the figures are in (nil = no games at all).
    var format: Int?
    /// Their games in that format (nil = none in it).
    var line: GameBox.Line?
    /// Their other formats, most games first.
    var others: [SquadStats.FormatLine] = []
    var leads: Set<SquadStats.Stat> = []
    /// Team records they hold in this format.
    var records: [SquadStats.Record] = []
    var badge: PlayerArchetype?
    var badgeReason: String?
    /// How they differ between formats, when they do.
    var tell: String?
    /// A quiet last line ("2 roles · 9 drills").
    var footer: String?

    /// A card for one player of a group.
    @MainActor
    static func make(_ person: Student, isCoach: Bool, group: SquadStats.Group, format: Int?,
                     rank: Int? = nil, leads: Set<SquadStats.Stat> = [], records: [SquadStats.Record] = [],
                     badge: PlayerArchetype? = nil, footer: String? = nil, chinese zh: Bool) -> MemberCardFacts {
        // An athlete's name as a roster prints it (given small, family bold);
        // a coach's as they wrote it.
        let parts = isCoach ? (first: "", last: person.primaryDisplayName) : AthletePostFacts.nameParts(person, chinese: zh)
        var facts = MemberCardFacts(id: person.id, first: parts.first, last: parts.last, isCoach: isCoach)
        let played = group.formats(of: person.id)
        facts.format = format ?? played.first?.format
        if let f = facts.format {
            facts.line = group.line(person.id, format: f)
            facts.others = played.filter { $0.format != f }
            facts.records = records.filter { $0.holders.contains(person.id) }
            if facts.line != nil {
                facts.rank = rank
                facts.leads = leads
            }
            // The badge: the athlete's own (ratings + data) when they have
            // one, else what these games give.
            if let badge {
                facts.badge = badge
            } else if let fromGames = group.badge(person.id, format: f, chinese: zh) ?? played.first.flatMap({ group.badge(person.id, format: $0.format, chinese: zh) }) {
                facts.badge = fromGames.archetype
                facts.badgeReason = fromGames.reason
            }
        } else {
            facts.badge = badge
        }
        facts.tell = group.tell(person.id, chinese: zh)
        facts.footer = footer
        return facts
    }
}

struct TeamMemberCard<Photo: View>: View {
    let facts: MemberCardFacts
    var accent: Color = .orange
    /// A narrow card (a phone's two columns): smaller figures and photo.
    var compact = false
    @ViewBuilder let photo: (CGFloat) -> Photo

    private var zh: Bool { LocalizationManager.shared.currentLanguage == .chinese }
    private var photoSize: CGFloat { compact ? 44 : 58 }

    var body: some View {
        VStack(alignment: .leading, spacing: compact ? 10 : 12) {
            header
            if let line = facts.line {
                figures(line)
            } else {
                Text(facts.format.map { zh ? "还没有 \(SquadStats.formatLabel($0, chinese: zh)) 比赛" : "No \(SquadStats.formatLabel($0, chinese: zh)) games yet" }
                     ?? (zh ? "还没有比赛" : "No games yet"))
                    .font(StatCardInk.cond(compact ? 15 : 17, .semibold))
                    .foregroundStyle(.white.opacity(0.45))
                    .padding(.vertical, compact ? 6 : 10)
            }
            extras
        }
        .padding(compact ? 12 : 16)
        // Cards of a row stand the same height in a grid.
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(StatCardInk.pane(accent: accent))
        .environment(\.colorScheme, .dark)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(accessibilityText)
    }

    // MARK: Header

    private var header: some View {
        HStack(alignment: .top, spacing: compact ? 8 : 12) {
            ZStack(alignment: .bottomTrailing) {
                photo(photoSize)
                    .frame(width: photoSize, height: photoSize)
                    .clipShape(Circle())
                    .overlay(Circle().strokeBorder(accent.opacity(0.9), lineWidth: 2))
                if let badge = facts.badge {
                    ArchetypeBadge(archetype: badge, size: compact ? 18 : 22)
                        .offset(x: 4, y: 4)
                        .help(facts.badgeReason ?? badge.basis(chinese: zh))
                }
            }
            VStack(alignment: .leading, spacing: 3) {
                VStack(alignment: .leading, spacing: -1) {
                    if !facts.first.isEmpty {
                        Text(facts.first).font(StatCardInk.cond(compact ? 12 : 13, .medium)).foregroundStyle(.white.opacity(0.7))
                    }
                    Text(facts.last).font(StatCardInk.cond(compact ? 17 : 20, .bold)).foregroundStyle(.white)
                }
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                HStack(spacing: 5) {
                    if facts.isCoach {
                        Text(zh ? "教练" : "COACH")
                            .font(StatCardInk.cond(10, .bold)).foregroundStyle(.white)
                            .padding(.horizontal, 5).padding(.vertical, 1)
                            .background(Color.indigo, in: Capsule())
                    }
                    if let f = facts.format, let line = facts.line {
                        Text("\(SquadStats.formatLabel(f, chinese: zh).uppercased()) · \(line.games) \(zh ? "场" : "GP")")
                            .font(StatCardInk.cond(11, .bold)).foregroundStyle(.white.opacity(0.8))
                            .padding(.horizontal, 6).padding(.vertical, 1)
                            .background(.white.opacity(0.1), in: Capsule())
                        if line.wins + line.losses > 0 {
                            Text("\(line.wins)–\(line.losses)")
                                .font(StatCardInk.cond(11, .bold)).monospacedDigit()
                                .foregroundStyle(line.wins > line.losses ? Color.green : .white.opacity(0.6))
                        }
                    }
                }
                .lineLimit(1)
            }
            Spacer(minLength: 4)
            if let rank = facts.rank {
                Text("#\(rank)")
                    .font(StatCardInk.cond(compact ? 17 : 22))
                    .foregroundStyle(rank == 1 ? StatCardInk.gold : .white.opacity(0.45))
                    .monospacedDigit()
            }
        }
    }

    // MARK: Figures

    private func figures(_ line: GameBox.Line) -> some View {
        VStack(alignment: .leading, spacing: compact ? 6 : 8) {
            HStack(alignment: .firstTextBaseline, spacing: 0) {
                big(.points, line)
                big(.rebounds, line)
                big(.assists, line)
            }
            let small = smallStats(line)
            if !small.isEmpty {
                // Wraps to a second line rather than pushing the card wider.
                FlowLayout(spacing: compact ? 8 : 12) {
                    ForEach(small, id: \.0) { stat, text in
                        HStack(spacing: 3) {
                            Text(stat.short(chinese: zh)).foregroundStyle(.white.opacity(0.5))
                            Text(text).foregroundStyle(facts.leads.contains(stat) ? StatCardInk.gold : .white)
                        }
                        .font(StatCardInk.cond(compact ? 12 : 14, .semibold))
                        .monospacedDigit()
                        .lineLimit(1)
                        .fixedSize()
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private func big(_ stat: SquadStats.Stat, _ line: GameBox.Line) -> some View {
        let leads = facts.leads.contains(stat)
        return VStack(alignment: .leading, spacing: 0) {
            Text(stat.value(line).map(stat.text) ?? "–")
                .font(StatCardInk.cond(compact ? 26 : 34))
                .foregroundStyle(leads ? StatCardInk.gold : .white)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Text(stat.short(chinese: zh))
                .font(StatCardInk.cond(compact ? 10 : 11, .semibold))
                .foregroundStyle(leads ? StatCardInk.gold.opacity(0.85) : .white.opacity(0.5))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// The small line: steals, blocks, shooting, plus-minus — only what these games counted.
    private func smallStats(_ line: GameBox.Line) -> [(SquadStats.Stat, String)] {
        var out: [(SquadStats.Stat, String)] = []
        out.append((.steals, String(format: "%.1f", line.perGame(line.steals))))
        out.append((.blocks, String(format: "%.1f", line.perGame(line.blocks))))
        if let made = line.made, let attempts = line.attempts, attempts > 0, let share = line.fieldGoalShare {
            out.append((.shooting, compact ? GameBox.percent(share) : "\(GameBox.percent(share)) \(made)/\(attempts)"))
        }
        if let v = SquadStats.Stat.plusMinus.value(line) {
            out.append((.plusMinus, SquadStats.Stat.plusMinus.text(v)))
        }
        return out
    }

    // MARK: Under the figures

    @ViewBuilder
    private var extras: some View {
        let hasExtras = !facts.others.isEmpty || facts.tell != nil || !facts.records.isEmpty || facts.footer != nil
        if hasExtras {
            Rectangle().fill(.white.opacity(0.08)).frame(height: 1)
            VStack(alignment: .leading, spacing: 5) {
                ForEach(facts.records) { record in
                    Label {
                        Text(zh ? "全队纪录 · 单场 \(record.value) \(record.stat.short(chinese: zh))"
                                : "Team record · \(record.value) \(record.stat.short(chinese: zh)) in a game")
                    } icon: {
                        Image(systemName: "flame.fill")
                    }
                    .font(StatCardInk.cond(compact ? 12 : 13, .bold))
                    .foregroundStyle(StatCardInk.orange)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                }
                ForEach(facts.others.prefix(2)) { other in
                    HStack(spacing: 6) {
                        Text(SquadStats.formatLabel(other.format, chinese: zh).uppercased())
                            .font(StatCardInk.cond(12, .bold)).foregroundStyle(.white.opacity(0.85))
                            .frame(width: compact ? 34 : 40, alignment: .leading)
                        Text("\(other.line.games) \(zh ? "场" : "GP")")
                            .font(StatCardInk.cond(12, .medium)).foregroundStyle(.white.opacity(0.5))
                            .frame(width: compact ? 30 : 36, alignment: .leading)
                        ForEach([SquadStats.Stat.points, .rebounds, .assists]) { stat in
                            HStack(spacing: 2) {
                                Text(one(other.line, stat)).foregroundStyle(.white.opacity(0.85))
                                Text(stat.short(chinese: zh)).foregroundStyle(.white.opacity(0.45))
                            }
                            .font(StatCardInk.cond(12, .semibold))
                            .monospacedDigit()
                        }
                    }
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                }
                if let tell = facts.tell {
                    Label(tell, systemImage: "arrow.left.arrow.right")
                        .font(.system(size: compact ? 11 : 12, weight: .medium))
                        .foregroundStyle(.white.opacity(0.75))
                        .fixedSize(horizontal: false, vertical: true)
                }
                if let footer = facts.footer {
                    Text(footer)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.white.opacity(0.45))
                        .lineLimit(1)
                }
            }
        }
    }

    private func one(_ line: GameBox.Line, _ stat: SquadStats.Stat) -> String {
        stat.value(line).map { String(format: "%.1f", $0) } ?? "–"
    }

    private var accessibilityText: String {
        var parts = [[facts.first, facts.last].filter { !$0.isEmpty }.joined(separator: " ")]
        if facts.isCoach { parts.append(zh ? "教练" : "Coach") }
        if let rank = facts.rank { parts.append("#\(rank)") }
        if let f = facts.format, let line = facts.line {
            parts.append("\(SquadStats.formatLabel(f, chinese: zh)), \(line.games) \(zh ? "场" : "games")")
            for stat in [SquadStats.Stat.points, .rebounds, .assists] {
                if let v = stat.value(line) { parts.append("\(stat.text(v)) \(stat.short(chinese: zh))") }
            }
        }
        if let badge = facts.badge { parts.append(badge.animal(chinese: zh)) }
        if let tell = facts.tell { parts.append(tell) }
        if let footer = facts.footer { parts.append(footer) }
        return parts.joined(separator: ", ")
    }
}

// MARK: - The group's controls

/// The formats a page can show ("3v3 · 6"), as a segmented control.
struct SquadFormatPicker: View {
    let group: SquadStats.Group
    @Binding var selection: Int

    private var zh: Bool { LocalizationManager.shared.currentLanguage == .chinese }

    var body: some View {
        Picker(zh ? "赛制" : "Format", selection: $selection) {
            ForEach(group.formats, id: \.self) { f in
                let n = group.gamesByFormat[f] ?? 0
                Text(zh ? "\(SquadStats.formatLabel(f, chinese: zh)) · \(n) 场" : "\(SquadStats.formatLabel(f, chinese: zh)) · \(n) \(n == 1 ? "game" : "games")").tag(f)
            }
        }
        .pickerStyle(.segmented)
        .labelsHidden()
        .fixedSize()
        .accessibilityIdentifier("team.format")
    }
}

/// What the cards are ranked by.
struct SquadSortMenu: View {
    @Binding var selection: SquadStats.Stat

    private var zh: Bool { LocalizationManager.shared.currentLanguage == .chinese }

    var body: some View {
        Menu {
            Picker(zh ? "排序" : "Rank by", selection: $selection) {
                ForEach(SquadStats.Stat.sorts) { Text($0.title(chinese: zh)).tag($0) }
            }
        } label: {
            Label(zh ? "按\(selection.title(chinese: zh))排名" : "Ranked by \(selection.title(chinese: zh).lowercased())",
                  systemImage: "arrow.up.arrow.down")
        }
        .fixedSize()
        .accessibilityIdentifier("team.sort")
    }
}

// MARK: - Records and who plays well together

struct SquadInsightsPanel: View {
    let records: [SquadStats.Record]
    let format: Int?
    let together: SquadStats.Together
    /// A player's name on this page.
    let name: (UUID) -> String

    private var zh: Bool { LocalizationManager.shared.currentLanguage == .chinese }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            if !records.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    StatCardInk.title(zh ? "全队纪录 · \(format.map { SquadStats.formatLabel($0, chinese: zh) } ?? "")"
                                         : "Team records · \(format.map { SquadStats.formatLabel($0, chinese: zh) } ?? "")")
                    ForEach(records) { record in
                        HStack(alignment: .firstTextBaseline, spacing: 10) {
                            Text("\(record.value)")
                                .font(StatCardInk.cond(26)).foregroundStyle(StatCardInk.orange).monospacedDigit()
                                .frame(minWidth: 42, alignment: .leading)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(zh ? "单场\(record.stat.title(chinese: zh))" : "\(record.stat.title(chinese: zh)) in a game")
                                    .font(StatCardInk.cond(15, .bold)).foregroundStyle(.white)
                                Text(record.holders.map(name).joined(separator: ", ") + " · "
                                     + record.date.formatted(.dateTime.day().month(.abbreviated)))
                                    .font(.system(size: 12)).foregroundStyle(.white.opacity(0.6))
                                    .lineLimit(1)
                            }
                        }
                        .accessibilityElement(children: .combine)
                        .accessibilityIdentifier("team.record")
                    }
                }
            }
            if !together.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    StatCardInk.title(zh ? "默契" : "Together")
                    ForEach(together.duos) { duo in
                        line(icon: "arrow.right",
                             text: zh ? "\(name(duo.passer)) → \(name(duo.scorer))" : "\(name(duo.passer)) → \(name(duo.scorer))",
                             detail: zh ? "\(duo.count) 次助攻" : "\(duo.count) assists")
                    }
                    ForEach(together.pairs) { pair in
                        line(icon: "person.2.fill",
                             text: "\(name(pair.first)) & \(name(pair.second))",
                             detail: zh ? "同队 \(pair.wins) 胜 \(pair.losses) 负" : "\(pair.wins)–\(pair.losses) on the same side")
                    }
                    if !together.winners.isEmpty {
                        Text(zh ? "谁在场，谁的一方就赢" : "Whose side wins")
                            .font(StatCardInk.cond(13, .bold)).foregroundStyle(.white.opacity(0.7))
                            .padding(.top, 2)
                        ForEach(together.winners) { w in
                            line(icon: "chart.line.uptrend.xyaxis",
                                 text: name(w.playerId),
                                 detail: zh ? "每场为本方多赢 \(String(format: "%.1f", w.worth)) 球 · \(w.wins) 胜 \(w.losses) 负"
                                            : "+\(String(format: "%.1f", w.worth)) baskets a game to their side · \(w.wins)–\(w.losses)")
                        }
                        Text(zh ? "来自 \(together.sideGames) 场队内对抗，已考虑同队和对手是谁。"
                                : "From \(together.sideGames) games between our own sides, allowing for who was with and against them.")
                            .font(.system(size: 11)).foregroundStyle(.white.opacity(0.45))
                    }
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(StatCardInk.pane(accent: .clear))
        .environment(\.colorScheme, .dark)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("team.insights")
    }

    private func line(icon: String, text: String, detail: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon).font(.system(size: 12, weight: .bold)).foregroundStyle(StatCardInk.gold)
                .frame(width: 18)
            Text(text).font(StatCardInk.cond(15, .bold)).foregroundStyle(.white).lineLimit(1)
            Spacer(minLength: 6)
            Text(detail).font(.system(size: 12)).foregroundStyle(.white.opacity(0.65)).lineLimit(1)
        }
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Results

/// The team's record against opponents and the games among ourselves.
struct SquadRecordStrip: View {
    let record: SquadStats.TeamRecord
    let byFormat: [Int: SquadStats.TeamRecord]
    let scrimmages: Int

    private var zh: Bool { LocalizationManager.shared.currentLanguage == .chinese }

    var body: some View {
        HStack(alignment: .top, spacing: 22) {
            if record.games > 0 {
                figure(record.text, zh ? "对外战绩" : "Record")
                figure(String(format: "%.1f", record.forPerGame), zh ? "场均得分" : "Scored a game")
                figure(String(format: "%.1f", record.againstPerGame), zh ? "场均失分" : "Allowed a game")
            }
            if scrimmages > 0 {
                figure("\(scrimmages)", zh ? "队内对抗" : "Scrimmages")
            }
            Spacer(minLength: 0)
            if byFormat.count >= 2 {
                VStack(alignment: .trailing, spacing: 3) {
                    ForEach(byFormat.keys.sorted(), id: \.self) { f in
                        if let r = byFormat[f] {
                            Text("\(SquadStats.formatLabel(f, chinese: zh)) \(r.text)")
                                .font(StatCardInk.cond(14, .bold)).foregroundStyle(.white.opacity(0.85)).monospacedDigit()
                        }
                    }
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(StatCardInk.pane(accent: .clear))
        .environment(\.colorScheme, .dark)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("team.record.strip")
    }

    private func figure(_ value: String, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(value).font(StatCardInk.cond(30)).foregroundStyle(.white).monospacedDigit()
                .lineLimit(1).fixedSize()
            Text(label.uppercased()).font(StatCardInk.cond(11, .semibold)).foregroundStyle(.white.opacity(0.5))
                .lineLimit(2).fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// One result: a Game Day against an opponent, or a game among ourselves.
struct SquadResultRow: View {
    let result: SquadStats.Result
    /// The team's own name, for a Game Day.
    let teamName: String

    private var zh: Bool { LocalizationManager.shared.currentLanguage == .chinese }

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 1) {
                Text(result.date.formatted(.dateTime.day().month(.abbreviated)))
                    .font(StatCardInk.cond(14, .bold)).foregroundStyle(.white)
                Text(result.format.map { GameBox.formatLabel($0) } ?? "–")
                    .font(StatCardInk.cond(11, .semibold)).foregroundStyle(.white.opacity(0.5))
            }
            .frame(width: 54, alignment: .leading)
            switch result.kind {
            case .gameDay(let score, let opponent, let home):
                VStack(alignment: .leading, spacing: 1) {
                    Text((home ? "vs " : "@ ") + opponent).font(StatCardInk.cond(16, .bold)).foregroundStyle(.white).lineLimit(1)
                    Text(zh ? "比赛日" : "Game Day").font(.system(size: 11)).foregroundStyle(.white.opacity(0.5))
                }
                Spacer(minLength: 6)
                Text(score.text(chinese: zh))
                    .font(StatCardInk.cond(18))
                    .foregroundStyle(score.isFinal ? (score.won ? Color.green : (score.tied ? .white.opacity(0.7) : Color.red)) : .white)
                    .monospacedDigit()
            case .scrimmage(let sides):
                // Each side on its own line with its score, the winner bright
                // (as a game tile reads).
                let top = sides.map(\.score).max() ?? 0
                let tied = Set(sides.map(\.score)).count == 1
                VStack(alignment: .leading, spacing: 3) {
                    ForEach(Array(sides.enumerated()), id: \.offset) { _, side in
                        let bright = tied || side.score == top
                        HStack(spacing: 7) {
                            Circle().fill(Color(hex: side.colorHex)).frame(width: 8, height: 8)
                                .overlay(Circle().strokeBorder(.white.opacity(0.3), lineWidth: 0.5))
                            Text(side.name).font(StatCardInk.cond(15, .bold)).foregroundStyle(bright ? .white : .white.opacity(0.55))
                                .lineLimit(1).minimumScaleFactor(0.75)
                            Spacer(minLength: 6)
                            Text("\(side.score)").font(StatCardInk.cond(18)).monospacedDigit()
                                .foregroundStyle(bright ? .white : .white.opacity(0.55))
                        }
                    }
                }
            }
        }
        .padding(.vertical, 8)
        .padding(.horizontal, 14)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

// MARK: - The team page's three parts

/// A team page is three parts (16 Dec 2026 — it was one long page of eight
/// blocks, several saying the same thing): who plays and how (the cards),
/// the games, the playbook.
enum TeamPageTab: String, CaseIterable, Identifiable {
    case players, games, playbook
    var id: String { rawValue }

    func title(chinese zh: Bool) -> String {
        switch self {
        case .players: zh ? "队员" : "Players"
        case .games: zh ? "比赛" : "Games"
        case .playbook: zh ? "战术本" : "Playbook"
        }
    }

    var icon: String {
        switch self {
        case .players: "person.3.fill"
        case .games: "flag.checkered"
        case .playbook: "sportscourt"
        }
    }
}

/// The three parts as a capsule, the chosen one in the team's colour.
struct TeamTabBar: View {
    @Binding var selection: TeamPageTab
    var accent: Color = .accentColor
    /// A count after a part's name ("7", "12").
    var counts: [TeamPageTab: Int] = [:]
    @Namespace private var pill

    private var zh: Bool { LocalizationManager.shared.currentLanguage == .chinese }

    private func label(_ tab: TeamPageTab, on: Bool, icon: Bool) -> some View {
        HStack(spacing: 6) {
            if icon { Image(systemName: tab.icon).font(.system(size: 13, weight: .semibold)) }
            Text(tab.title(chinese: zh)).font(.system(size: 15, weight: .semibold))
            if let count = counts[tab], count > 0 {
                Text("\(count)").font(.system(size: 13, weight: .medium)).monospacedDigit()
                    .opacity(on ? 0.8 : 0.6)
            }
        }
        .fixedSize()
    }

    var body: some View {
        HStack(spacing: 4) {
            ForEach(TeamPageTab.allCases) { tab in
                let on = selection == tab
                Button {
                    withAnimation(.snappy(duration: 0.25)) { selection = tab }
                } label: {
                    // A phone's width: the icons step aside before a word is cut.
                    ViewThatFits(in: .horizontal) {
                        label(tab, on: on, icon: true)
                        label(tab, on: on, icon: false)
                    }
                    .lineLimit(1)
                    .padding(.horizontal, 10).padding(.vertical, 9)
                    .frame(maxWidth: .infinity)
                    .foregroundStyle(on ? Color.white : Color.primary.opacity(0.75))
                    .background {
                        if on { Capsule().fill(accent).matchedGeometryEffect(id: "pill", in: pill) }
                    }
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("team.tab.\(tab.rawValue)")
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .padding(4)
        .background(Capsule().fill(Color.primary.opacity(0.07)))
        .overlay(Capsule().strokeBorder(Color.primary.opacity(0.06)))
        .frame(maxWidth: 560)
    }
}

/// "1 role · 2 drills" — a player's place in the playbook, or nil.
func teamRoleLine(roles: Int, drills: Int, chinese zh: Bool) -> String? {
    var parts: [String] = []
    if roles > 0 { parts.append(zh ? "\(roles) 个号位" : (roles == 1 ? "1 role" : "\(roles) roles")) }
    if drills > 0 { parts.append(zh ? "\(drills) 个练习" : (drills == 1 ? "1 drill" : "\(drills) drills")) }
    return parts.isEmpty ? nil : parts.joined(separator: " · ")
}

// MARK: - A player's games with a team, in depth

/// On the player's page on a team: their games with the team in one format —
/// what a game looks like, every worked-out number with what it stands on
/// (GameBox.advancedRows, the coach profile's), who they find and who finds
/// them. The card on the team page is the summary; this is the detail.
struct MemberGamesPanel: View {
    let playerId: UUID
    let teamName: String
    let group: SquadStats.Group
    let chemistry: GameChemistry.PlayerChemistry
    /// A player's name on this page.
    let name: (UUID) -> String
    @State private var choice = 0

    private var zh: Bool { LocalizationManager.shared.currentLanguage == .chinese }

    var body: some View {
        let played = group.formats(of: playerId)
        let shown = played.contains { $0.format == choice } ? choice : played.first?.format
        if let shown, let box = group.line(playerId, format: shown) {
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .center, spacing: 10) {
                    StatCardInk.title(zh ? "在\(teamName)的比赛" : "Games with \(teamName)")
                    Spacer(minLength: 6)
                    if played.count >= 2 {
                        Picker(zh ? "赛制" : "Format", selection: Binding(get: { shown }, set: { choice = $0 })) {
                            ForEach(played.map(\.format).sorted { a, b in
                                a == SquadStats.otherFormat ? false : (b == SquadStats.otherFormat ? true : a < b)
                            }, id: \.self) { Text(SquadStats.formatLabel($0, chinese: zh)).tag($0) }
                        }
                        .pickerStyle(.segmented).labelsHidden().fixedSize()
                        .accessibilityIdentifier("team.player.format")
                    } else {
                        Text(SquadStats.formatLabel(shown, chinese: zh)).font(StatCardInk.cond(15, .bold)).foregroundStyle(.white.opacity(0.7))
                    }
                }
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 64), spacing: 10, alignment: .leading)], alignment: .leading, spacing: 10) {
                    figure("\(box.games)", zh ? "场次" : "GP")
                    if box.wins + box.losses > 0 { figure("\(box.wins)–\(box.losses)", zh ? "胜负" : "W–L") }
                    ForEach([SquadStats.Stat.points, .rebounds, .assists, .steals, .blocks]) { stat in
                        figure(stat.value(box).map(stat.text) ?? "–", stat.short(chinese: zh))
                    }
                }
                let rows = GameBox.advancedRows(box, chinese: zh)
                if !rows.isEmpty {
                    VStack(spacing: 0) {
                        ForEach(rows) { row in
                            HStack(alignment: .firstTextBaseline, spacing: 12) {
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(row.title).font(.system(size: 14, weight: .semibold)).foregroundStyle(.white)
                                    Text(row.caption).font(.system(size: 11)).foregroundStyle(.white.opacity(0.55))
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                                Spacer(minLength: 8)
                                Text(row.value).font(StatCardInk.cond(22)).foregroundStyle(.white).monospacedDigit()
                            }
                            .padding(.vertical, 7)
                            .accessibilityElement(children: .combine)
                            if row.id != rows.last?.id { Rectangle().fill(.white.opacity(0.06)).frame(height: 1) }
                        }
                    }
                }
                let links = chemistryLines
                if !links.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        ForEach(links, id: \.self) { text in
                            Label(text, systemImage: "arrow.left.arrow.right")
                                .font(.system(size: 13, weight: .medium)).foregroundStyle(.white.opacity(0.85))
                        }
                    }
                }
                Text(zh ? "只统计这支球队的训练和比赛日里的比赛。" : "Only games in this team's practices and Game Days.")
                    .font(.system(size: 11)).foregroundStyle(.white.opacity(0.45))
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(StatCardInk.pane(accent: .clear))
            .environment(\.colorScheme, .dark)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("team.player.games")
        }
    }

    private var chemistryLines: [String] {
        var out: [String] = []
        if let feeds = chemistry.feeds, feeds.count >= 2 {
            out.append(zh ? "最常传给 \(name(feeds.player))：\(chemistry.assistsGiven) 次助攻中的 \(feeds.count) 次"
                          : "Finds \(name(feeds.player)) most: \(feeds.count) of \(chemistry.assistsGiven) assists")
        }
        if let fed = chemistry.fedBy, fed.count >= 2 {
            out.append(zh ? "\(name(fed.player)) 最常传给他们：\(chemistry.assisted) 个接传球得分中的 \(fed.count) 个"
                          : "\(name(fed.player)) finds them most: \(fed.count) of \(chemistry.assisted) baskets off a pass")
        }
        return out
    }

    private func figure(_ value: String, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(value).font(StatCardInk.cond(24)).foregroundStyle(.white).monospacedDigit().lineLimit(1).minimumScaleFactor(0.6)
            Text(label).font(StatCardInk.cond(11, .semibold)).foregroundStyle(.white.opacity(0.5))
        }
    }
}
