import SwiftUI

struct BadgeDetail: View {
    let badge: RackBadge
    let tier: BadgeTier?
    private var unlocked: Bool { tier != nil }
    let stamp: BadgeStamp?
    let partner: String?
    let progress: [String: Double]
    let zh: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var rest = 0.0
    @GestureState private var drag = 0.0
    @State private var ready = false
    @State private var feedback = 0

    private var back: Bool { cos(rest * .pi / 180) < 0 }
    private var date: String {
        guard let stamp else { return zh ? "未记录日期" : "Date unavailable" }
        return stamp.date.formatted(.dateTime.locale(Locale(identifier: zh ? "zh_CN" : "en_US")).year().month(.abbreviated).day())
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                Text((tier?.title(zh) ?? (zh ? "未解锁" : "Locked")).uppercased())
                    .font(.caption.bold()).tracking(1.4).foregroundStyle(tier?.metal ?? .secondary)
                coin
                    .frame(maxWidth: 275)
                    .padding(.vertical, 6)
                Button(action: flip) {
                    Label(back ? (zh ? "查看正面" : "Show front") : (zh ? "翻转徽章" : "Flip badge"),
                          systemImage: "arrow.triangle.2.circlepath")
                        .font(.subheadline.weight(.semibold))
                        .padding(.horizontal, 14).frame(minHeight: 44)
                        .background(.thinMaterial, in: Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("badge.flip")
                if !reduceMotion {
                    Text(zh ? "轻点翻面，左右滑动旋转" : "Tap to flip or swipe to spin")
                        .font(.caption).foregroundStyle(.secondary)
                }
                VStack(spacing: 5) {
                    Text(badge.title(zh)).font(.largeTitle.bold())
                    if let name = badge.animal(zh) {
                        Text(name).font(.title3.weight(.medium)).foregroundStyle(.secondary)
                    }
                }
                if let role = badge.role {
                    Text(role.why(chinese: zh)).font(.body)
                }
                if let partner, let given = stamp?.given, let received = stamp?.received {
                    Text(zh ? "与\(partner)配合，送出 \(given) 次助攻，接到 \(received) 次助攻。"
                            : "With \(partner) · \(given) assists given, \(received) received")
                        .font(.headline)
                }
                VStack(spacing: 10) {
                    ForEach(BadgeTier.allCases, id: \.self) { level in
                        milestoneRow(level)
                        if level != .legendary { Divider() }
                    }
                    if let role = badge.role, role != .allRounder {
                        Text(zh ? "青铜徽章也可通过达到目标的 75% 且在至少三人的班级中独占第一解锁。比赛数据至少需三场已结束的比赛。"
                                : "For Bronze, you can also reach 75% of the target and lead at least two classmates outright. Game stats count after three completed games.")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
                .frame(maxWidth: .infinity).padding(16)
                .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 18))
            }
            .multilineTextAlignment(.center)
            .frame(maxWidth: 430)
            .padding(22)
            .frame(maxWidth: .infinity)
        }
        .background(RadialGradient(colors: [(tier?.metal ?? .gray).opacity(0.12), .clear],
                                   center: UnitPoint(x: 0.5, y: 0.27), startRadius: 20, endRadius: 310)
            .background(Color(white: 0.09)))
        .navigationTitle(badge.title(zh))
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .sensoryFeedback(.selection, trigger: feedback)
        .onAppear {
            guard !ready else { return }
            withAnimation(reduceMotion ? nil : .spring(duration: 0.65, bounce: 0.25)) { ready = true }
        }
    }

    private func milestoneRow(_ level: BadgeTier) -> some View {
        let current = tier?.rawValue ?? -1
        let earned = level.rawValue <= current
        let next = level.rawValue == current + 1
        return HStack(alignment: .top, spacing: 12) {
            Image(systemName: earned ? "checkmark.seal.fill" : next ? "scope" : "lock.fill")
                .foregroundStyle(level.metal).frame(width: 22)
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(level.title(zh)).foregroundStyle(level.metal)
                    Spacer()
                    if next { Text(zh ? "下一目标" : "Next").foregroundStyle(.secondary) }
                }
                .font(.subheadline.bold())
                Text(badge.milestone(level, zh)).font(.subheadline)
                    .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                if next {
                    ProgressView(value: progress[level.key(badge)] ?? 0)
                        .tint(level.metal).padding(.top, 4)
                }
            }
        }
        .padding(.vertical, 4)
    }

    private var coin: some View {
        GeometryReader { proxy in
            let size = proxy.size.width
            let degrees = reduceMotion ? rest : rest + drag + (ready ? 0 : -66)
            BadgeCoin(badge: badge, size: size, tier: tier, date: date, zh: zh, angle: degrees)
                .shadow(color: .black.opacity(0.45), radius: 16, y: 12)
                .overlay {
                    if unlocked && !reduceMotion {
                        // The rim catches the light just as a turn settles.
                        MedalGlint(trigger: feedback, tint: (tier?.metal ?? .gray))
                            .allowsHitTesting(false).accessibilityHidden(true)
                    }
                }
                .contentShape(Circle())
                .gesture(DragGesture(minimumDistance: 8, coordinateSpace: .global)
                    .updating($drag) { value, delta, _ in
                        delta = 180 * value.translation.width / max(1, size)
                    }
                    .onEnded { value in
                        let distance = value.translation.width
                        guard abs(distance) > abs(value.translation.height) else { return }
                        let predicted = value.predictedEndTranslation.width / max(1, size)
                        let turns = reduceMotion ? 1.0 : min(5, max(1, abs(predicted).rounded()))
                        turn((distance < 0 ? -1 : 1) * turns)
                    }
                    .exclusively(before: TapGesture().onEnded { flip() }))
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(badge.title(zh))
                .accessibilityValue(back ? (unlocked ? date : (zh ? "未解锁" : "Locked")) : (zh ? "正面" : "Front"))
                .accessibilityAddTraits(.isButton)
                .accessibilityAction { flip() }
                .accessibilityIdentifier("badge.coin")
        }
        .aspectRatio(1, contentMode: .fit)
    }

    private func flip() { turn(1) }

    private func turn(_ steps: Double) {
        feedback += 1
        let motion = Animation.spring(duration: 0.47 + abs(steps) * 0.09, bounce: 0.12)
        withAnimation(reduceMotion ? nil : motion) { rest += steps * 180 }
    }
}

