import SwiftUI

// THE GAME'S HISTORY (6 Dec 2026, Luther, markup on the live screen's
// last-action line: "tap and hold should open the entire history allowing me
// to delete or change events (score +/-, assists…)"). Every stat logged on
// the live screen is kept in `SessionGame.events`; here the coach reads them
// newest first, deletes one (swipe, or in its page) or changes it — who, the
// basket's value, the assist, who the ball was taken from. A change is the
// old event taken back and the new one applied, so every count, the basket
// and steal logs and the score follow exactly as if it had been logged that
// way.


struct GameHistorySheet: View {
    @Binding var game: SessionGame
    let students: [Student]
    @Environment(\.dismiss) private var dismiss
    @State private var editing: EditTarget?
    private struct EditTarget: Identifiable { let id: UUID; let index: Int }

    private var isChinese: Bool { LocalizationManager.shared.currentLanguage == .chinese }
    private var events: [GameStatAction] { game.events ?? [] }

    var body: some View {
        NavigationStack {
            List {
                if events.isEmpty {
                    ContentUnavailableView(isChinese ? "还没有记录" : "Nothing logged yet",
                                           systemImage: "list.bullet.rectangle",
                                           description: Text(isChinese ? "比赛中记录的每一项都会出现在这里。"
                                                             : "Every stat logged in this game shows here."))
                        .listRowBackground(Color.clear)
                } else {
                    Section {
                        ForEach(Array(events.enumerated().reversed()), id: \.offset) { index, event in
                            Button { editing = EditTarget(id: UUID(), index: index) } label: {
                                GameHistoryRow(event: event, game: game, students: students, chinese: isChinese)
                            }
                            .buttonStyle(.plain)
                            .swipeActions(edge: .trailing) {
                                Button(role: .destructive) { delete(index) } label: {
                                    Label(isChinese ? "删除" : "Delete", systemImage: "trash")
                                }
                            }
                            .accessibilityIdentifier("history.row")
                        }
                    } header: {
                        Text(isChinese ? "\(events.count) 项 · 最新在上 · 点一项修改"
                             : "\(events.count) events · newest first · tap one to change it")
                    }
                }
            }
            .navigationTitle(isChinese ? "第 \(game.gameNumber) 场 · 记录" : "Game \(game.gameNumber) · History")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(isChinese ? "完成" : "Done") { dismiss() }
                }
            }
            .sheet(item: $editing) { target in
                if events.indices.contains(target.index) {
                    GameEventEditor(event: events[target.index], game: game, students: students) { result in
                        switch result {
                        case .save(let new): replace(target.index, with: new)
                        case .delete: delete(target.index)
                        }
                    }
                }
            }
        }
        .presentationDetents([.large])
    }

    private func delete(_ index: Int) {
        var g = game
        g.removeEvent(at: index)
        game = g
        HapticFeedback.impact(.light)
    }

    private func replace(_ index: Int, with new: GameStatAction) {
        var g = game
        g.replaceEvent(at: index, with: new)
        game = g
        HapticFeedback.impact(.light)
    }
}

/// One event: the game clock, what it was, who, and the team's colour.
private struct GameHistoryRow: View {
    let event: GameStatAction
    let game: SessionGame
    let students: [Student]
    let chinese: Bool
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        HStack(spacing: 12) {
            Text(clock)
                .font(.caption.monospacedDigit())
                .foregroundStyle(.secondary)
                .frame(width: 44, alignment: .leading)
            Image(systemName: GameEventText.symbol(event.kind))
                .font(.body.weight(.semibold))
                .foregroundStyle(GameEventText.color(event.kind))
                .frame(width: 26)
            VStack(alignment: .leading, spacing: 2) {
                Text(GameEventText.title(event, chinese: chinese))
                    .font(.body.weight(.semibold))
                Text(GameEventText.detail(event, students: students, chinese: chinese))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
            Spacer(minLength: 8)
            if let team = game.teams.first(where: { $0.id == event.teamId }) {
                Circle().fill(team.displayColor(for: colorScheme)).frame(width: 10, height: 10)
            }
            Image(systemName: "chevron.right")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.tertiary)
        }
        .padding(.vertical, 4)
        .contentShape(Rectangle())
    }

    private var clock: String {
        guard let s = event.clock else { return "—" }
        return String(format: "%d:%02d", s / 60, s % 60)
    }
}

/// The words for an event, shared by the history and its editor.
enum GameEventText {
    static func name(_ id: UUID?, students: [Student]) -> String {
        guard let id else { return "—" }
        return students.first { $0.id == id }?.primaryDisplayName ?? "—"
    }

