import SwiftUI
#if canImport(UIKit)
import UIKit
#else
import AppKit
#endif

// What the film desk does differently on the Mac and the iPad (18 Dec 2026).

@MainActor
enum FilmDeskPlatform {
    /// The Mac: ⌥ held at the start of a drag on the strip sweeps a range.
    /// The iPad sweeps with a hold instead (FilmDeskStrip.holdToSweep).
    static var optionHeld: Bool {
        #if canImport(UIKit)
        return false
        #else
        return NSEvent.modifierFlags.contains(.option)
        #endif
    }

    /// Touch: In / Out buttons in the dock, a tap on the picture shows or hides
    /// the controls, a hold on the strip sweeps, bigger targets.
    static var touch: Bool {
        #if canImport(UIKit)
        return true
        #else
        return false
        #endif
    }

    static func toggleFullScreen() {
        #if !canImport(UIKit)
        NSApp.keyWindow?.toggleFullScreen(nil)
        #endif
    }

    static func openMicrophoneSettings() {
        #if canImport(UIKit)
        if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
        #else
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone") {
            NSWorkspace.shared.open(url)
        }
        #endif
    }
}

/// The Mac window's full screen (the top bar then needs no room for the
/// window's buttons). Nothing on the iPad.
struct FullScreenWatch: ViewModifier {
    @Binding var fullScreen: Bool
    func body(content: Content) -> some View {
        #if canImport(UIKit)
        content
        #else
        content
            .onReceive(NotificationCenter.default.publisher(for: NSWindow.didEnterFullScreenNotification)) { _ in fullScreen = true }
            .onReceive(NotificationCenter.default.publisher(for: NSWindow.didExitFullScreenNotification)) { _ in fullScreen = false }
        #endif
    }
}

/// The iPad: the desk is the whole screen, no status bar over the film.
struct FilmDeskStatusBar: ViewModifier {
    func body(content: Content) -> some View {
        #if canImport(UIKit)
        content.statusBarHidden(true).persistentSystemOverlays(.hidden)
        #else
        content
        #endif
    }
}

/// Sizes that differ by input: a control 28 pt with a pointer, 36 pt by touch.
enum FilmDeskMetrics {
    static var control: CGFloat { FilmDeskPlatform.touch ? 36 : 28 }
}
