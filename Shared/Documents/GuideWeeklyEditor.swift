import SwiftUI

// Changing one item of the Guide's weekly sheet (16 Dec 2026, Luther: "allow
// me to change things in it like if I don't like the drill change it with
// something else even if that's more appropriate in my opinion"). Swap it for
// any drill — the library's or the coach's own —, write it in the coach's own
// words, take it off the sheet, or put the Guide's back. Written through
// `setGuideWeeklyEdit`; the Guide itself never changes. iPhone, iPad and Mac.

/// An item being changed (sheets want Identifiable).
struct GuideWeeklyEditTarget: Identifiable {
    let item: GuideWeeklyFacts.Item
    var id: String { item.place ?? UUID().uuidString }
}

struct GuideWeeklyItemEditor: View {
    @EnvironmentObject private var dataManager: DataManager
    @Environment(\.dismiss) private var dismiss
    let item: GuideWeeklyFacts.Item
    let age: String

    @State private var query = ""
    @State private var writing = false
    @State private var ownName = ""
    @State private var ownNameZh = ""
    @State private var ownPoints = ""
    @State private var ownPointsZh = ""

    private var zh: Bool { LocalizationManager.shared.currentLanguage == .chinese }
    private func t(_ en: String, _ cn: String) -> String { zh ? cn : en }
    private func shown(_ l: GuideLine) -> String { zh ? (l.zh ?? l.en) : l.en }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    VStack(alignment: .leading, spacing: 4) {
                        if let lead = item.lead {
                            Text(shown(lead)).font(.caption.weight(.bold)).foregroundStyle(.secondary)
                        }
                        Text(item.removed ? t("Taken off the sheet", "已从训练单上去掉") : shown(item.text))
                            .font(.headline)
                            .strikethrough(item.removed)
                        if let guide = item.guideText {
                            Text(t("The Guide's: ", "指南原文：") + shown(guide))
                                .font(.footnote).foregroundStyle(.secondary)
                        }
                    }
                    .padding(.vertical, 2)
                } footer: {
                    Text(t("Your change is kept for this place in the season, at any pace, and goes on every sheet you share. The Guide itself is not changed.",
                           "你的修改会保留在赛季的这个位置（不论每周几节课），之后分享的训练单都会用它。指南本身不会改变。"))
                }

                Section {
                    if writing {
                        TextField(t("In English", "英文"), text: $ownName)
                            .accessibilityIdentifier("guideWeeklyEdit.own.en")
                        TextField(t("In Chinese", "中文"), text: $ownNameZh)
                            .accessibilityIdentifier("guideWeeklyEdit.own.zh")
                        TextField(t("Key points in English, one a line", "英文要点，每行一条"), text: $ownPoints, axis: .vertical)
                            .lineLimit(1...5)
                        TextField(t("Key points in Chinese, one a line", "中文要点，每行一条"), text: $ownPointsZh, axis: .vertical)
                            .lineLimit(1...5)
                        Button(t("Use these words", "使用这段文字")) { saveOwn() }
                            .disabled(ownName.weeklyTrimmed.isEmpty && ownNameZh.weeklyTrimmed.isEmpty)
                            .accessibilityIdentifier("guideWeeklyEdit.own.save")
                    } else {
                        Button { startWriting() } label: {
                            Label(t("Write your own…", "自己写…"), systemImage: "square.and.pencil")
                        }
                        .accessibilityIdentifier("guideWeeklyEdit.own")
                    }
                    if !item.removed {
                        Button(role: .destructive) { save(GuideWeeklyReplacement(kind: .removed)) } label: {
                            Label(t("Take it off the sheet", "从训练单上去掉"), systemImage: "minus.circle")
                        }
                        .accessibilityIdentifier("guideWeeklyEdit.remove")
                    }
                    if item.edited {
                        Button { save(GuideWeeklyReplacement(kind: .guide)) } label: {
                            Label(t("Back to the Guide's", "恢复指南原文"), systemImage: "arrow.uturn.backward")
                        }
                        .accessibilityIdentifier("guideWeeklyEdit.restore")
                    }
                }

                let library = libraryChoices
                let own = ownChoices
                if !own.isEmpty {
                    Section(t("Your drills", "我的训练")) {
                        ForEach(own) { d in
                            Button { swap(d) } label: { row(d.name, nil, sub: "\(d.durationMinutes) min") }
                                .accessibilityIdentifier("guideWeeklyEdit.drill")
                        }
                    }
                }
                Section {
                    ForEach(library, id: \.key) { a in
                        Button { swap(a) } label: {
                            row(zh ? (a.nameZh ?? a.name) : a.name, zh ? a.name : a.nameZh, sub: a.age.rawValue)
                        }
                        .accessibilityIdentifier("guideWeeklyEdit.drill")
                    }
                    if library.isEmpty {
                        Text(t("No drill matches", "没有匹配的训练")).foregroundStyle(.secondary)
                    }
                } header: {
                    Text(query.weeklyTrimmed.isEmpty
                         ? t("Swap for · the library at \(age)", "换成 · \(age) 的资料库训练")
                         : t("Swap for · the whole library", "换成 · 整个资料库"))
                }
            }
            .searchable(text: $query, prompt: t("Search every drill", "搜索所有训练"))
            .navigationTitle(t("Change this item", "修改这一项"))
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(t("Cancel", "取消")) { dismiss() } }
            }
        }
        #if os(macOS)
        .frame(minWidth: 560, minHeight: 640)
        #endif
    }

    private func row(_ title: String, _ second: String?, sub: String) -> some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).foregroundStyle(.primary)
                if let second, second != title { Text(second).font(.caption).foregroundStyle(.secondary) }
            }
            Spacer()
            Text(sub).font(.caption).foregroundStyle(.secondary)
        }
        .contentShape(Rectangle())
    }

    // MARK: Choices

    private var wantsGames: Bool? {
        switch item.role {
        case .game, .smallGame: return true
        case .technical, .routine: return false
        default: return nil
        }
    }

    private var libraryChoices: [LibraryActivity] {
        let all = ActivityLibrary.shared.items.filter { !$0.isRemoved && $0.kind != "rule" }
        let q = query.weeklyTrimmed
        if q.isEmpty {
            var list = all.filter { $0.age.rawValue == age || ($0.suits ?? []).contains(age) }
            if let games = wantsGames {
                let fit = list.filter { ($0.kind == "game") == games }
                if !fit.isEmpty { list = fit }
            }
            return Array(list.prefix(120))
        }
        return Array(all.filter {
            SearchText.matches([$0.name, $0.nameZh ?? "", $0.howItRuns, $0.howItRunsZh ?? ""].joined(separator: " "), q)
        }.prefix(120))
    }

    private var ownChoices: [DrillItem] {
        // The coach's own drills, as the drills page's Personal: not the library,
        // not a series, not the built-in tracked shooting drills or Guide checks.
        let own = dataManager.drills.filter {
            !$0.isLibraryDrill && !$0.isHiddenFromLibrary && $0.guideCheck == nil && $0.trackedShooting == nil
        }
        let q = query.weeklyTrimmed
        let list = q.isEmpty ? own : own.filter {
            SearchText.matches([$0.name, $0.description, $0.instructions.joined(separator: " ")].joined(separator: " "), q)
        }
        return Array(list.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }.prefix(60))
    }

    // MARK: Writes

    private func swap(_ a: LibraryActivity) {
        let points = Array((a.points ?? []).prefix(2))
        let pointsZh = a.pointsZh.map { Array($0.prefix(2)) }
        save(GuideWeeklyReplacement(kind: .drill, name: a.name, nameZh: a.nameZh, points: points,
                                    pointsZh: pointsZh?.count == points.count ? pointsZh : nil,
                                    drillId: a.id, libraryKey: a.key))
    }

    private func swap(_ d: DrillItem) {
        save(GuideWeeklyReplacement(kind: .drill, name: d.name, points: Array(d.keyPoints.prefix(2)), drillId: d.id))
    }

    private func startWriting() {
        if let current = item.guideText.map({ _ in item.text }) {
            ownName = current.en
            ownNameZh = current.zh ?? ""
        }
        ownPoints = item.points.map(\.en).joined(separator: "\n")
        ownPointsZh = item.points.compactMap(\.zh).joined(separator: "\n")
        writing = true
    }

    private func saveOwn() {
        func lines(_ s: String) -> [String] { s.split(separator: "\n").map { String($0).weeklyTrimmed }.filter { !$0.isEmpty } }
        let en = ownName.weeklyTrimmed, cn = ownNameZh.weeklyTrimmed
        let points = lines(ownPoints), pointsZh = lines(ownPointsZh)
        // Key points in Chinese only stand in as the list when there is no English.
        let usePoints = points.isEmpty ? pointsZh : points
        save(GuideWeeklyReplacement(kind: .text, name: en.isEmpty ? cn : en, nameZh: cn.isEmpty ? nil : cn,
                                    points: usePoints,
                                    pointsZh: !points.isEmpty && pointsZh.count == points.count ? pointsZh : nil))
    }

    private func save(_ r: GuideWeeklyReplacement) {
        guard let place = item.place else { return }
        dataManager.setGuideWeeklyEdit(place, r)
        dismiss()
    }
}