    static func title(_ e: GameStatAction, chinese: Bool) -> String {
        switch e.kind {
        case .points(let n): return chinese ? "得分 +\(n)" : "Basket +\(n)"
        case .rebound: return chinese ? "篮板" : "Rebound"
        case .steal: return chinese ? "抢断" : "Steal"
        case .block: return chinese ? "盖帽" : "Block"
        case .miss: return chinese ? "不中" : "Miss"
        case .turnover: return chinese ? "失误" : "Turnover"
        case .foul: return chinese ? "犯规" : "Foul"
        }
    }

    static func detail(_ e: GameStatAction, students: [Student], chinese: Bool) -> String {
        let who = name(e.playerId, students: students)
        switch e.kind {
        case .points:
            if let a = e.assistId { return who + (chinese ? " · 助攻 " : " · assist ") + name(a, students: students) }
            return who
        case .steal:
            if let o = e.counterpartId { return who + (chinese ? " · 断 " : " · from ") + name(o, students: students) }
            return who
        case .turnover:
            if let o = e.counterpartId { return who + (chinese ? " · 被 \(name(o, students: students)) 断" : " · taken by \(name(o, students: students))") }
            return who
        default: return who
        }
    }

    static func symbol(_ k: GameStatAction.Kind) -> String {
        switch k {
        case .points: return "basketball.fill"
        case .rebound: return "arrow.down.to.line"
        case .steal: return "hand.raised.fill"
        case .block: return "hand.raised.slash.fill"
        case .miss: return "xmark.circle"
        case .turnover: return "arrow.uturn.backward"
        case .foul: return "exclamationmark.triangle.fill"
        }
    }

    static func color(_ k: GameStatAction.Kind) -> Color {
        switch k {
        case .points: return .green
        case .rebound: return .purple
        case .steal: return .orange
        case .block: return .teal
        case .miss: return .red
        case .turnover: return .indigo
        case .foul: return .pink
        }
    }
}

/// Change one event: who, and for a basket its value and assist, for a steal
/// or turnover the other player. Its kind stays (delete it and log another).
private struct GameEventEditor: View {
    enum Result { case save(GameStatAction), delete }

    let event: GameStatAction
    let game: SessionGame
    let students: [Student]
    let onDone: (Result) -> Void
    @Environment(\.dismiss) private var dismiss

    @State private var player: UUID
    @State private var value: Int
    @State private var assist: UUID?
    @State private var other: UUID?
    /// Seconds it really happened before it was logged (the game camera's
    /// clips follow it).
    @State private var earlier = 0

    init(event: GameStatAction, game: SessionGame, students: [Student], onDone: @escaping (Result) -> Void) {
        self.event = event
        self.game = game
        self.students = students
        self.onDone = onDone
        _player = State(initialValue: event.playerId)
        if case .points(let n) = event.kind { _value = State(initialValue: n) } else { _value = State(initialValue: 2) }
        _assist = State(initialValue: event.assistId)
        _other = State(initialValue: event.counterpartId)
    }

    private var isChinese: Bool { LocalizationManager.shared.currentLanguage == .chinese }
    private var isPoints: Bool { if case .points = event.kind { return true }; return false }
    private var hasOther: Bool { event.kind == .steal || event.kind == .turnover }

    /// Everyone who played for this event's team (its list, plus anyone who
    /// left it for the common bench), and anyone already named.
    private var teammates: [UUID] {
        var ids = game.teams.first { $0.id == event.teamId }?.playerIds ?? []
        ids += (game.benchTeams ?? [:]).filter { $0.value == event.teamId }.map(\.key)
        if !ids.contains(event.playerId) { ids.append(event.playerId) }
        var seen = Set<UUID>()
        return ids.filter { seen.insert($0).inserted }
    }

    private var opponents: [UUID] {
        let ids = game.teams.filter { $0.id != event.teamId }.flatMap(\.playerIds)
        var seen = Set<UUID>()
        return ids.filter { seen.insert($0).inserted }
    }

