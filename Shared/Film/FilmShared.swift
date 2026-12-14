import SwiftUI

// What the film screens shared by the iPhone/iPad and the Mac need on both:
// where a film is cut (the Mac opens a window; the iPad pushes a page), and the
// panes and pages they sit on (the iPad's film-room glass; the Mac's quiet
// panes).

/// A film to cut — opened as a window on the Mac.
struct FilmCutTarget: Codable, Hashable {
    static let windowId = "filmCut"
    var film: UUID
    var cut: UUID? = nil
    var reel: UUID? = nil
    var startAt: Double? = nil
}

extension View {
    /// A film page's background (the iPad's film room; nothing on the Mac).
    @ViewBuilder
    func reelPage() -> some View {
        #if canImport(UIKit)
        self.filmRoomPage()
        #else
        self
        #endif
    }

    /// A panel of the reel editor.
    @ViewBuilder
    func reelPane(cornerRadius: CGFloat) -> some View {
        #if canImport(UIKit)
        self.filmGlass(.regular, in: .rect(cornerRadius: cornerRadius))
        #else
        self.background(Color.secondary.opacity(0.07), in: RoundedRectangle(cornerRadius: cornerRadius))
        #endif
    }

    /// A sheet's size on the Mac (a sheet there has no size of its own).
    @ViewBuilder
    func macSheetSize(width: CGFloat, height: CGFloat) -> some View {
        #if canImport(UIKit)
        self
        #else
        self.frame(width: width, height: height)
        #endif
    }
}

#if !canImport(UIKit)
import AVFoundation
import Photos

/// The picture of a player (the Mac's; the iPhone's is a UIViewRepresentable
/// of the same name in the app).
struct PlayerSurface: NSViewRepresentable {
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

/// A Photos item as a square thumbnail, a video marked with its length (the
/// Mac's; the iPhone's lives with the media vault).
struct VaultThumbnail: View {
    let asset: PHAsset
    var side: CGFloat = 220
    @State private var image: NSImage?

    var body: some View {
        FilmFill.rest
            .overlay {
                if let image { Image(nsImage: image).resizable().scaledToFill() }
            }
            .clipped()
            .overlay(alignment: .bottomTrailing) {
                if asset.mediaType == .video {
                    HStack(spacing: 3) {
                        Image(systemName: "play.fill").font(.system(size: 9, weight: .bold))
                        Text(FilmStudy.length(asset.duration)).font(.caption2.weight(.semibold).monospacedDigit())
                    }
                    .foregroundStyle(.white)
                    .padding(.horizontal, 6).padding(.vertical, 3)
                    .background(Capsule().fill(.black.opacity(0.55)))
                    .padding(5)
                }
            }
            .task(id: asset.localIdentifier) { image = await PhotoVault.image(asset, side: side) }
    }
}
#endif
