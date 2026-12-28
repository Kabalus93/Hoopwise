import Foundation
import CoreGraphics
import ImageIO

// THE ATHLETE CARD (16 November 2026, Luther: "the student sharable cards …
// finish this once and for all"; decided: ONE collectible card for the child
// and the parents, shared any time and labelled with the month, as one image
// for WeChat AND as print sheets (A4 since 1 Dec 2026); the back shows what their classes
// trained — the octagon — never a guessed rating).
//
// Pure: every number on the card is a fact the app has. Nothing is invented —
// no height, no handedness, no grade, no "+2" scores. A missing fact leaves
// its place empty or says so.

struct AthleteCardFacts: Equatable {
    var emblems: [PlayerArchetype] = []
    var achievements: [RackBadge] = []
    var badgeTiers: [RackBadge: BadgeTier] = [:]
    var awardDates: [String: Date] = [:]
    // Stable sort preserves the shelf order for tied or undated awards.
    var rackEmblems: [RackBadge] {
        let badges = emblems.compactMap { RackBadge(rawValue: $0.rawValue) } + achievements
        return badges.sorted {
            (awardDates[$0.rawValue] ?? .distantPast) > (awardDates[$1.rawValue] ?? .distantPast)
        }
    }
    let studentId: UUID
    /// The big name (Chinese first in Chinese) and the small one.
    let name: String
    let secondName: String?
    let photo: Data?
    let program: String?
    let ageGroup: String?
    /// The program's age group ("U8"), for the card header.
    let ageBadge: String?
    /// Only when one was given.
    let jersey: Int?
    /// School grade as the app shows it (age and height are not on the card
    /// — Luther, 17 Nov 2026).
    let schoolGrade: String?
    /// The colour behind the child in their profile photo (its corners — the
    /// background-removal swatch, or whatever was behind them): the header's
    /// gradient runs out to it. nil without a photo.
    let photoBackgroundHex: String?
    /// The colour painted behind a TRANSPARENT (cut-out) photo — the athlete's
    /// skill level in the app, or what the coach picked when sharing (20 Nov
    /// 2026). nil = the photo is opaque, nothing is painted behind it.
    var backdropHex: String?
    /// The program's colour (else the age category's).
    var accentHex: String
    /// The month on the card (its first day).
    let month: Date
    /// THE NUMBER IN THE FRONT'S CORNER (1 Dec 2026, Luther: "since this is
    /// shared once a month, it should be the number of the month"): 12 on
    /// December's card. It was the jersey number, on the few cards that had
    /// one.
    let monthNumber: Int

    /// This month: classes where their attendance was TAKEN (present, excused
    /// or absent — AttendanceMath's rule: unmarked is not absent), and how
    /// many of those they were present at.
    let classesAttended: Int
    let classesExpected: Int
    /// This month's games, and every game.
    let gamesThisMonth: Int
    let gamesPlayed: Int
    /// Per game, over every game: points, rebounds, assists, steals, blocks.
    let perGame: [GameStatsReport.Metric: Double]

    /// What the classes they attended worked on (0…1 per axis, scaled to the
    /// top axis); empty when none of them had a plan.
    let trained: [DrillAttribute: Double]
    /// Whose plans `trained` reads: this month's classes, else every class.
    let trainedScope: TrainedScope
    let trainedClasses: Int
    /// The athlete's eight skills as 0…1 (÷ 10) — the card's octagon. Since
    /// 5 Dec 2026 the BLENDED value (Services/SkillBlend.swift): the coach's
    /// rating moved by what drills, games and the Guide show, by sample size;
    /// the rating alone where there is no evidence, and for a private client.
    /// Empty until evaluated; unrated skills are absent.
    let evaluation: [DrillAttribute: Double]
    /// THE GROUP on the same eight skills (27 Nov 2026, Luther, markup on the
    /// card's back: "make this a comparison against other players in the
    /// group — dots is the group and blue is the athlete"): the class's
    /// average of the same blended values (÷ 10), the athlete included, on
    /// each skill at least two of them are rated on. Empty without a group
    /// class or ratings. The graph has these two shapes and no third.
    let groupEvaluation: [DrillAttribute: Double]
    /// How far (in rating points) the chart reaches either side of the
    /// group's average — the same for every card of a group, so two cards
    /// can be held side by side. See `comparison`.
    let groupSpread: Double
    /// The rating preset the skill graph was read under (5 Dec 2026, Luther:
    /// "cards/A4 print which preset was used") — nil when the graph is the
    /// ratings alone (a private client, no class to stand against).
    var ratingPreset: SkillBlend.Preset? = nil
    /// What the athlete is good at, in words, strongest first
    /// (Services/AthleteStrengths.swift). Empty when no fact crossed a line.
    let strengths: [AthleteStrengths.Strength]

