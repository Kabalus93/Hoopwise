import SwiftUI
import SwiftData
import AVFoundation
import Photos

// THE CUTTING SCREEN (10 Dec 2026, Luther — the agreed board "2 · Cutting a
// film"). One film: the picture; a bar for the WHOLE film (blue = clips
// already cut, yellow = the one being made, white = the playhead); a zoomed
// strip of frames around the clip with yellow in and out handles; −5 s, one
// frame back / forward (held, they keep stepping), play, +5 s, speed; Mark in
// [ and Mark out ]. Beside it (under it on a phone) the clip: in and out,
// name, where it is FILED (plays, athletes, drills, players you study — it
// lands there on Add), the result (a tag for finding clips, not the box
// score), then the clips already cut from this film. Keys on a keyboard:
// I · O mark, Space or K plays, J / L move five seconds, , and . a frame.

private var isChinese: Bool { LocalizationManager.shared.currentLanguage == .chinese }

struct FilmCutScreen: View {
    let filmId: UUID
    /// Opened from a reel: each clip added also goes at the end of it.
    var reelId: UUID? = nil
    /// Where the playhead starts (film seconds).
    var startAt: Double? = nil
    @EnvironmentObject var dataManager: DataManager
    @Environment(\.dismiss) private var dismiss
    @State private var playback = ClipPlayback()
    @State private var video: AVAsset?
    @State private var missing = false
    @State private var inPoint: Double?
    @State private var outPoint: Double?
    /// The cut being changed (nil = a new one).
    @State private var editing: UUID?
    @State private var name = ""
    @State private var tags: [FilmTag] = []
    @State private var result: FilmResult?
    @State private var choosingTags = false
    @State private var showingDetails = false
    @State private var confirmDelete = false
    @State private var width: CGFloat = 0

    private var film: StudyFilm? { dataManager.studyFilm(filmId) }
    private var duration: Double { playback.duration > 0 ? playback.duration : (film?.duration ?? 0) }
    private var wide: Bool { width >= 900 }

    var body: some View {
        Group {
            if let film {
                if wide {
                    HStack(alignment: .top, spacing: 14) {
                        ScrollView { editor(film).padding(.bottom, 16) }
                            .frame(maxWidth: .infinity)
                        ScrollView { panel(film).padding(.bottom, 16) }
                            .frame(width: 340)
                    }
                    .padding(.horizontal, 16)
                } else {
                    ScrollView {
                        VStack(spacing: 16) {
                            editor(film)
                            panel(film)
                        }
                        .padding(.horizontal, 16)
                        .padding(.bottom, 24)
                    }
                }
            } else {
                ContentUnavailableView(isChinese ? "录像已移除" : "This film was removed", systemImage: "film")
            }
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .filmRoomPage()
        .navigationTitle(film?.title ?? "")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Menu {
                    Button { showingDetails = true } label: {
                        Label(isChinese ? "名称和类型…" : "Name and kind…", systemImage: "pencil")
                    }
                    Button(role: .destructive) { confirmDelete = true } label: {
                        Label(isChinese ? "从录像研究中移除" : "Remove from Film Study", systemImage: "trash")
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                }
                .accessibilityLabel(isChinese ? "更多" : "More")
                .accessibilityIdentifier("film.more")
            }
        }
        .sheet(isPresented: $showingDetails) {
            if let film { FilmDetailsSheet(film: film).environmentObject(dataManager) }
        }
        .sheet(isPresented: $choosingTags) {
            FilmTagPicker(tags: $tags).environmentObject(dataManager)
        }
        .confirmationDialog(isChinese ? "从录像研究中移除这段录像？" : "Remove this film from Film Study?",
                            isPresented: $confirmDelete, titleVisibility: .visible) {
            Button(isChinese ? "移除" : "Remove", role: .destructive) {
                let store = dataManager
                if let removed = store.removeFilm(filmId) {
                    MediaUndoCenter.shared.offer(isChinese ? "已移除录像，视频仍在照片中" : "Film removed — the video stays in Photos") {
                        store.restoreFilm(removed)
                    }
                }
                dismiss()
            }
        } message: {
            Text(isChinese ? "录像仍在“照片”里，已归档的片段也留在原处。"
                           : "The video stays in Photos, and every clip already filed stays where it is.")
        }
        .task(id: filmId) { await load() }
        .onAppear { if name.isEmpty { name = FilmStudy.defaultName(after: film?.cuts ?? [], chinese: isChinese) } }
        .onDisappear { playback.stop() }
        .mediaUndoToast()
        .background { keys }
    }

