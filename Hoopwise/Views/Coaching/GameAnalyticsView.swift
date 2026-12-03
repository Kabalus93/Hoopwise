import SwiftUI

// THE ANALYTICS WINDOW at the foot of the Games tab, rewritten (29 Nov 2026,
// Luther: "strictly useful and insightful. no noise"). One window, at most
// four findings (GameAnalytics), each a headline, the evidence, ONE thing to
// do, the players (a tap opens their Quick Peep) and how far to trust it.
// Nothing else: no numbers to fold open, no styles, no second list.

struct GameAnalyticsView: View {
    let programSessions: [SessionEvent]
    let roster: [UUID]
    let students: [Student]
    let excluding: Set<UUID>
    var onOpen: ((Student) -> Void)? = nil

    @EnvironmentObject private var dataManager: DataManager
    @Environment(\.horizontalSizeClass) private var sizeClass
    @State private var report = GameAnalytics.Report()
    @State private var reevaluating: Student?

    private var isChinese: Bool { LocalizationManager.shared.currentLanguage == .chinese }

    /// Worked out again when a game, a stat, a rating or a plan changes.
    private var key: String {
        let games = programSessions.map { s in "\(s.id)\(s.updatedAt.timeIntervalSince1970)\(s.games.count)" }.joined()
        let ratings = dataManager.players.filter { roster.contains($0.studentId) }
            .map { "\($0.studentId)\($0.skills.axes.description)" }.joined()
        return "\(games.hashValue)\(ratings.hashValue)\(isChinese)"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            header
            if report.findings.isEmpty {
                Text(report.waiting.isEmpty ? (isChinese ? "正在分析…" : "Reading the games…") : report.waiting)
                    .font(.subheadline).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("games.analytics.waiting")
            } else {
                let wide = sizeClass == .regular
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(report.findings.enumerated()), id: \.element.id) { i, f in
                        if i > 0 { Divider().padding(.vertical, 14) }
                        row(f, wide: wide)
                    }
                }
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .filmGlass(.regular, in: .rect(cornerRadius: 22))
        .task(id: key) { report = make() }
        .sheet(item: $reevaluating) { student in
            NavigationStack {
                ScrollView {
                    AthleteSkillsEvaluationCard(student: student, startsEditing: true).padding(16)
                }
                .navigationTitle(student.primaryDisplayName)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button(isChinese ? "完成" : "Done") { reevaluating = nil }
                    }
                }
            }
            .environmentObject(dataManager)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("games.analytics")
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 3) {
            Label {
                Text(isChinese ? "分析" : "ANALYTICS").font(.caption.weight(.bold)).monospaced()
            } icon: {
                Image(systemName: "sparkles").font(.caption)
            }
            .foregroundStyle(Color.accentColor)
            if report.games > 0 {
                Text(isChinese ? "整个训练班 · \(report.sessions) 次课的 \(report.games) 场比赛 · 只列出需要你处理的"
                               : "The whole class · \(report.games) games over \(report.sessions) sessions · only what needs you")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }
    }

    private func tint(_ tone: GameAnalytics.Tone) -> Color {
        switch tone {
        case .good: .green
        case .concern: .orange
        case .neutral: .accentColor
        }
    }

    private func row(_ f: GameAnalytics.Finding, wide: Bool) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Capsule().fill(tint(f.tone)).frame(width: 4)
            VStack(alignment: .leading, spacing: 8) {
                Text(f.headline)
                    .font(wide ? .title3.weight(.semibold) : .headline)
                    .fixedSize(horizontal: false, vertical: true)
                Text(f.detail).font(.subheadline).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Label {
                    Text(f.action).font(.subheadline.weight(.medium)).fixedSize(horizontal: false, vertical: true)
                } icon: {
                    Image(systemName: "arrow.turn.down.right").font(.caption.weight(.bold))
                }
                .foregroundStyle(tint(f.tone))
                .accessibilityIdentifier("games.analytics.action")
                HStack(spacing: 10) {
                    ForEach(f.players.prefix(3), id: \.self) { id in
                        if let s = students.first(where: { $0.id == id }) {
                            Button { onOpen?(s) } label: {
                                HStack(spacing: 5) {
                                    StudentAvatarView(student: s, size: 22)
                                    Text(s.primaryDisplayName).font(.caption.weight(.medium)).lineLimit(1)
                                }
                                .padding(.trailing, 8).padding(.leading, 2).padding(.vertical, 2)
                                .background(Capsule().fill(Color.primary.opacity(0.06)))
                            }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("games.analytics.player")
                        }
                    }
                    if let id = f.reevaluate, let s = students.first(where: { $0.id == id }) {
                        Button { reevaluating = s } label: {
                            Label(isChinese ? "重新打分" : "Re-evaluate", systemImage: "slider.horizontal.3")
                                .font(.caption.weight(.semibold))
                        }
                        .buttonStyle(.bordered).controlSize(.small)
                        .accessibilityIdentifier("games.analytics.reevaluate")
                    }
                    Spacer(minLength: 4)
                    trustMark(f.trust)
                    Text("\(f.trust.title(chinese: isChinese)) · \(f.basis)")
                        .font(.caption).foregroundStyle(.tertiary).lineLimit(1).minimumScaleFactor(0.8)
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("games.analytics.finding")
    }

    private func trustMark(_ trust: GameAnalytics.Trust) -> some View {
        HStack(spacing: 3) {
            ForEach(1...3, id: \.self) { i in
                Circle().fill(i <= trust.rawValue ? Color.primary.opacity(0.55) : Color.primary.opacity(0.15))
                    .frame(width: 5, height: 5)
            }
        }
        .accessibilityHidden(true)
    }

    private func make() -> GameAnalytics.Report {
        var trained: [UUID: [DrillAttribute: Double]] = [:]
        for s in programSessions { trained[s.id] = PlanCoverage.minutes(of: s.curriculum, drills: dataManager.drills) }
        var evaluations: [UUID: SkillsEvaluation] = [:]
        for player in dataManager.players { evaluations[player.studentId] = player.skills }
        let names = Dictionary(students.map { ($0.id, $0.primaryDisplayName) }, uniquingKeysWith: { a, _ in a })
        let zh = isChinese
        return GameAnalytics.make(.init(sessions: programSessions, roster: roster, evaluations: evaluations,
                                        trained: trained, excluding: excluding, chinese: zh,
                                        name: { names[$0] ?? (zh ? "队员" : "a player") }))
    }
}