    /// A line from the coach, typed when sharing (never stored).
    let coachLine: String
    let coach: String
    let academy: String
    /// The athlete's organization (ORGANIZATIONS.md): its logo is drawn on
    /// the back. nil = home.
    var organizationId: UUID? = nil

    /// A PRIVATE CLIENT'S CARD (12 Dec 2026, Luther, markup on a private
    /// client's card: "for private sessions client, their cards should carry
    /// their workout stats, like their shooting stats, 3pts/2pts and relevant
    /// things related to their performance", and on the back: "here the shot
    /// chart with the trend"). A client with no group class plays no games —
    /// the front's game numbers were all dashes — and the back's octagon
    /// stood against nobody. nil for anyone in a group class.
    var workout: Workout? = nil

    /// WHAT THE BACK SHOWS (15 Dec 2026, Luther: "I want the back of the card
    /// to be a feel good place"): the child's own progress (the default) or
    /// the class comparison. A private client's shot chart back is the same
    /// in both — it was always against their own past.
    var backStyle: CardBackStyle = .progress
    /// The Progress back's content (Services/AthleteProgress.swift); nil on
    /// a class comparison back.
    var progress: AthleteProgress? = nil
    /// The coach's pick of the month's highlight (an AthleteProgress.Item
    /// id), made when sharing; nil = the app's pick.
    var highlightId: String? = nil

    var highlight: AthleteProgress.Item? { progress?.highlight(picked: highlightId) }

    /// A private client's tracked shooting, over every session they had.
    struct Workout: Equatable {
        /// Shots that make a percentage (made of N, the shot chart, target
        /// makes), as the athlete's shooting trend splits them.
        let threes: ShotZoneValue?
        let twos: ShotZoneValue?
        let freeThrows: ShotZoneValue?
        /// The athlete's shot chart: the ten zones.
        let zones: [ShotZoneValue?]
        /// Session by session, oldest first.
        let trend: [ShootingHistory.SessionShooting]
        /// Sessions they were present at, every one so far.
        let sessionsAttended: Int
        /// Shots taken in the card's month.
        let shotsThisMonth: Int

        /// Every shot together.
        var all: ShotZoneValue? {
            let parts = [threes, twos, freeThrows].compactMap { $0 }
            let attempted = parts.reduce(0) { $0 + $1.attempted }
            return attempted > 0 ? ShotZoneValue(made: parts.reduce(0) { $0 + $1.made }, attempted: attempted) : nil
        }
        var hasShots: Bool { all != nil }

        static func make(student: UUID, sessions: [SessionEvent], attended: Int,
                         month: ClosedRange<Date>) -> Workout {
            let trend = ShootingHistory.trend(for: student, sessions: sessions)
            func total(_ pick: (ShootingHistory.SessionShooting) -> ShotZoneValue?,
                       _ points: [ShootingHistory.SessionShooting]) -> ShotZoneValue? {
                let values = points.compactMap(pick)
                let attempted = values.reduce(0) { $0 + $1.attempted }
                return attempted > 0 ? ShotZoneValue(made: values.reduce(0) { $0 + $1.made }, attempted: attempted) : nil
            }
            let inMonth = trend.filter { month.contains($0.date) }
            let monthShots = [total(\.threes, inMonth), total(\.twos, inMonth), total(\.freeThrows, inMonth)]
                .compactMap { $0 }.reduce(0) { $0 + $1.attempted }
            return Workout(threes: total(\.threes, trend), twos: total(\.twos, trend),
                           freeThrows: total(\.freeThrows, trend),
                           zones: ShootingHistory.zoneMap(for: student, sessions: sessions),
                           trend: trend, sessionsAttended: attended,
                           shotsThisMonth: Int(monthShots.rounded()))
        }
    }

