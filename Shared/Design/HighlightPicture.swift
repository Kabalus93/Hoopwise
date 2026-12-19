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

/// Any clip's picture (19 Dec 2026, Luther: "names don't mean too much in
/// relation to the video if there is no thumbnails"): the frame taken from
/// its film (HighlightFrames — every film's clips now), else a quiet card
/// with a film mark. Fills its frame — give it one and clip it.
struct ClipPicture: View {
    let filmId: UUID?
    let cutId: UUID?
    var tint: Color = .gray

    var body: some View {
        if let filmId, let cutId, let image = HighlightFrameStore.shared.image(film: filmId, cut: cutId) {
            Image(decorative: image, scale: 1)
                .resizable()
                .scaledToFill()
        } else {
            ZStack {
                LinearGradient(colors: [tint.opacity(0.55), tint.opacity(0.3)],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
                Image(systemName: "film")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.7))
            }
        }
    }
}
