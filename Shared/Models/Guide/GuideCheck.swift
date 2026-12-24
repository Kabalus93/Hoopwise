import Foundation

// MARK: - The Guide's phase checks as tracked drills (1 Dec 2026, phase 4)
//
// The handoff's "Tests": one measure per individual skill area, each a TRACKED
// DRILL so Hoopsidian logs a result per athlete and compares it with their
// history and their peers (CustomTracking — the coach's own tracked drills use
// the same definitions, station, profile section and peer standing). The
// measures are the handoff's own design and carry the "Hoopsidian original"
// mark; two parts are borrowed and credited (the CBA's 2-second penalty, the
// mini guide's passes in 20 seconds).
//
// Built in like the tracked shooting drills: fixed ids, seeded every launch by
// syncActivityLibrary, the definition in the drill's `track:` tag. No pass
// mark anywhere — results are recorded, never labelled pass or fail, until the
// pilot's first test week sets the marks.
//
// Rebounding's check is a coach rating, not a measure, so it has no drill.
//
// What a check is done WITH depends on the rung ("the rung's dribbles", "the
// rung's shot"): the drill is the same, the rung it is run at is said where it
// is used (the session's Guide card and sheet). Results under the same
// definition compare across rungs — a result's history is the athlete's own
// line over the phases.
nonisolated enum GuideCheck: String, CaseIterable, Identifiable, Sendable {
    case ballHandling, footwork, passing, shooting

    var id: String { rawValue }

    static let tag = "guide:check"
    static let tagPrefix = "guide:check:"

    var drillId: UUID { ActivityLibrary.drillId(forKey: "guide-check|" + rawValue) }

    /// The checks.json row this drill is made from.
    var row: Guide.PhaseCheck? { Guide.shared.checks.phaseChecks.first { $0.area == rawValue } }

    static func of(_ drill: DrillItem) -> GuideCheck? {
        drill.tags.lazy.compactMap { tag -> GuideCheck? in
            guard tag.hasPrefix(tagPrefix) else { return nil }
            return GuideCheck(rawValue: String(tag.dropFirst(tagPrefix.count)))
        }.first
    }

    static func forArea(_ area: String) -> GuideCheck? { GuideCheck(rawValue: area) }

    func areaTitle(chinese: Bool) -> String {
        Guide.shared.area(rawValue)?.title(chinese: chinese) ?? rawValue
    }

    var englishName: String { "Guide check: " + areaTitle(chinese: false) }

    func title(chinese: Bool) -> String {
        chinese ? "指南测试：" + areaTitle(chinese: true) : englishName
    }

    private static let originalNote = "Hoopsidian original. No pass mark yet: results are recorded, not marked pass or fail."
    private static let originalNoteZh = "Hoopsidian 原创。暂无及格线：只记录成绩，不判定通过与否。"

    var englishDescription: String {
        [row?.what, borrowedLine(chinese: false), Self.originalNote].compactMap { $0 }.joined(separator: " ")
    }

    func description(chinese: Bool) -> String {
        guard chinese else { return englishDescription }
        return [row?.what(chinese: true), borrowedLine(chinese: true), Self.originalNoteZh].compactMap { $0 }.joined()
    }

    /// The part borrowed from a source, credited.
    private func borrowedLine(chinese: Bool) -> String? {
        guard let b = row?.borrowed else { return nil }
        let source = Guide.shared.sources.first { $0.id == b.source }?.title ?? b.source
        let page = b.page.map { chinese ? "，第\($0)页" : ", p. \($0)" } ?? ""
        switch self {
        case .ballHandling:
            return chinese ? "每次失误加2秒的计分方式取自：\(source)\(page)。" : "The 2-second penalty per error is from \(source)\(page)."
        case .passing:
            return chinese ? "20秒内数传球次数取自：\(source)\(page)。" : "Counting passes in 20 seconds is from \(source)\(page)."
        default:
            return chinese ? "部分取自：\(source)\(page)。" : "\(b.what) is from \(source)\(page)."
        }
    }

    /// The definition its results are logged under.
    var tracking: TrackDefinition {
        var t: TrackDefinition
        switch self {
        case .ballHandling:
            t = TrackDefinition(measure: .timeToFinish, spots: ["Right hand", "Left hand"], skills: ["ballHandling"])
            t.kind = .ballHandling
        case .footwork:
            t = TrackDefinition(measure: .madeOf, amount: row?.amount ?? 10, skills: ["footwork"])
        case .passing:
            t = TrackDefinition(measure: .inTime, amount: row?.amount ?? 20, unit: row?.unit ?? "passes", skills: ["passing"])
            t.kind = .passing
        case .shooting:
            t = TrackDefinition(measure: .madeOf, amount: row?.amount ?? 10, skills: ["shooting"])
            t.kind = .shooting
        }
        return t
    }

    var drillItem: DrillItem {
        let (category, type, attrs): (DrillCategory, String, [String]) = {
            switch self {
            case .ballHandling: (.skills, "type:ballHandling", ["attr:ballHandling=3"])
            case .footwork: (.skills, "type:footwork", ["attr:footwork=3"])
            case .passing: (.skills, "type:passing", ["attr:passing=3"])
            case .shooting: (.shooting, "type:shooting", ["attr:shooting=3"])
            }
        }()
        let base = [Self.tag, Self.tagPrefix + rawValue, type, "kind:tracked"] + attrs
        return DrillItem(id: drillId, name: englishName, category: category, difficulty: .beginner,
                         durationMinutes: 10, description: englishDescription, minPlayers: 1,
                         tags: DrillItem.tags(base, tracking: tracking),
                         createdAt: Date(timeIntervalSince1970: 1_796_000_000),
                         updatedAt: Date(timeIntervalSince1970: 1_796_000_000))
    }

    // MARK: Which checks a phase takes

    /// One check per measured area the phase works on (its targets and its
    /// routine), at the highest stage the phase reaches in that area, in the
    /// checks' order. Rebounding (a coach rating) is left out.
    static func rungs(for phase: Guide.Phase) -> [GuideRung] {
        let all = (phase.targets.flatMap(\.rungs) + phase.routine.flatMap(\.rungs)).compactMap(GuideRung.init)
        return allCases.compactMap { check in
            all.filter { $0.area == check.rawValue }.max { $0.stage < $1.stage }
        }
    }
}

nonisolated extension DrillItem {
    /// One of the Guide's built-in phase checks.
    var guideCheck: GuideCheck? { GuideCheck.of(self) }
}
