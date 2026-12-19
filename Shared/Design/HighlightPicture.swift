import SwiftUI

// A highlight's picture (Models/HighlightFrames.swift): the frame of the play
// taken from the film, else the orange card it always was. Fills its frame —
// give it one and clip it.

struct HighlightPicture: View {
    let play: GamePlay

    var body: some View {
        if let image = HighlightFrameStore.shared.image(of: play) {
            Image(decorative: image, scale: 1)
                .resizable()
                .scaledToFill()
        } else {
            LinearGradient(colors: [.orange, .orange.opacity(0.7)], startPoint: .topLeading, endPoint: .bottomTrailing)
        }
    }

    /// Whether the play has a picture yet (a scrim under words on it).
    static func has(_ play: GamePlay) -> Bool { HighlightFrameStore.shared.image(of: play) != nil }
}

/// A small picture of a highlight with a play mark, for a list row.
struct HighlightRowPicture: View {
    let play: GamePlay
    var width: CGFloat = 64
    var height: CGFloat = 36

    var body: some View {
        HighlightPicture(play: play)
            .frame(width: width, height: height)
            .overlay {
                Image(systemName: "play.fill")
                    .font(.system(size: height * 0.32, weight: .bold))
                    .foregroundStyle(.white)
                    .shadow(color: .black.opacity(0.5), radius: 2)
            }
            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
            .accessibilityHidden(true)
    }
}