    private func name(_ id: UUID) -> String { GameEventText.name(id, students: students) }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Label(GameEventText.title(event, chinese: isChinese), systemImage: GameEventText.symbol(event.kind))
                        .foregroundStyle(GameEventText.color(event.kind))
                        .font(.headline)
                }
                Section(isChinese ? "球员" : "Player") {
                    Picker(isChinese ? "球员" : "Player", selection: $player) {
                        ForEach(teammates, id: \.self) { Text(name($0)).tag($0) }
                    }
                    .accessibilityIdentifier("history.edit.player")
                }
                if isPoints {
                    Section(isChinese ? "分值" : "Value") {
                        Picker(isChinese ? "分值" : "Value", selection: $value) {
                            ForEach(1...3, id: \.self) { Text("+\($0)").tag($0) }
                        }
                        .pickerStyle(.segmented)
                        .accessibilityIdentifier("history.edit.value")
                    }
                    Section(isChinese ? "助攻" : "Assist") {
                        Picker(isChinese ? "助攻" : "Assist", selection: $assist) {
                            Text(isChinese ? "无" : "None").tag(UUID?.none)
                            ForEach(teammates.filter { $0 != player }, id: \.self) { Text(name($0)).tag(UUID?.some($0)) }
                        }
                        .accessibilityIdentifier("history.edit.assist")
                    }
                }
                if hasOther {
                    Section(event.kind == .steal ? (isChinese ? "从谁手里断的" : "Taken from")
                                                 : (isChinese ? "被谁断的" : "Taken by")) {
                        Picker(isChinese ? "球员" : "Player", selection: $other) {
                            Text(isChinese ? "没记" : "Not named").tag(UUID?.none)
                            ForEach(opponents, id: \.self) { Text(name($0)).tag(UUID?.some($0)) }
                        }
                    }
                }
                Section {
                    Picker(isChinese ? "其实更早" : "It happened earlier", selection: $earlier) {
                        Text(isChinese ? "就是这时" : "No").tag(0)
                        ForEach(GameFilmEarlier.choices, id: \.self) { Text(isChinese ? "早 \($0) 秒" : "\($0) s").tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .accessibilityIdentifier("history.edit.earlier")
                } header: {
                    Text(isChinese ? "什么时候" : "When")
                } footer: {
                    Text(event.movedEarlier.map { isChinese ? "已提前 \($0) 秒。比赛录像的片段跟着它走。" : "Already moved \($0) s earlier. The game film's clips follow it." }
                         ?? (isChinese ? "记录晚了？把它往前挪，比赛录像的片段就对得上。" : "Logged it late? Move it back so the game film's clip lands on the play."))
                }
                Section {
                    Button(role: .destructive) {
                        onDone(.delete)
                        dismiss()
                    } label: {
                        Label(isChinese ? "删除这项" : "Delete this event", systemImage: "trash")
                    }
                    .accessibilityIdentifier("history.edit.delete")
                }
            }
            .navigationTitle(isChinese ? "修改" : "Change")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(isChinese ? "取消" : "Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(isChinese ? "保存" : "Save") {
                        onDone(.save(edited))
                        dismiss()
                    }
                    .accessibilityIdentifier("history.edit.save")
                }
            }
            .onChange(of: player) { _, p in if assist == p { assist = nil } }
        }
    }

    private var edited: GameStatAction {
        let kind: GameStatAction.Kind = isPoints ? .points(value) : event.kind
        var new = GameStatAction(playerId: player, teamId: event.teamId, kind: kind)
        new.assistId = isPoints ? assist : nil
        if hasOther, let other {
            new.counterpartId = other
            new.counterpartTeamId = game.team(of: other)
        }
        new.basketId = event.basketId
        new.stealId = event.stealId
        new.at = event.at.addingTimeInterval(-Double(earlier))
        new.clock = event.clock
        new.period = event.period
        new.movedEarlier = earlier > 0 ? (event.movedEarlier ?? 0) + earlier : event.movedEarlier
        return new
    }
}

/// An athlete's photo as a small ROUND picture for a menu row (a menu draws
/// only text and images), cached by athlete and photo.
@MainActor
enum MenuAvatar {
    private static var cache: [String: UIImage] = [:]

    static func image(for student: Student, side: CGFloat = 28) -> UIImage? {
        guard let data = student.thumbnailData(for: .appPhotos) else { return nil }
        let key = "\(student.id.uuidString)-\(data.count)-\(side)"
        if let hit = cache[key] { return hit }
        guard let photo = UIImage(data: data) else { return nil }
        let size = CGSize(width: side, height: side)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 3
        let round = UIGraphicsImageRenderer(size: size, format: format).image { _ in
            let rect = CGRect(origin: .zero, size: size)
            UIBezierPath(ovalIn: rect).addClip()
            UIColor.secondarySystemFill.setFill()
            UIRectFill(rect)
            let scale = max(side / photo.size.width, side / photo.size.height)
            let drawn = CGSize(width: photo.size.width * scale, height: photo.size.height * scale)
            photo.draw(in: CGRect(x: (side - drawn.width) / 2, y: (side - drawn.height) / 2,
                                  width: drawn.width, height: drawn.height))
        }.withRenderingMode(.alwaysOriginal)
        cache[key] = round
        return round
    }
}
