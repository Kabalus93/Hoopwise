import Foundation

// The Coach board's drawing, kept on this device (moved from Hoopwise/Views/
// Hub/CoachBoardScreen.swift, 14 Dec 2026, so the Mac's board window keeps it
// the same way): a file in Application Support — the board is a scratchpad,
// and syncing it would need a schema field.

enum CoachBoardStore {
    static var url: URL? {
        guard let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else { return nil }
        return dir.appendingPathComponent("CoachBoard", isDirectory: true).appendingPathComponent("board.json")
    }

    /// The board as it was left; nil when it was cleared or never used.
    static func load() -> DrillDrawing? {
        guard let url, let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(DrillDrawing.self, from: data)
    }

    static func save(_ drawing: DrillDrawing) {
        guard let url, let data = drawing.encoded else { return }
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? data.write(to: url, options: .atomic)
    }

    /// DEBUG HOOPWISE_BOARD_DEMO=blob | blobRim | slob: a 3v3 inbound with
    /// man defense (his 22 Nov 2026 screenshot), not saved unless edited.
    static func debugScene() -> DrillDrawing? {
        #if DEBUG
        guard let scene = ProcessInfo.processInfo.environment["HOOPWISE_BOARD_DEMO"] else { return nil }
        typealias P = JournalCourtPoint
        var d: JournalPlayDiagram
        var scheme = DefenseScheme.standard
        switch scene {
        case "slob":
            d = JournalPlayDiagram(offense: [.init(number: 1, at: P(-0.6, 8)), .init(number: 2, at: P(3.0, 9.0)),
                                             .init(number: 3, at: P(12, 4))], ball: 1)
        default:
            d = JournalPlayDiagram(offense: [.init(number: 2, at: P(5.2, -0.6)), .init(number: 3, at: P(2.4, 4.6)),
                                             .init(number: 1, at: P(9.8, 5.0))], ball: 2)
            if scene == "blobRim" { scheme.inbounder = .protectRim }
        }
        d.defense = d.offense.map { .init(at: P($0.at.x, max($0.at.y, 0.5) - 0.5)) }
        let placed = JournalPlayMath.applyingDefense(.man, to: [d], court: .half, scheme: scheme)
        return DrillDrawing(court: .half, steps: placed.map { DrillDrawing.Step(diagram: $0) })
        #else
        return nil
        #endif
    }

    static func clear() {
        guard let url else { return }
        try? FileManager.default.removeItem(at: url)
    }

    /// Whether `drawing` has nothing to keep: one step, untouched — an empty
    /// court, or the five in the default alignment (a drill drawing's start).
    static func isBlank(_ drawing: DrillDrawing) -> Bool {
        let id = drawing.steps.first?.id ?? UUID()
        return [JournalPlayDiagram(), JournalPlayMath.defaultAlignment(drawing.court)].contains { start in
            drawing == DrillDrawing(court: drawing.court, steps: [DrillDrawing.Step(id: id, diagram: start)])
        }
    }
}
