import XCTest

/// Shared/ is compiled by the iPhone/iPad app AND the native Mac app
/// (docs/mac-native/AUDIT.md §2). A bare `import UIKit` or `import AppKit`
/// there breaks the other platform's build the moment anything uses it, so
/// every such import must sit inside an `#if` (canImport / os). Naming an
/// interface type from Hoopwise/Views or HoopwiseMac/ is caught by the
/// compiler itself: neither target can see the other's views.
final class SharedLayerTests: XCTestCase {
    func testSharedImportsNoUIFrameworkOutsideAConditional() throws {
        let repo = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        let shared = repo.appendingPathComponent("Shared")
        guard let files = FileManager.default.enumerator(at: shared, includingPropertiesForKeys: nil) else {
            return XCTFail("Shared/ not found at \(shared.path)")
        }
        var offenders: [String] = []
        var scanned = 0
        for case let url as URL in files where url.pathExtension == "swift" {
            scanned += 1
            let text = try String(contentsOf: url, encoding: .utf8)
            var depth = 0
            for (n, raw) in text.components(separatedBy: .newlines).enumerated() {
                let line = raw.trimmingCharacters(in: .whitespaces)
                if line.hasPrefix("#if") { depth += 1 }
                else if line.hasPrefix("#endif") { depth = max(0, depth - 1) }
                else if depth == 0, line == "import UIKit" || line == "import AppKit" {
                    offenders.append("\(url.path.replacingOccurrences(of: repo.path + "/", with: "")):\(n + 1)")
                }
            }
        }
        XCTAssertGreaterThan(scanned, 100, "Shared/ should hold the app's models, services and managers")
        XCTAssertTrue(offenders.isEmpty, "Unguarded UI framework imports in Shared/:\n" + offenders.joined(separator: "\n"))
    }
}
