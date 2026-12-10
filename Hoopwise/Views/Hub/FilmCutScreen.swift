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
                dataManager.deleteFilm(filmId)
                dismiss()
            }
        } message: {
            Text(isChinese ? "录像仍在“照片”里，已归档的片段也留在原处。"
                           : "The video stays in Photos, and every clip already filed stays where it is.")
        }
        .task(id: filmId) { await load() }
        .onAppear { if name.isEmpty { name = FilmStudy.defaultName(after: film?.cuts ?? [], chinese: isChinese) } }
        .onDisappear { playback.stop() }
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
                    dataManager.deleteCut(id, in: filmId)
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
                Text(cut.trimmedName ?? (isChinese ? "片段" : "Clip")).font(.subheadline.weight(.semibold)).lineLimit(1)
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
        guard let film, await PhotoVault.requestAccess(),
              let asset = PhotoVault.assets(for: [film.media]).first?.asset,
              let av = await VideoPost.asset(for: asset) else {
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

// MARK: - The whole film

/// The whole film as one bar: blue = clips already cut, yellow = the clip being
/// made, white = the playhead. Touch or drag anywhere to go there.
struct FilmOverviewBar: View {
    let duration: Double
    let time: Double
    let cuts: [FilmCut]
    var selected: UUID?
    var inPoint: Double?
    var outPoint: Double?
    var seek: (Double) -> Void

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let x: (Double) -> CGFloat = { duration > 0 ? CGFloat($0 / duration) * w : 0 }
            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: 4).fill(Color(.tertiarySystemFill)).frame(height: 14)
                ForEach(cuts) { cut in
                    RoundedRectangle(cornerRadius: 3)
                        .fill(cut.id == selected ? Color.accentColor : Color.blue.opacity(0.75))
                        .frame(width: max(4, x(cut.end) - x(cut.start)), height: 14)
                        .offset(x: x(cut.start))
                }
                if let a = inPoint {
                    let b = outPoint ?? a
                    RoundedRectangle(cornerRadius: 3).fill(Color.yellow.opacity(0.35))
                        .overlay(RoundedRectangle(cornerRadius: 3).stroke(Color.yellow, lineWidth: 2))
                        .frame(width: max(5, x(b) - x(a)), height: 20)
                        .offset(x: x(a))
                }
                Capsule().fill(Color.primary).frame(width: 3, height: 24).offset(x: x(time) - 1.5)
            }
            .frame(height: 26)
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { value in
                guard w > 0 else { return }
                seek(ClipTime.clamped(Double(value.location.x / w) * duration, to: duration))
            })
        }
        .frame(height: 26)
        .accessibilityElement()
        .accessibilityLabel(isChinese ? "整段录像" : "Whole film")
        .accessibilityValue(FilmStudy.label(time))
        .accessibilityIdentifier("film.overview")
    }
}

// MARK: - The zoomed strip

/// Frames of the film around the clip, with yellow in and out handles to drag.
/// The window is 30 s (wider for a longer clip) around the clip, else around
/// the playhead; it holds still while a handle is dragged.
struct FilmZoomStrip: View {
    let asset: AVAsset
    let duration: Double
    let time: Double
    @Binding var inPoint: Double?
    @Binding var outPoint: Double?
    var seek: (Double) -> Void
    @State private var frames: [CGImage] = []
    @State private var held: ClosedRange<Double>?
    @State private var dragging: Handle?

    private enum Handle { case start, end, scrub }

    private var window: ClosedRange<Double> {
        if let held { return held }
        let span: Double
        let centre: Double
        if let a = inPoint, let b = outPoint, b > a {
            span = max(30, (b - a) * 1.4)
            centre = (a + b) / 2
        } else {
            span = 30
            centre = inPoint ?? time
        }
        let length = min(span, max(duration, 0.1))
        let lower = min(max(0, centre - length / 2), max(0, duration - length))
        return lower...(lower + length)
    }

