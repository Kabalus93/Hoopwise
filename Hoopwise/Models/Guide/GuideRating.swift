import Foundation

// MARK: - The Guide's coach rating (2 Dec 2026)
//
// The handoff's second kind of check: "In the Block 3 game the coach rates
// each player on the phase's team rung: not yet, sometimes, most of the time."
// Rebounding's phase check is a coach rating too (checks.json — it has no
// measure), so the same three words cover it, at the highest rebounding stage
// the phase works on.
//
// Kept on the SESSION (SessionCurriculum.guideRatings, its own key in the
// curriculum JSON, written only when there are some — no schema change):
// athlete, rung, word. THE writer is SwiftDataManager.setGuideRatings; a
// whole-session save keeps the stored ratings (they are live data, like
// tracked results). No pass mark: the words are recorded, never turned into
// pass or fail — the pilot's first test week sets the marks.

nonisolated enum GuideRatingValue: Int, Codable, CaseIterable, Hashable, Sendable {
    case notYet = 0, sometimes, mostOfTheTime

    /// checks.json's scale key ("notYet", "sometimes", "mostOfTheTime").
    var key: String {
        switch self {
        case .notYet: "notYet"
        case .sometimes: "sometimes"
        case .mostOfTheTime: "mostOfTheTime"
        }
    }

    func title(chinese: Bool) -> String {
        if !chinese, let i = Guide.shared.checks.teamRating.scale.firstIndex(of: key),
           i < Guide.shared.checks.teamRating.titles.count {
            return Guide.shared.checks.teamRating.titles[i]
        }
        switch self {
        case .notYet: return chinese ? "还不会" : "Not yet"
        case .sometimes: return chinese ? "有时做到" : "Sometimes"
        case .mostOfTheTime: return chinese ? "大多数时候做到" : "Most of the time"
        }
    }
}

nonisolated struct GuideRating: Codable, Hashable, Sendable {
    var athleteId: UUID
    /// "teamOffence.1", "rebounding.2"
    var rung: String
    var value: GuideRatingValue
}

nonisolated enum GuideRatings {
    /// What the coach rates in a phase: its team rungs (Block 3), then
    /// rebounding at the highest stage the phase works on, when it does.
    /// Rungs an age teaches together (one slot, "Team defence 1–2") are rated
    /// once, at the higher stage.
    static func rungs(for phase: Guide.Phase, age: String) -> [GuideRung] {
        var out = phase.game.teamRungs.compactMap(GuideRung.init)
        let rebounding = (phase.targets.flatMap(\.rungs) + phase.routine.flatMap(\.rungs))
            .compactMap(GuideRung.init).filter { $0.area == "rebounding" }.max { $0.stage < $1.stage }
        if let rebounding, !out.contains(rebounding) { out.append(rebounding) }
        var bySlot: [[String]: GuideRung] = [:]
        var order: [[String]] = []
        for rung in out {
            let key = Guide.shared.slot(for: rung, age: age)?.rungs ?? [rung.id]
            if let seen = bySlot[key] {
                if rung.stage > seen.stage { bySlot[key] = rung }
            } else {
                bySlot[key] = rung; order.append(key)
            }
        }
        return order.compactMap { bySlot[$0] }
    }

    static func value(_ ratings: [GuideRating], athlete: UUID, rung: String) -> GuideRatingValue? {
        ratings.first { $0.athleteId == athlete && $0.rung == rung }?.value
    }

    /// `ratings` with this athlete's word on this rung set, or removed (nil).
    static func setting(_ value: GuideRatingValue?, athlete: UUID, rung: String,
                        in ratings: [GuideRating]) -> [GuideRating] {
        var out = ratings.filter { !($0.athleteId == athlete && $0.rung == rung) }
        if let value { out.append(GuideRating(athleteId: athlete, rung: rung, value: value)) }
        return out
    }

    /// One rating of an athlete on a rung, with the session it was given in.
    struct Entry: Hashable {
        var rung: GuideRung
        var value: GuideRatingValue
        var date: Date
        var sessionId: UUID
        var pathway: String
        var phase: Int
    }

    /// An athlete's ratings over every session that happened, newest first.
    static func history(of athlete: UUID, sessions: [SessionEvent]) -> [Entry] {
        sessions
            .filter { !SessionLifecycle.didNotHappen($0) && !$0.curriculum.guideRatings.isEmpty }
            .flatMap { s -> [Entry] in
                s.curriculum.guideRatings.compactMap { r in
                    guard r.athleteId == athlete, let rung = GuideRung(r.rung) else { return nil }
                    return Entry(rung: rung, value: r.value, date: s.startTime, sessionId: s.id,
                                 pathway: s.curriculum.guide?.pathway ?? "", phase: s.curriculum.guide?.phase ?? 0)
                }
            }
            .sorted { $0.date > $1.date }
    }

    /// Per rung: the latest word and the ones before it (newest first), rungs
    /// in ladder order.
    static func latest(of athlete: UUID, sessions: [SessionEvent]) -> [(rung: GuideRung, entries: [Entry])] {
        let grouped = Dictionary(grouping: history(of: athlete, sessions: sessions), by: \.rung)
        return grouped.keys.sorted().map { ($0, grouped[$0] ?? []) }
    }
}

extension GuideRatings {
    /// Who is rated: the athletes marked present once roll call started,
    /// else everyone expected.
    static func athletes(of session: SessionEvent, programs: [Program]) -> [UUID] {
        if !session.actualAttendeeIds.isEmpty { return session.actualAttendeeIds }
        return AttendanceMath.expectedIds(of: session, programs: programs)
    }
}

// MARK: - The group's standing (2 Dec 2026)
//
// What the ratings MEAN for the class: per rung, each athlete's latest word
// (over the program's held sessions), counted. Shown on the class's Guide card
// and the rating sheet; "ready" when two thirds of the rated group are at most
// of the time — the moment to move on, as with a drill ladder.

nonisolated struct GuideGroupStanding: Hashable {
    var rung: GuideRung
    var mostOfTheTime = 0
    var sometimes = 0
    var notYet = 0
    var unrated = 0

    var rated: Int { mostOfTheTime + sometimes + notYet }
    var total: Int { rated + unrated }
    /// Two thirds of the rated group have it, and at least half the group was rated.
    var ready: Bool { rated > 0 && rated * 2 >= total && mostOfTheTime * 3 >= rated * 2 }
}

extension GuideRatings {
    /// The latest word of each athlete on each rung, from the program's
    /// sessions that happened.
    static func standing(rungs: [GuideRung], athletes: [UUID], programId: UUID,
                         sessions: [SessionEvent]) -> [GuideGroupStanding] {
        let own = sessions.filter { $0.programId == programId && !SessionLifecycle.didNotHappen($0) }
            .sorted { $0.startTime > $1.startTime }
        return rungs.map { rung in
            var out = GuideGroupStanding(rung: rung)
            for athlete in athletes {
                let latest = own.lazy.compactMap { value($0.curriculum.guideRatings, athlete: athlete, rung: rung.id) }.first
                switch latest {
                case .mostOfTheTime: out.mostOfTheTime += 1
                case .sometimes: out.sometimes += 1
                case .notYet: out.notYet += 1
                case nil: out.unrated += 1
                }
            }
            return out
        }
    }
}
