import SwiftUI

// THE PLAY SCRUB BAR (11 Dec 2026, Luther, markups on the play page and the
// step editor: "add a scrub bar to every play viewer and editor … scrub through
// smoothly to show slowly"). One bar under the court runs through the WHOLE
// play — every step end to end, a tick where one step hands to the next.
// Dragging moves the players exactly as playback would at that moment and
// leaves them there when the finger lifts, so a coach can stop on the moment
// he is explaining. Time is the playback's own (`PlayScrub.duration`), so the
// bar and ▶ agree.

enum PlayScrub {
    /// Seconds a step plays: 1.2 s a beat (`JournalPlayMath.playBeats`).
    static func duration(_ diagram: JournalPlayDiagram) -> Double {
        max(1.2, 1.2 * JournalPlayMath.playBeats(diagram))
    }

    /// Where a step starts on the whole play's clock.
    static func start(of index: Int, _ durations: [Double]) -> Double {
        durations.prefix(max(0, index)).reduce(0, +)
    }

    /// The step a moment of the play falls in, and how far through it (0…1).
    static func locate(_ seconds: Double, _ durations: [Double]) -> (index: Int, t: Double) {
        guard !durations.isEmpty else { return (0, 0) }
        var left = max(0, seconds)
        for (i, d) in durations.enumerated() {
            if left <= d || i == durations.count - 1 {
                return (i, d > 0 ? min(1, left / d) : 1)
            }
            left -= d
        }
        return (durations.count - 1, 1)
    }
}

struct PlayScrubBar: View {
    /// Each step's length in seconds, in order.
    let durations: [Double]
    /// The moment shown, on the whole play's clock.
    let position: Double
    /// Scrubbing to a moment (seconds on the whole play's clock).
    let onScrub: (Double) -> Void
    var onEnd: () -> Void = {}

    @State private var dragging = false

    private var total: Double { max(0.001, durations.reduce(0, +)) }

    var body: some View {
        GeometryReader { geo in
            let inset: CGFloat = 11
            let width = max(1, geo.size.width - inset * 2)
            let share = min(1, max(0, position / total))
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(JPalette.ink.opacity(0.14))
                    .frame(height: 6)
                    .padding(.horizontal, inset)
                Capsule()
                    .fill(Color.accentColor)
                    .frame(width: width * share, height: 6)
                    .padding(.leading, inset)
                // A tick where each step begins.
                ForEach(1..<max(1, durations.count), id: \.self) { i in
                    Capsule()
                        .fill(JPalette.ink.opacity(0.45))
                        .frame(width: 2, height: 14)
                        .offset(x: inset + width * PlayScrub.start(of: i, durations) / total - 1)
                }
                Circle()
                    .fill(Color.white)
                    .frame(width: dragging ? 26 : 22, height: dragging ? 26 : 22)
                    .shadow(color: .black.opacity(0.25), radius: 3, y: 1)
                    .overlay(Circle().stroke(JPalette.ink.opacity(0.12), lineWidth: 0.5))
                    .offset(x: inset + width * share - (dragging ? 13 : 11))
                    .animation(.snappy(duration: 0.15), value: dragging)
            }
            .frame(maxHeight: .infinity)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        dragging = true
                        let x = min(max(0, value.location.x - inset), width)
                        onScrub(Double(x / width) * total)
                    }
                    .onEnded { _ in
                        dragging = false
                        onEnd()
                    }
            )
        }
        .frame(height: 36)
        .accessibilityElement()
        .accessibilityLabel(JText("Scrub through the play"))
        .accessibilityValue(Text("\(Int((min(1, max(0, position / total)) * 100).rounded()))%"))
        .accessibilityAdjustableAction { direction in
            let step = total / 20
            switch direction {
            case .increment: onScrub(min(total, position + step))
            case .decrement: onScrub(max(0, position - step))
            @unknown default: break
            }
        }
        .accessibilityIdentifier("plays.scrub")
    }
}
