import SwiftUI
import SwiftData

// THE PLAY ON TODAY (LEDGER HOM-010; the iPhone's Home play card): the play
// pinned from its page (Show This Step on Today), else one edited in the last
// 7 days ("Working on"), else one opened in the last 3 ("Last studied") — the
// step drawn, its name and kind, steps · wrinkles · variations, and "in N
// upcoming plans · <team> runs it". A click opens the play.

struct TodayPlaySection: View {
    @EnvironmentObject private var data: DataManager
    let open: (String) -> Void
    @State private var shown: (play: JournalPlay, mark: PlayActivity.Mark, edited: Bool)?

    var body: some View {
        Group {
            if let shown { card(shown.play, mark: shown.mark, edited: shown.edited) }
        }
        .onAppear(perform: load)
        .onReceive(NotificationCenter.default.publisher(for: .hoopwisePlayActivity)) { _ in load() }
    }

    private func load() {
        guard let current = PlayActivity.current() else { shown = nil; return }
        let plays = (try? data.modelContainer.mainContext.fetch(FetchDescriptor<JournalPlay>())) ?? []
        shown = plays.first { $0.planRef.key == current.mark.key }.map { ($0, current.mark, current.edited) }
    }

    private func card(_ play: JournalPlay, mark: PlayActivity.Mark, edited: Bool) -> some View {
        let all = play.conceptPart?.sortedSteps ?? []
        let pinned = mark.step.flatMap { $0 >= 0 && $0 < all.count ? $0 : nil }
        let step = pinned.map { all[$0] } ?? all.first
        return VStack(alignment: .leading, spacing: 8) {
            TodayHeading(pinned != nil ? tr("Pinned Play", "固定的战术") : edited ? tr("Working On", "正在做的战术") : tr("Last Studied", "最近看过"))
            Button { open(play.planRef.key) } label: {
                HStack(alignment: .top, spacing: 16) {
                    JournalPlayThumbnail(diagram: step?.diagram, court: play.court, width: 200, height: play.court == .full ? 150 : 170)
                    VStack(alignment: .leading, spacing: 6) {
                        if let pinned {
                            Label(tr("Step \(pinned + 1) of \(all.count)", "第 \(pinned + 1)/\(all.count) 步"), systemImage: "pin.fill")
                                .font(.caption.weight(.semibold)).foregroundStyle(Color.accentColor)
                        } else {
                            Text(mark.date, format: .relative(presentation: .named)).font(.caption).foregroundStyle(.secondary)
                        }
                        Text(play.name).font(.title3.weight(.semibold)).lineLimit(2)
                        Text(jp(play.category.label)).foregroundStyle(.secondary)
                        Text(counts(play, steps: all.count)).font(.callout).foregroundStyle(.secondary)
                        if let usedIn = usedIn(play) {
                            Label(usedIn, systemImage: "calendar").font(.callout).foregroundStyle(.secondary)
                        }
                    }
                    Spacer(minLength: 0)
                }
                .padding(12)
                .background(Color.secondary.opacity(0.08), in: RoundedRectangle(cornerRadius: 12))
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(tr("Open the play", "打开战术"))
            .accessibilityIdentifier("home.play")
        }
    }

    private func counts(_ play: JournalPlay, steps: Int) -> String {
        var parts = [tr("\(steps) steps", "\(steps) 步")]
        let w = play.parts(.wrinkle).count, v = play.parts(.variation).count
        if w > 0 { parts.append(tr("\(w) wrinkles", "\(w) 个变化")) }
        if v > 0 { parts.append(tr("\(v) variations", "\(v) 个变体")) }
        return parts.joined(separator: " · ")
    }

    /// "In 2 upcoming plans · Kuxun runs it".
    private func usedIn(_ play: JournalPlay) -> String? {
        let key = play.planRef.key
        let upcoming = data.sessionEvents.filter { s in
            s.startTime > .now && !SessionLifecycle.didNotHappen(s) && s.curriculum.plays.contains { play.isNamed(by: $0) || $0.key == key }
        }.count
        let teams = data.teams.filter { $0.playbook.allPlays.contains { $0.ref.key == key } }.map(\.name)
        var parts: [String] = []
        if upcoming > 0 { parts.append(tr(upcoming == 1 ? "In 1 upcoming plan" : "In \(upcoming) upcoming plans", "在 \(upcoming) 节即将到来的课程计划里")) }
        if !teams.isEmpty {
            let list = teams.prefix(2).joined(separator: ", ")
            parts.append(tr("\(list) \(teams.count == 1 ? "runs" : "run") it", "\(list) 在用"))
        }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }
}
