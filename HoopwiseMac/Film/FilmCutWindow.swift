import SwiftUI
import SwiftData
import AVFoundation

// CUTTING A FILM, in its own window (SPEC.md §4.12; LEDGER FLM-020…039): the
// picture, transport (−5 s, frame steps that repeat when held, play, +5 s,
// speed, sound), the WHOLE-FILM BAR (blue = clips cut, yellow = this one) and
// the ZOOMED STRIP with in / out handles (both shared with the iPhone); keys
// I · O mark in and out, K or Space play, J / L −5 s / +5 s, , / . a frame.
// The inspector: the clip being made (in, out, name, filed under — plays,
// athletes, drills, players studied —, result), Add Clip / Save Changes,
// Delete; the clips already cut, filterable by where they are filed; the
// film's name and kind. Written by saveCut / deleteCut (linked clips follow;
// an athlete gets a copy in their media).

struct FilmCutWindow: View {
    static let id = FilmCutTarget.windowId
    @EnvironmentObject private var data: DataManager
    @Environment(\.dismiss) private var dismiss
    let target: FilmCutTarget

    @State private var playback = ClipPlayback()
    @State private var video: AVAsset?
    @State private var missing = false
    @State private var inPoint: Double?
    @State private var outPoint: Double?
    @State private var editing: UUID?
    @State private var name = ""
    @State private var tags: [FilmTag] = []
    @State private var result: FilmResult?
    @State private var choosingTags = false
    @State private var confirmingDelete = false
    @State private var confirmingRemoveFilm = false
    @State private var filter: FilmTag.Kind?
    @FocusState private var pictureFocused: Bool

    private var zh: Bool { LocalizationManager.shared.currentLanguage == .chinese }
    private var film: StudyFilm? { data.studyFilm(target.film) }
    private var duration: Double { playback.duration > 0 ? playback.duration : (film?.duration ?? 0) }
    private var valid: (start: Double, end: Double)? {
        guard let a = inPoint, let b = outPoint else { return nil }
        return FilmStudy.cut(start: a, end: b, duration: duration)
    }

    var body: some View {
        Group {
            if let film {
                HSplitView {
                    stage(film).frame(minWidth: 620, maxWidth: .infinity, maxHeight: .infinity)
                    inspector(film).frame(minWidth: 320, idealWidth: 360, maxWidth: 440)
                }
            } else {
                ContentUnavailableView(tr("This Film Was Removed", "这段录像已移除"), systemImage: "film")
            }
        }
        .frame(minWidth: 1000, minHeight: 640)
        .navigationTitle(film?.title ?? tr("Film", "录像"))
        .navigationSubtitle(target.reel != nil ? tr("Clips go on the reel too", "片段也会加入剪辑") : "")
        .task { await load() }
        .onDisappear { playback.stop() }
        .sheet(isPresented: $choosingTags) { FilmTagPicker(tags: $tags) }
        .confirmationDialog(tr("Delete this clip?", "删除这个片段？"), isPresented: $confirmingDelete, titleVisibility: .visible) {
            Button(tr("Delete Clip", "删除片段"), role: .destructive) {
                if let editing { data.deleteCut(editing, in: target.film) }
                startNew()
            }
        } message: {
            Text(tr("It leaves the places it was filed under; a copy already in an athlete's media stays.",
                    "它会从归档的地方移除；已复制到学员媒体中的保留。"))
        }
        .confirmationDialog(tr("Remove this film from Film?", "从录像中移除这段录像？"), isPresented: $confirmingRemoveFilm, titleVisibility: .visible) {
            Button(tr("Remove", "移除"), role: .destructive) { data.deleteFilm(target.film); dismiss() }
        } message: {
            Text(tr("The footage stays in Photos.", "视频仍留在照片中。"))
        }
    }

    // MARK: - Picture, transport, bars

