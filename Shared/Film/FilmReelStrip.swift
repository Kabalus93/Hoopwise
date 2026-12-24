import SwiftUI

// THE REEL STRIP (Film desk, sheets B6–B9): the four lanes of the old
// timeline as one strip. Clips end to end with their names (and their speed
// when not 1×); a freeze is a purple block inside its clip, because it adds
// time; above the strip, a FLAG per moment and a thin bar in its colour per
// mark that plays over moving film; under it, the VOICE line in green. A click
// or drag scrubs; a click on a clip selects it; the selected clip has fat
// yellow ends that trim it (in film seconds, at its speed) and can be dragged
// along the strip to a new place; the + at the end adds clips.

struct FilmDeskReelStrip: View {
    let reel: StudyReel
    let timeline: ReelTimeline
    let time: Double
    let selected: UUID?
    var thin = false
    /// A film's length, for the end handle's stop.
    var filmLength: (UUID) -> Double? = { _ in nil }
    let seek: (Double) -> Void
    let select: (UUID?) -> Void
    let trim: (UUID, Double, Double) -> Void
    let move: (UUID, Int) -> Void
    let addClips: () -> Void
    /// A freeze, flag or mark bar selected (step 6) — its card opens.
    var selectedOther: UUID? = nil
    var selectFreeze: (UUID) -> Void = { _ in }
    var selectMoment: (UUID) -> Void = { _ in }
    var selectMark: (UUID) -> Void = { _ in }
    /// The voice line (step 7): selected, its tap, and a recording growing.
    var voiceSelected = false
    var selectVoice: () -> Void = {}
    var recording: ClosedRange<Double>? = nil
    /// Who a clip is about (its first credited player), for its colour
    /// (19 Dec 2026, Luther: "colour code and if possible images").
    var personKey: (ReelClip) -> String? = { _ in nil }

    static let height: CGFloat = 56
    @State private var trimDrag: (id: UUID, start: Double, end: Double, leading: Bool)?
    @State private var moveDrag: (id: UUID, dx: CGFloat)?
    @State private var dragging: DragKind?

    private enum DragKind { case scrub, move(UUID, CGFloat) }
    private var zh: Bool { LocalizationManager.shared.currentLanguage == .chinese }

