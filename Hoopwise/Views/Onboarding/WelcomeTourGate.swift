import Foundation

/// When the first-launch tour shows itself (November 2026, App Store prep).
///
/// ONCE, and only to a NEW coach: it appears after the splash on an install
/// that has neither seen the tour nor finished the name step. Finishing or
/// skipping it marks it seen for good. A coach who was already using the app
/// when the tour arrived (the name step is done) is never interrupted — they
/// can open it from Settings → About → Replay the Tour, which does not touch
/// this record.
///
/// Pure over a `UserDefaults`, so the shown-once rule is tested without the
/// app (WelcomeTourGateTests).
enum WelcomeTourGate {
    /// Set when the tour was finished or skipped.
    static let seenKey = "welcomeTour.seen"
    /// The existing name step's key (OnboardingView / SAMApp).
    static let onboardedKey = "hasOnboarded"

    /// Should the tour come up by itself at this launch?
    static func shouldShowAtLaunch(defaults: UserDefaults = .standard) -> Bool {
        !defaults.bool(forKey: seenKey) && !defaults.bool(forKey: onboardedKey)
    }

    /// The tour was finished or skipped: never show it by itself again.
    static func markSeen(defaults: UserDefaults = .standard) {
        defaults.set(true, forKey: seenKey)
    }
}

/// The tour's steps and their words, apart from the view so the wording and
/// the "at most six" rule can be checked in tests.
enum WelcomeTourStep: Int, CaseIterable, Identifiable {
    case programs, rollCall, plan, games, athletes, library

    var id: Int { rawValue }

    /// Where in the app the step lives.
    func place(chinese: Bool) -> String {
        switch self {
        case .programs: chinese ? "课程 · 项目" : "SESSIONS · PROGRAMS"
        case .rollCall: chinese ? "课程 · 考勤" : "SESSION · ATTEND"
        case .plan: chinese ? "课程 · 计划" : "SESSION · PLAN"
        case .games: chinese ? "课程 · 比赛" : "SESSION · GAMES"
        case .athletes: chinese ? "学员" : "ATHLETES"
        case .library: chinese ? "中心 · 首页" : "HUB · HOME"
        }
    }

    func title(chinese: Bool) -> String {
        switch self {
        case .programs: chinese ? "从项目开始" : "Start with a program"
        case .rollCall: chinese ? "点名只用一个开关" : "Roll call is one switch"
        case .plan: chinese ? "让计划自动生成" : "Let the plan write itself"
        case .games: chinese ? "边打边记分" : "Score a game as it happens"
        case .athletes: chinese ? "了解每位学员的水平" : "Know where each athlete stands"
        case .library: chinese ? "你的资料库，你的数据" : "Your library, your data"
        }
    }

    func body(chinese: Bool) -> String {
        switch self {
        case .programs:
            chinese
            ? "一个项目就是一个班：学员、每周上课时间和训练阶段。在项目里排好课程后，每节课到点自动开始，不用手动点“开始”。"
            : "A program is one group: its athletes, its weekly schedule and its phases. Once its sessions are on the calendar, each class starts on its own at class time. There is no Start button to remember."
        case .rollCall:
            chinese
            ? "右边是出席，左边是请假，中间是未记录。开始点名后，仍留在中间的学员按缺席计算。出席和缺席各扣 1 课时，请假不扣。"
            : "Right is present, left is excused, the middle is not marked. Once roll call has started, anyone left in the middle counts as absent. Present and absent each use one prepaid session; excused uses none."
        case .plan:
            chinese
            ? "“自动生成计划”会按年龄和水平，从训练库里选出热身和技术练习，并避开上一节课练过的内容。八边形图显示这节课练到了哪些技能。"
            : "Generate Plan picks a warm-up and skills from the drill library for the group's age and level, and avoids repeating the last class. The octagon shows which of the eight skills the class trains."
        case .games:
            chinese
            ? "点一下球员记一次进球；按住并拖到队友身上，同时记一次助攻。篮板、抢断、盖帽各点一下，长按可撤回一次。"
            : "Tap a player for a basket. Press and drag onto a teammate to add the assist. Rebounds, steals and blocks are one tap each; hold to take one back."
        case .athletes:
            chinese
            ? "在学员档案里为八项技能打分。头像背后的颜色表示该学员在班里的水平；预付课时会随考勤自动扣减。"
            : "Rate eight skills on an athlete's profile. The colour behind a photo shows their level in the group, and prepaid sessions count down as you take attendance."
        case .library:
            chinese
            ? "“中心”里有战术、训练、球队，还有可以随手画的战术板。在首页下拉即可搜索全部内容。无需注册账号：数据只保存在本机和你自己的 iCloud 中。"
            : "The Hub holds your plays, drills, teams and a coach board to draw on. Pull Home down to search everything. There is no account: your data lives on this device and in your own iCloud."
        }
    }
}
