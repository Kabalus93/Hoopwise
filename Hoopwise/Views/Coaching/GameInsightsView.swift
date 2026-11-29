import SwiftUI
import Charts

// MARK: - Game insights (October 2026, Luther)
//
// The Games tab ends with at most three insights from the program's games —
// Luther found the unfolded record too much ("limited smart insight"). The
// rules live in GameStatsReport.insights; this file words and draws them.
// The Metric labels and StatDirectionChip are shared with the athlete
// profile's Training Stats.

extension GameStatsReport.Metric {
    func title(_ zh: Bool) -> String {
        switch self {
        case .points: return zh ? "得分" : "Points"
        case .rebounds: return zh ? "篮板" : "Rebounds"
        case .assists: return zh ? "助攻" : "Assists"
        case .steals: return zh ? "抢断" : "Steals"
        case .blocks: return zh ? "盖帽" : "Blocks"
        case .assistRate: return zh ? "助攻率" : "Assist rate"
        }
    }

    /// What the number is per.
    func unit(_ zh: Bool) -> String {
        self == .assistRate ? (zh ? "每次进球的助攻" : "assists per basket") : (zh ? "每场" : "per game")
    }

    var short: String {
        switch self {
        case .points: return "PTS"
        case .rebounds: return "REB"
        case .assists: return "AST"
        case .steals: return "STL"
        case .blocks: return "BLK"
        case .assistRate: return "AST%"
        }
    }

    var icon: String {
        switch self {
        case .points: return "scope"
        case .rebounds: return "arrow.down.to.line"
        case .assists: return "arrow.triangle.branch"
        case .steals: return "hand.raised.fill"
        case .blocks: return "hand.raised.slash.fill"
        case .assistRate: return "point.3.connected.trianglepath.dotted"
        }
    }

    var tint: Color {
        switch self {
        case .points: return .orange
        case .rebounds: return .teal
        case .assists: return .blue
        case .steals: return .purple
        case .blocks: return .pink
        case .assistRate: return .indigo
        }
    }

    func format(_ v: Double) -> String {
        self == .assistRate ? String(format: "%.2f", v) : String(format: "%.1f", v)
    }
}

/// "▲ 12%" / "▼ 8%" / "—", up is better for every stat here.
struct StatDirectionChip: View {
    let change: Double?

    var body: some View {
        if let change, abs(change) >= 0.05 {
            let up = change > 0
            Label("\(Int((abs(change) * 100).rounded()))%", systemImage: up ? "arrow.up.right" : "arrow.down.right")
                .font(.caption2.weight(.bold))
                .labelStyle(.titleAndIcon)
                .foregroundStyle(up ? Color.green : Color.red)
        } else if change != nil {
            Text(LocalizationManager.shared.currentLanguage == .chinese ? "持平" : "steady")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.secondary)
        }
    }
}