    /// A private client: their lessons are their only class.
    static func isPrivateClient(_ student: Student, in programs: [Program]) -> Bool {
        guard comparisonClass(of: student, in: programs) == nil else { return false }
        return programs.contains { $0.programType == .privateSessions
            && ($0.id == student.programId || $0.enrolledStudentIds.contains(student.id)) }
    }

    enum TrainedScope: Equatable { case month, allTime, none }

    /// The chart never reaches less than this far either side of the average
    /// (a group rated almost alike would otherwise turn a rounding
    /// difference into a spike), nor more (one far outlier would flatten
    /// everyone else back into the middle; the outlier sits on the edge).
    static let spreadRange: ClosedRange<Double> = 1.5...3

    /// THE OCTAGON AGAINST THE GROUP (1 Dec 2026, Luther, holding the printed
    /// cards: "the diagram has the same shape for everyone it seems … the
    /// variation is imperceptible"). The ratings were drawn on the whole
    /// 0–10 scale: a coach's ratings sit in a narrow band, so one rating
    /// point was a tenth of the radius — under a millimetre on the printed
    /// card — and every card was the same blob over the same blob.
    /// Both shapes are drawn ZOOMED on one scale, centred on the class's
    /// OVERALL level (the average of its eight skill averages): the middle
    /// ring is that level, the edge `groupSpread` points above it.
    ///
    /// THE CLASS KEEPS ITS OWN SHAPE (6 Dec 2026, Luther: "the rest of the
    /// class … is a perfect octagon as if the average of the class was that
    /// perfect"). From 1 Dec the class's average was put on the middle ring on
    /// EVERY skill — an even octagon by construction, whatever the class was
    /// like — and only the athlete moved. Now the class bulges where it is
    /// strong and dips where it is weak, and the athlete is drawn on the same
    /// scale: outside the class's line where above the class on that skill,
    /// inside where below. Nil unless the group has an average on every skill
    /// the athlete is rated on — then the card draws the ratings as they are.
    var comparison: (athlete: [DrillAttribute: Double], group: [DrillAttribute: Double])? {
        guard !evaluation.isEmpty, groupSpread > 0,
              evaluation.keys.allSatisfy({ groupEvaluation[$0] != nil }) else { return nil }
        let center = Self.overallLevel(groupEvaluation.mapValues { $0 * 10 })
        func drawn(_ value: Double) -> Double { min(1, max(0.04, 0.5 + 0.5 * (value - center) / groupSpread)) }
        var athlete: [DrillAttribute: Double] = [:]
        var group: [DrillAttribute: Double] = [:]
        for (axis, share) in evaluation { athlete[axis] = drawn(share * 10) }
        for (axis, share) in groupEvaluation { group[axis] = drawn(share * 10) }
        return (athlete, group)
    }

    /// The class's overall level: the average of its skill averages (1…10).
    static func overallLevel(_ averages: [DrillAttribute: Double]) -> Double {
        averages.isEmpty ? 0 : averages.values.reduce(0, +) / Double(averages.count)
    }

    /// How far the chart reaches either side of the class's overall level:
    /// the widest any athlete of the class — or the class's own average on a
    /// skill — stands from it, held to `spreadRange`. The same for every card
    /// of the class.
    static func reach(of blend: SkillBlend.ClassBlend) -> Double {
        let center = overallLevel(blend.average)
        var widest = blend.average.values.map { abs($0 - center) }.max() ?? 0
        for (_, skills) in blend.athletes {
            for (axis, skill) in skills where blend.average[axis] != nil {
                if let v = skill.value { widest = max(widest, abs(v - center)) }
            }
        }
        return min(spreadRange.upperBound, max(spreadRange.lowerBound, widest))
    }

    /// A card made in a month's first days is LAST month's card (1 Dec 2026,
    /// Luther, holding cards printed on the 1st: "This month" read "—" and 0,
    /// and the card said December with nothing of December on it). Through
    /// the 7th — one full week of the timetable, so every weekly class has
    /// met once — the card is the month just ended: its name, the corner's
    /// number and "This month" all say that month. From the 8th it is the
    /// current month.
    static let previousMonthThroughDay = 7