    /// The window rounded to whole seconds, so frames are not re-made for
    /// every small move.
    private var frameKey: String {
        String(format: "%.0f-%.0f", window.lowerBound, window.upperBound)
    }

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let win = window
            let span = max(0.001, win.upperBound - win.lowerBound)
            let x: (Double) -> CGFloat = { CGFloat(($0 - win.lowerBound) / span) * w }
            let t: (CGFloat) -> Double = { ClipTime.clamped(win.lowerBound + Double($0 / max(1, w)) * span, to: duration) }
            ZStack(alignment: .leading) {
                HStack(spacing: 1) {
                    if frames.isEmpty {
                        Rectangle().fill(Color(.tertiarySystemFill))
                    } else {
                        ForEach(frames.indices, id: \.self) { i in
                            Image(decorative: frames[i], scale: 1)
                                .resizable().aspectRatio(contentMode: .fill)
                                .frame(width: max(1, w / CGFloat(frames.count) - 1), height: 64)
                                .clipped()
                        }
                    }
                }
                .frame(width: w, height: 64, alignment: .leading)
                .clipShape(RoundedRectangle(cornerRadius: 8))
                if let a = inPoint {
                    let b = outPoint ?? a
                    let left = max(0, x(a))
                    let right = min(w, x(b))
                    // Outside the clip, dimmed.
                    Rectangle().fill(.black.opacity(0.5)).frame(width: left, height: 64)
                    Rectangle().fill(.black.opacity(0.5)).frame(width: max(0, w - right), height: 64).offset(x: right)
                    // The clip's frame.
                    Rectangle().stroke(Color.yellow, lineWidth: 3)
                        .frame(width: max(2, right - left), height: 64).offset(x: left)
                    // Handles stay on the strip at the film's ends.
                    handle.offset(x: min(max(0, left - 14), w - 16))
                    if outPoint != nil { handle.offset(x: min(max(0, right - 2), w - 16)) }
                }
                Capsule().fill(Color.white).frame(width: 2, height: 64).offset(x: x(time) - 1)
                    .shadow(color: .black.opacity(0.4), radius: 1)
            }
            .frame(height: 64)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        if dragging == nil {
                            held = win
                            let p = value.startLocation.x
                            if let a = inPoint, abs(p - x(a)) < 24 { dragging = .start }
                            else if let b = outPoint, abs(p - x(b)) < 24 { dragging = .end }
                            else { dragging = .scrub }
                        }
                        let s = t(value.location.x)
                        switch dragging {
                        case .start:
                            inPoint = min(s, (outPoint ?? duration) - FilmStudy.shortest)
                            seek(inPoint ?? s)
                        case .end:
                            outPoint = max(s, (inPoint ?? 0) + FilmStudy.shortest)
                            seek(outPoint ?? s)
                        default:
                            seek(s)
                        }
                    }
                    .onEnded { _ in dragging = nil; held = nil }
            )
        }
        .frame(height: 64)
        .task(id: frameKey) { await makeFrames() }
        .accessibilityElement()
        .accessibilityLabel(isChinese ? "片段附近的画面" : "Frames around the clip")
        .accessibilityIdentifier("film.strip")
    }

    private var handle: some View {
        RoundedRectangle(cornerRadius: 5).fill(Color.yellow)
            .frame(width: 16, height: 64)
            .overlay(Capsule().fill(Color.black.opacity(0.8)).frame(width: 3, height: 22))
    }

    private func makeFrames() async {
        let win = window
        let count = 10
        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: 200, height: 120)
        generator.requestedTimeToleranceBefore = CMTime(seconds: 0.5, preferredTimescale: 600)
        generator.requestedTimeToleranceAfter = CMTime(seconds: 0.5, preferredTimescale: 600)
        var made: [CGImage] = []
        let step = (win.upperBound - win.lowerBound) / Double(count)
        for i in 0..<count {
            guard !Task.isCancelled else { return }
            let at = CMTime(seconds: win.lowerBound + step * (Double(i) + 0.5), preferredTimescale: 600)
            if let image = try? await generator.image(at: at).image { made.append(image) }
        }
        guard !Task.isCancelled, !made.isEmpty else { return }
        frames = made
    }
}