    private func stage(_ film: StudyFilm) -> some View {
        VStack(spacing: 10) {
            ZStack {
                Color.black
                if missing {
                    ContentUnavailableView(tr("Not in Photos on This Mac", "这台 Mac 的照片中没有它"), systemImage: "icloud.and.arrow.down",
                                           description: Text(tr("iCloud Photos may still be bringing it.", "iCloud 照片可能还在同步。")))
                        .foregroundStyle(.white)
                } else {
                    PlayerSurfaceMac(player: playback.player)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .onTapGesture { playback.toggle(); pictureFocused = true }
            .accessibilityIdentifier("film.picture")
            transport
            FilmOverviewBar(duration: duration, time: playback.time, cuts: film.cuts, selected: editing,
                            inPoint: inPoint, outPoint: outPoint) { playback.seek(to: $0) }
                .frame(height: 22)
            if let video {
                FilmZoomStrip(asset: video, duration: duration, time: playback.time,
                              inPoint: $inPoint, outPoint: $outPoint) { playback.seek(to: $0) }
            }
        }
        .padding(14)
        .focusable()
        .focused($pictureFocused)
        .focusEffectDisabled()
        .onKeyPress(characters: .init(charactersIn: "iokjl,. ")) { press in
            switch press.characters {
            case "i": markIn()
            case "o": markOut()
            case "k", " ": playback.toggle()
            case "j": jump(-5)
            case "l": jump(5)
            case ",": playback.pause(); playback.step(-1)
            case ".": playback.pause(); playback.step(1)
            default: return .ignored
            }
            return .handled
        }
        .onAppear { pictureFocused = true }
    }

    private var transport: some View {
        HStack(spacing: 10) {
            Text(FilmStudy.label(playback.time) + " / " + FilmStudy.label(duration)).monospacedDigit().foregroundStyle(.secondary)
                .frame(width: 130, alignment: .leading)
            Spacer()
            Button { jump(-5) } label: { Image(systemName: "gobackward.5") }.help(tr("Back 5 seconds  J", "后退 5 秒  J"))
                .accessibilityIdentifier("film.back5")
            Button { playback.pause(); playback.step(-1) } label: { Image(systemName: "backward.frame") }
                .buttonRepeatBehavior(.enabled).help(tr("Frame back  ,", "后退一帧  ,"))
            Button { playback.toggle() } label: { Image(systemName: playback.isPlaying ? "pause.fill" : "play.fill").frame(width: 20) }
                .help(tr("Play / pause  K", "播放 / 暂停  K"))
                .accessibilityIdentifier("film.play")
            Button { playback.pause(); playback.step(1) } label: { Image(systemName: "forward.frame") }
                .buttonRepeatBehavior(.enabled).help(tr("Frame forward  .", "前进一帧  ."))
            Button { jump(5) } label: { Image(systemName: "goforward.5") }.help(tr("Forward 5 seconds  L", "前进 5 秒  L"))
                .accessibilityIdentifier("film.forward5")
            Menu {
                ForEach([0.125, 0.25, 0.5, 1, 1.5, 2], id: \.self) { s in
                    Button(s == 0.125 ? "⅛×" : s == 0.25 ? "¼×" : s == 0.5 ? "½×" : "\(s.formatted())×") { playback.setSpeed(s) }
                }
            } label: { Text(playback.speed == 1 ? "1×" : "\(playback.speed.formatted())×").monospacedDigit() }
            .fixedSize()
            .accessibilityIdentifier("film.speed")
            Button { playback.setMuted(!playback.isMuted) } label: { Image(systemName: playback.isMuted ? "speaker.slash" : "speaker.wave.2") }
                .help(tr("Sound", "声音"))
            Spacer()
            Button(tr("[ Mark In", "[ 入点")) { markIn() }.help("I").accessibilityIdentifier("film.markIn")
            Button(tr("Mark Out ]", "出点 ]")) { markOut() }.help("O").accessibilityIdentifier("film.markOut")
        }
        .buttonStyle(.bordered)
    }

    // MARK: - Inspector

    private func inspector(_ film: StudyFilm) -> some View {
        Form {
            Section(editing == nil ? tr("New Clip", "新片段") : tr("Clip", "片段")) {
                LabeledContent(tr("In", "入点")) { Text(inPoint.map(FilmStudy.label) ?? "—").monospacedDigit() }
                LabeledContent(tr("Out", "出点")) { Text(outPoint.map(FilmStudy.label) ?? "—").monospacedDigit() }
                if let valid { LabeledContent(tr("Length", "时长")) { Text(FilmStudy.length(valid.end - valid.start)).monospacedDigit() } }
                TextField(tr("Name", "名称"), text: $name).accessibilityIdentifier("film.clip.name")
                VStack(alignment: .leading, spacing: 6) {
                    Text(tr("Filed under", "归档到")).foregroundStyle(.secondary)
                    FlowTags(tags: tags) { tag in tags.removeAll { $0.id == tag.id } }
                    Button(tr("Choose Where…", "选择归档…")) { choosingTags = true }.accessibilityIdentifier("film.tag.add")
                }
                Picker(tr("Result", "结果"), selection: $result) {
                    Text(tr("None", "无")).tag(FilmResult?.none)
                    ForEach(FilmResult.allCases, id: \.self) { r in Text(r.title(chinese: zh)).tag(FilmResult?.some(r)) }
                }
                .accessibilityIdentifier("film.result")
                HStack {
                    Button(editing == nil ? (target.reel != nil ? tr("Add to the Reel", "加入剪辑") : tr("Add Clip", "添加片段"))
                                          : tr("Save Changes", "保存修改")) { save(film) }
                        .keyboardShortcut(.return, modifiers: .command)
                        .buttonStyle(.borderedProminent)
                        .disabled(valid == nil)
                        .accessibilityIdentifier("film.clip.save")
                    if editing != nil {
                        Button(tr("New Clip", "新片段")) { startNew() }.accessibilityIdentifier("film.newClip")
                        Button(tr("Delete…", "删除…"), role: .destructive) { confirmingDelete = true }.accessibilityIdentifier("film.clip.delete")
                    }
                }
                if valid == nil {
                    Text(tr("Mark in (I) and out (O) on the picture, or drag the yellow handles.", "在画面上标记入点（I）和出点（O），或拖动黄色手柄。"))
                        .font(.caption).foregroundStyle(.secondary)
                }
                copyStatus(film)
            }
            Section {
                Picker(tr("Show", "显示"), selection: $filter) {
                    Text(tr("All", "全部")).tag(FilmTag.Kind?.none)
                    Text(tr("Plays", "战术")).tag(FilmTag.Kind?.some(.play))
                    Text(tr("Athletes", "学员")).tag(FilmTag.Kind?.some(.athlete))
                    Text(tr("Drills", "训练")).tag(FilmTag.Kind?.some(.drill))
                    Text(tr("Players", "球员")).tag(FilmTag.Kind?.some(.study))
                }
                let cuts = film.cutsInOrder.filter { c in filter.map { k in c.tags.contains { $0.kind == k } } ?? true }
                if cuts.isEmpty { Text(tr("No clips yet.", "还没有片段。")).foregroundStyle(.secondary) }
                ForEach(cuts) { cut in
                    Button { open(cut) } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(cut.trimmedName ?? data.highlightTitle(cut, in: film, chinese: zh) ?? FilmStudy.label(cut.start)).lineLimit(1)
                                Text(FilmStudy.label(cut.start) + "–" + FilmStudy.label(cut.end) + (cut.result.map { " · " + $0.title(chinese: zh) } ?? ""))
                                    .font(.caption).foregroundStyle(.secondary).monospacedDigit()
                            }
                            Spacer()
                            ForEach(cut.tags.prefix(2)) { FilmTagChip(tag: $0, compact: true) }
                        }
                        .contentShape(Rectangle())
                        .padding(.vertical, 2)
                        .background(editing == cut.id ? Color.accentColor.opacity(0.12) : .clear, in: RoundedRectangle(cornerRadius: 6))
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("film.cut")
                }
            } header: {
                Text(tr("Clips · \(film.cuts.count)", "片段 · \(film.cuts.count)"))
            }
            Section(tr("Film", "录像")) {
                TextField(tr("Title", "标题"), text: Binding(get: { film.title }, set: { v in data.setFilm(target.film) { $0.title = v } }))
                    .accessibilityIdentifier("film.details.title")
                Picker(tr("Kind", "类型"), selection: Binding(get: { film.kind }, set: { v in data.setFilm(target.film) { $0.kind = v } })) {
                    ForEach(FilmKind.allCases, id: \.self) { k in Text(k.title(chinese: zh)).tag(k) }
                }
                Button(tr("Remove from Film…", "从录像中移除…"), role: .destructive) { confirmingRemoveFilm = true }
            }
        }
        .formStyle(.grouped)
    }

