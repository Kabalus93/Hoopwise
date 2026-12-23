import SwiftUI

// FIND (Film desk, sheet B5): the clip list, one key away (⌘F, the
// magnifier, or the clip count under the title). It takes the dock's place
// while open; the strip lights only the clips that match. Search matches
// names and the places they are filed under; All · Plays · Athletes · Drills ·
// Players are the old inspector's Show picker, the result dots are new.
// ↑ ↓ move, ↩ opens the clip and closes Find, ⌘↩ adds it to the window's
// reel, esc closes.

private var findChinese: Bool { LocalizationManager.shared.currentLanguage == .chinese }
private func findTr(_ en: String, _ zh: String) -> String { findChinese ? zh : en }

struct FilmDeskFindPanel: View {
    @Binding var find: FilmDeskFind
    let cuts: [FilmCut]
    let total: Int
    let name: (FilmCut) -> String
    let thumbnail: (FilmCut) -> CGImage?
    /// The window has a reel: ⌘↩ adds the selected clip to it.
    let canAddToReel: Bool
    /// A game film's athletes (id, name): pick one to see only their highlights.
    var people: [(UUID, String)] = []
    @Binding var selected: UUID?
    let open: (FilmCut) -> Void
    let addToReel: (FilmCut) -> Void
    let close: () -> Void
    @FocusState private var searching: Bool

