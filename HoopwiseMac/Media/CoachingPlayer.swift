import SwiftUI
import AVFoundation
import AppKit

// THE COACHING PLAYER on the Mac (LEDGER PLN-041; the iPhone's study tools,
// driven by keys): Space plays / pauses, , and . step a frame (held: repeat),
// A and B mark a loop (Esc clears it), M turns sound on and off (off at
// first), 1–4 pick ⅛× ¼× ½× 1×. The scrub bar lands on the exact frame both
// ways; a drag across the picture moves through a few seconds. Times are those
// of the WHOLE clip; a trimmed clip plays just its part. ClipPlayback (shared)
// does the seeking.

/// The picture: an AVPlayerLayer, whole frame visible.
struct PlayerSurfaceMac: NSViewRepresentable {
    let player: AVPlayer

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        view.wantsLayer = true
        let layer = AVPlayerLayer(player: player)
        layer.videoGravity = .resizeAspect
        layer.backgroundColor = NSColor.black.cgColor
        view.layer = layer
        return view
    }

    func updateNSView(_ view: NSView, context: Context) {
        (view.layer as? AVPlayerLayer)?.player = player
    }
}

struct CoachingPlayer: View {
    let playback: ClipPlayback
    var marks: [Double] = []
    @State private var dragStart: Double?

    var body: some View {
        VStack(spacing: 8) {
            ZStack(alignment: .topTrailing) {
                PlayerSurfaceMac(player: playback.player)
                    .gesture(DragGesture(minimumDistance: 4)
                        .onChanged { g in
                            if dragStart == nil { dragStart = playback.time; playback.pause() }
                            let span = min(4, playback.duration)
                            playback.seek(to: (dragStart ?? 0) + Double(g.translation.width) / 600 * span)
                        }
                        .onEnded { _ in dragStart = nil })
                    .onTapGesture { playback.toggle() }
                HStack(spacing: 6) {
                    if playback.speed != 1 { badge(ClipPlayback.speedLabel(playback.speed)) }
                    if playback.loop != nil { badge(tr("LOOP", "循环")) }
                    Button { playback.setMuted(!playback.isMuted) } label: {
                        Image(systemName: playback.isMuted ? "speaker.slash.fill" : "speaker.wave.2.fill")
                            .padding(6).background(.black.opacity(0.45), in: Circle()).foregroundStyle(.white)
                    }
                    .buttonStyle(.plain)
                    .help(playback.isMuted ? tr("Sound on (M)", "打开声音（M）") : tr("Sound off (M)", "关闭声音（M）"))
                }
                .padding(8)
            }
            .aspectRatio(16 / 9, contentMode: .fit)
            .clipShape(RoundedRectangle(cornerRadius: 8))

            ScrubBar(playback: playback, marks: marks)
                .frame(height: 22)

            HStack(spacing: 10) {
                Text(ClipTime.label(playback.time) + " / " + ClipTime.label(playback.window.upperBound))
                    .monospacedDigit().foregroundStyle(.secondary)
                Spacer()
                Button { playback.step(-1) } label: { Image(systemName: "backward.frame.fill") }
                    .help(tr("Frame back (,)", "后退一帧（,）"))
                Button { playback.toggle() } label: { Image(systemName: playback.isPlaying ? "pause.fill" : "play.fill") }
                    .help(tr("Play / pause (Space)", "播放 / 暂停（空格）"))
                    .frame(width: 28)
                Button { playback.step(1) } label: { Image(systemName: "forward.frame.fill") }
                    .help(tr("Frame on (.)", "前进一帧（.）"))
                Spacer()
                Picker(tr("Speed", "速度"), selection: Binding(get: { playback.speed }, set: { playback.setSpeed($0) })) {
                    ForEach(ClipPlayback.speeds, id: \.self) { Text(ClipPlayback.speedLabel($0)).tag($0) }
                }
                .pickerStyle(.segmented).fixedSize()
                .help(tr("Speed (1–4)", "速度（1–4）"))
                Button(tr("A", "A")) { playback.markLoopStart() }.help(tr("Loop starts here (A)", "循环起点（A）"))
                Button(tr("B", "B")) { playback.markLoopEnd() }.help(tr("Loop ends here (B)", "循环终点（B）"))
                if playback.loop != nil {
                    Button { playback.clearLoop() } label: { Image(systemName: "xmark") }.help(tr("Clear the loop (Esc)", "清除循环（Esc）"))
                }
            }
            .controlSize(.small)
        }
        .focusable()
        .focusEffectDisabled()
        .onKeyPress { press in
            switch press.characters.lowercased() {
            case " ": playback.toggle()
            case ",": playback.step(-1)
            case ".": playback.step(1)
            case "a": playback.markLoopStart()
            case "b": playback.markLoopEnd()
            case "m": playback.setMuted(!playback.isMuted)
            case "1": playback.setSpeed(0.125)
            case "2": playback.setSpeed(0.25)
            case "3": playback.setSpeed(0.5)
            case "4": playback.setSpeed(1)
            default:
                if press.key == .escape, playback.loop != nil { playback.clearLoop(); return .handled }
                return .ignored
            }
            return .handled
        }
    }

    private func badge(_ text: String) -> some View {
        Text(text).font(.caption.weight(.bold)).foregroundStyle(.white)
            .padding(.horizontal, 6).padding(.vertical, 3)
            .background(.black.opacity(0.45), in: Capsule())
    }
}

/// The part that plays, as a bar: click or drag anywhere, both ways; the loop
/// in orange; moments as ticks.
private struct ScrubBar: View {
    let playback: ClipPlayback
    let marks: [Double]

    var body: some View {
        GeometryReader { geo in
            let part = playback.window
            let width = max(1, geo.size.width)
            let x = { (t: Double) -> CGFloat in CGFloat(ClipMoments.share(of: t, in: part)) * width }
            ZStack(alignment: .leading) {
                Capsule().fill(.quaternary).frame(height: 6)
                if let loop = playback.loop {
                    Capsule().fill(Color.orange.opacity(0.6))
                        .frame(width: max(2, x(loop.upperBound) - x(loop.lowerBound)), height: 6)
                        .offset(x: x(loop.lowerBound))
                }
                Capsule().fill(Color.accentColor).frame(width: x(playback.time), height: 6)
                ForEach(marks.filter { part.contains($0) }, id: \.self) { m in
                    Rectangle().fill(.primary.opacity(0.6)).frame(width: 2, height: 12).offset(x: x(m) - 1)
                }
                Circle().fill(.white).shadow(radius: 1).frame(width: 14, height: 14).offset(x: x(playback.time) - 7)
            }
            .frame(maxHeight: .infinity)
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { g in
                playback.pause()
                playback.seek(to: ClipMoments.time(atShare: Double(g.location.x / width), in: part))
            })
        }
        .accessibilityElement()
        .accessibilityLabel(tr("Position", "位置"))
        .accessibilityValue(ClipTime.label(playback.time))
        .accessibilityAdjustableAction { direction in
            let step = max(playback.frame, (playback.window.upperBound - playback.window.lowerBound) / 20)
            playback.seek(to: playback.time + (direction == .increment ? step : -step))
        }
    }
}