    /// The month a card made on `date` is for.
    static func cardMonth(for date: Date, calendar: Calendar = .current) -> ClosedRange<Date> {
        let current = monthRange(containing: date, calendar: calendar)
        guard calendar.component(.day, from: date) <= previousMonthThroughDay,
              let before = calendar.date(byAdding: .day, value: -1, to: current.lowerBound) else { return current }
        return monthRange(containing: before, calendar: calendar)
    }

    /// The month containing `date`.
    static func monthRange(containing date: Date, calendar: Calendar = .current) -> ClosedRange<Date> {
        let start = calendar.date(from: calendar.dateComponents([.year, .month], from: date)) ?? date
        let end = calendar.date(byAdding: DateComponents(month: 1, second: -1), to: start) ?? date
        return start...end
    }

    /// Which month a card is for.
    enum Period: Equatable {
        /// The card in the app (3 Dec 2026, Luther, on a card saying November
        /// with 0 games for a player who had played three in December): THIS
        /// month as soon as the athlete has anything in it — a class where
        /// they were marked, or a game — and last month only while this one
        /// is still empty for them, in its first week.
        case live
        /// One month for a whole sheet: the month just ended through the 7th.
        case byDate
        /// The month the coach chose (any date in it).
        case month(Date)
    }

    /// The two months a card can be made for today: the one just ended and this one.
    static func monthChoices(now: Date = Date(), calendar: Calendar = .current) -> [Date] {
        let current = monthRange(containing: now, calendar: calendar).lowerBound
        guard let before = calendar.date(byAdding: .month, value: -1, to: current) else { return [current] }
        return [before, current]
    }

