import SwiftUI
import os

/// AN OPEN iPHONE DUO (12 December 2026, Luther: "the duo version of
/// Hoopwise … not just an adaptation but a conscious effort").
///
/// Folded, the Duo's outer screen (466 × 678 pt) is a phone and Hoopwise is
/// the phone app. Open, its inner screen is 951 × 669 pt — wider than tall,
/// SHORT, and folded like a book down the middle. Hoopwise lays a page out as
/// a SPREAD there: one page each side of the fold, nothing important lying
/// across it, headers kept low because height is the scarce side.
///
/// iOS tells an app nothing about the hinge (half-open draws exactly like
/// open), so the spread is recognised by the WINDOW'S SHAPE, never the
/// device (Apple: ask about space, not idiom):
/// · at least 860 pt wide — two pages of a phone's width;
/// · 600 to 720 pt tall — an iPad's shortest window is the mini on its side
///   (744 pt), so no iPad page changes; a phone on its side is under 450 pt.
/// The Mac keeps its own film-room layouts and never takes this one.
///
/// THE FOLD is assumed to sit at the middle of the SCREEN (the outer screen
/// is half the inner one's width). The content's middle is not the fold:
/// iOS draws the status bar and the tab bar as a column down the right edge,
/// so the content area ends about 84 pt short of the screen's edge.
enum BookSpread {
    static let minimumWidth: CGFloat = 860
    static let log = Logger(subsystem: "hoopwise.duo", category: "spread")
    static let heights: ClosedRange<CGFloat> = 600...720

    /// Whether a window of this size is an open Duo's spread.
    static func isSpread(_ window: CGSize) -> Bool {
        #if targetEnvironment(macCatalyst)
        return false
        #else
        if FilmRoom.isOn { return false }
        #if DEBUG
        // HOOPWISE_BOOK_SPREAD=1 draws the spread on any simulator (to look
        // at it on the iPad mini); =0 turns it off on the Duo.
        if let forced = ProcessInfo.processInfo.environment["HOOPWISE_BOOK_SPREAD"] { return forced == "1" }
        #endif
        return window.width >= minimumWidth && heights.contains(window.height)
        #endif
    }

    /// The window a page sits in, read by `BookSpreadReader` from the page's
    /// own UIKit view: the window's size, the page's x in the window, and the
    /// page's width.
    struct Window: Equatable {
        var size: CGSize = .zero
        var leadingInset: CGFloat = 0
        var contentWidth: CGFloat = 0

        /// A spread only when the page fills most of the window: a session
        /// opened in a popup on an open Duo keeps its popup layout.
        var isSpread: Bool {
            BookSpread.isSpread(size) && contentWidth >= size.width * 0.8
        }

        /// The fold's x in the page's own coordinates.
        var fold: CGFloat { (size.width / 2 - leadingInset).rounded() }

        /// iOS's column at the right edge (status bar, tab bar): the window
        /// past the page's trailing edge.
        var trailingInset: CGFloat { max(0, size.width - leadingInset - contentWidth) }

        /// The right page: from the fold to the page's trailing edge.
        var rightPage: CGFloat { BookSpread.rightPage(pageWidth: contentWidth, fold: fold) }
    }

    /// The right page's width in a page `pageWidth` wide: from the fold to
    /// the page's trailing edge, never narrower than a usable column.
    static func rightPage(pageWidth: CGFloat, fold: CGFloat, minimum: CGFloat = 300) -> CGFloat {
        max(minimum, min(pageWidth - minimum, pageWidth - fold))
    }
}

#if os(iOS)
/// Reports the window a page sits in (`BookSpread.Window`) as it changes —
/// folding and unfolding resize the window, and the probe is laid out again.
/// Local, not global: it reads its own `window`, never the screen.
struct BookSpreadReader: UIViewRepresentable {
    var onChange: (BookSpread.Window) -> Void

    func makeUIView(context: Context) -> Probe {
        let probe = Probe()
        probe.isUserInteractionEnabled = false
        probe.onChange = onChange
        return probe
    }

    func updateUIView(_ probe: Probe, context: Context) {
        probe.onChange = onChange
    }

    final class Probe: UIView {
        var onChange: ((BookSpread.Window) -> Void)?
        private var last: BookSpread.Window?

        override func layoutSubviews() {
            super.layoutSubviews()
            report()
        }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            report()
        }

        private func report() {
            guard let window else { return }
            let origin = convert(CGPoint.zero, to: window)
            let reading = BookSpread.Window(size: window.bounds.size,
                                            leadingInset: origin.x,
                                            contentWidth: bounds.width)
            guard reading != last else { return }
            last = reading
            #if DEBUG
            let i = window.safeAreaInsets
            BookSpread.log.info("window \(Int(reading.size.width), privacy: .public)×\(Int(reading.size.height), privacy: .public) page x \(Int(reading.leadingInset), privacy: .public) w \(Int(reading.contentWidth), privacy: .public) insets t\(Int(i.top), privacy: .public) l\(Int(i.left), privacy: .public) b\(Int(i.bottom), privacy: .public) r\(Int(i.right), privacy: .public)")
            #endif
            let onChange = onChange
            DispatchQueue.main.async { onChange?(reading) }
        }
    }
}

extension View {
    /// Keeps `window` up to date with the window this view sits in.
    func readingBookSpread(_ window: Binding<BookSpread.Window>) -> some View {
        background(BookSpreadReader { window.wrappedValue = $0 }.allowsHitTesting(false))
    }
}
#endif