// MARK: - A frame button that keeps stepping

/// One frame on a tap; held, it keeps stepping (after a third of a second,
/// twelve frames a second).
struct RepeatStepButton: View {
    let symbol: String
    let label: String
    let identifier: String
    let step: () -> Void
    @State private var timer: Timer?
    @State private var pressed = false

    var body: some View {
        Image(systemName: symbol)
            .font(.body)
            .foregroundStyle(.primary)
            .frame(width: 48, height: 40)
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(pressed ? Color(.secondarySystemFill) : Color(.tertiarySystemFill)))
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { _ in
                        guard !pressed else { return }
                        pressed = true
                        step()
                        timer?.invalidate()
                        timer = Timer.scheduledTimer(withTimeInterval: 0.33, repeats: false) { _ in
                            MainActor.assumeIsolated {
                                guard pressed else { return }
                                timer = Timer.scheduledTimer(withTimeInterval: 1.0 / 12, repeats: true) { _ in
                                    MainActor.assumeIsolated { step() }
                                }
                            }
                        }
                    }
                    .onEnded { _ in
                        pressed = false
                        timer?.invalidate()
                        timer = nil
                    }
            )
            .onDisappear { timer?.invalidate(); timer = nil }
            .accessibilityElement()
            .accessibilityLabel(label)
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { step() }
            .accessibilityIdentifier(identifier)
    }
}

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

// MARK: - Where a clip is filed

