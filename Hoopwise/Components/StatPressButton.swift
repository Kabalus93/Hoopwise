import SwiftUI

// MARK: - One touch, one action
//
// Live-game stat buttons: TAP adds the stat, HOLD removes one. They used to be
// a `Button` with a `simultaneousGesture(LongPressGesture)`: the hold removed
// the stat at 0.5s and lifting the finger then fired the Button's own tap, so
// the stat came straight back (October 2026, field report). The gate below is
// the rule — a touch that removed can never also add — and the view feeds it
// from exclusive tap / long-press recognisers.

/// Decides what a touch on a stat button does. Pure, so it can be tested.
struct StatPressGate {
    /// How long a touch must be held to remove instead of add.
    static let holdDuration: TimeInterval = 0.5
    /// A tap this soon after a removal is the same touch being lifted.
    static let releaseWindow: TimeInterval = 0.6

    private(set) var lastRemoval: Date?

    /// The hold elapsed: remove one.
    mutating func hold(at now: Date) -> Bool {
        lastRemoval = now
        return true
    }

    /// The finger lifted as a tap: add — unless this touch already removed.
    func tap(at now: Date) -> Bool {
        guard let lastRemoval else { return true }
        return now.timeIntervalSince(lastRemoval) > Self.releaseWindow
    }
}

/// THE HIT LIGHTS UP (27 Nov 2026, Luther: "a visual cue, like the button I
/// hit lighting up — gentle and sophisticated light"). Each time `trigger`
/// changes the shape fills with its colour, gains a soft halo and a bright
/// edge, and lets them fade over half a second. Nothing moves; taps pass
/// through.
struct HitGlow: ViewModifier {
    let trigger: Int
    let color: Color
    var cornerRadius: CGFloat = 10
    @State private var glow = 0.0

    func body(content: Content) -> some View {
        content
            .overlay {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(color.opacity(0.30 * glow))
                    .overlay(
                        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                            .strokeBorder(Color.white.opacity(0.55 * glow), lineWidth: 1)
                    )
                    .allowsHitTesting(false)
            }
            .shadow(color: color.opacity(0.55 * glow), radius: 12 * glow)
            .onChange(of: trigger) { _, _ in
                var instant = Transaction()
                instant.disablesAnimations = true
                withTransaction(instant) { glow = 1 }
                withAnimation(.easeOut(duration: 0.55)) { glow = 0 }
            }
    }
}

extension View {
    func hitGlow(trigger: Int, color: Color, cornerRadius: CGFloat = 10) -> some View {
        modifier(HitGlow(trigger: trigger, color: color, cornerRadius: cornerRadius))
    }
}

/// A live-game stat button: tap = add, hold = remove one. Never both.
struct StatPressButton: View {
    let label: String
    let color: Color
    let add: () -> Void
    let remove: () -> Void
    /// Grow to the height the parent offers (the live panel's tall rows)
    /// instead of the 34pt strip button.
    var fillsHeight = false
    var font: Font = .caption.bold()
    /// SF Symbol shown above the label, so the action reads at a glance.
    var icon: String? = nil
    /// A DRAG that starts on the button (5 Dec 2026 — a steal dragged onto
    /// the player who lost the ball, as an assist is dragged onto the
    /// passer). `changed` and `ended` get where the finger went down and
    /// where it is, ON SCREEN; `ended` records the stat itself, so the tap
    /// never adds a second one. A touch that already removed one (a hold) is
    /// not also a drag.
    struct Drag {
        let changed: (_ from: CGPoint, _ to: CGPoint) -> Void
        let ended: (_ from: CGPoint, _ to: CGPoint) -> Void
    }
    var drag: Drag? = nil

    @State private var gate = StatPressGate()
    @State private var addTick = 0
    @State private var removeTick = 0
    private enum DragState { case idle, active, blocked }
    @State private var dragState = DragState.idle
    @State private var lastDragEnd: Date?

    private var dragGesture: some Gesture {
        DragGesture(minimumDistance: AssistDrop.dragThreshold, coordinateSpace: .global)
            .onChanged { value in
                guard let drag else { return }
                if dragState == .idle { dragState = gate.tap(at: Date()) ? .active : .blocked }
                guard dragState == .active else { return }
                drag.changed(value.startLocation, value.location)
            }
            .onEnded { value in
                let was = dragState
                dragState = .idle
                guard let drag, was == .active else { return }
                lastDragEnd = Date()
                addTick += 1
                drag.ended(value.startLocation, value.location)
            }
    }

    private func label(_ font: Font) -> some View {
        Text(label)
            .font(font)
            .lineLimit(1)
            .minimumScaleFactor(0.6)
    }

    var body: some View {
        // Icon and label keep clear of the edges at any size (Luther,
        // November 2026: STL and BLK's hands touched their borders): both
        // are sized from the button's own height, inside an inset.
        GeometryReader { proxy in
            let inner = proxy.size.height - 10
            SwiftUI.Group {
                // A narrow button (three in a row) keeps the word alone, or
                // the symbol over it when it is tall.
                if let icon, inner >= 40, proxy.size.width >= 28 {
                    // Tall: the symbol over the word.
                    VStack(spacing: max(2, inner * 0.06)) {
                        Image(systemName: icon)
                            .font(.system(size: min(fillsHeight ? 20 : 14, inner * 0.34), weight: .semibold))
                            .symbolRenderingMode(.hierarchical)
                        label(font)
                    }
                } else if let icon, inner >= 18, proxy.size.width >= 46 {
                    // Short: the symbol beside the word.
                    HStack(spacing: 4) {
                        Image(systemName: icon)
                            .font(.system(size: min(14, inner * 0.55), weight: .semibold))
                            .symbolRenderingMode(.hierarchical)
                        label(font)
                    }
                } else {
                    label(font)
                }
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
        }
            .padding(.horizontal, 6)
            .frame(maxWidth: .infinity, minHeight: 34, maxHeight: fillsHeight ? .infinity : 34)
            .foregroundStyle(color)
            .background(color.opacity(0.13), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .onTapGesture {
                guard gate.tap(at: Date()) else { return }
                // The lift that ends a drag is not a tap as well.
                if let lastDragEnd, Date().timeIntervalSince(lastDragEnd) < 0.4 { return }
                addTick += 1
                add()
            }
            .onLongPressGesture(minimumDuration: StatPressGate.holdDuration) {
                guard gate.hold(at: Date()) else { return }
                removeTick += 1
                remove()
            }
            .simultaneousGesture(dragGesture, including: drag == nil ? .subviews : .all)
            .hitGlow(trigger: addTick, color: color)
            // A firm, short tap in the hand for every stat added (it was the
            // lightest impact, easy to miss in a gym).
            .sensoryFeedback(.impact(flexibility: .solid, intensity: 0.9), trigger: addTick)
            .sensoryFeedback(.warning, trigger: removeTick)
            .accessibilityElement()
            .accessibilityLabel(label)
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { if gate.tap(at: Date()) { add() } }
            .accessibilityAction(named: "Remove one") { remove() }
    }
}
