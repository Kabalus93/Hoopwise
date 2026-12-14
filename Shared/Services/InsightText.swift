import Foundation

// Lifted from Hoopwise/Views/Components/WhyThisGraph.swift (14 Dec 2026) so the
// native Mac app writes numbers the same way. Unchanged.

enum InsightText {
    static func one(_ v: Double?) -> String { v.map { String(format: "%.1f", $0) } ?? "—" }
    static func signed(_ v: Double?) -> String {
        guard let v else { return "—" }
        return (v >= 0 ? "+" : "−") + String(format: "%.1f", abs(v))
    }
    static func percent(_ v: Double?) -> String { v.map { "\(Int(($0 * 100).rounded()))%" } ?? "—" }
    static func day(_ date: Date, chinese zh: Bool) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: zh ? "zh_CN" : "en_US")
        f.dateFormat = zh ? "M月d日" : "d MMM"
        return f.string(from: date)
    }
    /// "4 Nov – 2 Dec", or the one day.
    static func span(_ first: Date?, _ last: Date?, chinese zh: Bool) -> String? {
        guard let first, let last else { return nil }
        let a = day(first, chinese: zh), b = day(last, chinese: zh)
        return a == b ? a : "\(a) – \(b)"
    }
}
