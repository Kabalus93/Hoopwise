import Foundation

/// The live game's running clock, counted in WALL TIME (audit #5). The
/// screen's one-second timer does not fire while the app is in the background
/// or the device is locked; counting ticks lost that time. Each tick now adds
/// the whole seconds since the last counted one.
enum GameClock {
    /// Whole seconds passed since `mark` (the moment the last counted second
    /// ended), and the new mark — the fraction of a second carries over.
    /// A nil mark (the clock just started) counts nothing and sets the mark.
    static func advance(mark: Date?, now: Date) -> (seconds: Int, mark: Date) {
        guard let mark else { return (0, now) }
        let whole = max(0, Int(now.timeIntervalSince(mark)))
        return (whole, mark.addingTimeInterval(TimeInterval(whole)))
    }
}