/// Plays, athletes, drills and the players you study, to file a clip under.
/// A tap adds or removes; Done keeps the choice.
struct FilmTagPicker: View {
    @Binding var tags: [FilmTag]
    @EnvironmentObject var dataManager: DataManager
    @Environment(\.dismiss) private var dismiss
    @State private var kind: FilmTag.Kind = .play
    @State private var search = ""
    @State private var plays: [JournalPlay] = []
    @State private var draft: [FilmTag] = []

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Picker("", selection: $kind) {
                        Text(isChinese ? "战术" : "Plays").tag(FilmTag.Kind.play)
                        Text(isChinese ? "学员" : "Athletes").tag(FilmTag.Kind.athlete)
                        Text(isChinese ? "训练" : "Drills").tag(FilmTag.Kind.drill)
                        Text(isChinese ? "球员" : "Players").tag(FilmTag.Kind.study)
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets())
                    .accessibilityIdentifier("film.picker.kind")
                }
                switch kind {
                case .play: playRows
                case .athlete: athleteRows
                case .drill: drillRows
                case .study: studyRows
                }
            }
            .searchable(text: $search, placement: .navigationBarDrawer(displayMode: .always))
            .navigationTitle(isChinese ? "归档到" : "File under")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(isChinese ? "取消" : "Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(isChinese ? "完成" : "Done") { tags = draft; dismiss() }
                        .accessibilityIdentifier("film.picker.done")
                }
            }
            .onAppear {
                draft = tags
                plays = ((try? dataManager.modelContext.fetch(FetchDescriptor<JournalPlay>())) ?? [])
                    .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
            }
        }
        .presentationSizing(.page)
    }

    private var query: String { search.trimmingCharacters(in: .whitespacesAndNewlines) }

    @ViewBuilder
    private var playRows: some View {
        let list = query.isEmpty ? plays : plays.filter { SearchText.matches($0.name, query) }
        if list.isEmpty { emptyRow(isChinese ? "没有战术" : "No plays") }
        ForEach(list, id: \.persistentModelID) { play in
            toggleRow(FilmTag(kind: .play, ref: play.planRef.key, label: play.name), title: play.name, detail: nil)
        }
    }

    @ViewBuilder
    private var athleteRows: some View {
        let list = dataManager.students
            .filter { query.isEmpty || $0.matchesSearch(query) }
            .sorted { $0.primaryDisplayName.localizedStandardCompare($1.primaryDisplayName) == .orderedAscending }
        if list.isEmpty { emptyRow(isChinese ? "没有学员" : "No athletes") }
        ForEach(list) { student in
            toggleRow(FilmTag(kind: .athlete, ref: student.id.uuidString, label: student.primaryDisplayName),
                      title: student.primaryDisplayName, detail: student.secondaryNameLine)
        }
    }

    @ViewBuilder
    private var drillRows: some View {
        let list = dataManager.drills
            .filter { !$0.isHiddenFromLibrary && !$0.isSeries }
            .filter { query.isEmpty || SearchText.matches($0.localizedName, query) || SearchText.matches($0.name, query) }
            .sorted { $0.localizedName.localizedStandardCompare($1.localizedName) == .orderedAscending }
        if list.isEmpty { emptyRow(isChinese ? "没有训练" : "No drills") }
        ForEach(list.prefix(query.isEmpty ? 80 : 200)) { drill in
            toggleRow(FilmTag(kind: .drill, ref: drill.id.uuidString, label: drill.localizedName),
                      title: drill.localizedName, detail: drill.isLibraryDrill ? nil : (isChinese ? "个人" : "Personal"))
        }
        if query.isEmpty, list.count > 80 {
            emptyRow(isChinese ? "输入名称查找更多训练" : "Type a name to find more drills")
        }
    }

    @ViewBuilder
    private var studyRows: some View {
        let list = dataManager.studyPlayers.filter { query.isEmpty || SearchText.matches($0.name, query) }
        if list.isEmpty {
            emptyRow(isChinese ? "还没有研究的球员——在录像研究首页的“球员”里添加。" : "No players yet — add one under Players on the Film Study home.")
        }
        ForEach(list) { player in
            Section(player.name) {
                ForEach(player.aspects) { aspect in
                    toggleRow(FilmTag(kind: .study, ref: player.id.uuidString, aspect: aspect.id,
                                      label: "\(player.name) · \(aspect.name)"),
                              title: aspect.name, detail: nil)
                }
                ForEach(PlayerStudy.suggestions(for: player).prefix(4), id: \.self) { starter in
                    Button {
                        let name = starter.name(chinese: isChinese)
                        dataManager.setStudyPlayer(player.id) { $0 = PlayerStudy.adding(aspect: name, skill: starter.skill, to: $0) }
                        if let made = dataManager.studyPlayer(player.id)?.aspects.first(where: { $0.name == name }) {
                            draft = FilmStudy.adding(FilmTag(kind: .study, ref: player.id.uuidString, aspect: made.id,
                                                             label: "\(player.name) · \(made.name)"), to: draft)
                        }
                    } label: {
                        Label(starter.name(chinese: isChinese), systemImage: "plus").font(.subheadline)
                    }
                    .accessibilityIdentifier("film.picker.newAspect")
                }
            }
        }
    }

    private func toggleRow(_ tag: FilmTag, title: String, detail: String?) -> some View {
        let on = draft.contains { $0.sameTarget(as: tag) }
        return Button {
            if on { draft.removeAll { $0.sameTarget(as: tag) } } else { draft = FilmStudy.adding(tag, to: draft) }
        } label: {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).foregroundStyle(.primary)
                    if let detail, !detail.isEmpty { Text(detail).font(.caption).foregroundStyle(.secondary) }
                }
                Spacer()
                if on { Image(systemName: "checkmark").font(.body.weight(.semibold)).foregroundStyle(Color.accentColor) }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
        .accessibilityIdentifier("film.picker.row")
    }

    private func emptyRow(_ text: String) -> some View {
        Text(text).font(.footnote).foregroundStyle(.secondary)
    }
}