    // MARK: The film

    @ViewBuilder
    private func editor(_ film: StudyFilm) -> some View {
        VStack(spacing: 12) {
            picture
            FilmOverviewBar(duration: duration, time: playback.time, cuts: film.cuts, selected: editing,
                            inPoint: inPoint, outPoint: outPoint) { seconds in
                playback.pause()
                playback.seek(to: seconds)
            }
            HStack {
                Text("0:00")
                Spacer()
                Text(isChinese ? "整段录像 · 蓝色是已剪的片段" : "Whole film · blue marks are clips already cut")
                    .lineLimit(1).minimumScaleFactor(0.8)
                Spacer()
                Text(FilmStudy.length(duration))
            }
            .font(.caption2.monospacedDigit()).foregroundStyle(.secondary)
            if let video {
                FilmZoomStrip(asset: video, duration: duration, time: playback.time,
                              inPoint: $inPoint, outPoint: $outPoint) { seconds in
                    playback.pause()
                    playback.seek(to: seconds)
                }
            }
            controls
        }
        .padding(.top, 8)
    }

    private var picture: some View {
        ZStack {
            Color.black
            if video != nil {
                PlayerSurface(player: playback.player)
                    .contentShape(Rectangle())
                    .onTapGesture { playback.toggle() }
                    .scrubsOnDrag(.clip(playback))
            } else if missing {
                VStack(spacing: 8) {
                    Image(systemName: "icloud.slash").font(.title2)
                    Text(isChinese ? "这段录像还不在这台设备的“照片”里。" : "This film is not in Photos on this device yet.")
                        .font(.footnote).multilineTextAlignment(.center)
                }
                .foregroundStyle(.white.opacity(0.8))
                .padding()
            } else {
                ProgressView().tint(.white)
            }
        }
        .aspectRatio(16 / 9, contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(alignment: .topLeading) {
            badge(FilmStudy.label(playback.time), ink: .white, fill: .black.opacity(0.7)).padding(10)
        }
        .overlay(alignment: .topTrailing) {
            if let a = inPoint, let b = outPoint, b > a, playback.time >= a - 0.05, playback.time <= b + 0.05 {
                badge((isChinese ? "在新片段内 · " : "Inside the new clip · ") + String(format: "%.1f s", b - a),
                      ink: .black, fill: Color.yellow.opacity(0.92)).padding(10)
            }
        }
        .overlay(alignment: .bottomTrailing) {
            if video != nil {
                Button { playback.setMuted(!playback.isMuted) } label: {
                    Image(systemName: playback.isMuted ? "speaker.slash.fill" : "speaker.wave.2.fill")
                        .font(.body.weight(.semibold)).foregroundStyle(.white)
                        .frame(width: 40, height: 40)
                        .background(Circle().fill(.black.opacity(0.5)))
                }
                .buttonStyle(.plain)
                .padding(8)
                .accessibilityLabel(playback.isMuted ? (isChinese ? "打开声音" : "Unmute") : (isChinese ? "静音" : "Mute"))
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("film.picture")
    }

    private var controls: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) {
                transport
                Spacer(minLength: 8)
                markButtons
            }
            VStack(spacing: 10) {
                transport
                markButtons
            }
        }
    }

