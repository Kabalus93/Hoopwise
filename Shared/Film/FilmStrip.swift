import SwiftUI

// THE STRIP (Film desk, sheets B0 ⑥, B1, B2): one strip is the film, the clip
// list and the timeline. Clips cut are teal boxes with their names (dashed =
// highlights from the stat sheet), the playhead is yellow. A click or drag
// seeks; a ⌥-drag (`sweeps`) sweeps a new range. The RANGE is yellow: open
// (In set) it runs to the playhead; closed, it has fat yellow ends to drag,
// with the in and out times under them, and the strip ZOOMS to about 30 s
// around it — a thin line above then shows the whole film with a yellow box
// where the strip is. While the controls are hidden it thins to a 3 px line.
// Stat ticks come with game films (step 4); opening a clip in step 3.

struct FilmDeskStrip: View {
    let duration: Double
    let time: Double
    let cuts: [FilmCut]
    var range = FilmDeskRange()
    /// Controls hidden: draw only the progress line.
    var thin = false
    /// A clip's name on its box (a highlight's comes from the stat sheet).
    var name: (FilmCut) -> String = { $0.name }
    /// Whether a drag starting now sweeps a range instead of scrubbing.
    var sweeps: () -> Bool = { false }
    let seek: (Double) -> Void
    /// A new range from a sweep, or an end dragged. Nil: the strip only seeks.
    var setRange: ((FilmDeskRange) -> Void)? = nil
    /// A click on a clip's box opens it (step 3).
    var openCut: ((FilmCut) -> Void)? = nil
    /// The clip open on the card: the range draws it, so its box steps aside.
    var openId: UUID? = nil
    /// Find is filtering: only these clips stay lit.
    var lit: Set<UUID>? = nil
    /// A game film's logged stats: a tick on the strip's lower edge each.
    var ticks: [Double] = []
    /// The range's ends can be dragged (not on a highlight: it moves whole).
    var endsMovable = true
    /// The iPad: a touch held still 0.35 s before it moves sweeps a range.
    var holdToSweep = false

    static let height: CGFloat = 56
    private static let handle: CGFloat = 12
    @State private var dragMode: DragMode?
    @State private var sweepStart: Double?
    @State private var touchedAt: Date?

    private enum DragMode { case scrub, sweep }
    private var zh: Bool { LocalizationManager.shared.currentLanguage == .chinese }

    var body: some View {
        GeometryReader { geo in
            let w = max(1, geo.size.width)
            let view = FilmDeskCutting.window(range: range, duration: duration)
            let zoomed = duration > 0 && (view.upperBound - view.lowerBound) < duration - 0.001
            let x = { (t: Double) -> CGFloat in
                let span = view.upperBound - view.lowerBound
                return span > 0 ? CGFloat((t - view.lowerBound) / span) * w : 0
            }
            let t = { (px: CGFloat) -> Double in
                let span = view.upperBound - view.lowerBound
                return min(max(0, view.lowerBound + Double(px / w) * span), duration)
            }
            ZStack(alignment: .bottomLeading) {
                if thin {
                    Capsule().fill(Color.white.opacity(0.22)).frame(height: 3)
                    Capsule().fill(FilmDeskInk.here).frame(width: max(3, wholeX(time, w)), height: 3)
                } else {
                    track
                    tickMarks(x: x, width: w)
                    clipBoxes(x: x, width: w)
                    rangeLayer(x: x, t: t, width: w)
                    playhead(x(time), width: w)
                }
            }
            .frame(width: w, height: thin ? 3 : Self.height, alignment: .bottomLeading)
            .coordinateSpace(.named("filmDesk.strip"))
            .frame(maxHeight: .infinity, alignment: .bottom)
            .contentShape(Rectangle())
            .gesture(trackGesture(t: t))
            .overlay(alignment: .top) {
                if zoomed && !thin { overview(view: view, width: w).offset(y: -10) }
            }
            .overlay(alignment: .bottomLeading) {
                if !thin, let a = range.inPoint, let b = range.outPoint {
                    endTimes(a: min(a, b), b: max(a, b), x: x, width: w)
                }
            }
        }
        .frame(height: Self.height)
        .environment(\.colorScheme, .dark)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(zh ? "录像进度" : "Film strip")
        .accessibilityIdentifier("filmDesk.strip")
    }

    private func wholeX(_ t: Double, _ w: CGFloat) -> CGFloat { duration > 0 ? CGFloat(t / duration) * w : 0 }