    var body: some View {
        HStack(spacing: 10) {
            GeometryReader { geo in
                let w = max(1, geo.size.width - (thin ? 0 : 12))
                let total = max(0.001, timeline.duration)
                let x = { (t: Double) -> CGFloat in CGFloat(t / total) * w }
                let t = { (px: CGFloat) -> Double in min(max(0, Double(px / w) * total), total) }
                ZStack(alignment: .bottomLeading) {
                    if thin {
                        Capsule().fill(Color.white.opacity(0.22)).frame(height: 3)
                        Capsule().fill(FilmDeskInk.here).frame(width: max(3, x(time)), height: 3)
                    } else {
                        track.padding(.horizontal, -6)
                        clips(x: x, w: w)
                        playhead(x(time), w: w)
                    }
                }
                .frame(width: w, height: thin ? 3 : Self.height, alignment: .bottomLeading)
                .overlay(alignment: .topLeading) { if !thin { above(x: x) } }
                .overlay(alignment: .bottomLeading) { if !thin { voiceLine(x: x) } }
                .frame(maxHeight: .infinity, alignment: .bottom)
                .contentShape(Rectangle())
                .gesture(stripGesture(x: x, t: t, w: w))
                .coordinateSpace(.named("filmDesk.reelStrip"))
                .padding(.horizontal, thin ? 0 : 6)
            }
            if !thin {
                Button(action: addClips) {
                    Image(systemName: "plus")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(width: 40, height: 40)
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .filmDeskGlass(Circle())
                .help(zh ? "添加片段（来自任何录像）" : "Add clips from any film")
                .accessibilityLabel(zh ? "添加片段" : "Add clips")
                .accessibilityIdentifier("filmDesk.reel.add")
            }
        }
        .frame(height: Self.height)
        .environment(\.colorScheme, .dark)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("filmDesk.reelStrip")
    }

    private var track: some View {
        RoundedRectangle(cornerRadius: 10)
            .fill(Color(white: 0.09).opacity(0.8))
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Color.white.opacity(0.16), lineWidth: 1))
    }

    // MARK: Clips and freezes

    private func clips(x: @escaping (Double) -> CGFloat, w: CGFloat) -> some View {
        ForEach(Array(reel.clips.enumerated()), id: \.element.id) { index, clip in
            let range = timeline.clipRanges.indices.contains(index) ? timeline.clipRanges[index] : 0...0
            let on = selected == clip.id
            let dx: CGFloat = moveDrag?.id == clip.id ? moveDrag!.dx : 0
            let drag = trimDrag?.id == clip.id ? trimDrag : nil
            let low = max(0, x(range.lowerBound + ((drag?.start ?? clip.start) - clip.start) / clip.safeSpeed))
            let high = min(w, x(range.upperBound + ((drag?.end ?? clip.end) - clip.end) / clip.safeSpeed))
            let gap = min(4, max(0, high - low) / 5)
            let left = low + gap / 2
            let width = max(1, high - low - gap)
            let hue = clip.highlightKinds?.first?.tint ?? ReelClipColors.color(personKey(clip) ?? clip.filmId?.uuidString ?? clip.name)
            let active = time >= range.lowerBound && time < range.upperBound
            let shape = RoundedRectangle(cornerRadius: 6, style: .continuous)
            ZStack(alignment: .leading) {
                ClipPicture(filmId: clip.filmId, cutId: clip.cutId, tint: hue)
                    .frame(width: width, height: Self.height - 12)
                    .clipped()
                    .overlay(LinearGradient(colors: [.black.opacity(0.18), .black.opacity(0.8)],
                                            startPoint: .top, endPoint: .bottom))
                    .overlay(alignment: .top) {
                        HStack(spacing: 0) {
                            if let kinds = clip.highlightKinds, !kinds.isEmpty {
                                ForEach(kinds, id: \.self) { kind in Rectangle().fill(kind.tint) }
                            } else { Rectangle().fill(hue) }
                        }.frame(height: 3)
                    }
                // Freezes inside the clip.
                ForEach(clip.freezes) { freeze in
                    if let f = timeline.range(ofFreeze: freeze.id) {
                        RoundedRectangle(cornerRadius: 4)
                            .fill(FilmDeskInk.freeze.opacity(0.85))
                            .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(Color.white, lineWidth: selectedOther == freeze.id ? 2 : 0))
                            .overlay(Text(String(format: "%.1f s", freeze.hold)).font(.system(size: 10, weight: .bold)).foregroundStyle(.black)
                                        .lineLimit(1).minimumScaleFactor(0.6).padding(.horizontal, 2))
                            .frame(width: max(4, x(f.upperBound) - x(f.lowerBound)), height: Self.height - 26)
                            .offset(x: x(f.lowerBound) - left)
                            .accessibilityIdentifier("filmDesk.reel.freeze")
                    }
                }
                caption(clip, index: index, width: width, on: on, active: active)
            }
            .frame(width: width, height: Self.height - 12)
            .clipShape(shape)
            .overlay(shape.strokeBorder(on ? FilmDeskInk.here : Color.white.opacity(active ? 0.9 : 0.16),
                                        lineWidth: on || active ? 2 : 1))
            .help("\(index + 1) · \(clip.name) · \(FilmStudy.label(clip.reelLength))")
            .shadow(color: .black.opacity(dx != 0 ? 0.5 : 0), radius: 8)
            .zIndex(dx != 0 || drag != nil ? 1 : 0)
            .contextMenu {
                Button(tr("Move earlier", "前移")) { move(clip.id, index - 1) }.disabled(index == 0)
                Button(tr("Move later", "后移")) { move(clip.id, index + 1) }.disabled(index + 1 >= reel.clips.count)
            }
            .offset(x: left + dx, y: -6)
            .accessibilityIdentifier("filmDesk.reel.clip")
            if on, moveDrag == nil {
                handle(clip: clip, start: true, at: low, w: w)
                handle(clip: clip, start: false, at: high, w: w)
            }
        }
    }

    private func caption(_ clip: ReelClip, index: Int, width: CGFloat, on: Bool, active: Bool) -> some View {
        VStack(spacing: 1) {
            if on && width >= 44 {
                Image(systemName: "line.3.horizontal").frame(maxWidth: .infinity).frame(height: 18)
                    .foregroundStyle(FilmDeskInk.here).background(.black.opacity(0.55))
                    .help(tr("Drag the grip to reorder", "拖动手柄调整顺序"))
            } else if width >= 24 {
                HStack(spacing: 3) {
                    Text("\(index + 1)").monospacedDigit()
                        .foregroundStyle(active ? Color.black : Color.white)
                        .padding(.horizontal, 4)
                        .background(active ? FilmDeskInk.here : Color.black.opacity(0.65), in: Capsule())
                    if clip.speed != 1 && width >= 68 { Text(ClipPlayback.speedLabel(clip.speed)) }
                    Spacer(minLength: 0)
                }.padding(.horizontal, 3).frame(height: 18)
            }
            if width >= 54 {
                Text(clip.name.isEmpty ? tr("Clip", "片段") : clip.name)
                    .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, on ? 9 : 5)
            }
        }
        .padding(.top, 3).font(.system(size: 11, weight: .semibold)).foregroundStyle(.white)
        .lineLimit(1).shadow(radius: 2)
    }

    private func handle(clip: ReelClip, start: Bool, at px: CGFloat, w: CGFloat) -> some View {
        RoundedRectangle(cornerRadius: 4)
            .fill(FilmDeskInk.here)
            .overlay(Capsule().fill(Color.black.opacity(0.55)).frame(width: 2, height: 16))
            .frame(width: 12, height: Self.height)
            .contentShape(Rectangle().inset(by: -6))
            .highPriorityGesture(
                DragGesture(minimumDistance: 1, coordinateSpace: .named("filmDesk.reelStrip"))
                    .onChanged { g in
                        let seconds = Double(g.translation.width / w) * max(0.001, timeline.duration)
                        let next = FilmDeskReelRules.dragged(clip, start: start, reelSeconds: seconds,
                                                             filmLength: clip.filmId.flatMap(filmLength))
                        trimDrag = (clip.id, next.start, next.end, start)
                    }
                    .onEnded { _ in
                        if let d = trimDrag { trim(d.id, d.start, d.end) }
                        trimDrag = nil
                    }
            )
            .overlay(alignment: .bottom) {
                if let d = trimDrag, d.id == clip.id, d.leading == start {
                    Text(FilmStudy.label(start ? d.start : d.end))
                        .font(.system(size: 11, weight: .semibold).monospacedDigit())
                        .foregroundStyle(FilmDeskInk.here)
                        .padding(.horizontal, 7).padding(.vertical, 3)
                        .background(.black.opacity(0.9), in: Capsule())
                        .fixedSize()
                        .offset(x: min(max(px, 34), max(34, w - 34)) - px, y: 22)
                }
            }
            .offset(x: min(w, max(0, px)) - 6)
            .zIndex(3)
            .help(start ? (zh ? "拖动片段开始  [" : "Drag the clip's start  [") : (zh ? "拖动片段结束  ]" : "Drag the clip's end  ]"))
            .accessibilityIdentifier(start ? "filmDesk.reel.trim.start" : "filmDesk.reel.trim.end")
    }

    private func playhead(_ px: CGFloat, w: CGFloat) -> some View {
        ZStack(alignment: .bottomLeading) {
            Rectangle().fill(FilmDeskInk.here)
                .frame(width: 2, height: Self.height)
                .offset(x: min(max(0, px - 1), w - 2))
            Circle().fill(FilmDeskInk.here)
                .frame(width: 10, height: 10)
                .offset(x: min(max(-4, px - 5), w - 6), y: -(Self.height - 5))
        }
        .allowsHitTesting(false).zIndex(2)
    }

    // MARK: Above and below

    /// Flags (moments) and the bars of marks over moving film.
    private func above(x: @escaping (Double) -> CGFloat) -> some View {
        ZStack(alignment: .topLeading) {
            ForEach(reel.drawings) { d in
                let s = d.start ?? 0, e = d.end ?? (s + 2)
                Capsule().fill(Color(hex: d.color))
                    .frame(width: max(4, x(e) - x(s)), height: selectedOther == d.id ? 5 : 3)
                    .padding(.vertical, 4)
                    .contentShape(Rectangle())
                    .offset(x: x(s), y: -10)
                    .onTapGesture { selectMark(d.id) }
                    .accessibilityIdentifier("filmDesk.reel.markBar")
            }
            ForEach(reel.moments) { m in
                HStack(spacing: 3) {
                    Image(systemName: "flag.fill").font(.system(size: 9))
                    Text(m.name).font(.system(size: 10, weight: .semibold)).lineLimit(1)
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 5).frame(height: 16)
                .background(selectedOther == m.id ? FilmDeskInk.here.opacity(0.5) : Color.black.opacity(0.6), in: Capsule())
                .offset(x: x(m.time) - 4, y: -26)
                .onTapGesture { selectMoment(m.id) }
                .accessibilityIdentifier("filmDesk.reel.flag")
            }
        }
    }

    private func voiceLine(x: @escaping (Double) -> CGFloat) -> some View {
        ZStack(alignment: .leading) {
            if let r = recording {
                // Red while recording.
                Capsule().fill(FilmDeskInk.stop)
                    .frame(width: max(4, x(r.upperBound) - x(r.lowerBound)), height: 4)
                    .offset(x: x(r.lowerBound))
                    .accessibilityIdentifier("filmDesk.reel.recording")
            } else if let voice = reel.voice {
                Capsule().fill(FilmDeskInk.voice)
                    .frame(width: max(4, x(voice.start + voice.length) - x(voice.start)), height: voiceSelected ? 5 : 3)
                    .overlay(Capsule().strokeBorder(Color.white, lineWidth: voiceSelected ? 1 : 0))
                    .padding(.vertical, 4)
                    .contentShape(Rectangle())
                    .offset(x: x(voice.start))
                    .onTapGesture { selectVoice() }
                    .accessibilityIdentifier("filmDesk.reel.voice")
            }
        }
        .frame(height: 11)
        .offset(y: 12)
    }

    // MARK: Gesture

    /// Only the selected clip’s top grip moves it. The rest always scrubs.
    /// A click selects the clip under it.
    private func stripGesture(x: @escaping (Double) -> CGFloat, t: @escaping (CGFloat) -> Double, w: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { g in
                if dragging == nil {
                    let at = t(g.startLocation.x)
                    if !thin, g.startLocation.y <= 28, let id = selected,
                       let i = reel.clips.firstIndex(where: { $0.id == id }),
                       timeline.clipRanges.indices.contains(i), timeline.clipRanges[i].contains(at),
                       x(timeline.clipRanges[i].upperBound) - x(timeline.clipRanges[i].lowerBound) >= 48 {
                        dragging = .move(id, x(timeline.clipRanges[i].lowerBound))
                    } else {
                        dragging = .scrub
                    }
                }
                switch dragging {
                case .move(let id, _):
                    if abs(g.translation.width) > 4 { moveDrag = (id, g.translation.width) }
                default:
                    seek(t(g.location.x))
                }
            }
            .onEnded { g in
                let moved = hypot(g.translation.width, g.translation.height) >= 4
                switch dragging {
                case .move(let id, _) where moved:
                    if let i = reel.clips.firstIndex(where: { $0.id == id }), timeline.clipRanges.indices.contains(i) {
                        let r = timeline.clipRanges[i]
                        let drop = (r.lowerBound + r.upperBound) / 2 + Double(g.translation.width / w) * timeline.duration
                        let to = FilmDeskReelRules.dropIndex(clipRanges: timeline.clipRanges, dragged: i, dropTime: drop)
                        if to != i { move(id, to) }
                    }
                default:
                    if moved { seek(t(g.location.x)) } else {
                        let at = t(g.location.x)
                        // A click on a stop opens its card.
                        for clip in reel.clips {
                            for f in clip.freezes {
                                if let r = timeline.range(ofFreeze: f.id), r.contains(at) {
                                    selectFreeze(f.id)
                                    seek(r.lowerBound + 0.01)
                                    moveDrag = nil; dragging = nil
                                    return
                                }
                            }
                        }
                        let hit = timeline.clipIndex(at: at).flatMap { reel.clips.indices.contains($0) ? reel.clips[$0].id : nil }
                        select(hit)
                        seek(at)
                    }
                }
                moveDrag = nil
                dragging = nil
            }
    }
}


/// A clip's colour on the strip: one of eight, the same for the same person
/// (or film) everywhere — the key's characters summed, never Swift's hash
/// (it changes between launches).
enum ReelClipColors {
    static let palette: [Color] = [
        Color(red: 0.23, green: 0.49, blue: 0.93), Color(red: 0.94, green: 0.45, blue: 0.13),
        Color(red: 0.18, green: 0.65, blue: 0.55), Color(red: 0.62, green: 0.40, blue: 0.90),
        Color(red: 0.90, green: 0.29, blue: 0.40), Color(red: 0.85, green: 0.68, blue: 0.10),
        Color(red: 0.25, green: 0.70, blue: 0.86), Color(red: 0.42, green: 0.70, blue: 0.27)]

    static func color(_ key: String) -> Color {
        let sum = key.unicodeScalars.reduce(0) { ($0 &* 31 &+ Int($1.value)) & 0xFFFFFF }
        return palette[sum % palette.count]
    }
}