    static func make(student: Student, players: [Player], programs: [Program], sessions: [SessionEvent],
                     drills: [DrillItem], categoryHex: String, coach: String, academy: String,
                     coachLine: String = "", backdropHex: String? = nil,
                     blend: SkillBlend.ClassBlend? = nil, preset: SkillBlend.Preset = .current,
                     now: Date = Date(), calendar: Calendar = .current, period: Period = .live,
                     back: CardBackStyle = .current,
                     chinese: Bool = AreaLanguage.isChinese(.playerCard)) -> AthleteCardFacts {
        let player = players.first { $0.studentId == student.id }
        let program = rosterProgram(of: student, in: programs)

        // The classes this athlete belonged to: expected (the session's own
        // roster, else the program's) or marked either way.
        let theirs = sessions.filter { session in
            guard !SessionLifecycle.didNotHappen(session), session.startTime <= now else { return false }
            return AttendanceMath.expectedIds(of: session, programs: programs).contains(student.id)
                || session.actualAttendeeIds.contains(student.id)
                || session.excusedAbsences.contains(student.id)
                || session.unexcusedAbsences.contains(student.id)
        }
        func marked(_ session: SessionEvent) -> Bool {
            session.actualAttendeeIds.contains(student.id) || session.excusedAbsences.contains(student.id)
                || session.unexcusedAbsences.contains(student.id)
        }
        let month: ClosedRange<Date>
        switch period {
        case .month(let date): month = monthRange(containing: date, calendar: calendar)
        case .byDate: month = cardMonth(for: now, calendar: calendar)
        case .live:
            let current = monthRange(containing: now, calendar: calendar)
            let hasSomething = theirs.contains { current.contains($0.startTime) && marked($0) }
                || !GameStatsReport.playerGames(student.id, in: sessions, in: current).isEmpty
            month = hasSomething ? current : cardMonth(for: now, calendar: calendar)
        }
        let thisMonth = theirs.filter { month.contains($0.startTime) }
        let markedThisMonth = thisMonth.filter(marked)
        let attendedThisMonth = thisMonth.filter { $0.actualAttendeeIds.contains(student.id) }

        // What their classes trained: the plans of the classes they were AT.
        func coverage(_ classes: [SessionEvent]) -> (values: [DrillAttribute: Double], count: Int) {
            var total: [DrillAttribute: Double] = [:]
            var planned = 0
            for session in classes {
                let minutes = PlanCoverage.minutes(of: session.curriculum, drills: drills)
                guard minutes.values.contains(where: { $0 > 0 }) else { continue }
                planned += 1
                for (axis, value) in minutes { total[axis, default: 0] += value }
            }
            return (PlanCoverage.normalized(total), planned)
        }
        var trained = coverage(attendedThisMonth)
        var scope = TrainedScope.month
        if trained.count == 0 {
            trained = coverage(theirs.filter { $0.actualAttendeeIds.contains(student.id) })
            scope = trained.count == 0 ? .none : .allTime
        }

        // THE CLASS: each athlete's blended skills (SkillBlend — the rating
        // moved by drills, games and the Guide), the class's average of them
        // on each skill (two athletes or more), and how far its athletes
        // stand from that average at most: the chart's reach, the same on
        // every card of the class.
        var groupEvaluation: [DrillAttribute: Double] = [:]
        var groupRatings: [DrillAttribute: [Int]] = [:]
        var mateIds: [UUID] = []
        var own = player?.skills.axisShares ?? [:]
        var groupSpread = 0.0
        var usedPreset: SkillBlend.Preset?
        // The blended skills (1…10) for the strengths: the athlete's and
        // every class-mate's, per skill.
        var blendedOwn: [DrillAttribute: Double] = [:]
        var groupBlended: [DrillAttribute: [Double]] = [:]
        if let program = Self.comparisonClass(of: student, in: programs) {
            mateIds = program.enrolledStudentIds
            let members = Set(program.enrolledStudentIds)
            let mates = players.filter { members.contains($0.studentId) }
            for axis in DrillAttribute.allCases { groupRatings[axis] = mates.compactMap { $0.skills.rating(axis) } }
            let classBlend = blend ?? SkillBlend.make(
                members: Self.blendMembers(of: program, including: student.id),
                evaluations: Dictionary(players.map { ($0.studentId, $0.skills) }, uniquingKeysWith: { a, _ in a }),
                sessions: sessions, now: now, calendar: calendar, preset: preset)
            let blended = classBlend.values(student.id)
            if !blended.isEmpty { own = blended.mapValues { $0 / 10 }; usedPreset = preset }
            blendedOwn = blended
            for axis in DrillAttribute.allCases {
                let all = Self.blendMembers(of: program, including: student.id).compactMap { classBlend.value($0, axis) }
                if !all.isEmpty { groupBlended[axis] = all }
            }
            groupEvaluation = classBlend.average.mapValues { $0 / 10 }
            if !groupEvaluation.isEmpty { groupSpread = Self.reach(of: classBlend) }
        }

        // Every class of theirs where attendance was taken, for the strengths.
        let markedEver = theirs.filter { session in
            session.actualAttendeeIds.contains(student.id) || session.excusedAbsences.contains(student.id)
                || session.unexcusedAbsences.contains(student.id)
        }
        let strengths = AthleteStrengths.make(
            studentId: student.id, mates: mateIds, skills: player?.skills,
            groupRatings: groupRatings, blended: blendedOwn, groupBlended: groupBlended, sessions: sessions,
            attended: markedEver.filter { $0.actualAttendeeIds.contains(student.id) }.count,
            marked: markedEver.count, chinese: chinese, calendar: calendar)

        let photoIsTransparent = student.profileImageData.map(ProfilePhotoEncoding.isTransparent(data:)) ?? false
        let report = GameStatsReport.player(student.id, sessions: sessions)
        let monthGames = GameStatsReport.playerGames(student.id, in: sessions, in: month).count

        var facts = AthleteCardFacts(
            studentId: student.id,
            name: student.primaryName(chinese: chinese),
            secondName: student.secondaryName(chinese: chinese),
            photo: student.profileImageData,
            program: program.map { $0.name.isEmpty ? $0.resolvedDisplayName(in: programs) : $0.name },
            // Not repeated when the program's name already says it ("Elite U8").
            ageGroup: program.flatMap { p in
                let age = p.ageGroup.rawValue
                return p.name.localizedCaseInsensitiveContains(age) ? nil : age
            },
            ageBadge: program?.ageGroup.rawValue,
            jersey: player?.jerseyNumber,
            // "二年级" on a Chinese card (19 Nov 2026, Luther), "P2" in English.
            schoolGrade: student.currentSchoolGrade(asOf: now)?.shortName(chinese: chinese),
            // A cut-out's corners are clear: the backdrop is its background.
            photoBackgroundHex: photoIsTransparent ? backdropHex : student.profileImageData.flatMap(Self.backgroundHex(ofPhoto:)),
            backdropHex: photoIsTransparent ? backdropHex : nil,
            accentHex: program?.colorHex ?? categoryHex,
            month: month.lowerBound,
            monthNumber: calendar.component(.month, from: month.lowerBound),
            classesAttended: attendedThisMonth.count,
            classesExpected: markedThisMonth.count,
            gamesThisMonth: monthGames,
            gamesPlayed: report.games,
            perGame: report.games > 0 ? report.average : [:],
            trained: trained.values,
            trainedScope: scope,
            trainedClasses: trained.count,
            evaluation: own,
            groupEvaluation: groupEvaluation,
            groupSpread: groupSpread,
            strengths: strengths,
            coachLine: coachLine.trimmingCharacters(in: .whitespacesAndNewlines),
            coach: coach,
            academy: academy)
        facts.ratingPreset = usedPreset
        facts.backStyle = back
        if back == .progress {
            facts.progress = AthleteProgress.make(
                studentId: student.id, skills: player?.skills, sessions: sessions, month: month, now: now,
                drills: drills, strengths: strengths, attendedThisMonth: attendedThisMonth.count,
                markedThisMonth: markedThisMonth.count, chinese: chinese, calendar: calendar)
        }
        if Self.isPrivateClient(student, in: programs) {
            facts.workout = Workout.make(
                student: student.id, sessions: sessions.filter { $0.startTime <= now },
                attended: theirs.filter { $0.actualAttendeeIds.contains(student.id) }.count, month: month)
        }
        return facts
    }

