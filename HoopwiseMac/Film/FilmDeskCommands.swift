import SwiftUI

// THE FILM MENU (Direction B step 7 — sheet L3): every command of the film
// desk with its key, so each key can be found without guessing. It acts on
// the desk window in front (a FocusedValue each view sets); with none in
// front its items are dimmed. The keys themselves are handled by the views —
// letters only while no text field is typed in — so the menu names them
// rather than binding them twice.

struct FilmDeskActions {
    var view: FilmDeskView
    // Both views
    var playPause: () -> Void
    var showFilm: (() -> Void)?
    var showReel: (() -> Void)?
    // Film view
    var markIn: (() -> Void)? = nil
    var markOut: (() -> Void)? = nil
    var clearRange: (() -> Void)? = nil
    var commit: (() -> Void)? = nil
    var commitTitle: String? = nil
    var find: (() -> Void)? = nil
    var previousClip: (() -> Void)? = nil
    var nextClip: (() -> Void)? = nil
    var back5: (() -> Void)? = nil
    var forward5: (() -> Void)? = nil
    var fileUnder: (() -> Void)? = nil
    // Reel view
    var split: (() -> Void)? = nil
    var freeze: (() -> Void)? = nil
    var moment: (() -> Void)? = nil
    var record: (() -> Void)? = nil
    var loop: (() -> Void)? = nil
    var export: (() -> Void)? = nil
    var addClips: (() -> Void)? = nil
    var tool: ((ReelDrawTool) -> Void)? = nil
}

extension FocusedValues {
    @Entry var filmDesk: FilmDeskActions?
}

struct FilmDeskMenu: Commands {
    @FocusedValue(\.filmDesk) private var desk

    var body: some Commands {
        CommandMenu(tr("Film", "录像")) {
            item(tr("Film View", "录像视图"), "⇧⌘1", desk?.showFilm)
            item(tr("Reel View", "剪辑视图"), "⇧⌘2", desk?.showReel)
            Divider()
            item(tr("Play · Pause", "播放 · 暂停"), tr("Space · K", "空格 · K"), desk?.playPause)
            if desk?.view != .reel {
                item(tr("Back 5 Seconds", "后退 5 秒"), "J", desk?.back5)
                item(tr("Forward 5 Seconds", "前进 5 秒"), "L", desk?.forward5)
                Divider()
                item(tr("Mark In", "入点"), "I", desk?.markIn)
                item(tr("Mark Out", "出点"), "O", desk?.markOut)
                item(tr("Clear the Range", "清除范围"), "esc", desk?.clearRange)
                item(desk?.commitTitle ?? tr("Add Clip", "添加片段"), "⌘↩", desk?.commit)
                item(tr("File Under…", "归档到…"), "T", desk?.fileUnder)
                Divider()
                item(tr("Find Clips…", "查找片段…"), "⌘F", desk?.find)
                item(tr("Previous Clip", "上一个片段"), "↑", desk?.previousClip)
                item(tr("Next Clip", "下一个片段"), "↓", desk?.nextClip)
            } else {
                Divider()
                item(tr("Split at the Playhead", "在播放头处分割"), "⌘B", desk?.split)
                item(tr("Freeze Here", "在这里定格"), "F", desk?.freeze)
                item(tr("Name This Moment…", "标记这一刻…"), "M", desk?.moment)
                item(tr("Loop the Clip", "循环片段"), "⌘L", desk?.loop)
                item(tr("Record a Voice-over", "录旁白"), "R", desk?.record)
                Divider()
                item(tr("Arrow", "箭头"), "A", desk?.tool.map { t in { t(.arrow) } })
                item(tr("Circle", "圆圈"), "C", desk?.tool.map { t in { t(.circle) } })
                item(tr("Pen", "画笔"), "P", desk?.tool.map { t in { t(.pen) } })
                item(tr("Text", "文字"), "T", desk?.tool.map { t in { t(.text) } })
                item(tr("Spotlight", "聚光"), "S", desk?.tool.map { t in { t(.spotlight) } })
                item(tr("Line", "直线"), "", desk?.tool.map { t in { t(.line) } })
                item(tr("Zoom In", "放大"), "", desk?.tool.map { t in { t(.zoom) } })
                Divider()
                item(tr("Add Clips…", "添加片段…"), "", desk?.addClips)
                item(tr("Export…", "导出…"), "⌘E", desk?.export)
            }
        }
    }

    /// A menu item that names its key (the view handles the key itself).
    private func item(_ title: String, _ key: String, _ action: (() -> Void)?) -> some View {
        Button(key.isEmpty ? title : "\(title)\t\(key)") { action?() }
            .disabled(action == nil)
    }
}