/// Select the visible face from the interpolated angle on every frame.
/// A thin, dark edge remains visible at 90° and the reverse always reads upright.
struct BadgeCoin: View, Animatable {
    let badge: RackBadge
    let size: CGFloat
    let tier: BadgeTier?
    private var unlocked: Bool { tier != nil }
    let date: String
    let zh: Bool
    var angle: Double
    nonisolated var animatableData: Double {
        get { angle }
        set { angle = newValue }
    }

    var body: some View {
        let radians = angle * .pi / 180
        let reverse = cos(radians) < 0
        let shift = sin(radians)
        let tint = tier?.metal ?? Color(white: 0.62)
        ZStack {
            Capsule()
                .fill(LinearGradient(colors: [.gray, tint, .gray, .black], startPoint: .top, endPoint: .bottom))
                .frame(width: size * 0.055 * abs(shift), height: size * 0.99)
            ZStack {
                Circle().fill(tint)
                Circle().fill(LinearGradient(colors: [.white.opacity(0.35), .clear, .black.opacity(0.15)],
                                             startPoint: .topLeading, endPoint: .bottomTrailing))
                Circle().strokeBorder(AngularGradient(colors: [.gray, .white, .black.opacity(0.45), .white, .gray],
                                                       center: .center, angle: .degrees(angle)), lineWidth: size * 0.022)
                Circle().strokeBorder(.black.opacity(0.23), lineWidth: 1.1).padding(size * 0.038)
                Circle().strokeBorder(.black.opacity(0.32),
                                      style: StrokeStyle(lineWidth: size * 0.018, dash: [1.2, size * 0.021]))
                    .padding(size * 0.055)
                if reverse {
                    reverseFace
                } else {
                    BadgeGlyph(badge: badge).padding(size * 0.135)
                }
                LinearGradient(colors: [.clear, .white.opacity(0.55), .clear],
                               startPoint: .leading, endPoint: .trailing)
                    .frame(width: size * 0.28, height: size * 1.6)
                    .rotationEffect(.degrees(24))
                    .offset(x: size * (0.64 * cos(radians) - 0.32 * shift))
                    .opacity(0.25 + 0.75 * abs(shift))
                    .frame(width: size, height: size).clipShape(Circle())
            }
            .frame(width: size, height: size)
            .rotation3DEffect(.degrees(angle + (reverse ? 180 : 0)), axis: (0, 1, 0), perspective: 0.32)
            .offset(x: shift * size * (reverse ? -0.024 : 0.024))
        }
        .frame(width: size, height: size)
    }

    private var reverseFace: some View {
        VStack(spacing: size * 0.033) {
            Text("HOOPWISE").font(.system(size: size * 0.044, weight: .bold)).tracking(2)
            Image(systemName: unlocked ? "checkmark.seal.fill" : "lock.fill")
                .font(.system(size: size * 0.118))
            Text(unlocked ? (zh ? "获得日期" : "EARNED") : (zh ? "未解锁" : "LOCKED"))
                .font(.system(size: size * 0.043, weight: .bold)).tracking(1.8)
            Text(unlocked ? date : badge.title(zh))
                .font(.system(size: size * 0.085, weight: .bold, design: .rounded))
                .lineLimit(1).minimumScaleFactor(0.55)
            Capsule().frame(width: size * 0.17, height: 1)
            Text(unlocked ? badge.title(zh) : badge.group.title(zh))
                .font(.system(size: size * 0.054, weight: .medium)).lineLimit(1).minimumScaleFactor(0.65)
        }
        .foregroundStyle(Color(white: 0.12))
        .frame(width: size * 0.7)
    }
}

private struct MedalGlint: View {
    let trigger: Int
    let tint: Color

    var body: some View {
        Color.clear
            .keyframeAnimator(initialValue: 0.0, trigger: trigger) { view, phase in
                view.overlay {
                    GeometryReader { geo in
                        let radius = geo.size.width / 2
                        let burst = max(0, sin(Double.pi * phase))
                        ForEach(0..<12, id: \.self) { i in
                            Capsule().fill(tint)
                                .frame(width: 2, height: (i.isMultiple(of: 3) ? 16 : 8) * burst)
                                .offset(y: -radius - 2 - 21 * phase)
                                .rotationEffect(.degrees(Double(i) * 30 + 12))
                                .position(x: radius, y: radius)
                        }
                        .opacity(burst)
                    }
                }
            } keyframes: { _ in
                LinearKeyframe(0, duration: 0.4)
                LinearKeyframe(1, duration: 0.46)
            }
    }
}