    @ViewBuilder
    private func copyStatus(_ film: StudyFilm) -> some View {
        if let editing {
            let store = FilmStudyStore.shared
            ForEach(tags.filter { $0.kind == .athlete }) { tag in
                let key = FilmStudyStore.copyKey(cut: editing, athlete: tag.ref)
                if store.copying.contains(key) {
                    Label(tr("Copying to \(tag.label)'s media…", "正在复制到\(tag.label)的媒体…"), systemImage: "arrow.down.doc").font(.caption)
                } else if store.failed.contains(key) {
                    HStack {
                        Label(tr("Couldn't save to \(tag.label)'s media", "无法保存到\(tag.label)的媒体"), systemImage: "exclamationmark.triangle")
                            .font(.caption).foregroundStyle(.orange)
                        Button(tr("Retry", "重试")) { data.retryCopy(cut: editing, athlete: tag.ref, in: target.film) }.controlSize(.small)
                    }
                }
            }
        }
    }

    // MARK: - Actions

    private func load() async {
        #if DEBUG
        // The demo film (HOOPWISE_MAC_DEMO_FILM) is a file, never Photos.
        if let film, let demo = ReelComposition.debugAssets[film.media.localId] {
            video = demo
            await playback.load(demo)
            playback.pause()
            if let cutId = target.cut, let cut = film.cut(cutId) { open(cut) } else { startNew() }
            return
        }
        #endif
        guard let film, await PhotoVault.requestAccess(),
              let asset = PhotoVault.assets(for: [film.media]).first?.asset,
              let av = await VideoPost.asset(for: asset) else {
            missing = true
            return
        }
        video = av
        await playback.load(av)
        playback.pause()
        if let startAt = target.startAt { playback.seek(to: startAt) }
        if film.duration <= 0, playback.duration > 0 {
            let length = playback.duration
            data.setFilm(target.film) { $0.duration = length }
        }
        if let cutId = target.cut, let cut = film.cut(cutId) { open(cut) } else { startNew() }
    }

