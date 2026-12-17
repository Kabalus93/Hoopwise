import SwiftUI

// The film desk's commands for the window in front: the Mac's Film menu
// (HoopwiseMac/Film/FilmDeskCommands.swift) reads them; the views set them.

struct FilmDeskActions {
    var view: FilmDeskView
    // Both views
    var playPause: () -> Void
    var showFilm: (() -> Void)?
    var showReel: (() -> Void)?
    // Film view
    var markIn: (() -> Void)? = nil
    var markOut: (() -> Void)? = nil
    var clearRange: (() -> Void)? = nil
    var commit: (() -> Void)? = nil
    var commitTitle: String? = nil
    var find: (() -> Void)? = nil
    var previousClip: (() -> Void)? = nil
    var nextClip: (() -> Void)? = nil
    var back5: (() -> Void)? = nil
    var forward5: (() -> Void)? = nil
    var fileUnder: (() -> Void)? = nil
    // Reel view
    var split: (() -> Void)? = nil
    var freeze: (() -> Void)? = nil
    var moment: (() -> Void)? = nil
    var record: (() -> Void)? = nil
    var loop: (() -> Void)? = nil
    var export: (() -> Void)? = nil
    var addClips: (() -> Void)? = nil
    var tool: ((ReelDrawTool) -> Void)? = nil
}

extension FocusedValues {
    @Entry var filmDesk: FilmDeskActions?
}
