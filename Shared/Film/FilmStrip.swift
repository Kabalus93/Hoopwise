import SwiftUI

// THE STRIP (Film desk, sheet B0 ⑥): one strip is the film, the clip list and
// the timeline. Step 1: the whole film — clips cut as teal boxes (dashed =
// highlights from the stat sheet), the playhead in yellow; a click or a drag
// seeks. While the controls are hidden it thins to a 3 px progress line.
// Marking a range, self-zoom, stat ticks and opening a clip come in step 2.

struct FilmDeskStrip: View {
    let duration: Double
    let time: Double
    let cuts: [FilmCut]
    /// Controls hidden: draw only the progress line.
    var thin = false
    /// A clip's name on its box (a highlight's comes from the stat sheet).
    var name: (FilmCut) -> String = { $0.name }
    let seek: (Double) -> Void

    static let height: CGFloat = 56
    @State private var scrubbing = false

    var body: some View {
        GeometryReader { geo in
            let w = max(1, geo.size.width)
            let x = { (t: Double) -> CGFloat in duration > 0 ? CGFloat(t / duration) * w : 0 }
            ZStack(alignment: .bottomLeading) {
                if thin {
                    Capsule().fill(Color.white.opacity(0.22)).frame(height: 3)
                    Capsule().fill(FilmDeskInk.here).frame(width: max(3, x(time)), height: 3)
                } else {
                    RoundedRectangle(cornerRadius: 10)
                        .fill(Color(white: 0.09).opacity(0.8))
                        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 10))
                        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Color.white.opacity(0.16), lineWidth: 1))
                    ForEach(cuts) { cut in
                        let left = x(cut.start), width = max(4, x(cut.end) - x(cut.start))
                        clipBox(auto: cut.auto == true)
                            .overlay(alignment: .leading) {
                                if width > 44 {
                                    Text(name(cut))
                                        .font(.system(size: 11, weight: .semibold))
                                        .foregroundStyle(.white)
                                        .lineLimit(1)
                                        .padding(.horizontal, 8)
                                }
                            }
                            .frame(width: width, height: Self.height - 20)
                            .offset(x: left, y: -10)
                            .accessibilityIdentifier("filmDesk.strip.clip")
                    }
                    // The playhead: a line the strip's height, a knob on top.
                    Rectangle().fill(FilmDeskInk.here)
                        .frame(width: 2, height: Self.height)
                        .offset(x: min(max(0, x(time) - 1), w - 2))
                    Circle().fill(FilmDeskInk.here)
                        .frame(width: 10, height: 10)
                        .offset(x: min(max(-4, x(time) - 5), w - 6), y: -(Self.height - 5))
                }
            }
            .frame(width: w, height: thin ? 3 : Self.height, alignment: .bottomLeading)
            .frame(maxHeight: .infinity, alignment: .bottom)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { g in
                        scrubbing = true
                        guard duration > 0 else { return }
                        seek(min(max(0, Double(g.location.x / w) * duration), duration))
                    }
                    .onEnded { _ in scrubbing = false }
            )
        }
        .frame(height: Self.height)
        .environment(\.colorScheme, .dark)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(LocalizationManager.shared.currentLanguage == .chinese ? "录像进度" : "Film strip")
        .accessibilityIdentifier("filmDesk.strip")
    }

    @ViewBuilder
    private func clipBox(auto: Bool) -> some View {
        let shape = RoundedRectangle(cornerRadius: 8)
        if auto {
            shape.fill(FilmDeskInk.clip.opacity(0.14))
                .overlay(shape.strokeBorder(FilmDeskInk.clip.opacity(0.9), style: StrokeStyle(lineWidth: 1.5, dash: [4, 3])))
        } else {
            shape.fill(FilmDeskInk.clip.opacity(0.55))
                .overlay(shape.strokeBorder(FilmDeskInk.clip, lineWidth: 1))
        }
    }
}
