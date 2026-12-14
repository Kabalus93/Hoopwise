import SwiftUI

// THE STEP PLAYER (LEDGER PLY-060–063, PLY-067): a part played step by step —
// the caption and "Step 2 of 4", the court as large as the space allows, the
// scrub bar through the WHOLE play (shared PlayScrubBar: the same clock as ▶),
// ‹ ▶ › and the step's words. Playback is the shared timeline
// (JournalPlayMath.frame, the simulated defense); dragging the bar holds the
// players at that moment and ▶ plays on from there. Space plays / pauses and
// ← → move between steps while the player is in front (the play's menu).

struct PlayPlayer: View {
    struct Step: Equatable {
        var diagram: JournalPlayDiagram
        var caption: String
        var text: String
    }

    let steps: [Step]
    let court: JournalCourtKind
    @Binding var index: Int
    var autoplay = false
    /// Shown before the caption ("Concept", the part's name).
    var title: String = ""
    @Binding var playing: Bool
    /// The step's words under the court (off where the page edits them beside it).
    var showsText = true

    @State private var stepStart = Date.now
    @State private var playback: Task<Void, Never>?
    @State private var playedIndex: Int?
    @State private var frozen: Double?
    @State private var scrubbedIndex: Int?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var current: Step? { steps.indices.contains(index) ? steps[index] : nil }
    private var durations: [Double] { steps.map { PlayScrub.duration($0.diagram) } }

