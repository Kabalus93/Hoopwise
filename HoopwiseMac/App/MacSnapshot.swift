#if DEBUG && HOOPWISE_MACDEV
import AppKit

/// Draws every visible window of the app (title bar and toolbar included)
/// into ~/HoopwiseEvidence/<name>-<n>.png — evidence screenshots for the
/// native rebuild without screen recording or bringing Hoopsidian forward.
@MainActor
enum MacSnapshot {
    static func write(name: String) {
        guard let home = getpwuid(getuid())?.pointee.pw_dir.map({ String(cString: $0) }) else { return }
        let folder = URL(fileURLWithPath: home).appendingPathComponent("HoopwiseEvidence")
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        var n = 0
        for window in NSApp.windows where window.isVisible && window.frame.width > 200 {
            guard let frameView = window.contentView?.superview ?? window.contentView,
                  let rep = frameView.bitmapImageRepForCachingDisplay(in: frameView.bounds) else { continue }
            frameView.cacheDisplay(in: frameView.bounds, to: rep)
            guard let png = rep.representation(using: .png, properties: [:]) else { continue }
            n += 1
            let url = folder.appendingPathComponent("\(name)-\(n).png")
            try? png.write(to: url)
            FileHandle.standardError.write(Data("snapshot \(url.path) \(Int(window.frame.width))x\(Int(window.frame.height)) \(window.title)\n".utf8))
        }
    }
}
#endif
