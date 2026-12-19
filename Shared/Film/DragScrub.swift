import SwiftUI
import AVFoundation
#if canImport(UIKit)
import UIKit
#endif

// SCRUB WITH A FINGER ON THE PICTURE (19 Dec 2026, Luther: "On all video
// players make scrubbing the finger on the screen scrub through the film").
// A sideways drag across the picture moves through the film, either way, and
// stops on the frame under the finger — the coaching player's own measure
// (ClipPlayback.dragged: a full width is four seconds), now on every player.
// The picture pauses while it is dragged; a plain AVPlayer that was playing
// on its own (the video-post preview, the Mac's team media) plays again when
// the finger lifts. A tap does what it always did.
// On the iPhone and iPad the drag is a UIKit pan that only BEGINS sideways:
// a drag up or down is never claimed, so the page under the picture scrolls
// (a SwiftUI DragGesture there stopped the scroll view, even a simultaneous
// one). The Mac has no such page and uses a DragGesture.

/// What a drag on the picture needs from a player.
struct ScrubTarget {
    var time: () -> Double
    var duration: () -> Double
    var pause: () -> Void
    var seek: (Double) -> Void
    /// The finger lifted.
    var ended: () -> Void = {}
}

extension ScrubTarget {
    static func clip(_ playback: ClipPlayback) -> ScrubTarget {
        ScrubTarget(time: { playback.time }, duration: { playback.duration },
                    pause: { playback.pause() }, seek: { playback.seek(to: $0) })
    }

    static func reel(_ playback: ReelPlayback) -> ScrubTarget {
        ScrubTarget(time: { playback.time }, duration: { playback.duration },
                    pause: { playback.pause() }, seek: { playback.seek(to: $0) })
    }

    /// A bare AVPlayer; `resumes`: it plays again when the finger lifts.
    static func player(_ player: AVPlayer, resumes: Bool) -> ScrubTarget {
        ScrubTarget(time: { DragScrub.finite(player.currentTime().seconds) },
                    duration: { DragScrub.finite(player.currentItem?.duration.seconds ?? 0) },
                    pause: { player.pause() },
                    seek: { player.seek(to: CMTime(seconds: $0, preferredTimescale: 600),
                                        toleranceBefore: .zero, toleranceAfter: .zero) },
                    ended: { if resumes { player.play() } })
    }
}

struct DragScrub: ViewModifier {
    let target: ScrubTarget
    /// Asked as a drag starts: false leaves this drag to whatever else is on
    /// the picture (the paused reel's markup).
    var allowed: () -> Bool = { true }
    /// Told when a scrub begins (the film desk shows its controls).
    var began: () -> Void = {}
    @State private var from: Double?
    @State private var width: CGFloat = 0

    func body(content: Content) -> some View {
        content
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
            #if canImport(UIKit)
            .gesture(SidewaysPan(allowed: allowed, moved: move, ended: end))
            #else
            .simultaneousGesture(
                DragGesture(minimumDistance: 4)
                    .onChanged { value in
                        if from == nil, !(DragScrub.isSideways(value.translation) && allowed()) { return }
                        move(value.translation.width)
                    }
                    .onEnded { _ in end() }
            )
            #endif
    }

    /// The finger is `translation` points across from where it went down.
    private func move(_ translation: CGFloat) {
        if from == nil {
            from = target.time()
            target.pause()
            began()
        }
        target.seek(ClipPlayback.dragged(from: from ?? 0, translation: translation, width: width,
                                         duration: target.duration()))
    }

    private func end() {
        guard from != nil else { return }
        from = nil
        target.ended()
    }

    /// More across than up or down is a scrub.
    nonisolated static func isSideways(_ movement: CGSize) -> Bool {
        abs(movement.width) >= abs(movement.height)
    }

    nonisolated static func finite(_ seconds: Double) -> Double { seconds.isFinite ? max(0, seconds) : 0 }
}

#if canImport(UIKit)
/// One finger, sideways only: the pan does not begin when the drag starts up
/// or down (or when `allowed` says no), so the scroll view and any gesture
/// on the picture keep that drag.
private struct SidewaysPan: UIGestureRecognizerRepresentable {
    let allowed: () -> Bool
    let moved: (CGFloat) -> Void
    let ended: () -> Void

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator { Coordinator(allowed: allowed) }

    func makeUIGestureRecognizer(context: Context) -> UIPanGestureRecognizer {
        let pan = UIPanGestureRecognizer()
        pan.maximumNumberOfTouches = 1
        pan.delegate = context.coordinator
        return pan
    }

    func updateUIGestureRecognizer(_ pan: UIPanGestureRecognizer, context: Context) {
        context.coordinator.allowed = allowed
    }

    func handleUIGestureRecognizerAction(_ pan: UIPanGestureRecognizer, context: Context) {
        switch pan.state {
        case .began, .changed: moved(pan.translation(in: pan.view).x)
        case .ended, .cancelled, .failed: ended()
        default: break
        }
    }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        var allowed: () -> Bool
        init(allowed: @escaping () -> Bool) { self.allowed = allowed }

        func gestureRecognizerShouldBegin(_ recognizer: UIGestureRecognizer) -> Bool {
            guard let pan = recognizer as? UIPanGestureRecognizer else { return true }
            let v = pan.velocity(in: pan.view)
            return DragScrub.isSideways(CGSize(width: v.x, height: v.y)) && allowed()
        }
    }
}
#endif

extension View {
    /// A sideways drag across this picture scrubs the film (see DragScrub).
    func scrubsOnDrag(_ target: ScrubTarget, allowed: @escaping () -> Bool = { true },
                      began: @escaping () -> Void = {}) -> some View {
        modifier(DragScrub(target: target, allowed: allowed, began: began))
    }
}