/// The changes on the sheet as shown, each with a way back — and a removed
/// item's only way back.
struct GuideWeeklyChangesList: View {
    let facts: GuideWeeklyFacts
    let age: String
    let onTap: (GuideWeeklyFacts.Item) -> Void

    private var zh: Bool { LocalizationManager.shared.currentLanguage == .chinese }
    private func shown(_ l: GuideLine) -> String { zh ? (l.zh ?? l.en) : l.en }

    private var changed: [GuideWeeklyFacts.Item] {
        var seen = Set<String>()
        var out: [GuideWeeklyFacts.Item] = []
        for level in facts.levels {
            for case let .row(row) in level.chunks {
                for item in row.items where item.edited {
                    if let p = item.place, seen.insert(p).inserted { out.append(item) }
                }
            }
        }
        return out
    }

    var body: some View {
        let list = changed
        let total = GuideWeeklyEditStore.shared.changes(age: age).count
        VStack(alignment: .leading, spacing: 6) {
            Text(zh ? "点训练单上的训练或比赛即可换掉、改写或去掉。"
                    : "Tap a drill or game on the sheet to swap it, rewrite it or take it off.")
                .font(.caption).foregroundStyle(.secondary)
            if !list.isEmpty {
                Text(zh ? "你的修改 · \(list.count)" : "Your changes · \(list.count)").font(.subheadline.weight(.semibold))
                ForEach(list, id: \.place) { item in
                    Button { onTap(item) } label: {
                        HStack(spacing: 6) {
                            Image(systemName: item.removed ? "minus.circle" : "pencil.circle").foregroundStyle(.orange)
                            Text(item.removed
                                 ? (zh ? "已去掉：" : "Taken off: ") + shown(item.text)
                                 : shown(item.guideText ?? item.text) + " → " + shown(item.text))
                                .font(.caption).lineLimit(2).multilineTextAlignment(.leading)
                            Spacer(minLength: 0)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("guideWeekly.change")
                }
            }
            if total > list.count {
                Text(zh ? "其他周还有 \(total - list.count) 处修改" : "\(total - list.count) more in other weeks")
                    .font(.caption2).foregroundStyle(.secondary)
            }
        }
    }
}

private extension String {
    var weeklyTrimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }
}
