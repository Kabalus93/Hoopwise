import SwiftUI
import Metal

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

/// SwiftUI owns the gesture and spring. The renderer only consumes its angle.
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

    @State private var studio: CoinStudio?
    private static let hasGPU = MTLCreateSystemDefaultDevice() != nil
    private static let cache: NSCache<NSString, CoinDies> = {
        let cache = NSCache<NSString, CoinDies>()
        cache.totalCostLimit = 28 * 1024 * 1024
        return cache
    }()

    private var key: String { "\(badge.rawValue)|\(tier?.rawValue ?? -1)|\(zh)|\(date)" }

    var body: some View {
        Group {
            if let studio {
                CoinStage(studio: studio, angle: angle)
                    .allowsHitTesting(false)
            } else {
                placeholder
            }
        }
        .frame(width: size, height: size)
        .task(id: key) { await prepare() }
    }

    private func prepare() async {
        studio = nil
        guard Self.hasGPU else { return }
        let cacheKey = key as NSString
        if let dies = Self.cache.object(forKey: cacheKey) {
            studio = CoinStudio(front: dies.front, back: dies.back, tier: tier)
            return
        }
        guard let front = mask(reverse: false), let back = mask(reverse: true) else { return }
        let metal = tier, design = badge
        let work = Task.detached(priority: .userInitiated) { () -> CoinDies? in
            async let frontMaps = CoinFinish.strike(front, badge: design, tier: metal, reverse: false)
            async let backMaps = CoinFinish.strike(back, badge: design, tier: metal, reverse: true)
            _ = CoinFinish.environment
            guard let obverse = await frontMaps, let reverse = await backMaps else { return nil }
            return CoinDies(front: obverse, back: reverse)
        }
        let dies = await withTaskCancellationHandler { await work.value } onCancel: { work.cancel() }
        guard let dies, !Task.isCancelled else { return }
        Self.cache.setObject(dies, forKey: cacheKey, cost: CoinFinish.side * CoinFinish.side * 18)
        studio = CoinStudio(front: dies.front, back: dies.back, tier: tier)
    }

    /// Render once at a fixed resolution, preserving the asset silhouettes and
    /// the exact typography of the current language, including undated awards.
    func mask(reverse: Bool) -> CGImage? {
        let renderer = ImageRenderer(content: artwork(reverse: reverse, width: 256)
            .frame(width: 256, height: 256)
            .environment(\.colorScheme, .light))
        renderer.scale = CGFloat(CoinFinish.side) / 256
        return renderer.cgImage
    }

    @ViewBuilder
    private func artwork(reverse: Bool, width size: CGFloat) -> some View {
        if !reverse {
            BadgeGlyph(badge: badge).padding(size * 0.113)
        } else {
            VStack(spacing: size * 0.033) {
                Text("HOOPSIDIAN").font(.system(size: size * 0.044, weight: .bold)).tracking(2)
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
            .frame(width: size * 0.74)
        }
    }

    // Also keeps the content legible in previews without a Metal device.
    private var placeholder: some View {
        let radians = angle * .pi / 180
        let reverse = cos(radians) < 0
        let tint = tier?.metal ?? .gray
        return ZStack {
            Capsule().fill(tint.gradient)
                .frame(width: size * 0.07 * abs(sin(radians)), height: size * 0.97)
            Circle().fill(tint.gradient)
                .overlay(Circle().strokeBorder(.white.opacity(0.4), lineWidth: size * 0.016))
                .overlay(Circle().strokeBorder(.black.opacity(0.25), lineWidth: size * 0.009).padding(size * 0.038))
                .overlay {
                    artwork(reverse: reverse, width: size)
                        .frame(width: size, height: size)
                        .shadow(color: .white.opacity(0.8), radius: 0.5, y: 1)
                        .opacity(0.65)
                }
                .rotation3DEffect(.degrees(angle + (reverse ? 180 : 0)), axis: (0, 1, 0), perspective: 0.15)
        }
        .scaleEffect(0.97)
    }
}

private nonisolated final class CoinDies: Sendable {
    let front: CoinFinish
    let back: CoinFinish

    init(front: CoinFinish, back: CoinFinish) {
        self.front = front
        self.back = back
    }
}
