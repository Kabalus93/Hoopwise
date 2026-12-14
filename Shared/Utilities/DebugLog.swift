import Foundation

/// Debug-only logging utility. All output is stripped from Release builds.
/// Usage: `debugLog("message")` instead of `print("message")`
@inline(__always)
func debugLog(_ items: Any..., separator: String = " ", terminator: String = "\n") {
    #if DEBUG
    let output = items.map { "\($0)" }.joined(separator: separator)
    print(output, terminator: terminator)
    #endif
}

#if os(macOS) && !targetEnvironment(macCatalyst)
import OSLog
private let nativeMacLog = Logger(subsystem: "hoopwise.mac", category: "native")
/// The Catalyst build's log line (Hoopwise/Utilities/MacPresentation.swift),
/// on the native Mac: the connector writes its trace through it.
func macPopupTrace(_ message: String) {
    nativeMacLog.log("\(message, privacy: .public)")
}
#endif
