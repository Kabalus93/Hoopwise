import SwiftUI
import AVFoundation
import Photos

// THE REEL ON THE PHONE and the router (ReelEditorScreen and its parts live in
// Shared/Film/ReelEditorViews.swift since 14 Dec 2026, shared with the Mac).

private var isChinese: Bool { LocalizationManager.shared.currentLanguage == .chinese }

struct ReelScreen: View {
    let reelId: UUID
    @Environment(\.horizontalSizeClass) private var sizeClass
    @EnvironmentObject var dataManager: DataManager

    var body: some View {
        // Regular width (iPad) edits in the film desk (18 Dec 2026; it was
        // ReelEditorScreen); compact (iPhone, a narrow Split View) watches.
        if sizeClass == .regular {
            FilmDeskHost(target: .reel(reelId, data: dataManager))
        } else {
            ReelWatchScreen(reelId: reelId)
        }
    }
}

// MARK: - The phone: watch a reel

/// The bare minimum on the iPhone: watch, step frames, slow down, moments,
/// cut a clip from the film under the playhead, send.
struct ReelWatchScreen: View {
    let reelId: UUID
    @EnvironmentObject var dataManager: DataManager
    @State private var playback = ReelPlayback()
    @State private var cutting: ReelCutTarget?
    @State private var namingMoment = false
    @State private var momentName = ""
    @Environment(\.verticalSizeClass) private var vertical
    @State private var rate: Float = 1
    @State private var sending = false

    private var reel: StudyReel? { dataManager.studyReel(reelId) }

