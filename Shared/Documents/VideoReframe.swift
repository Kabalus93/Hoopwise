import SwiftUI
import AVFoundation

// Normalized position within the surplus pixels, keyed on source time.
struct CropPath: Equatable {
    struct Key: Equatable {
        let time: Double
        let point: CGPoint
    }
    private(set) var keys: [Key] = []
    mutating func remove(at time: Double) { keys.removeAll { abs($0.time - time) < 1.0 / 60 } }
    mutating func put(_ p: CGPoint, at time: Double) {
        remove(at: time)
        keys.append(Key(time: time, point: CGPoint(x: min(1,max(0,p.x)), y: min(1,max(0,p.y)))))
        keys.sort { $0.time < $1.time }
    }
    func position(_ t: Double) -> CGPoint {
        guard let first = keys.first, let last = keys.last else { return CGPoint(x: 0.5,y: 0.5) }
        guard t > first.time else { return first.point }
        for (a,b) in zip(keys, keys.dropFirst()) where t <= b.time {
            let f = (t - a.time) / (b.time - a.time)
            return CGPoint(x: a.point.x + f * (b.point.x - a.point.x), y: a.point.y + f * (b.point.y - a.point.y))
        }
        return last.point
    }
}

@MainActor @Observable
final class CropEditor {
    var active = false
    var seconds = 0.0
    var paths: [VideoPostAspect: CropPath] = [:]
    var anchor: CGPoint?

    func seek(_ player: AVPlayer, _ t: Double) {
        player.pause()
        seconds = max(0,t)
        player.seek(to: CMTime(seconds: seconds, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero)
    }
}

struct ReframeControls: View {
    @Bindable var editor: CropEditor
    let player: AVPlayer
    let cut: VideoPost.Cut
    let changed: () -> Void
    private var zh: Bool { LocalizationManager.shared.currentLanguage == .chinese }
    var body: some View {
        let path = editor.paths[cut.aspect] ?? CropPath()
        let time = cut.start + editor.seconds
        let end = max(0.001, cut.duration - cut.videoComposition.frameDuration.seconds)
        VStack(spacing: 6) {
            Toggle(zh ? "手动取景" : "Reframe", isOn: $editor.active)
                .onChange(of: editor.active) { _, active in
                    editor.anchor = nil
                    if active { editor.seek(player, min(end, player.currentTime().seconds)) }
                    else { player.seek(to: .zero); player.play() }
                }
            if editor.active {
                Text(zh ? "拖动画面即可添加关键帧" : "Drag the video to set a keyframe").font(.caption)
                HStack {
                    Slider(value: Binding(get: { min(editor.seconds,end) }, set: { editor.seek(player,$0) }), in: 0...end)
                    Text(String(format: "%.2fs", editor.seconds)).monospacedDigit()
                }
                HStack {
                    Button { editor.seek(player, (path.keys.last { $0.time < time - 0.017 && $0.time >= cut.start }?.time ?? cut.start) - cut.start) } label: { Image(systemName: "backward.end") }
                    Button {
                        editor.paths[cut.aspect,default: CropPath()].put(path.position(time), at: time)
                        changed()
                    } label: { Label("\(path.keys.filter { $0.time >= cut.start && $0.time < cut.start + cut.duration }.count)", systemImage: "diamond.fill") }
                    Button { editor.seek(player, min(end, (path.keys.first { $0.time > time + 0.017 }?.time ?? cut.start + end) - cut.start)) } label: { Image(systemName: "forward.end") }
                    Button {
                        editor.paths[cut.aspect]?.remove(at: time)
                        changed()
                    } label: { Image(systemName: "trash") }
                    .disabled(!path.keys.contains { abs($0.time - time) < 1.0 / 60 })
                    Button(zh ? "重置" : "Reset") { editor.paths[cut.aspect] = nil; changed() }
                }.buttonStyle(.bordered).controlSize(.small)
            }
        }
    }
}

struct ReframeSurface: ViewModifier {
    let editor: CropEditor
    let player: AVPlayer
    let cut: VideoPost.Cut?
    let changed: () -> Void
    @ViewBuilder func body(content: Content) -> some View {
        if editor.active, let cut {
            content.overlay {
                GeometryReader { geo in
                    Color.clear.contentShape(Rectangle()).gesture(DragGesture(minimumDistance: 1)
                        .onChanged { drag in
                            let time = cut.start + editor.seconds
                            let p = editor.anchor ?? (editor.paths[cut.aspect] ?? CropPath()).position(time)
                            editor.anchor = p
                            let scale = geo.size.width / cut.renderSize.width
                            let dx = cut.extra.width > 0.5 ? drag.translation.width / (scale * cut.extra.width) : 0
                            let dy = cut.extra.height > 0.5 ? drag.translation.height / (scale * cut.extra.height) : 0
                            editor.paths[cut.aspect, default: CropPath()].put(CGPoint(x: p.x - dx, y: p.y - dy), at: time)
                            changed()
                        }.onEnded { _ in editor.anchor = nil })
                }
            }
        } else {
            content.scrubsOnDrag(.player(player, resumes: true))
                .onTapGesture { player.seek(to: .zero); player.play() }
        }
    }
}
