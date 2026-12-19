import Foundation
import CoreGraphics
import ImageIO

// HIGHLIGHT FRAMES (19 Dec 2026, Luther, on the session's Media tab: "the
// videos shot with the iPhone should show the thumbnail on the iPhone, and on
// the iPad as soon as it appears in iCloud"). A highlight tile was an orange
// card: nothing ever read a picture from the film.
//
// · One small JPEG a highlight (a cut of a game film), taken from the film
//   by a device that HAS the footage on it — the phone that filmed it, the
//   iPad that received a guest's film or opened the film — never by pulling
//   a whole game down from iCloud (Services/HighlightFrameMaker.swift).
// · SYNCED, NO SCHEMA CHANGE: one SDDrillMedia row a film with no drill,
//   `kindRaw` "studyFilmFrames", `caption` = "hoopwise-frames:" + JSON (the
//   JPEGs base64 inside it). So the iPad shows the phone's frames as soon as
//   the row syncs — usually before iCloud Photos has the video itself.
// · The frame is the moment before the logged stat (the shot in the air), not
//   the clip's first second; a clip the coach moved gets a new one from the
//   device that has the footage. A frame a little off still shows meanwhile.

/// One highlight's picture.
nonisolated struct HighlightFrame: Codable, Hashable, Sendable {
    /// Film seconds the picture was taken at.
    var at: Double
    var jpeg: Data
}

/// A film's frames, by cut id.
nonisolated struct HighlightFrameSet: Codable, Hashable, Sendable {
    var film: UUID
    var frames: [UUID: HighlightFrame] = [:]
}

