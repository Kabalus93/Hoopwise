import SwiftUI
import AVFoundation

// The film's two bars, lifted from Hoopwise/Views/Hub/FilmCutScreen.swift
// (14 Dec 2026) so the iPhone/iPad cutting screen and the Mac's cutting
// window draw the same thing. Unchanged.

private var isChinese: Bool { LocalizationManager.shared.currentLanguage == .chinese }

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