    var body: some View {
        VStack(spacing: 12) {
            header
            court(for: current)
                .aspectRatio(JournalPlayCourt.aspectRatio(court), contentMode: .fit)
                .padding(8)
                .background(JPalette.courtTile, in: RoundedRectangle(cornerRadius: 12))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text(verbatim: current?.caption ?? ""))
                .accessibilityValue(Text(tr("Step \(index + 1) of \(steps.count)", "第 \(index + 1) 步，共 \(steps.count) 步")))
                .accessibilityAdjustableAction { direction in
                    switch direction {
                    case .increment: go(to: index + 1)
                    case .decrement: go(to: index - 1)
                    @unknown default: break
                    }
                }
                .accessibilityIdentifier("plays.court")
            scrubBar
            controls
            if showsText, let text = current?.text, !text.isEmpty {
                Text(verbatim: text)
                    .font(.body)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(12)
                    .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 10))
                    .id(index)
                    .accessibilityIdentifier("plays.stepText")
            }
        }
        .environment(\.playShowsAdvantage, true)
        .onAppear { if autoplay, !steps.isEmpty { play() } }
        .onDisappear(perform: stop)
        .onChange(of: index) { _, new in
            if playing, new != playedIndex { stop() }
            if new != scrubbedIndex { frozen = nil }
        }
        .onChange(of: playing) { _, now in
            if now, playback == nil { play() }
            if !now, playback != nil { stop() }
        }
        .onChange(of: steps) { _, list in
            if !list.indices.contains(index) { index = max(0, list.count - 1) }
        }
    }

    private var header: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            if !title.isEmpty {
                Text(title).font(.caption.weight(.semibold)).foregroundStyle(.secondary).textCase(.uppercase)
            }
            Text(verbatim: current?.caption ?? "").font(.headline)
            Spacer()
            Text(tr("Step \(index + 1) of \(steps.count)", "第 \(index + 1) 步 / 共 \(steps.count) 步"))
                .font(.subheadline).monospacedDigit().foregroundStyle(.secondary)
        }
    }

    @ViewBuilder
    private func court(for step: Step?) -> some View {
        if let step {
            if let frozen {
                JournalPlayDiagramView(diagram: step.diagram, court: court,
                                       frame: JournalPlayMath.frame(step.diagram, at: frozen, court: court))
            } else if playing, !reduceMotion {
                let diagram = step.diagram
                let length = PlayScrub.duration(diagram)
                TimelineView(.animation) { timeline in
                    let t = timeline.date.timeIntervalSince(stepStart) / length
                    JournalPlayDiagramView(diagram: diagram, court: court,
                                           frame: JournalPlayMath.frame(diagram, at: t, court: court))
                }
            } else {
                JournalPlayDiagramView(diagram: step.diagram, court: court)
            }
        } else {
            JournalPlayDiagramView(diagram: JournalPlayDiagram(), court: court)
        }
    }

    private var scrubBar: some View {
        let durations = durations
        return TimelineView(.animation(paused: !playing)) { timeline in
            PlayScrubBar(durations: durations, position: position(at: timeline.date, durations),
                         onScrub: { scrub(to: $0, durations) })
        }
        .frame(maxWidth: 720)
    }

    private var controls: some View {
        HStack(spacing: 14) {
            Button { go(to: index - 1) } label: { Image(systemName: "chevron.left").frame(width: 22) }
                .help(tr("Previous step", "上一步"))
                .disabled(index == 0)
                .accessibilityLabel(tr("Previous step", "上一步"))
            Button { playing ? stop() : play() } label: {
                Label(playing ? tr("Pause", "暂停") : tr("Play", "播放"), systemImage: playing ? "pause.fill" : "play.fill")
                    .frame(minWidth: 80)
            }
            .buttonStyle(.borderedProminent)
            .accessibilityIdentifier("plays.player.play")
            Button { go(to: index + 1) } label: { Image(systemName: "chevron.right").frame(width: 22) }
                .help(tr("Next step", "下一步"))
                .disabled(index >= steps.count - 1)
                .accessibilityLabel(tr("Next step", "下一步"))
        }
        .controlSize(.large)
    }

    // MARK: - Playback

    private func position(at date: Date, _ durations: [Double]) -> Double {
        let start = PlayScrub.start(of: index, durations)
        let d = durations.indices.contains(index) ? durations[index] : 0
        if let frozen { return start + min(1, max(0, frozen)) * d }
        if playing { return start + min(d, max(0, date.timeIntervalSince(stepStart))) }
        return start
    }

    private func scrub(to seconds: Double, _ durations: [Double]) {
        if playing { stop() }
        let (i, t) = PlayScrub.locate(seconds, durations)
        scrubbedIndex = i
        if i != index {
            var transaction = Transaction()
            transaction.disablesAnimations = true
            withTransaction(transaction) { index = i }
        }
        frozen = t
    }

    func go(to newIndex: Int) {
        stop()
        frozen = nil
        guard steps.indices.contains(newIndex) else { return }
        index = newIndex
    }

    /// From this step to the last; from the start when already at the end.
    private func play() {
        guard !steps.isEmpty else { return }
        playback?.cancel()
        var from = frozen ?? 0
        frozen = nil
        if index >= steps.count - 1, from >= 1 || from == 0, steps.count > 1 { setIndex(0); from = 0 }
        playing = true
        playedIndex = index
        playback = Task { @MainActor in
            while !Task.isCancelled, steps.indices.contains(index) {
                let length = PlayScrub.duration(steps[index].diagram)
                stepStart = Date.now.addingTimeInterval(-from * length)
                let hold = reduceMotion ? 2.4 : length * (1 - from) + 0.8
                from = 0
                try? await Task.sleep(for: .seconds(hold))
                guard !Task.isCancelled else { return }
                guard index < steps.count - 1 else { break }
                var transaction = Transaction()
                transaction.disablesAnimations = true
                withTransaction(transaction) { setIndex(index + 1) }
            }
            playback = nil
            playing = false
        }
    }

    private func setIndex(_ new: Int) {
        playedIndex = new
        index = new
    }

    private func stop() {
        playback?.cancel()
        playback = nil
        if playing { playing = false }
    }
}

extension PlayPlayer.Step {
    init(_ step: JournalPlayStep) {
        self.init(diagram: step.diagram, caption: step.caption, text: step.text)
    }
}