    var body: some View {
        ScrollView {
            if let reel {
                let timeline = ReelTimeline(reel)
                VStack(alignment: .leading, spacing: 12) {
                    Text(watchCounts(reel, timeline)).font(.subheadline).foregroundStyle(.secondary).padding(.horizontal, 16)
                    ZStack {
                        Color.black
                        GeometryReader { geo in
                            ZStack {
                                PlayerSurface(player: playback.player)
                                ReelDrawingOverlay(items: Reels.visible(at: playback.time, in: reel, timeline: timeline).filter { $0.drawing.kind != .zoom })
                            }
                            .modifier(ReelZoomModifier(box: Reels.zoom(at: playback.time, in: reel, timeline: timeline), size: geo.size))
                        }
                        .clipped()
                        .contentShape(Rectangle())
                        .onTapGesture {
                            playback.toggle()
                            if playback.isPlaying { playback.player.rate = rate }
                        }
                        .scrubsOnDrag(.reel(playback))
                    }
                    .aspectRatio(playback.aspect, contentMode: .fit)
                    .frame(maxWidth: .infinity, maxHeight: vertical == .compact ? 180 : 420)
                    ClipScrubBar(time: playback.time, duration: playback.duration, ticks: reel.moments.map(\.time)) { t in
                        playback.pause(); playback.seek(to: t)
                    }
                    .padding(.horizontal, 16)
                    HStack {
                        Text(FilmStudy.label(playback.time)).monospacedDigit()
                        Spacer()
                        Text(FilmStudy.label(playback.duration)).monospacedDigit()
                    }
                    .font(.caption).foregroundStyle(.secondary).padding(.horizontal, 16)
                    HStack(spacing: 12) {
                        Menu {
                            ForEach([Float(0.25), 0.5, 1], id: \.self) { r in
                                Button(ClipPlayback.speedLabel(Double(r))) { rate = r; if playback.isPlaying { playback.player.rate = r } }
                            }
                        } label: {
                            Text(ClipPlayback.speedLabel(Double(rate))).font(.footnote.weight(.bold)).frame(width: 46, height: 40)
                                .background(RoundedRectangle(cornerRadius: 10).fill(Color(.tertiarySystemFill)))
                        }
                        RepeatStepButton(symbol: "backward.frame.fill", label: isChinese ? "后退一帧" : "Back one frame",
                                         identifier: "reel.watch.back") { playback.step(-1) }
                        Button {
                            playback.toggle()
                            if playback.isPlaying { playback.player.rate = rate }
                        } label: {
                            Image(systemName: playback.isPlaying ? "pause.fill" : "play.fill").font(.title3).foregroundStyle(.white)
                                .frame(width: 64, height: 46).background(RoundedRectangle(cornerRadius: 13).fill(Color.accentColor))
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("reel.watch.play")
                        RepeatStepButton(symbol: "forward.frame.fill", label: isChinese ? "前进一帧" : "Forward one frame",
                                         identifier: "reel.watch.forward") { playback.step(1) }
                        Button { toggleLoop(timeline) } label: {
                            Image(systemName: "repeat").frame(width: 44, height: 40)
                                .foregroundStyle(playback.loop != nil ? Color.white : Color.primary)
                                .background(RoundedRectangle(cornerRadius: 10).fill(playback.loop != nil ? Color.accentColor : Color(.tertiarySystemFill)))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(isChinese ? "循环这个片段" : "Loop this clip")
                    }
                    .frame(maxWidth: .infinity)
                    HStack(spacing: 8) {
                        Button { cutHere(reel, timeline) } label: {
                            Text(isChinese ? "在这里剪片段" : "Cut a clip here").font(.subheadline.weight(.bold))
                                .frame(maxWidth: .infinity, minHeight: 44)
                                .foregroundStyle(Color.yellow)
                                .background(RoundedRectangle(cornerRadius: 12).fill(Color.yellow.opacity(0.16)))
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("reel.watch.cut")
                        Button { playback.pause(); momentName = ""; namingMoment = true } label: {
                            Text(isChinese ? "+ 标记" : "+ Moment").font(.subheadline.weight(.semibold))
                                .frame(maxWidth: .infinity, minHeight: 44)
                                .background(RoundedRectangle(cornerRadius: 12).fill(Color(.tertiarySystemFill)))
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("reel.watch.moment")
                    }
                    .padding(.horizontal, 16)
                    if !reel.moments.isEmpty {
                        Text(isChinese ? "标记" : "MOMENTS").font(.caption.weight(.bold)).tracking(0.6).foregroundStyle(.secondary)
                            .padding(.horizontal, 16)
                        VStack(spacing: 0) {
                            ForEach(reel.moments.sorted { $0.time < $1.time }) { moment in
                                Button { playback.pause(); playback.seek(to: moment.time) } label: {
                                    HStack(spacing: 10) {
                                        Text(FilmStudy.label(moment.time)).font(.footnote.monospacedDigit()).foregroundStyle(.secondary)
                                            .frame(width: 58, alignment: .leading)
                                        Text(moment.name).font(.subheadline.weight(.semibold)).foregroundStyle(.primary)
                                        Spacer()
                                        Image(systemName: "chevron.right").font(.caption2).foregroundStyle(.tertiary)
                                    }
                                    .padding(.horizontal, 12).frame(minHeight: 46)
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .filmGlass(.regular, in: .rect(cornerRadius: 12))
                        .padding(.horizontal, 16)
                    }
                    Text(isChinese ? "在 iPhone 上：观看、逐帧、慢放、标记、剪片段并归档、发送。时间线、标注和旁白在 iPad 和 Mac 上。"
                                   : "On iPhone: watch, step frames, slow down, moments, cut a clip and file it, send. The timeline, drawing and voice-over are on iPad and Mac.")
                        .font(.caption).foregroundStyle(.secondary)
                        .padding(12)
                        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.secondary.opacity(0.3), style: StrokeStyle(lineWidth: 1, dash: [4, 3])))
                        .padding(.horizontal, 16)
                }
                .padding(.vertical, 8)
                .task(id: reel) { await playback.load(reel, voice: voiceURL(reel)) }
            }
        }
        .filmRoomPage()
        .navigationTitle(reel?.title ?? "")
        .navigationBarTitleDisplayMode(.inline)
        .navigationDestination(item: $cutting) { target in
            FilmCutScreen(filmId: target.filmId, reelId: reelId, startAt: target.at)
        }
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button { sending = true } label: { Text(isChinese ? "发送剪辑…" : "Send reel…") }
                    .disabled(reel?.clips.isEmpty ?? true)
                    .accessibilityIdentifier("reel.send")
            }
        }
        .sheet(isPresented: $sending) { ReelSendSheet(reelId: reelId).environmentObject(dataManager) }
        .alert(isChinese ? "标记" : "Moment", isPresented: $namingMoment) {
            TextField(isChinese ? "名称" : "Name", text: $momentName)
            Button(isChinese ? "添加" : "Add") {
                let name = momentName.trimmingCharacters(in: .whitespacesAndNewlines)
                let t = playback.time
                dataManager.setReel(reelId) { $0.moments.append(ReelMoment(name: name.isEmpty ? (isChinese ? "标记" : "Moment") : name, time: t)) }
            }
            Button(isChinese ? "取消" : "Cancel", role: .cancel) {}
        }
        .onDisappear { playback.stop() }
    }

    private func watchCounts(_ reel: StudyReel, _ timeline: ReelTimeline) -> String {
        isChinese ? "\(reel.clips.count) 个片段 · \(FilmStudy.length(timeline.duration))"
                  : "\(reel.clips.count) \(reel.clips.count == 1 ? "clip" : "clips") · \(FilmStudy.length(timeline.duration))"
    }

    private func toggleLoop(_ timeline: ReelTimeline) {
        if playback.loop != nil { playback.loop = nil; return }
        if let i = timeline.clipIndex(at: playback.time) { playback.loop = timeline.clipRanges[i] }
    }

    private func cutHere(_ reel: StudyReel, _ timeline: ReelTimeline) {
        playback.pause()
        guard let i = timeline.clipIndex(at: playback.time), let film = reel.clips[i].filmId else { return }
        cutting = ReelCutTarget(filmId: film, at: timeline.filmTime(at: playback.time, in: reel))
    }

    private func voiceURL(_ reel: StudyReel) -> URL? {
        guard reel.voice != nil, dataManager.reelVoiceData(reel.id) != nil else { return nil }
        return ReelVoiceFiles.url(reel: reel.id)
    }
}


// MARK: - Reels sent to a place (moved here from ReelSendViews.swift, 14 Dec 2026)

/// The reels sent (linked) to a place, on that place's page.
struct ReelsSentCard: View {
    let kind: FilmTag.Kind
    let ref: String
    var aspect: UUID? = nil
    @EnvironmentObject var dataManager: DataManager

    var body: some View {
        let reels = ReelStore.shared.reels(sentTo: kind, ref: ref, aspect: aspect)
        if !reels.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                Label {
                    Text(isChinese ? "剪辑" : "REELS").font(.caption2.weight(.bold)).monospaced()
                } icon: { Image(systemName: "film.stack").font(.caption) }
                .foregroundStyle(Color.accentColor)
                ForEach(reels) { reel in
                    NavigationLink(destination: ReelScreen(reelId: reel.id).environmentObject(dataManager)) {
                        HStack(spacing: 10) {
                            Image(systemName: "play.rectangle.fill").font(.title3).foregroundStyle(Color.accentColor)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(reel.title).font(.subheadline.weight(.semibold)).foregroundStyle(.primary)
                                Text(FilmStudy.length(reel.duration) + " · " + (isChinese ? "\(reel.clips.count) 个片段" : "\(reel.clips.count) clips"))
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Image(systemName: "chevron.right").font(.caption2).foregroundStyle(.tertiary)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("reels.sent.row")
                }
            }
            .padding(18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .reelPane(cornerRadius: 22)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("reels.sent")
        }
    }
}