    private func jump(_ seconds: Double) { playback.seek(to: ClipTime.clamped(playback.time + seconds, to: duration)) }

    private func markIn() {
        let t = playback.time
        inPoint = t
        if let out = outPoint, out - t < FilmStudy.shortest { outPoint = nil }
    }

    private func markOut() {
        let t = playback.time
        if inPoint == nil || (inPoint ?? 0) > t - FilmStudy.shortest { inPoint = max(0, t - 5) }
        outPoint = t
    }

    private func open(_ cut: FilmCut) {
        editing = cut.id
        inPoint = cut.start
        outPoint = cut.end
        name = cut.name
        tags = cut.tags
        result = cut.result
        playback.pause()
        playback.seek(to: cut.start)
    }

    private func startNew() {
        editing = nil
        inPoint = nil
        outPoint = nil
        result = nil
        name = FilmStudy.defaultName(after: film?.cuts ?? [], chinese: zh)
        // The places stay: the next clip often goes to the same play.
    }

    private func save(_ film: StudyFilm) {
        guard let valid else { return }
        let old = editing.flatMap { film.cut($0) }
        let cut = FilmCut(id: old?.id ?? UUID(), name: name.trimmingCharacters(in: .whitespacesAndNewlines),
                          start: valid.start, end: valid.end, tags: tags, result: result, createdAt: old?.createdAt ?? Date())
        data.saveCut(cut, in: target.film)
        if old == nil, let reel = target.reel, let stored = data.studyFilm(target.film), let saved = stored.cut(cut.id) {
            data.setReel(reel) { $0.clips.append(ReelClip(cut: saved, of: stored)) }
        }
        if old == nil { startNew() } else { tags = data.studyFilm(target.film)?.cut(cut.id)?.tags ?? tags }
    }
}

/// The places a clip is filed under, as chips; ✕ takes one off.
struct FlowTags: View {
    let tags: [FilmTag]
    let remove: (FilmTag) -> Void

    var body: some View {
        if tags.isEmpty {
            Text(tr("Nowhere yet", "还没有归档")).font(.caption).foregroundStyle(.tertiary)
        } else {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 110), alignment: .leading)], alignment: .leading, spacing: 4) {
                ForEach(tags) { tag in
                    HStack(spacing: 2) {
                        FilmTagChip(tag: tag, compact: true)
                        Button { remove(tag) } label: { Image(systemName: "xmark.circle.fill").font(.caption2) }
                            .buttonStyle(.plain).foregroundStyle(.secondary)
                    }
                    .accessibilityIdentifier("film.tag")
                }
            }
        }
    }
}