    private var transport: some View {
        HStack(spacing: 8) {
            plainButton(isChinese ? "−5秒" : "−5 s", id: "film.back5") { jump(-5) }
            RepeatStepButton(symbol: "backward.frame.fill", label: isChinese ? "后退一帧（按住连续）" : "Back one frame (hold to repeat)",
                             identifier: "film.frameBack") { playback.pause(); playback.step(-1) }
            Button { playback.toggle() } label: {
                Image(systemName: playback.isPlaying ? "pause.fill" : "play.fill")
                    .font(.title3).foregroundStyle(.white)
                    .frame(width: 58, height: 40)
                    .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(Color.accentColor))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(playback.isPlaying ? (isChinese ? "暂停" : "Pause") : (isChinese ? "播放" : "Play"))
            .accessibilityIdentifier("film.play")
            RepeatStepButton(symbol: "forward.frame.fill", label: isChinese ? "前进一帧（按住连续）" : "Forward one frame (hold to repeat)",
                             identifier: "film.frameForward") { playback.pause(); playback.step(1) }
            plainButton(isChinese ? "+5秒" : "+5 s", id: "film.forward5") { jump(5) }
            Menu {
                ForEach(ClipPlayback.speeds, id: \.self) { speed in
                    Button(ClipPlayback.speedLabel(speed)) { playback.setSpeed(speed) }
                }
            } label: {
                Text(ClipPlayback.speedLabel(playback.speed))
                    .font(.footnote.weight(.semibold)).foregroundStyle(.primary)
                    .frame(minWidth: 44, minHeight: 36)
                    .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color(.tertiarySystemFill)))
            }
            .accessibilityLabel(isChinese ? "速度" : "Speed")
            .accessibilityIdentifier("film.speed")
        }
    }

    private var markButtons: some View {
        HStack(spacing: 8) {
            markButton(isChinese ? "[ 入点" : "[ Mark in", id: "film.markIn") { markIn() }
            markButton(isChinese ? "出点 ]" : "Mark out ]", id: "film.markOut") { markOut() }
        }
    }

    // MARK: The clip

    @ViewBuilder
    private func panel(_ film: StudyFilm) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            clipForm(film)
            cutList(film)
        }
        .padding(.top, 8)
    }

    @ViewBuilder
    private func clipForm(_ film: StudyFilm) -> some View {
        let valid = inPoint.flatMap { a in outPoint.flatMap { b in FilmStudy.cut(start: a, end: b, duration: duration) } }
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text(editing == nil ? (isChinese ? "新片段" : "NEW CLIP") : (isChinese ? "修改片段" : "CHANGE CLIP"))
                    .font(.caption.weight(.bold)).tracking(0.6)
                    .foregroundStyle(editing == nil ? Color.yellow : Color.accentColor)
                Spacer()
                if editing != nil {
                    Button(isChinese ? "新片段" : "New clip") { startNew() }
                        .font(.footnote.weight(.semibold))
                        .accessibilityIdentifier("film.newClip")
                }
            }
            HStack(spacing: 8) {
                timeBox(isChinese ? "入点" : "In", inPoint)
                timeBox(isChinese ? "出点" : "Out", outPoint)
            }
            if valid == nil {
                Text(isChinese ? "用“入点”和“出点”标出片段，或拖动下方黄色把手。"
                               : "Mark in and out, or drag the yellow handles on the strip.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            TextField(isChinese ? "片段名称" : "Clip name", text: $name)
                .textFieldStyle(.roundedBorder)
                .accessibilityIdentifier("film.clip.name")
            VStack(alignment: .leading, spacing: 6) {
                Text(isChinese ? "归档到" : "File under").font(.footnote).foregroundStyle(.secondary)
                FlowLayout(spacing: 6) {
                    ForEach(tags) { tag in
                        Button { tags.removeAll { $0.sameTarget(as: tag) } } label: {
                            HStack(spacing: 4) {
                                FilmTagChip(tag: tag)
                            }
                        }
                        .buttonStyle(.plain)
                        .accessibilityHint(isChinese ? "点一下移除" : "Tap to remove")
                        .accessibilityIdentifier("film.tag")
                    }
                    Button { choosingTags = true } label: {
                        Image(systemName: "plus").font(.footnote.weight(.bold))
                            .frame(width: 30, height: 30)
                            .background(Circle().fill(Color(.tertiarySystemFill)))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(isChinese ? "归档到…" : "File under…")
                    .accessibilityIdentifier("film.tag.add")
                }
                Text(isChinese ? "片段剪好就会出现在那里：战术、训练和研究的球员页面上，学员的媒体库里存一份副本。"
                               : "The clip lands there as soon as it is cut: on the play, drill or player's page, and as a copy in an athlete's media.")
                    .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                copyStatus(film)
            }
            VStack(alignment: .leading, spacing: 6) {
                Text(isChinese ? "结果" : "Result").font(.footnote).foregroundStyle(.secondary)
                HStack(spacing: 6) {
                    ForEach(FilmResult.allCases, id: \.self) { value in
                        let on = result == value
                        Button { result = on ? nil : value } label: {
                            Text(value.title(chinese: isChinese))
                                .font(.footnote.weight(on ? .bold : .semibold))
                                .foregroundStyle(on ? Color.black : Color.primary)
                                .padding(.horizontal, 12).frame(height: 30)
                                .background(Capsule().fill(on ? Color.green : Color(.tertiarySystemFill)))
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(on ? .isSelected : [])
                        .accessibilityIdentifier("film.result.\(value.rawValue)")
                    }
                }
                Text(isChinese ? "用于以后查找片段，不计入技术统计。" : "For finding clips later. Not linked to the box score.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Button { save(film, valid) } label: {
                Text(editing != nil ? (isChinese ? "保存修改" : "Save changes")
                     : (reelId != nil ? (isChinese ? "加到剪辑里" : "Add to the reel") : (isChinese ? "添加片段" : "Add clip")))
                    .font(.body.weight(.semibold))
                    .frame(maxWidth: .infinity, minHeight: 44)
            }
            .buttonStyle(.borderedProminent)
            .disabled(valid == nil)
            .accessibilityIdentifier("film.clip.save")
            if let id = editing {
                Button(role: .destructive) {
                    // Undo (the toast) puts it back, filed where it was.
                    let store = dataManager
                    if let before = store.studyFilm(filmId) {
                        store.deleteCut(id, in: filmId)
                        MediaUndoCenter.shared.offer(isChinese ? "片段已删除" : "Clip deleted") { store.restoreFilm(before) }
                    }
                    startNew()
                } label: {
                    Text(isChinese ? "删除片段" : "Delete clip").frame(maxWidth: .infinity, minHeight: 40)
                }
                .buttonStyle(.bordered)
                .accessibilityIdentifier("film.clip.delete")
                Text(isChinese ? "它会从战术、训练和研究的球员页面移出；学员媒体库里的副本保留。"
                               : "It leaves the plays, drills and players it was filed under; an athlete's copy stays in their media.")
                    .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .filmGlass(.regular, in: .rect(cornerRadius: 18))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("film.clip")
    }

    /// "Saving to Liú Chén's media…", or a retry when a copy failed.
    @ViewBuilder
    private func copyStatus(_ film: StudyFilm) -> some View {
        if let id = editing, let cut = film.cut(id) {
            let store = FilmStudyStore.shared
            ForEach(cut.tags.filter { $0.kind == .athlete }) { tag in
                let key = FilmStudyStore.copyKey(cut: id, athlete: tag.ref)
                if store.copying.contains(key) {
                    Label(isChinese ? "正在存进 \(tag.label) 的媒体库…" : "Saving to \(tag.label)'s media…", systemImage: "arrow.down.circle")
                        .font(.caption).foregroundStyle(.secondary)
                } else if store.failed.contains(key) {
                    Button { dataManager.retryCopy(cut: id, athlete: tag.ref, in: filmId) } label: {
                        Label(isChinese ? "没能存进 \(tag.label) 的媒体库 · 重试" : "Couldn't save to \(tag.label)'s media · Retry",
                              systemImage: "exclamationmark.triangle")
                            .font(.caption)
                    }
                    .foregroundStyle(.orange)
                } else if tag.copy != nil {
                    Label(isChinese ? "已存进 \(tag.label) 的媒体库" : "In \(tag.label)'s media", systemImage: "checkmark.circle")
                        .font(.caption).foregroundStyle(.green)
                }
            }
        }
    }

    @ViewBuilder
    private func cutList(_ film: StudyFilm) -> some View {
        let cuts = film.cutsInOrder
        if !cuts.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Text(isChinese ? "从这段录像剪出的片段" : "CUT FROM THIS FILM")
                    .font(.caption.weight(.bold)).tracking(0.6).foregroundStyle(.secondary)
                VStack(spacing: 0) {
                    ForEach(cuts) { cut in
                        Button { open(cut) } label: { cutRow(cut) }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("film.cut")
                        if cut.id != cuts.last?.id { Divider().padding(.leading, 12) }
                    }
                }
                .filmGlass(.regular, in: .rect(cornerRadius: 16))
            }
        }
    }

    private func cutRow(_ cut: FilmCut) -> some View {
        let on = editing == cut.id
        return HStack(spacing: 10) {
            RoundedRectangle(cornerRadius: 2).fill(on ? Color.accentColor : Color.blue.opacity(0.6)).frame(width: 4, height: 30)
            VStack(alignment: .leading, spacing: 2) {
                Text(cut.trimmedName ?? film.flatMap { dataManager.highlightTitle(cut, in: $0, chinese: isChinese) } ?? (isChinese ? "片段" : "Clip"))
                    .font(.subheadline.weight(.semibold)).lineLimit(1)
                Text(cutDetail(cut)).font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer(minLength: 6)
            if let result = cut.result {
                Text(result.title(chinese: isChinese)).font(.caption2.weight(.bold)).foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 12).padding(.vertical, 9)
        .background(on ? Color.accentColor.opacity(0.1) : .clear)
        .contentShape(Rectangle())
    }

    private func cutDetail(_ cut: FilmCut) -> String {
        let range = FilmStudy.label(cut.start) + "–" + FilmStudy.label(cut.end)
        guard !cut.tags.isEmpty else { return range + (isChinese ? " · 未归档" : " · not filed") }
        return range + " · " + cut.tags.map { FilmTagChip.word($0.kind) + " " + $0.label }.joined(separator: ", ")
    }

    // MARK: Pieces

    private func timeBox(_ title: String, _ value: Double?) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            Text(value.map(FilmStudy.label) ?? "—").font(.body.weight(.bold).monospacedDigit())
        }
        .padding(.horizontal, 10).padding(.vertical, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color(.tertiarySystemFill)))
        .accessibilityElement(children: .combine)
    }

    private func badge(_ text: String, ink: Color, fill: Color) -> some View {
        Text(text)
            .font(.footnote.weight(.bold).monospacedDigit())
            .foregroundStyle(ink)
            .padding(.horizontal, 10).frame(height: 26)
            .background(Capsule().fill(fill))
    }

    private func plainButton(_ title: String, id: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).font(.footnote.weight(.semibold)).foregroundStyle(.primary)
                .padding(.horizontal, 10).frame(minHeight: 36)
                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color(.tertiarySystemFill)))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(id)
    }

    private func markButton(_ title: String, id: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).font(.footnote.weight(.bold)).foregroundStyle(Color.yellow)
                .padding(.horizontal, 14).frame(minHeight: 36)
                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.yellow.opacity(0.18)))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(id)
    }

    /// Keyboard: I · O mark in and out, Space / K play, J / L five seconds,
    /// , and . one frame.
    private var keys: some View {
        Group {
            Button("") { markIn() }.keyboardShortcut("i", modifiers: [])
            Button("") { markOut() }.keyboardShortcut("o", modifiers: [])
            Button("") { playback.toggle() }.keyboardShortcut("k", modifiers: [])
            Button("") { jump(-5) }.keyboardShortcut("j", modifiers: [])
            Button("") { jump(5) }.keyboardShortcut("l", modifiers: [])
            Button("") { playback.pause(); playback.step(-1) }.keyboardShortcut(",", modifiers: [])
            Button("") { playback.pause(); playback.step(1) }.keyboardShortcut(".", modifiers: [])
        }
        .opacity(0)
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }

    // MARK: Actions

    private func load() async {
        guard let film, let av = await FilmFiles.video(film.media) else {
            missing = true
            return
        }
        video = av
        await playback.load(av)
        playback.pause()
        if let startAt { playback.seek(to: startAt) }
        // The film's length, read once (a film added without it).
        if film.duration <= 0, playback.duration > 0 {
            let length = playback.duration
            dataManager.setFilm(filmId) { $0.duration = length }
        }
        #if DEBUG
        // HOOPWISE_FILM_EDIT=1: the film's first cut opens for changing.
        if ProcessInfo.processInfo.environment["HOOPWISE_FILM_EDIT"] == "1", let first = film.cutsInOrder.first { open(first) }
        #endif
    }

    private func jump(_ seconds: Double) {
        playback.seek(to: ClipTime.clamped(playback.time + seconds, to: duration))
    }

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
        name = FilmStudy.defaultName(after: film?.cuts ?? [], chinese: isChinese)
        // The places stay: the next clip often goes to the same play.
    }

    private func save(_ film: StudyFilm, _ valid: (start: Double, end: Double)?) {
        guard let valid else { return }
        let old = editing.flatMap { film.cut($0) }
        let cut = FilmCut(id: old?.id ?? UUID(), name: name.trimmingCharacters(in: .whitespacesAndNewlines),
                          start: valid.start, end: valid.end, tags: tags, result: result,
                          createdAt: old?.createdAt ?? Date())
        dataManager.saveCut(cut, in: filmId)
        if old == nil, let reelId, let stored = dataManager.studyFilm(filmId), let saved = stored.cut(cut.id) {
            let clip = ReelClip(cut: saved, of: stored)
            dataManager.setReel(reelId) { $0.clips.append(clip) }
        }
        if old == nil {
            startNew()
        } else {
            tags = dataManager.studyFilm(filmId)?.cut(cut.id)?.tags ?? tags
        }
    }
}

