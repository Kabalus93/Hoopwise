import SwiftUI

// The iPhone / iPad editor names a glyph by its own tool (the glyphs moved to
// Shared/Plays/EditorToolGlyph.swift, 14 Dec 2026, so the Mac draws the same).
extension EditorToolGlyph {
    init(tool: JournalPlayStepEditor.Tool, size: CGFloat = 20, colored: Bool = true) {
        self.init(tool: EditorGlyphKind(rawValue: tool.rawValue) ?? .move, size: size, colored: colored)
    }
}
