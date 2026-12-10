import Foundation
import Testing
@testable import Hoopwise

/// Auto defense in motion (10 Dec 2026, Luther: "they jiggle when they have to
/// move … they always perfectly defend so it's impossible to see the effect of
/// a screen"): defenders move smoothly, get caught on screens, recover.
struct JournalPlayDefenseMotionTests {
    typealias P = JournalCourtPoint
    typealias D = JournalPlayDiagram

    /// 5v5 half court: 5 sets a ball screen for 1 at the top, 1 drives off it
    /// toward the rim, 2 cuts from the wing, 1 kicks to 3 in the corner.
    static func pickAndRoll(_ mode: D.DefenseMode = .man, screens: DefenseScheme.Screens = .switchAll) -> D {
        var d = D(offense: [.init(number: 1, at: P(7.5, 9)), .init(number: 2, at: P(13, 5.5)),
                            .init(number: 3, at: P(1.2, 1.4)), .init(number: 4, at: P(13.8, 1.4)),
                            .init(number: 5, at: P(4.5, 3.5))], ball: 1,
                  actions: [.init(kind: .screen, player: 5, path: [P(4.5, 3.5), P(6.6, 8.3)]),
                            .init(kind: .dribble, player: 1, path: [P(7.5, 9), P(6.2, 7.6), P(7.8, 3.6)]),
                            .init(kind: .cut, player: 2, path: [P(13, 5.5), P(11, 3), P(12.5, 1.6)]),
                            .init(kind: .pass, player: 1, path: [P(7.8, 3.6), P(1.2, 1.4)], receiver: 3)])
        d.defense = d.offense.map { .init(at: P($0.at.x, max(0.5, $0.at.y - 1))) }
        d = JournalPlayMath.applyingDefense(mode, to: [d], court: .half)[0]
        if mode == .man, screens != .switchAll {
            d = JournalPlayMath.applyingScheme(DefenseScheme(screens: screens), to: [d], court: .half)[0]
        }
        return d
    }

    /// How often a defender's direction of travel reverses while he moves —
    /// the jiggle. Sampled as a 60 fps playback would (1.2 s a beat).
    static func reversals(_ d: D) -> Int { reversalDetail(d).count }

    /// Each reversal: defender, frame, speed before and after (m a frame).
    static func reversalDetail(_ d: D) -> [String] {
        let beats = JournalPlayMath.playBeats(d)
        let frames = max(2, Int(beats * 1.2 * 60))
        var tracks: [[P]] = Array(repeating: [], count: d.defense.count)
        for k in 0...frames {
            let f = JournalPlayMath.frame(d, at: Double(k) / Double(frames), court: .half)
            for i in f.defense.indices { tracks[i].append(f.defense[i]) }
        }
        var out: [String] = []
        for (i, track) in tracks.enumerated() where track.count > 2 {
            for k in 1..<(track.count - 1) {
                let a = P(track[k].x - track[k - 1].x, track[k].y - track[k - 1].y)
                let b = P(track[k + 1].x - track[k].x, track[k + 1].y - track[k].y)
                let la = hypot(a.x, a.y), lb = hypot(b.x, b.y)
                // Moving (≥ 1 cm a frame) and turning back by more than 120°.
                if la > 0.01, lb > 0.01, (a.x * b.x + a.y * b.y) / (la * lb) < -0.5 {
                    out.append("X\(i) f\(k)/\(frames) \(String(format: "%.3f→%.3f", la, lb))")
                }
            }
        }
        return out
    }

    @Test func defendersDoNotJiggle() {
        for d in [Self.pickAndRoll(), Self.pickAndRoll(screens: .drop), Self.pickAndRoll(screens: .hedge),
                  Self.pickAndRoll(.zone23), Self.pickAndRoll(.zone32)] {
            let detail = Self.reversalDetail(d)
            #expect(detail.count <= 2, "\(d.defenseMode?.rawValue ?? "-") \(detail)")
        }
    }
}

extension JournalPlayDefenseMotionTests {
    /// The caught level of every defender, frame by frame.
    static func caughtTrack(_ d: D) -> [[Double]] {
        (0...200).map { JournalPlayMath.frame(d, at: Double($0) / 200, court: .half).caught }
    }