    /// A transfer can leave programId pointing at the old class. Prefer
    /// actual enrolment, keeping the pointer as a fallback for incomplete rosters.
    private static func rosterProgram(of student: Student, in programs: [Program], groupsOnly: Bool = false) -> Program? {
        let primary = programs.first { $0.id == student.programId && (!groupsOnly || $0.programType != .privateSessions) }
        if let primary, primary.enrolledStudentIds.contains(student.id) { return primary }
        return programs.first {
            (!groupsOnly || $0.programType != .privateSessions) && $0.enrolledStudentIds.contains(student.id)
        } ?? primary
    }

    static func comparisonClass(of student: Student, in programs: [Program]) -> Program? {
        rosterProgram(of: student, in: programs, groupsOnly: true)
    }

    /// Who a class's blend is worked out for: its enrolment, and the athlete
    /// the card is for (a pointer to the class without a place on its roster).
    static func blendMembers(of program: Program, including id: UUID? = nil) -> [UUID] {
        var out = program.enrolledStudentIds
        if let id, !out.contains(id) { out.append(id) }
        return out
    }

    /// The average colour of a photo's four corners ("#RRGGBB"), read from a
    /// 32-pixel thumbnail.
    static func backgroundHex(ofPhoto data: Data) -> String? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceThumbnailMaxPixelSize: 32,
                kCGImageSourceCreateThumbnailWithTransform: true,
              ] as CFDictionary) else { return nil }
        let w = image.width, h = image.height
        guard w >= 8, h >= 8 else { return nil }
        var pixels = [UInt8](repeating: 0, count: w * h * 4)
        guard let context = CGContext(data: &pixels, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                      space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        context.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        var r = 0, g = 0, b = 0, n = 0
        let patch = 3
        for (x0, y0) in [(0, 0), (w - patch, 0), (0, h - patch), (w - patch, h - patch)] {
            for y in y0..<(y0 + patch) {
                for x in x0..<(x0 + patch) {
                    let i = (y * w + x) * 4
                    guard pixels[i + 3] > 0 else { continue }
                    r += Int(pixels[i]); g += Int(pixels[i + 1]); b += Int(pixels[i + 2]); n += 1
                }
            }
        }
        guard n > 0 else { return nil }
        return String(format: "#%02X%02X%02X", r / n, g / n, b / n)
    }

    /// Relative luminance (0 black … 1 white) of "#RRGGBB"; 0 when unreadable.
    static func luminance(ofHex hex: String) -> Double {
        let digits = hex.trimmingCharacters(in: CharacterSet(charactersIn: "#"))
        guard digits.count == 6, let value = UInt32(digits, radix: 16) else { return 0 }
        func channel(_ shift: UInt32) -> Double {
            let c = Double((value >> shift) & 0xFF) / 255
            return c <= 0.03928 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * channel(16) + 0.7152 * channel(8) + 0.0722 * channel(0)
    }
}
