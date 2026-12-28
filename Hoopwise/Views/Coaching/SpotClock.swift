import SwiftUI
import AudioToolbox
import Combine

/// ONE CLOCK PER SPOT for a drill scored on the clock (20 Nov 2026; a view of
/// its own since 11 Dec 2026, shared by the table and the court). ‹ the spot ›,
/// the time large, play / pause, a buzzer when it runs out — then the button
/// becomes Log, which opens the pad on that spot.
struct SpotClock: View {
    @Binding var spot: Int
    let seconds: Int
    let spotCount: Int
    let spotName: (Int) -> String
    let onLog: (Int) -> Void

    @State private var remaining: Int?
    @State private var running = false
    @State private var buzz = 0
    private let tick = Timer.publish(every: 1, on: .main, in: .common).autoconnect()
    private var isChinese: Bool { LocalizationManager.shared.currentLanguage == .chinese }

    var body: some View {
        let left = remaining ?? seconds
        HStack(spacing: 12) {
            if spotCount > 1 {
                Button { move(-1) } label: { Image(systemName: "chevron.left").frame(width: 28, height: 28) }
                    .disabled(spot == 0 || running)
                VStack(alignment: .leading, spacing: 1) {
                    Text(isChinese ? "第 \(spot + 1)/\(spotCount) 点" : "SPOT \(spot + 1) OF \(spotCount)")
                        .font(.caption2.weight(.bold)).foregroundStyle(.secondary)
                    Text(spotName(spot)).font(.subheadline.weight(.semibold)).lineLimit(1)
                }
                Button { move(1) } label: { Image(systemName: "chevron.right").frame(width: 28, height: 28) }
                    .disabled(spot >= spotCount - 1 || running)
            }
            Spacer(minLength: 6)
            Text(String(format: "%d:%02d", left / 60, left % 60))
                .font(.system(size: 30, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(left == 0 ? .red : (left <= 5 && running ? .orange : .primary))
                .contentTransition(.numericText(countsDown: true))
                .animation(.snappy, value: left)
            if remaining != nil && !running {
                Button { remaining = nil } label: {
                    Image(systemName: "arrow.counterclockwise").font(.subheadline.weight(.semibold))
                        .frame(width: 36, height: 36)
                        .background(Circle().fill(Color(.tertiarySystemFill)))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(isChinese ? "重置" : "Reset")
            }
            Button {
                if left == 0 { onLog(spot) } else {
                    if remaining == nil { remaining = seconds }
                    running.toggle()
                }
            } label: {
                Image(systemName: left == 0 ? "square.and.pencil" : (running ? "pause.fill" : "play.fill"))
                    .font(.system(size: 17, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 44, height: 44)
                    .background(Circle().fill(left == 0 || running ? Color.orange : Color.green))
                    .contentTransition(.symbolEffect(.replace))
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("shooting.clock")
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color(.tertiarySystemFill).opacity(0.6)))
        .onReceive(tick) { _ in
            guard running, let r = remaining else { return }
            if r <= 1 {
                remaining = 0; running = false; buzz += 1
                AudioServicesPlayAlertSound(SystemSoundID(1005))
            } else {
                remaining = r - 1
            }
        }
        .onChange(of: seconds) { remaining = nil; running = false }
        .sensoryFeedback(.warning, trigger: buzz)
    }

    private func move(_ d: Int) {
        spot = min(max(0, spot + d), spotCount - 1)
        remaining = nil
        running = false
    }
}

/// The two buttons at a tracked drill's top right (11 Dec 2026, Luther: the
/// setup's "Change" moved beside Log): Setup — what it is scored on, opens
/// the setup sheet, gone once results exist — and Log.
struct ShootingHeaderButtons: View {
    let canSetUp: Bool
    let canLog: Bool
    let logTitle: String
    let onSetup: () -> Void
    let onLog: () -> Void
    private var isChinese: Bool { LocalizationManager.shared.currentLanguage == .chinese }

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) { actions }.fixedSize()
            VStack(alignment: .leading, spacing: 8) { actions }
        }
    }

    @ViewBuilder private var actions: some View {
        if canSetUp {
            Button(action: onSetup) {
                Label(isChinese ? "设置" : "Setup", systemImage: "slider.horizontal.3")
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1).fixedSize()
            }
            .buttonStyle(.bordered)
            .buttonBorderShape(.capsule)
            .tint(.orange)
            .accessibilityIdentifier("shooting.setup")
        }
        if canLog {
            Button(action: onLog) {
                Label(logTitle, systemImage: "square.and.pencil")
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1).fixedSize()
            }
            .buttonStyle(.borderedProminent)
            .buttonBorderShape(.capsule)
            .tint(.orange)
            .accessibilityIdentifier("shooting.log")
        }
    }
}

/// Keep the disclosure with the drill name when the actions need another line.
struct ShootingDrillHeader: View {
    let symbol: String
    let title: String
    let summary: String
    let station: Bool
    @Binding var expanded: Bool
    let buttons: ShootingHeaderButtons

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 10) {
                heading.fixedSize(horizontal: true, vertical: false)
                Spacer(minLength: 6)
                buttons.fixedSize()
                foldButton
            }
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    heading
                    Spacer(minLength: 0)
                    foldButton
                }
                if buttons.canSetUp || buttons.canLog { buttons }
            }
        }
    }

    private var heading: some View {
        HStack(spacing: 10) {
            Image(systemName: symbol)
                .font(.title3.weight(.semibold))
                .foregroundStyle(.orange)
                .frame(width: 34, height: 34)
                .background(Circle().fill(Color.orange.opacity(0.14)))
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.headline)
                Text(summary)
                    .font(.subheadline).foregroundStyle(.secondary)
                    .accessibilityIdentifier("shooting.summary")
            }
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    @ViewBuilder private var foldButton: some View {
        if !station {
            let zh = LocalizationManager.shared.currentLanguage == .chinese
            Button {
                withAnimation(.snappy) { expanded.toggle() }
            } label: {
                Image(systemName: "chevron.down")
                    .font(.footnote.weight(.bold))
                    .rotationEffect(.degrees(expanded ? 0 : -90))
                    .frame(width: 30, height: 30)
                    .background(Circle().fill(Color(.tertiarySystemFill)))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(expanded ? (zh ? "收起" : "Fold") : (zh ? "展开" : "Unfold"))
        }
    }
}
