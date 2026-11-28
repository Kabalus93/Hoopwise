import SwiftUI

/// The first-launch tour (November 2026, App Store prep): six steps on the
/// six things a new coach trips over, after the splash and before the name
/// step. Skippable at any step; shown once (WelcomeTourGate); replayable from
/// Settings → About.
///
/// It is the splash's blue with the app's court drawn over it, and each step
/// shows a small DRAWING of the control it talks about — drawn in code, never
/// a screenshot, so it follows the language and cannot go stale as a picture.
/// Nothing here reads or writes the coach's data.
struct WelcomeTourView: View {
    /// Finished or skipped.
    var onFinish: () -> Void

    @ObservedObject private var localization = LocalizationManager.shared
    @State private var step: WelcomeTourStep = .programs

    /// The splash's blue (SAMApp.splashView), so the tour continues from it.
    static let blue = Color(red: 30 / 255, green: 58 / 255, blue: 138 / 255)

    private var zh: Bool { localization.currentLanguage == .chinese }
    private var isLast: Bool { step == WelcomeTourStep.allCases.last }

    var body: some View {
        GeometryReader { geo in
            VStack(spacing: 0) {
                topBar
                TabView(selection: $step) {
                    ForEach(WelcomeTourStep.allCases) { item in
                        page(item, height: geo.size.height)
                            .tag(item)
                    }
                }
                .tabViewStyle(.page(indexDisplayMode: .never))
                bottomBar
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background {
            ZStack {
                if FilmRoom.isOn {
                    // The Mac has no court behind anything: a wash on the glass.
                    Self.blue.opacity(0.5)
                    CardCourtBackground(color: Self.blue, style: .fullCourt)
                } else {
                    Self.blue
                    LinearGradient(colors: [Self.blue, Self.blue.opacity(0.75), .black.opacity(0.55)],
                                   startPoint: .topLeading, endPoint: .bottomTrailing)
                    // Fainter than a card header's court: words sit over it.
                    CourtArtwork(style: .fullCourt, lineOpacity: 0.09)
                }
            }
            .ignoresSafeArea()
        }
        // White type on the blue whatever the app's theme is.
        .environment(\.colorScheme, .dark)
    }

    // MARK: Bars

    private var topBar: some View {
        HStack {
            languageSwitch
            Spacer()
            Button(zh ? "跳过" : "Skip") { onFinish() }
                .font(.body.weight(.medium))
                .foregroundStyle(.white.opacity(0.85))
                .padding(.horizontal, 14)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
                .opacity(isLast ? 0 : 1)
                .disabled(isLast)
                .accessibilityIdentifier("tour.skip")
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
    }

    /// English | 中文, here because the app opens in English on a new
    /// install and a Chinese-speaking coach should not have to find Settings
    /// first. Writes the app's own language setting.
    private var languageSwitch: some View {
        HStack(spacing: 0) {
            languageButton("English", .english)
            languageButton("中文", .chinese)
        }
        .padding(3)
        .background(.white.opacity(0.14), in: Capsule())
    }

    private func languageButton(_ label: String, _ language: AppLanguage) -> some View {
        let on = (language == .chinese) == zh
        return Button {
            localization.setLanguage(language)
        } label: {
            Text(label)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(on ? Self.blue : .white)
                .padding(.horizontal, 14)
                .frame(minHeight: 34)
                .background(on ? Color.white : .clear, in: Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
        .accessibilityIdentifier("tour.language.\(language.rawValue)")
    }

    private var bottomBar: some View {
        VStack(spacing: 18) {
            HStack(spacing: 7) {
                ForEach(WelcomeTourStep.allCases) { item in
                    Capsule()
                        .fill(.white.opacity(item == step ? 1 : 0.3))
                        .frame(width: item == step ? 22 : 7, height: 7)
                }
            }
            .accessibilityElement()
            .accessibilityLabel(zh
                ? "第 \(step.rawValue + 1) 步，共 \(WelcomeTourStep.allCases.count) 步"
                : "Step \(step.rawValue + 1) of \(WelcomeTourStep.allCases.count)")

            HStack(spacing: 12) {
                if step.rawValue > 0 {
                    Button {
                        move(-1)
                    } label: {
                        Text(zh ? "上一步" : "Back")
                            .font(.body.weight(.semibold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 22)
                            .frame(minHeight: 52)
                            .background(.white.opacity(0.14), in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("tour.back")
                }
                Button {
                    if isLast { onFinish() } else { move(1) }
                } label: {
                    Text(isLast ? (zh ? "开始使用" : "Get Started") : (zh ? "下一步" : "Next"))
                        .font(.body.weight(.bold))
                        .foregroundStyle(Self.blue)
                        .frame(maxWidth: .infinity, minHeight: 52)
                        .background(.white, in: Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("tour.next")
            }
            .frame(maxWidth: 460)
        }
        .padding(.horizontal, 24)
        .padding(.top, 8)
        .padding(.bottom, 20)
        .animation(.snappy(duration: 0.25), value: step)
    }

    private func move(_ by: Int) {
        guard let next = WelcomeTourStep(rawValue: step.rawValue + by) else { return }
        withAnimation(.snappy(duration: 0.3)) { step = next }
    }

    // MARK: A step

    private func page(_ item: WelcomeTourStep, height: CGFloat) -> some View {
        ScrollView {
            VStack(spacing: 0) {
                WelcomeTourExhibit(step: item, chinese: zh)
                    .frame(maxWidth: 440)
                    .frame(height: min(300, max(210, height * 0.36)))
                    .padding(.top, 12)
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 10) {
                    Text(item.place(chinese: zh))
                        .font(.caption.weight(.bold))
                        .tracking(zh ? 1 : 1.6)
                        .foregroundStyle(.white.opacity(0.62))
                    Text(item.title(chinese: zh))
                        .font(.system(.title, design: .rounded, weight: .bold))
                        .foregroundStyle(.white)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(item.body(chinese: zh))
                        .font(.body)
                        .lineSpacing(zh ? 5 : 3)
                        .foregroundStyle(.white.opacity(0.86))
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: 440, alignment: .leading)
                .padding(.top, 26)
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("tour.step.\(item.rawValue + 1)")
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 12)
            .frame(maxWidth: .infinity)
        }
        .scrollBounceBehavior(.basedOnSize)
    }
}

// MARK: - The drawings

/// One step's drawing: a miniature of the real control on a pane of the
/// hero's glass. Sample names are invented.
private struct WelcomeTourExhibit: View {
    let step: WelcomeTourStep
    let chinese: Bool

    var body: some View {
        Group {
            switch step {
            case .programs: programs
            case .rollCall: rollCall
            case .plan: plan
            case .games: games
            case .athletes: athletes
            case .library: library
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.white.opacity(0.10), in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .strokeBorder(.white.opacity(0.18), lineWidth: 1)
        }
    }

    private func t(_ en: String, _ zh: String) -> String { chinese ? zh : en }

    // 1 — a program, its phases, its classes.
    private var programs: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                Text("U10")
                    .font(.system(.headline, design: .rounded, weight: .heavy))
                    .foregroundStyle(WelcomeTourView.blue)
                    .frame(width: 46, height: 46)
                    .background(.white, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                VStack(alignment: .leading, spacing: 2) {
                    Text(t("U10 Development", "U10 提高班"))
                        .font(.headline)
                    Text(t("Tue · Thu  17:00 · 8 athletes", "周二 · 周四  17:00 · 8 名学员"))
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.7))
                }
            }
            HStack(spacing: 6) {
                phase(t("Foundations", "打基础"), on: true)
                phase(t("Skills", "练技术"), on: false)
                phase(t("Game play", "打比赛"), on: false)
            }
            VStack(spacing: 8) {
                classRow(t("Today 17:00", "今天 17:00"), t("Session 3 of 8", "第 3 节 / 共 8 节"),
                         status: t("Live", "进行中"), live: true)
                classRow(t("Thu 17:00", "周四 17:00"), t("Session 4 of 8", "第 4 节 / 共 8 节"),
                         status: t("Scheduled", "已排课"), live: false)
            }
        }
        .foregroundStyle(.white)
    }

    private func phase(_ name: String, on: Bool) -> some View {
        Text(name)
            .font(.caption.weight(.semibold))
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .padding(.horizontal, 10)
            .frame(maxWidth: .infinity, minHeight: 28)
            .foregroundStyle(on ? WelcomeTourView.blue : .white.opacity(0.8))
            .background(on ? Color.white : .white.opacity(0.12), in: Capsule())
    }

    private func classRow(_ when: String, _ name: String, status: String, live: Bool) -> some View {
        HStack(spacing: 10) {
            RoundedRectangle(cornerRadius: 2)
                .fill(live ? AppTheme.successColor : .white.opacity(0.4))
                .frame(width: 4, height: 30)
            VStack(alignment: .leading, spacing: 1) {
                Text(when).font(.subheadline.weight(.semibold))
                Text(name).font(.caption).foregroundStyle(.white.opacity(0.7))
            }
            Spacer(minLength: 4)
            Text(status)
                .font(.caption2.weight(.bold))
                .padding(.horizontal, 8)
                .frame(minHeight: 22)
                .foregroundStyle(live ? .black : .white)
                .background(live ? AppTheme.successColor : .white.opacity(0.16), in: Capsule())
        }
        .padding(.horizontal, 12)
        .frame(minHeight: 46)
        .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    // 2 — the three-position attendance control.
    private var rollCall: some View {
        VStack(spacing: 10) {
            markRow(t("Maya", "陈悦"), mark: 2, caption: t("Present · uses 1 session", "出席 · 扣除 1 课时"))
            markRow(t("Leo", "李昂"), mark: 0, caption: t("Excused · no session used", "请假 · 不扣课时"))
            markRow(t("Sofia", "王可"), mark: 1, caption: t("Not marked · absent later", "未记录 · 课后按缺席计"))
        }
        .foregroundStyle(.white)
    }

    private func markRow(_ name: String, mark: Int, caption: String) -> some View {
        HStack(spacing: 10) {
            Text(String(name.prefix(1)))
                .font(.subheadline.weight(.bold))
                .frame(width: 36, height: 36)
                .background(.white.opacity(0.18), in: Circle())
            VStack(alignment: .leading, spacing: 1) {
                Text(name).font(.subheadline.weight(.semibold))
                Text(caption)
                    .font(.caption2)
                    .foregroundStyle(.white.opacity(0.7))
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
            Spacer(minLength: 4)
            HStack(spacing: 0) {
                segment("clock", on: mark == 0)
                segment("minus", on: mark == 1)
                segment("checkmark", on: mark == 2)
            }
            .padding(2)
            .background(.white.opacity(0.14), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
        }
        .padding(.horizontal, 12)
        .frame(maxHeight: .infinity)
        .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private func segment(_ symbol: String, on: Bool) -> some View {
        Image(systemName: symbol)
            .font(.caption.weight(.bold))
            .foregroundStyle(on ? WelcomeTourView.blue : .white.opacity(0.7))
            .frame(width: 34, height: 28)
            .background(on ? Color.white : .clear, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
    }

    // 3 — the plan and its octagon.
    private var plan: some View {
        HStack(spacing: 8) {
            VStack(spacing: 4) {
                // Unlabelled: with its corner words the shape came out thumb-sized.
                AttributeOctagon(
                    values: [.ballHandling: 0.9, .passing: 0.55, .shooting: 0.35, .finishing: 0.7,
                             .playmaking: 0.3, .gameIQ: 0.45, .defense: 0.2, .footwork: 0.6],
                    tint: .white, showLabels: false)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                Text(t("What this class trains", "这节课练到的技能"))
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.white.opacity(0.7))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 6) {
                    Image(systemName: "wand.and.stars")
                    Text(t("Generate Plan", "自动生成计划"))
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
                .font(.caption.weight(.bold))
                .foregroundStyle(WelcomeTourView.blue)
                .padding(.horizontal, 10)
                .frame(minHeight: 30)
                .background(.white, in: Capsule())
                planBlock(t("Warm-up", "热身"), t("10 min", "10 分钟"), rows: 2)
                planBlock(t("Skills", "技术"), t("25 min", "25 分钟"), rows: 3)
            }
            .frame(width: 136)
        }
        .foregroundStyle(.white)
    }

    private func planBlock(_ name: String, _ minutes: String, rows: Int) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(name).font(.caption.weight(.bold))
                Spacer()
                Text(minutes).font(.caption2).foregroundStyle(.white.opacity(0.7))
            }
            ForEach(0..<rows, id: \.self) { row in
                Capsule()
                    .fill(.white.opacity(0.28))
                    .frame(width: row.isMultiple(of: 2) ? 96 : 70, height: 6)
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    // 4 — a basket with its assist, and the stat buttons.
    private var games: some View {
        VStack(spacing: 10) {
            HStack(spacing: 6) {
                ForEach(["+1", "+2", "+3"], id: \.self) { value in
                    Text(value)
                        .font(.subheadline.weight(.bold))
                        .frame(maxWidth: .infinity, minHeight: 30)
                        .foregroundStyle(value == "+2" ? WelcomeTourView.blue : .white)
                        .background(value == "+2" ? Color.white : .white.opacity(0.12), in: Capsule())
                }
            }
            VStack(spacing: 8) {
                playerRow(t("Maya", "陈悦"), line: t("2 PTS", "2 分"), ring: false)
                playerRow(t("Leo", "李昂"), line: t("1 AST", "1 助攻"), ring: true)
            }
            .overlay { AssistArrow().allowsHitTesting(false) }
            HStack(spacing: 6) {
                stat("REB", t("Rebound", "篮板"), Color(hex: "#3D9BE9"))
                stat("STL", t("Steal", "抢断"), Color(hex: "#2FA58C"))
                stat("BLK", t("Block", "盖帽"), Color(hex: "#8E7CE0"))
            }
        }
        .foregroundStyle(.white)
    }

    private func playerRow(_ name: String, line: String, ring: Bool) -> some View {
        HStack(spacing: 10) {
            Text(String(name.prefix(1)))
                .font(.subheadline.weight(.bold))
                .frame(width: 34, height: 34)
                .background(.white.opacity(0.18), in: Circle())
            Text(name).font(.subheadline.weight(.semibold))
            Spacer()
            Text(line)
                .font(.caption.weight(.semibold).monospacedDigit())
                .foregroundStyle(.white.opacity(0.75))
        }
        .padding(.horizontal, 12)
        .frame(maxHeight: .infinity)
        .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay {
            if ring {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(.white.opacity(0.9), lineWidth: 2)
            }
        }
    }

    private func stat(_ code: String, _ name: String, _ color: Color) -> some View {
        Text(chinese ? name : code)
            .font(.caption.weight(.heavy))
            .frame(maxWidth: .infinity, minHeight: 34)
            .background(color.opacity(0.85), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    /// The live game's one red line with an arrowhead: from the scorer's row
    /// down onto the passer's.
    private struct AssistArrow: View {
        var body: some View {
            Canvas { context, size in
                let from = CGPoint(x: size.width * 0.50, y: size.height * 0.24)
                let to = CGPoint(x: size.width * 0.62, y: size.height * 0.76)
                let red = GraphicsContext.Shading.color(Color(hex: "#FF4757"))
                var line = Path()
                line.move(to: from)
                line.addLine(to: to)
                context.stroke(line, with: red, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                let angle = atan2(to.y - from.y, to.x - from.x)
                let length: CGFloat = 13, half: CGFloat = 6
                let back = CGPoint(x: to.x - cos(angle) * length, y: to.y - sin(angle) * length)
                var head = Path()
                head.move(to: CGPoint(x: to.x + cos(angle) * 3, y: to.y + sin(angle) * 3))
                head.addLine(to: CGPoint(x: back.x + sin(angle) * half, y: back.y - cos(angle) * half))
                head.addLine(to: CGPoint(x: back.x - sin(angle) * half, y: back.y + cos(angle) * half))
                head.closeSubpath()
                context.fill(head, with: red)
                context.fill(Path(ellipseIn: CGRect(x: from.x - 5, y: from.y - 5, width: 10, height: 10)), with: red)
            }
        }
    }

    // 5 — levels behind photos, ratings, prepaid sessions.
    private var athletes: some View {
        VStack(spacing: 12) {
            HStack(spacing: 0) {
                ForEach(SkillTier.allCases, id: \.rawValue) { tier in
                    VStack(spacing: 5) {
                        Image(systemName: "person.fill")
                            .font(.system(size: 20))
                            .foregroundStyle(.white)
                            .frame(width: 42, height: 42)
                            .background(Color(hex: tier.hex), in: Circle())
                        Text(tier.title(chinese: chinese))
                            .font(.system(size: 10, weight: .semibold))
                            .lineLimit(2)
                            .multilineTextAlignment(.center)
                            .minimumScaleFactor(0.8)
                            .foregroundStyle(.white.opacity(0.8))
                    }
                    .frame(maxWidth: .infinity, alignment: .top)
                }
            }
            VStack(spacing: 7) {
                rating(DrillAttribute.shooting.title(chinese: chinese), 7)
                rating(DrillAttribute.passing.title(chinese: chinese), 5)
                rating(DrillAttribute.defense.title(chinese: chinese), 4)
            }
            HStack(spacing: 8) {
                Image(systemName: "ticket.fill")
                Text(t("Prepaid sessions", "预付课时"))
                Spacer()
                Text(t("7 of 10 left", "剩 7 / 共 10"))
                    .fontWeight(.bold)
                    .monospacedDigit()
            }
            .font(.caption)
            .padding(.horizontal, 12)
            .frame(minHeight: 34)
            .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
        .foregroundStyle(.white)
    }

    private func rating(_ name: String, _ value: Int) -> some View {
        HStack(spacing: 10) {
            Text(name)
                .font(.caption.weight(.semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .frame(width: 92, alignment: .leading)
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(.white.opacity(0.16))
                    Capsule().fill(.white).frame(width: geo.size.width * CGFloat(value) / 10)
                }
            }
            .frame(height: 7)
            Text("\(value)")
                .font(.caption.weight(.bold).monospacedDigit())
                .frame(width: 18, alignment: .trailing)
        }
    }

    // 6 — the Hub's library, Home search, and where the data lives.
    private var library: some View {
        VStack(spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                Text(t("Search everything", "搜索全部内容"))
                Spacer()
                Image(systemName: "arrow.down")
            }
            .font(.subheadline)
            .foregroundStyle(.white.opacity(0.75))
            .padding(.horizontal, 14)
            .frame(minHeight: 40)
            .background(.white.opacity(0.14), in: Capsule())

            HStack(spacing: 8) {
                tile(.plays, t("Plays", "战术"))
                tile(.drills, t("Drills", "训练"))
                tile(.board, t("Board", "战术板"))
                tile(.teams, t("Teams", "球队"))
            }
            .frame(maxHeight: .infinity)

            HStack(spacing: 8) {
                Image(systemName: "lock.icloud.fill")
                Text(t("On this device and in your iCloud. No account.", "只在本机和你的 iCloud 中，无需账号。"))
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
                Spacer(minLength: 0)
            }
            .font(.caption.weight(.semibold))
            .padding(.horizontal, 12)
            .frame(minHeight: 38)
            .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
        .foregroundStyle(.white)
    }

    private func tile(_ kind: HubGlyph.Kind, _ name: String) -> some View {
        VStack(spacing: 8) {
            HubGlyph(kind: kind, tint: .white, size: 30)
                .frame(width: 30, height: 30)
            Text(name)
                .font(.caption.weight(.semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

#Preview {
    WelcomeTourView(onFinish: {})
}