    static var width: CGFloat { 620 }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass").foregroundStyle(.white.opacity(0.55))
                TextField(findTr("Find clips", "查找片段"), text: $find.query)
                    .textFieldStyle(.plain)
                    .font(.system(size: 15))
                    .focused($searching)
                    .onKeyPress(.upArrow) { move(-1); return .handled }
                    .onKeyPress(.downArrow) { move(1); return .handled }
                    .onKeyPress(.return) { openSelected(); return .handled }
                    .onKeyPress(.escape) { close(); return .handled }
                    .accessibilityIdentifier("filmDesk.find.search")
                Text(findTr("\(cuts.count) of \(total) clips", "\(total) 个中的 \(cuts.count) 个"))
                    .font(.system(size: 12).monospacedDigit())
                    .foregroundStyle(.white.opacity(0.55))
                    .accessibilityIdentifier("filmDesk.find.count")
            }
            .padding(.horizontal, 10)
            .frame(height: 36)
            .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 9))

            filters

            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: 2) {
                        ForEach(cuts) { cut in
                            row(cut).id(cut.id)
                        }
                    }
                }
                // As tall as its rows, up to six.
                .frame(height: min(300, CGFloat(cuts.count) * 50))
                .onChange(of: selected) { _, id in if let id { proxy.scrollTo(id) } }
            }
            if cuts.isEmpty {
                Text(findTr("No clip matches.", "没有符合的片段。"))
                    .font(.system(size: 13)).foregroundStyle(.white.opacity(0.55))
                    .frame(maxWidth: .infinity).padding(.vertical, 12)
            }

            HStack(spacing: 14) {
                hint("↑ ↓", findTr("Move", "移动"))
                hint("↩", findTr("Open", "打开"))
                if canAddToReel { hint("⌘↩", findTr("Add to Reel", "加入剪辑")) }
                hint("esc", findTr("Close", "关闭"))
                Spacer()
            }
        }
        .padding(14)
        .frame(maxWidth: Self.width)
        .filmDeskGlass(RoundedRectangle(cornerRadius: 18), card: true)
        .foregroundStyle(.white)
        .onAppear {
            searching = true
            if selected == nil || !cuts.contains(where: { $0.id == selected }) { selected = cuts.first?.id }
        }
        .onChange(of: cuts.map(\.id)) { _, ids in
            if selected == nil || !ids.contains(selected!) { selected = ids.first }
        }
        .accessibilityIdentifier("filmDesk.find")
    }

    private var filters: some View {
        HStack(spacing: 4) {
            chip(findTr("All", "全部"), on: find.kind == nil, id: "all") { find.kind = nil }
            chip(findTr("Plays", "战术"), on: find.kind == .play, id: "play") { find.kind = .play }
            chip(findTr("Athletes", "学员"), on: find.kind == .athlete, id: "athlete") { find.kind = .athlete }
            chip(findTr("Drills", "训练"), on: find.kind == .drill, id: "drill") { find.kind = .drill }
            chip(findTr("Players", "球员"), on: find.kind == .study, id: "study") { find.kind = .study }
            if !people.isEmpty {
                Menu {
                    Button(findTr("Everyone", "全部")) { find.player = nil }
                    Divider()
                    ForEach(people, id: \.0) { id, name in Button(name) { find.player = id } }
                } label: {
                    HStack(spacing: 4) {
                        Text(find.player.flatMap { p in people.first { $0.0 == p }?.1 } ?? findTr("Athlete", "学员"))
                        Image(systemName: "chevron.down").font(.system(size: 9, weight: .bold))
                    }
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(find.player != nil ? Color.black : .white.opacity(0.85))
                    .padding(.horizontal, 10).frame(height: 24)
                    .background(find.player != nil ? Color.white.opacity(0.92) : Color.white.opacity(0.08), in: Capsule())
                }
                .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).fixedSize()
                .accessibilityIdentifier("filmDesk.find.athlete")
            }
            Spacer(minLength: 8)
            ForEach(FilmResult.allCases, id: \.self) { r in
                let on = find.results.contains(r)
                chip(r.title(chinese: findChinese), on: on, id: "result.\(r.rawValue)") {
                    if on { find.results.remove(r) } else { find.results.insert(r) }
                }
            }
        }
    }

    private func chip(_ title: String, on: Bool, id: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(on ? Color.black : .white.opacity(0.85))
                .padding(.horizontal, 10)
                .frame(height: 24)
                .background(on ? Color.white.opacity(0.92) : Color.white.opacity(0.08), in: Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
        .accessibilityIdentifier("filmDesk.find.filter.\(id)")
    }

    private func row(_ cut: FilmCut) -> some View {
        let on = selected == cut.id
        return Button { selected = cut.id; open(cut) } label: {
            HStack(spacing: 10) {
                Group {
                    if let image = thumbnail(cut) {
                        Image(decorative: image, scale: 1).resizable().aspectRatio(contentMode: .fill)
                    } else {
                        Color.white.opacity(0.08)
                    }
                }
                .frame(width: 64, height: 36)
                .clipShape(RoundedRectangle(cornerRadius: 5))
                VStack(alignment: .leading, spacing: 2) {
                    Text(name(cut)).font(.system(size: 13, weight: .semibold)).lineLimit(1)
                    Text(FilmStudy.label(cut.start) + " – " + FilmStudy.label(cut.end) + " · "
                         + String(format: findChinese ? "%.1f 秒" : "%.1f s", cut.end - cut.start))
                        .font(.system(size: 11).monospacedDigit()).foregroundStyle(.white.opacity(0.55))
                }
                Spacer(minLength: 6)
                ForEach(cut.tags.prefix(2)) { FilmTagChip(tag: $0, compact: true) }
                if let r = cut.result {
                    Text(r.title(chinese: findChinese)).font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.7)).frame(minWidth: 34)
                }
            }
            .padding(6)
            .background(on ? FilmDeskInk.here.opacity(0.18) : .clear, in: RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(on ? FilmDeskInk.here.opacity(0.8) : .clear, lineWidth: 1))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("filmDesk.find.row")
    }

    private func hint(_ key: String, _ word: String) -> some View {
        HStack(spacing: 4) {
            Text(key).font(.system(size: 11, weight: .semibold)).foregroundStyle(.white.opacity(0.85))
            Text(word).font(.system(size: 11)).foregroundStyle(.white.opacity(0.5))
        }
    }

    private func move(_ step: Int) {
        guard !cuts.isEmpty else { return }
        let i = cuts.firstIndex { $0.id == selected } ?? -1
        selected = cuts[min(max(0, i + step), cuts.count - 1)].id
    }

    private func openSelected() {
        if let cut = cuts.first(where: { $0.id == selected }) { open(cut) }
    }
}