// FilmOverviewBar and FilmZoomStrip live in Shared/Design/FilmBars.swift.

// MARK: - A frame button that keeps stepping

// RepeatStepButton lives in Shared/Film/RepeatStepButton.swift.

// MARK: - Name and kind

struct FilmDetailsSheet: View {
    let film: StudyFilm
    @EnvironmentObject var dataManager: DataManager
    @Environment(\.dismiss) private var dismiss
    @State private var title = ""
    @State private var kind: FilmKind = .game

    var body: some View {
        NavigationStack {
            Form {
                Section(isChinese ? "名称" : "Name") {
                    TextField(isChinese ? "录像名称" : "Film name", text: $title)
                        .accessibilityIdentifier("film.details.title")
                }
                Section(isChinese ? "类型" : "Kind") {
                    Picker(isChinese ? "类型" : "Kind", selection: $kind) {
                        ForEach(FilmKind.allCases, id: \.self) { Text($0.title(chinese: isChinese)).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .accessibilityIdentifier("film.details.kind")
                }
            }
            .navigationTitle(isChinese ? "录像" : "Film")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(isChinese ? "取消" : "Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(isChinese ? "保存" : "Save") {
                        let clean = title.trimmingCharacters(in: .whitespacesAndNewlines)
                        dataManager.setFilm(film.id) { stored in
                            if !clean.isEmpty { stored.title = clean }
                            stored.kind = kind
                        }
                        dismiss()
                    }
                    .accessibilityIdentifier("film.details.save")
                }
            }
            .onAppear { title = film.title; kind = film.kind }
        }
        .presentationDetents([.medium])
    }
}

// FilmTagPicker lives in Shared/Film/FilmTagPicker.swift.