    @Test func theScreenedDefenderIsCaughtThenRecovers() {
        let d = Self.pickAndRoll()
        let x1 = d.defense.firstIndex { $0.guards == 1 }!
        let track = Self.caughtTrack(d).map { $0[x1] }
        let start = track.firstIndex { $0 >= 0.99 }
        #expect(start != nil)                                   // caught on 5's screen
        if let start {
            // Held a while, then fading back to normal before the step ends.
            #expect(track[start...].prefix { $0 >= 0.99 }.count >= 8)
            #expect(track.last! < 0.05)
        }
        // Nobody else is caught.
        for i in d.defense.indices where i != x1 {
            #expect(Self.caughtTrack(d).allSatisfy { $0[i] == 0 })
        }
        // The same every time.
        DefenseTrackCache.shared.clear()
        #expect(Self.caughtTrack(d).map { $0[x1] } == track)
    }

    @Test func fightingThroughIsShorterThanGettingCaught() {
        func held(_ fight: DefenseScheme.ScreenFight) -> Int {
            var d = Self.pickAndRoll(screens: .chase)
            d = JournalPlayMath.applyingScheme(DefenseScheme(screens: .chase, screenFight: fight), to: [d], court: .half)[0]
            let x1 = d.defense.firstIndex { $0.guards == 1 }!
            return Self.caughtTrack(d).filter { $0[x1] >= 0.99 }.count
        }
        let fights = held(.fights), average = held(.average), caught = held(.caught)
        #expect(fights < average && average < caught)
    }

    @Test func aDefenderUnderTheScreenIsNotCaught() {
        #expect(JournalPlayMath.catchBeats(closeness: 0, fight: .caught, seed: 1) == 0)
        #expect(JournalPlayMath.catchBeats(closeness: 1, fight: .average, seed: 0.5) > 0.7)
    }

    @Test func aZoneDefenderIsCaughtToo() {
        let d = Self.pickAndRoll(.zone23)
        #expect(Self.caughtTrack(d).contains { $0.contains { $0 >= 0.99 } })
    }

    @Test func playbackShowsWhoEachDefenderGuardsAfterTheSwitch() {
        let d = Self.pickAndRoll()
        let x1 = d.defense.firstIndex { $0.guards == 1 }!
        #expect(JournalPlayMath.frame(d, at: 1, court: .half).guards[x1] == 5)
    }
}

import SwiftUI

/// TEST_RUNNER_HOOPWISE_RENDER_DEFENSE=1 writes the pick-and-roll at eight
/// moments (man switch, man chase, 2-3) with the advantage map, as one sheet
/// per defense in the test host's temporary folder ("defense-motion-*.png").
@MainActor
struct JournalPlayDefenseMotionRenderTests {
    @Test func renderTheMotion() throws {
        guard ProcessInfo.processInfo.environment["HOOPWISE_RENDER_DEFENSE"] == "1" else { return }
        let store = PlayAdvantageStore.shared
        let was = store.isOn
        store.isOn = true
        defer { store.isOn = was }
        let folder = FileManager.default.temporaryDirectory
        let cases: [(String, JournalPlayDiagram)] = [
            ("switch", JournalPlayDefenseMotionTests.pickAndRoll()),
            ("chase", JournalPlayDefenseMotionTests.pickAndRoll(screens: .chase)),
            ("zone23", JournalPlayDefenseMotionTests.pickAndRoll(.zone23)),
        ]
        for (name, d) in cases {
            let moments: [Double] = [0, 0.2, 0.3, 0.38, 0.46, 0.55, 0.7, 1]
            let sheet = HStack(spacing: 8) {
                ForEach(Array(moments.enumerated()), id: \.offset) { _, t in
                    VStack(spacing: 2) {
                        JournalPlayDiagramView(diagram: d, court: .half, frame: JournalPlayMath.frame(d, at: t, court: .half))
                            .environment(\.playShowsAdvantage, true)
                            .frame(width: 300)
                        Text(verbatim: String(format: "t %.2f", t)).font(.caption)
                    }
                }
            }
            .padding(8)
            .background(Color.white)
            .environment(\.colorScheme, .light)
            let renderer = ImageRenderer(content: sheet)
            renderer.scale = 2
            let image = try #require(renderer.uiImage)
            try image.pngData()?.write(to: folder.appendingPathComponent("defense-motion-\(name).png"))
        }
        print("DEFENSE RENDERS: \(folder.path)")
    }
}
