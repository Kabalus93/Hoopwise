import Foundation
import SwiftUI
import Testing
import UIKit
@testable import Hoopwise

/// Play drawing themes (7 Dec 2026): Hoopsidian or Classic, one choice for the
/// device, followed by every court; a printed sheet picks its own.
@MainActor
@Suite(.serialized)
struct PlayThemeTests {
    private typealias P = JournalCourtPoint

    private var diagram: JournalPlayDiagram {
        var d = JournalPlayDiagram(offense: [.init(number: 1, at: P(7.5, 9)), .init(number: 2, at: P(13, 6))], ball: 1)
        d.actions = [.init(kind: .dribble, player: 1, path: [P(7.5, 9), P(11, 7)]),
                     .init(kind: .pass, player: 1, path: [P(11, 7), P(13, 6)], receiver: 2)]
        return d
    }

    /// The court as a bitmap, in dark mode, with or without an override.
    private func picture(override: PlayTheme? = nil) -> CGImage? {
        let view = JournalPlayDiagramView(diagram: diagram, court: .half)
            .environment(\.playThemeOverride, override)
            .environment(\.colorScheme, .dark)
            .frame(width: 300, height: 300 / JournalPlayCourt.aspectRatio(.half))
        let renderer = ImageRenderer(content: view)
        renderer.scale = 1
        return renderer.cgImage
    }

    /// Red, green, blue (0…255) of a pixel.
    private func pixel(_ image: CGImage, x: Int, y: Int) -> (Int, Int, Int, Int) {
        var data = [UInt8](repeating: 0, count: 4)
        let ctx = CGContext(data: &data, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.draw(image, in: CGRect(x: -x, y: -(image.height - 1 - y), width: image.width, height: image.height))
        return (Int(data[0]), Int(data[1]), Int(data[2]), Int(data[3]))
    }

    @Test func theChoiceIsKeptOnTheDevice() {
        let store = PlayThemeStore.shared
        let before = store.theme
        defer { store.theme = before }
        store.theme = .classic
        #expect(UserDefaults.standard.string(forKey: PlayThemeStore.key) == "classic")
        store.theme = .hoopwise
        #expect(UserDefaults.standard.string(forKey: PlayThemeStore.key) == "hoopwise")
    }

    @Test func classicIsWhitePaperEvenInTheDark() throws {
        let store = PlayThemeStore.shared
        let before = store.theme
        defer { store.theme = before }

        store.theme = .classic
        let classic = try #require(picture())
        // An empty patch of floor, low on the half court.
        let paper = pixel(classic, x: 60, y: classic.height - 40)
        #expect(paper.0 > 245 && paper.1 > 245 && paper.2 > 245 && paper.3 == 255, "Classic is drawn on white")

        store.theme = .hoopwise
        let own = try #require(picture())
        let floor = pixel(own, x: 60, y: own.height - 40)
        #expect(floor.3 == 0 || floor.0 < 80, "Hoopsidian leaves the page's own background")
    }

    @Test func aSheetsStyleWinsOverTheDevice() throws {
        let store = PlayThemeStore.shared
        let before = store.theme
        defer { store.theme = before }
        store.theme = .hoopwise
        let forced = try #require(picture(override: .classic))
        let paper = pixel(forced, x: 60, y: forced.height - 40)
        #expect(paper.0 > 245 && paper.3 == 255, "an override draws Classic whatever the device says")
    }

    @Test func aKeyActionRoundTrips() throws {
        var d = diagram
        d.actions[0].highlight = true
        let back = try JSONDecoder().decode(JournalPlayDiagram.self, from: JSONEncoder().encode(d))
        #expect(back.actions[0].isHighlighted && !back.actions[1].isHighlighted)
        // Not written when off: an older build's JSON is unchanged.
        let plain = String(data: try JSONEncoder().encode(diagram), encoding: .utf8) ?? ""
        #expect(!plain.contains("highlight"))
    }
}
