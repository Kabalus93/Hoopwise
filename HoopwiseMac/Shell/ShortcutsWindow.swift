import SwiftUI

// HELP ▸ KEYBOARD SHORTCUTS (LEDGER SET-004 — the iPhone Settings' list, on the
// Mac a window from the Help menu): every shortcut the menus and windows answer,
// grouped by where they work. Kept beside the commands; change one, change it here.

struct ShortcutsWindow: View {
    static let id = "shortcuts"
    @State private var query = ""

    private struct Item: Identifiable { let keys: String; let what: String; var id: String { keys + what } }
    private struct Group: Identifiable { let title: String; let items: [Item]; var id: String { title } }

    private var groups: [Group] {
        [
            Group(title: tr("Anywhere", "任何地方"), items: [
                Item(keys: "⌘N", what: tr("New Session…", "新建课程…")),
                Item(keys: "⇧⌘N", what: tr("New Athlete…", "新建学员…")),
                Item(keys: "⌃⌘C", what: tr("New Class…", "新建训练班…")),
                Item(keys: "⌃⌘P", what: tr("New Play…", "新建战术…")),
                Item(keys: "⇧⌘D", what: tr("New Drill…", "新建训练…")),
                Item(keys: "⌥⌘N", what: tr("New Window", "新建窗口")),
                Item(keys: "⌘T", what: tr("New Tab", "新建标签页")),
                Item(keys: "⌘R", what: tr("Reload Data", "重新载入数据")),
                Item(keys: "⌘K", what: tr("Search Everything…", "搜索全部…")),
                Item(keys: "⇧⌘P", what: tr("Phase Plan", "阶段计划")),
                Item(keys: "⇧⌘B", what: tr("Coach Board", "教练板")),
                Item(keys: "⌘,", what: tr("Settings…", "设置…")),
                Item(keys: "⌘/", what: tr("Keyboard Shortcuts", "键盘快捷键")),
            ]),
            Group(title: tr("Go", "前往"), items: [
                Item(keys: "⌘1 … ⌘0", what: tr("Today, Calendar, Athletes, Classes, Teams, Revenue, Plays, Drills, Film, Guide", "今天、日历、学员、训练班、球队、收入、战术、训练、录像、训练指南")),
                Item(keys: "⌥⌘T", what: tr("Today", "今天")),
                Item(keys: "⇧⌘T", what: tr("Next Session", "下一节课")),
                Item(keys: "⌘[  ⌘]", what: tr("Back · Forward", "后退 · 前进")),
                Item(keys: "⌘←  ⌘→", what: tr("Calendar: previous · next", "日历：上一段 · 下一段")),
                Item(keys: "⌥⌘1 … ⌥⌘3", what: tr("Calendar: day · week · month", "日历：日 · 周 · 月")),
            ]),
            Group(title: tr("A session", "一节课"), items: [
                Item(keys: "⌥⌘1 … ⌥⌘4", what: tr("Plan · Roll Call · Games · Notes", "计划 · 点名 · 比赛 · 笔记")),
                Item(keys: "⇧⌘A", what: tr("Add Drills…", "添加训练…")),
                Item(keys: "⌥⌘G", what: tr("Generate Plan…", "生成计划…")),
                Item(keys: "⌥⌘B", what: tr("Show Plan Balance", "显示计划平衡")),
                Item(keys: "⌘L", what: tr("Edit Details…", "编辑详情…")),
                Item(keys: "⌥⌘P", what: tr("Mark All Present…", "全部到场…")),
                Item(keys: "⇧⌘↩", what: tr("Complete Session", "结束课程")),
                Item(keys: "⌘⌫", what: tr("Delete Session…", "删除课程…")),
                Item(keys: "⌃⌘G", what: tr("New Game…", "新建比赛…")),
            ]),
            Group(title: tr("A live game", "比赛中"), items: [
                Item(keys: tr("Space", "空格"), what: tr("Start · stop the clock", "开始 · 暂停计时")),
                Item(keys: "⌥1  ⌥2  ⌥3", what: tr("Basket worth 1 · 2 · 3", "投篮 1 · 2 · 3 分")),
                Item(keys: "1 … 5  6 … 0", what: tr("Choose a player on the floor (left team, right team)", "选中场上球员（左队、右队）")),
                Item(keys: "↩", what: tr("Basket at the chosen value", "按所选分值进球")),
                Item(keys: "M  R  S  B  T  F", what: tr("Miss · rebound · steal · block · turnover · foul", "不中 · 篮板 · 抢断 · 盖帽 · 失误 · 犯规")),
                Item(keys: "A", what: tr("Basket with an assist: then the passer's key", "带助攻的进球：再按传球者的键")),
                Item(keys: "Esc", what: tr("Clear the choice", "取消选择")),
                Item(keys: "⌘Z", what: tr("Undo the last stat", "撤销上一条数据")),
            ]),
            Group(title: tr("An athlete", "学员"), items: [
                Item(keys: "⌘L", what: tr("Edit", "编辑")),
                Item(keys: "⇧⌘K", what: tr("Player Card…", "球员卡…")),
                Item(keys: "⌥↩", what: tr("Open in New Window", "在新窗口中打开")),
            ]),
            Group(title: tr("A play", "战术"), items: [
                Item(keys: "⌘↩", what: tr("Play · Pause", "播放 · 暂停")),
                Item(keys: "⌥⌘←  ⌥⌘→", what: tr("Previous · next step", "上一步 · 下一步")),
                Item(keys: "⌘E", what: tr("Edit Steps…", "编辑步骤…")),
                Item(keys: "⇧⌘E", what: tr("Export Play Sheet…", "导出战术单…")),
                Item(keys: "⇧⌘=", what: tr("Add Step", "添加一步")),
                Item(keys: "⌘⌫", what: tr("Delete Step", "删除这一步")),
                Item(keys: "⌘L", what: tr("Edit Details…", "编辑详情…")),
            ]),
            Group(title: tr("Clips and film", "片段与录像"), items: [
                Item(keys: tr("Space · K", "空格 · K"), what: tr("Play · pause", "播放 · 暂停")),
                Item(keys: "J  L", what: tr("Back · forward", "后退 · 前进")),
                Item(keys: ",  .", what: tr("One frame back · on", "后退 · 前进一帧")),
                Item(keys: "I  O", what: tr("Mark in · out", "标记入点 · 出点")),
                Item(keys: "A  B", what: tr("Loop from · to", "循环起点 · 终点")),
                Item(keys: "M", what: tr("Sound on · off", "声音开 · 关")),
                Item(keys: "⌘[  ⌘]", what: tr("Previous · next clip", "上一个 · 下一个片段")),
            ]),
            Group(title: tr("Film: the Film view", "录像：录像视图"), items: [
                Item(keys: "⇧⌘1  ⇧⌘2", what: tr("Film view · Reel view", "录像视图 · 剪辑视图")),
                Item(keys: tr("Space · K", "空格 · K"), what: tr("Play · pause", "播放 · 暂停")),
                Item(keys: "J  L", what: tr("Back · forward 5 seconds", "后退 · 前进 5 秒")),
                Item(keys: ",  .", what: tr("One frame back · on (held: repeats)", "后退 · 前进一帧（按住连续）")),
                Item(keys: "I  O", what: tr("Mark in · out", "标记入点 · 出点")),
                Item(keys: "⌘↩", what: tr("Add Clip · Add to the Reel · Save", "添加片段 · 加入剪辑 · 保存")),
                Item(keys: "esc", what: tr("Close the card · drop the range", "关闭卡片 · 清除范围")),
                Item(keys: "1  2  3  4", what: tr("Make · Miss · TO · Foul on the open clip", "命中 · 未中 · 失误 · 犯规")),
                Item(keys: "T", what: tr("File under…", "归档到…")),
                Item(keys: "↑  ↓", what: tr("Previous · next clip (or highlight)", "上一个 · 下一个片段（或精彩片段）")),
                Item(keys: "↩", what: tr("Play the open clip once", "播放打开的片段一次")),
                Item(keys: "⌫", what: tr("Delete the open clip (asks)", "删除打开的片段（会确认）")),
                Item(keys: "⌘F", what: tr("Find clips", "查找片段")),
                Item(keys: tr("⌥-drag on the strip", "在进度条上按住 ⌥ 拖动"), what: tr("Sweep a new range", "拉出新范围")),
            ]),
            Group(title: tr("Film: the Reel view", "录像：剪辑视图"), items: [
                Item(keys: "⌘B", what: tr("Split at the playhead", "在播放头处分割")),
                Item(keys: "⌘Z  ⇧⌘Z", what: tr("Undo · redo (50 steps)", "撤销 · 重做（50 步）")),
                Item(keys: "F", what: tr("Freeze here", "在这里定格")),
                Item(keys: "M", what: tr("Name this moment", "标记这一刻")),
                Item(keys: "A  C  P  T  S", what: tr("Arrow · Circle · Pen · Text · Spotlight", "箭头 · 圆圈 · 画笔 · 文字 · 聚光")),
                Item(keys: "1  2  3  4", what: tr("Cut · Pass · Dribble · Screen on the selected arrow", "所选箭头：空切 · 传球 · 运球 · 掩护")),
                Item(keys: "R", what: tr("Record or stop the voice-over", "录制或停止旁白")),
                Item(keys: "⌘L", what: tr("Loop the selected clip", "循环所选片段")),
                Item(keys: "[  ]", what: tr("Trim the selected clip's start · end to the playhead", "把所选片段的开头 · 结尾剪到播放头")),
                Item(keys: "⌥←  ⌥→", what: tr("Move the selected clip earlier · later", "所选片段前移 · 后移")),
                Item(keys: "⌫", what: tr("Delete what is selected", "删除所选")),
                Item(keys: "⌘E", what: tr("Export…", "导出…")),
            ]),
            Group(title: tr("Lists and windows", "列表与窗口"), items: [
                Item(keys: "⌘L", what: tr("Edit the selection (class, drill, revenue)", "编辑所选（训练班、训练、收入）")),
                Item(keys: "↩", what: tr("Open the selection", "打开所选")),
                Item(keys: tr("Esc", "Esc"), what: tr("Cancel · close a sheet", "取消 · 关闭面板")),
                Item(keys: "⌘P", what: tr("Print a sheet or report", "打印")),
                Item(keys: "⌘S", what: tr("Save a PDF or a form", "存储")),
            ]),
        ]
    }

    private var shown: [Group] {
        let q = query.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return groups }
        return groups.compactMap { g in
            let items = g.items.filter { SearchText.matches($0.what, q) || $0.keys.localizedCaseInsensitiveContains(q) }
            return items.isEmpty ? nil : Group(title: g.title, items: items)
        }
    }

    var body: some View {
        List {
            ForEach(shown) { g in
                Section(g.title) {
                    ForEach(g.items) { item in
                        HStack {
                            Text(item.what)
                            Spacer()
                            Text(item.keys).font(.system(.body, design: .rounded).weight(.medium)).monospacedDigit().foregroundStyle(.secondary)
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
            }
        }
        .listStyle(.inset)
        .searchable(text: $query, placement: .toolbar, prompt: Text(tr("Search shortcuts", "搜索快捷键")))
        .overlay { if shown.isEmpty { ContentUnavailableView.search(text: query) } }
        .frame(minWidth: 460, minHeight: 520)
        .navigationTitle(tr("Keyboard Shortcuts", "键盘快捷键"))
        .accessibilityIdentifier("help.shortcuts")
    }
}