nonisolated enum HighlightFrames {
    /// `SDDrillMedia.kindRaw` of a film's frames row.
    static let kind = "studyFilmFrames"
    static let prefix = "hoopwise-frames:"
    /// The picture's longest side, in pixels (a 124 × 104 pt tile, filled).
    static let side: CGFloat = 400
    static let quality: CGFloat = 0.55
    /// A stored frame this far from where the cut wants it is taken again.
    static let drift = 0.75
    /// How much of one row the pictures may take (a CloudKit record holds 1 MB).
    static let budget = 600_000
    /// Seconds before the clip's last logged stat (the tap comes after the
    /// ball went in): the play itself.
    static let beforeTap = 1.5

    // MARK: Where the picture is taken

    /// Film seconds of a cut's picture: a highlight just before its last
    /// logged stat (the clip ends `tail` s after it); a clip cut by hand, its
    /// middle. Always inside the clip.
    static func time(of cut: FilmCut, tail: Double) -> Double {
        let start = min(cut.start, cut.end), end = max(cut.start, cut.end)
        guard end > start else { return start }
        guard cut.event != nil || cut.auto == true else { return (start + end) / 2 }
        let wanted = end - tail - beforeTap
        if wanted < start { return (start + end) / 2 }
        return min(max(wanted, start), end)
    }

    static func time(of cut: FilmCut, in film: StudyFilm) -> Double {
        time(of: cut, tail: film.game?.settings.tail ?? GameFilmSettings().tail)
    }

    /// The cuts of a film still without a usable picture (none, or taken too
    /// far from where the cut wants it now).
    static func needed(_ film: StudyFilm, have: [UUID: HighlightFrame]) -> [FilmCut] {
        film.cuts.filter { cut in
            guard let frame = have[cut.id] else { return true }
            return abs(frame.at - time(of: cut, in: film)) > drift
        }
    }

    /// The frames worth keeping: only cuts the film still has, within the
    /// row's budget (in the film's order — later ones show the orange card).
    static func kept(_ frames: [UUID: HighlightFrame], film: StudyFilm) -> [UUID: HighlightFrame] {
        var out: [UUID: HighlightFrame] = [:]
        var used = 0
        for cut in film.cutsInOrder {
            guard let frame = frames[cut.id] else { continue }
            let size = (frame.jpeg.count * 4) / 3 + 64
            if used + size > budget { break }
            used += size
            out[cut.id] = frame
        }
        return out
    }

    // MARK: The row

    static func caption(_ set: HighlightFrameSet) -> String? {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        guard let data = try? encoder.encode(set), let text = String(data: data, encoding: .utf8) else { return nil }
        return prefix + text
    }

    static func decode(caption: String?) -> HighlightFrameSet? {
        guard let caption, caption.hasPrefix(prefix) else { return nil }
        let data = Data(caption.dropFirst(prefix.count).utf8)
        return try? JSONDecoder().decode(HighlightFrameSet.self, from: data)
    }

    /// Several rows of one film (two devices before syncing): every cut's
    /// picture, the first given winning (pass the newest row first).
    static func merged(_ sets: [HighlightFrameSet]) -> [UUID: [UUID: HighlightFrame]] {
        var out: [UUID: [UUID: HighlightFrame]] = [:]
        for set in sets {
            for (cut, frame) in set.frames where out[set.film]?[cut] == nil {
                out[set.film, default: [:]][cut] = frame
            }
        }
        return out
    }

    // MARK: Pictures

    /// A JPEG of a frame, its longest side at most `side` pixels.
    static func jpeg(_ image: CGImage, side: CGFloat = side, quality: CGFloat = quality) -> Data? {
        let scaled = scaledDown(image, side: side) ?? image
        let data = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(data, "public.jpeg" as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(dest, scaled, [kCGImageDestinationLossyCompressionQuality: quality] as CFDictionary)
        guard CGImageDestinationFinalize(dest) else { return nil }
        return data as Data
    }

    static func image(_ jpeg: Data) -> CGImage? {
        guard let source = CGImageSourceCreateWithData(jpeg as CFData, nil) else { return nil }
        return CGImageSourceCreateImageAtIndex(source, 0, nil)
    }

    private static func scaledDown(_ image: CGImage, side: CGFloat) -> CGImage? {
        let w = CGFloat(image.width), h = CGFloat(image.height)
        let longest = max(w, h)
        guard longest > side, longest > 0 else { return nil }
        let scale = side / longest
        let size = CGSize(width: (w * scale).rounded(), height: (h * scale).rounded())
        guard let context = CGContext(data: nil, width: Int(size.width), height: Int(size.height),
                                      bitsPerComponent: 8, bytesPerRow: 0,
                                      space: CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return nil }
        context.interpolationQuality = .high
        context.draw(image, in: CGRect(origin: .zero, size: size))
        return context.makeImage()
    }
}

/// The frames of every film, as last read from the store; the pictures
/// decoded once each.
@MainActor
@Observable
final class HighlightFrameStore {
    static let shared = HighlightFrameStore()

    private(set) var frames: [UUID: [UUID: HighlightFrame]] = [:]
    /// The rows as last read (id → written), so an unchanged store is not decoded again.
    @ObservationIgnored var stamps: [UUID: Date] = [:]
    @ObservationIgnored private var images: [String: CGImage] = [:]

    func set(_ frames: [UUID: [UUID: HighlightFrame]]) {
        guard frames != self.frames else { return }
        self.frames = frames
    }

    func frames(of film: UUID) -> [UUID: HighlightFrame] { frames[film] ?? [:] }

    /// The picture of one cut.
    func image(film: UUID, cut: UUID) -> CGImage? {
        guard let frame = frames[film]?[cut] else { return nil }
        let key = "\(film)|\(cut)|\(frame.at)|\(frame.jpeg.count)"
        if let cached = images[key] { return cached }
        guard let image = HighlightFrames.image(frame.jpeg) else { return nil }
        if images.count > 400 { images.removeAll() }
        images[key] = image
        return image
    }

    /// A play's picture: from the angle it plays from, else any angle that has one.
    func image(of play: GamePlay) -> CGImage? {
        let chosen = play.chosen
        if let image = image(film: chosen.filmId, cut: chosen.cut.id) { return image }
        for angle in play.angles where angle.filmId != chosen.filmId || angle.cut.id != chosen.cut.id {
            if let image = image(film: angle.filmId, cut: angle.cut.id) { return image }
        }
        return nil
    }
}