    private var track: some View {
        RoundedRectangle(cornerRadius: 10)
            .fill(Color(white: 0.09).opacity(0.8))
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Color.white.opacity(0.16), lineWidth: 1))
    }

    private func clipBoxes(x: @escaping (Double) -> CGFloat, width w: CGFloat) -> some View {
        let lanes = FilmDeskStrip.lanes(cuts)
        let stacked = lanes.values.contains(1)
        let boxHeight = stacked ? (Self.height - 20) / 2 - 1 : Self.height - 20
        return ForEach(cuts) { cut in
            let left = x(cut.start), right = x(cut.end)
            let lane = lanes[cut.id] ?? 0
            if right > 0, left < w, cut.id != openId {
                let shown = max(4, right - left)
                // A highlight is dashed until the coach names it.
                clipBox(auto: cut.isAuto && cut.trimmedName == nil, review: cut.review != nil)
                    .overlay(alignment: .leading) {
                        if shown > 32 {
                            Text(shown >= 100 ? name(cut) : FilmStudy.length(cut.start))
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(.white)
                                .lineLimit(1)
                                .minimumScaleFactor(0.8)
                                .padding(.horizontal, shown >= 100 ? 8 : 3)
                        }
                    }
                    .frame(width: shown, height: boxHeight)
                    .offset(x: left, y: stacked ? -10 - CGFloat(1 - lane) * (boxHeight + 2) : -10)
                    .opacity(range.isClosed || (lit.map { !$0.contains(cut.id) } ?? false) ? 0.3 : 1)
                    .help(name(cut) + " · " + FilmStudy.label(cut.start) + " – " + FilmStudy.label(cut.end))
                    .accessibilityIdentifier("filmDesk.strip.clip")
            }
        }
    }

    private func tickMarks(x: @escaping (Double) -> CGFloat, width w: CGFloat) -> some View {
        ForEach(Array(ticks.enumerated()), id: \.offset) { _, t in
            let px = x(t)
            if px >= 0, px <= w {
                Rectangle().fill(Color.white.opacity(0.75))
                    .frame(width: 1.5, height: 7)
                    .offset(x: px - 0.75, y: -2)
            }
        }
        .allowsHitTesting(false)
        .accessibilityIdentifier("filmDesk.strip.tick")
    }

    /// Clips that overlap go in two lanes (a clip in the second lane when it
    /// starts before the first lane's last clip ends); a third overlap shares
    /// the first lane.
    static func lanes(_ cuts: [FilmCut]) -> [UUID: Int] {
        var ends: [Double] = [-.infinity, -.infinity]
        var out: [UUID: Int] = [:]
        for cut in cuts.sorted(by: { $0.start < $1.start }) {
            let lane = cut.start >= ends[0] ? 0 : (cut.start >= ends[1] ? 1 : 0)
            ends[lane] = max(ends[lane], cut.end)
            out[cut.id] = lane
        }
        return out
    }

    @ViewBuilder
    private func clipBox(auto: Bool, review: Bool) -> some View {
        let shape = RoundedRectangle(cornerRadius: 8)
        if review {
            shape.fill(Color.orange.opacity(0.46)).overlay(shape.strokeBorder(.orange, lineWidth: 1.5))
        } else if auto {
            shape.fill(FilmDeskInk.clip.opacity(0.14))
                .overlay(shape.strokeBorder(FilmDeskInk.clip.opacity(0.9), style: StrokeStyle(lineWidth: 1.5, dash: [4, 3])))
        } else {
            shape.fill(FilmDeskInk.clip.opacity(0.55))
                .overlay(shape.strokeBorder(FilmDeskInk.clip, lineWidth: 1))
        }
    }

    // MARK: The range

    @ViewBuilder
    private func rangeLayer(x: @escaping (Double) -> CGFloat, t: @escaping (CGFloat) -> Double, width w: CGFloat) -> some View {
        if let a = range.inPoint {
            let b = range.outPoint ?? max(a, time)
            let lo = min(a, b), hi = max(a, b)
            let left = x(lo), right = max(x(hi), left + 2)
            let box = RoundedRectangle(cornerRadius: 8)
            box.fill(FilmDeskInk.here.opacity(0.22))
                .overlay(box.strokeBorder(FilmDeskInk.here, lineWidth: 2))
                .frame(width: right - left, height: Self.height - 12)
                .offset(x: left, y: -6)
                .allowsHitTesting(false)
                .accessibilityIdentifier("filmDesk.strip.range")
            if range.outPoint != nil, endsMovable {
                endHandle(at: left - Self.handle / 2, isIn: true, t: t, width: w)
                endHandle(at: right - Self.handle / 2, isIn: false, t: t, width: w)
            }
        }
    }

    private func endHandle(at left: CGFloat, isIn: Bool, t: @escaping (CGFloat) -> Double, width w: CGFloat) -> some View {
        RoundedRectangle(cornerRadius: 4)
            .fill(FilmDeskInk.here)
            .overlay(Capsule().fill(Color.black.opacity(0.55)).frame(width: 2, height: 16))
            .frame(width: Self.handle, height: Self.height)
            .contentShape(Rectangle().inset(by: FilmDeskPlatform.touch ? -14 : -6))
            .offset(x: left)
            .highPriorityGesture(
                DragGesture(minimumDistance: 0, coordinateSpace: .named("filmDesk.strip"))
                    .onChanged { g in
                        guard let setRange else { return }
                        let at = t(g.location.x)
                        var next = range
                        if isIn {
                            next.inPoint = min(at, (range.outPoint ?? at) - FilmStudy.shortest)
                        } else {
                            next.outPoint = max(at, (range.inPoint ?? at) + FilmStudy.shortest)
                        }
                        setRange(next)
                        seek(isIn ? (next.inPoint ?? at) : (next.outPoint ?? at))
                    }
            )
            .help(isIn ? (zh ? "拖动入点" : "Drag the start") : (zh ? "拖动出点" : "Drag the end"))
            .accessibilityIdentifier(isIn ? "filmDesk.strip.in" : "filmDesk.strip.out")
    }

    private func endTimes(a: Double, b: Double, x: (Double) -> CGFloat, width w: CGFloat) -> some View {
        ZStack(alignment: .topLeading) {
            label(FilmStudy.label(a)).position(x: min(max(28, x(a)), w - 28), y: 8)
            label(FilmStudy.label(b)).position(x: min(max(28, x(b)), w - 28), y: 8)
        }
        .frame(width: w, height: 16)
        .offset(y: 22)
        .allowsHitTesting(false)
    }

    private func label(_ s: String) -> some View {
        Text(s).font(.system(size: 11, weight: .semibold).monospacedDigit())
            .foregroundStyle(FilmDeskInk.here)
            .shadow(color: .black.opacity(0.8), radius: 3)
    }

    private func playhead(_ px: CGFloat, width w: CGFloat) -> some View {
        ZStack(alignment: .bottomLeading) {
            Rectangle().fill(FilmDeskInk.here)
                .frame(width: 2, height: Self.height)
                .offset(x: min(max(0, px - 1), w - 2))
            Circle().fill(FilmDeskInk.here)
                .frame(width: 10, height: 10)
                .offset(x: min(max(-4, px - 5), w - 6), y: -(Self.height - 5))
        }
        .allowsHitTesting(false)
    }

    /// The whole film above a zoomed strip: where the strip is, and the playhead.
    private func overview(view: ClosedRange<Double>, width w: CGFloat) -> some View {
        ZStack(alignment: .leading) {
            Capsule().fill(Color.white.opacity(0.22)).frame(height: 3)
            RoundedRectangle(cornerRadius: 2).strokeBorder(FilmDeskInk.here, lineWidth: 1.5)
                .frame(width: max(6, wholeX(view.upperBound, w) - wholeX(view.lowerBound, w)), height: 7)
                .offset(x: wholeX(view.lowerBound, w))
            Circle().fill(Color.white).frame(width: 5, height: 5).offset(x: wholeX(time, w) - 2.5)
        }
        .frame(width: w, height: 7)
        .allowsHitTesting(false)
        .accessibilityIdentifier("filmDesk.strip.overview")
    }

    // MARK: Gestures

    private func trackGesture(t: @escaping (CGFloat) -> Double) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { g in
                guard duration > 0 else { return }
                if dragMode == nil {
                    if holdToSweep && setRange != nil {
                        // Touch: the first contact starts the clock; moving
                        // after a still hold sweeps, moving at once scrubs.
                        if touchedAt == nil { touchedAt = Date() }
                        guard hypot(g.translation.width, g.translation.height) > 4 else { return }
                        dragMode = Date().timeIntervalSince(touchedAt ?? Date()) >= 0.35 ? .sweep : .scrub
                    } else {
                        dragMode = (setRange != nil && sweeps()) ? .sweep : .scrub
                    }
                    sweepStart = t(g.startLocation.x)
                }
                let at = t(g.location.x)
                switch dragMode {
                case .sweep:
                    var next = range
                    next.sweep(from: sweepStart ?? at, to: at)
                    setRange?(next)
                    seek(at)
                default:
                    seek(at)
                }
            }
            .onEnded { g in
                // A click (no travel — by touch the mode is never set) on a
                // clip's box opens it.
                let tap = (dragMode ?? .scrub) == .scrub && hypot(g.translation.width, g.translation.height) < 4
                if tap, let openCut,
                   let cut = FilmDeskCutting.cut(at: t(g.location.x), in: cuts.filter { lit?.contains($0.id) ?? true }) {
                    openCut(cut)
                } else if tap, let near = FilmDeskCutting.nearestTick(to: t(g.location.x), in: ticks,
                                                                      within: t(g.location.x + 8) - t(g.location.x)) {
                    // A click near a stat's tick jumps to it.
                    seek(near)
                } else if tap, dragMode == nil {
                    seek(t(g.location.x))
                }
                dragMode = nil; sweepStart = nil; touchedAt = nil
            }
    }
}
