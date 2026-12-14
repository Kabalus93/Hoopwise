#if DEBUG
import Foundation

// A SAMPLE SEASON FOR THE SIMULATOR (6 Dec 2026, Luther: "loads with at least
// 10 sample students and an organization … attended a month of practice with
// games in it … instead of having to go from 0 every time I open the app
// fresh"). DEBUG, the DEMO store only — never the synced store.
//
// ON for a simulator by either marker (both survive opening the app from the
// home screen, where no launch environment is passed):
//   · `screenshots.store.on` in the App Group's Application Support (the
//     existing demo-device switch — ScreenshotStore), or
//   · `hoopwise-demo-store` in the simulator's own data folder
//     ($SIMULATOR_SHARED_RESOURCES_DIRECTORY), which also survives deleting
//     the app. Turn it on for a simulator with:
//       touch ~/Library/Developer/CoreSimulator/Devices/<UDID>/data/hoopwise-demo-store
//
// What it writes, through the app's own writers (so balances are charged by
// the real redemption rules): an organization (name, colour, address); two
// staff coaches; a venue; twelve athletes with school grades, guardians and
// eight-skill evaluations (an older one five weeks back); a group class
// "U10 Development" — Tue, Thu, Sat — with a 24-session balance each; every
// class of the last four and a half weeks completed with attendance and two
// timed games each (made and missed shots, assists from a basket log,
// rebounds, steals, blocks, turnovers, fouls, minutes on court); the next
// three weeks scheduled. Every record has a FIXED id (`5A301E00-…`), so the
// demo store's prune leaves it alone and a second launch writes nothing.
// When its newest class is more than ten days old the sample is deleted and
// written again around today.
@MainActor
enum SampleSeason {
    static let className = "U10 Development"

    // MARK: Switch

    /// The simulator-level marker (DEBUG, simulator only).
    static var simulatorMarked: Bool {
        #if targetEnvironment(simulator)
        guard let dir = ProcessInfo.processInfo.environment["SIMULATOR_SHARED_RESOURCES_DIRECTORY"] else { return false }
        return FileManager.default.fileExists(atPath: (dir as NSString).appendingPathComponent("hoopwise-demo-store"))
        #else
        return false
        #endif
    }

    /// Seed only on a demo DEVICE (a marker), not on every run that passes
    /// HOOPWISE_SCREENSHOT_STORE=1 (App Store screenshots expect their own data).
    static var isWanted: Bool {
        if simulatorMarked { return true }
        #if HOOPWISE_MACDEV
        if MacDevStore.isDemo { return true }
        #endif
        guard let dir = WidgetShared.containerURL?
                .appendingPathComponent("Library/Application Support", isDirectory: true) else { return false }
        return FileManager.default.fileExists(atPath: dir.appendingPathComponent("screenshots.store.on").path)
    }

    // MARK: Fixed ids

    private static func id(_ n: Int) -> UUID {
        UUID(uuidString: String(format: "5A301E00-0000-4000-8000-%012d", n))!
    }
    static let programId = id(1)
    static let venueId = id(2)
    static let coachIds = [id(10), id(11)]
    static let studentIds = (0..<12).map { id(100 + $0) }
    private static func contractId(_ i: Int) -> UUID { id(200 + i) }

    static func owns(student: UUID) -> Bool { studentIds.contains(student) }
    static func owns(coach: UUID) -> Bool { coachIds.contains(coach) }

    // MARK: The athletes

    private struct Athlete {
        let name: String
        let chinese: String
        let grade: SchoolGrade
        /// Eight ratings, octagon order: ball handling, passing, shooting,
        /// finishing, playmaking, game IQ, defense, footwork.
        let ratings: [Int]
        /// How much they score / pass / rebound / defend in games, 0…1.
        let scoring: Double, passing: Double, boards: Double, defense: Double
        let guardian: String
    }

    private static let athletes: [Athlete] = [
        .init(name: "Lǐ Hào Rán", chinese: "李浩然", grade: .primary4, ratings: [7, 6, 8, 7, 6, 6, 5, 7], scoring: 0.9, passing: 0.4, boards: 0.4, defense: 0.4, guardian: "李女士"),
        .init(name: "Chén Yǔ Tóng", chinese: "陈雨彤", grade: .primary4, ratings: [6, 8, 5, 5, 8, 7, 6, 6], scoring: 0.4, passing: 0.9, boards: 0.3, defense: 0.5, guardian: "陈先生"),
        .init(name: "Wáng Zǐ Háng", chinese: "王子航", grade: .primary5, ratings: [5, 5, 5, 7, 4, 5, 8, 7], scoring: 0.5, passing: 0.3, boards: 0.9, defense: 0.8, guardian: "王女士"),
        .init(name: "Zhào Xīn Yí", chinese: "赵欣怡", grade: .primary3, ratings: [4, 5, 4, 4, 5, 5, 5, 5], scoring: 0.3, passing: 0.5, boards: 0.4, defense: 0.5, guardian: "赵先生"),
        .init(name: "Liú Jùn Xī", chinese: "刘俊熙", grade: .primary5, ratings: [8, 7, 7, 6, 7, 7, 6, 7], scoring: 0.8, passing: 0.7, boards: 0.5, defense: 0.6, guardian: "刘女士"),
        .init(name: "Yáng Sī Qí", chinese: "杨思琪", grade: .primary4, ratings: [5, 6, 6, 5, 5, 6, 4, 5], scoring: 0.5, passing: 0.5, boards: 0.3, defense: 0.3, guardian: "杨先生"),
        .init(name: "Huáng Yì Chén", chinese: "黄奕辰", grade: .primary3, ratings: [3, 4, 3, 4, 3, 4, 5, 4], scoring: 0.2, passing: 0.3, boards: 0.5, defense: 0.5, guardian: "黄女士"),
        .init(name: "Zhōu Mù Yáng", chinese: "周沐阳", grade: .primary5, ratings: [6, 5, 7, 8, 5, 5, 6, 8], scoring: 0.8, passing: 0.3, boards: 0.7, defense: 0.6, guardian: "周先生"),
        .init(name: "Wú Kě Xīn", chinese: "吴可欣", grade: .primary4, ratings: [5, 6, 5, 5, 6, 7, 7, 6], scoring: 0.4, passing: 0.6, boards: 0.4, defense: 0.8, guardian: "吴女士"),
        .init(name: "Xú Tiān Yòu", chinese: "徐天佑", grade: .primary3, ratings: [4, 4, 5, 5, 4, 4, 4, 5], scoring: 0.4, passing: 0.3, boards: 0.4, defense: 0.3, guardian: "徐先生"),
        .init(name: "Sūn Yǔ Xuān", chinese: "孙语萱", grade: .primary4, ratings: [6, 7, 6, 5, 7, 6, 5, 6], scoring: 0.5, passing: 0.8, boards: 0.3, defense: 0.4, guardian: "孙女士"),
        .init(name: "Mǎ Chéng Zé", chinese: "马成泽", grade: .primary5, ratings: [5, 4, 4, 6, 4, 5, 7, 7], scoring: 0.4, passing: 0.2, boards: 0.8, defense: 0.7, guardian: "马先生"),
    ]

    // MARK: Seed

    static func seedIfNeeded(dataManager dm: DataManager) {
        guard ScreenshotStore.isActive, isWanted else { return }
        UserDefaults.standard.set(true, forKey: "hasOnboarded")
        fillOrganization(dm)
        demoClients(dm)

        if dm.programs.contains(where: { $0.id == programId }) {
            let newest = dm.sessionEvents
                .filter { $0.programId == programId && $0.status == .completed }
                .map(\.startTime).max() ?? .distantPast
            guard Date().timeIntervalSince(newest) > 10 * 86_400 else { return }
            remove(dm)
        }
        write(dm)
    }

    /// The organization: fills only the fields left blank (a name or detail
    /// typed in stays), and writes nothing when there is nothing to fill.
    private static func fillOrganization(_ dm: DataManager) {
        var org = OrganizationStore.identity
        let before = org
        func fill(_ key: WritableKeyPath<OrganizationIdentity, String>, _ value: String) {
            if org[keyPath: key].isEmpty { org[keyPath: key] = value }
        }
        fill(\.name, "Riverside Basketball Academy")
        fill(\.chineseName, "河畔篮球学院")
        fill(\.shortName, "RBA")
        fill(\.tagline, "Play smart. Play together.")
        fill(\.colorHex, "#1F6FEB")
        fill(\.address, "88 Riverside Road")
        fill(\.city, "Hangzhou")
        fill(\.phone, "+86 571 0000 0000")
        fill(\.email, "hello@riverside.example")
        fill(\.website, "riverside.example")
        if org != before { dm.saveOrganization(org, logo: OrganizationStore.logoData) }
    }

    /// HOOPWISE_DEMO_CLIENTS=1 gives three sample athletes a private bundle
    /// (3 of 10 left, 2 of 8 left — the orange case — and 22 of 30), so the
    /// Hub's client rings can be looked at; =clear takes them away. Demo
    /// store only (the seed's own guard); fixed ids, written once.
    private static func demoClients(_ dm: DataManager) {
        let mode = ProcessInfo.processInfo.environment["HOOPWISE_DEMO_CLIENTS"] ?? ""
        let plans = [(size: 10, used: 7), (size: 8, used: 6), (size: 30, used: 8)]
        let ids = plans.indices.map { id(300 + $0) }
        if mode == "clear" {
            for contract in dm.contracts where ids.contains(contract.id) { dm.deleteContract(contract) }
            return
        }
        guard mode == "1" else { return }
        let bought = Calendar.current.date(byAdding: .day, value: -20, to: Date()) ?? Date()
        for (i, plan) in plans.enumerated() where !dm.contracts.contains(where: { $0.id == ids[i] }) {
            let studentId = studentIds[i]
            guard dm.students.contains(where: { $0.id == studentId }) else { continue }
            let next = (dm.allContracts(for: studentId).map(\.contractNumber).max() ?? 0) + 1
            dm.addContract(Contract(id: ids[i], studentId: studentId, contractNumber: next, kind: .privateBundle,
                                    enrollmentDate: bought, pricePerSession: 300, bundleSize: plan.size,
                                    bundlePurchaseDate: bought,
                                    bundleSessionIds: (0..<plan.used).map { _ in UUID() }))
        }
        // …and a bonus shooting session yesterday evening, attended, 90 min.
        let bonusClient = studentIds[1]
        if dm.students.contains(where: { $0.id == bonusClient }),
           !dm.sessionEvents.contains(where: { $0.curriculum.bonus && $0.actualAttendeeIds.contains(bonusClient) }) {
            let cal = Calendar.current
            let day = cal.date(byAdding: .day, value: -1, to: cal.startOfDay(for: Date())) ?? Date()
            let start = cal.date(bySettingHour: 18, minute: 0, second: 0, of: day) ?? day
            _ = dm.createSession(SessionCreation.Intent(
                group: .privateClient(bonusClient), start: start, durationMinutes: 90,
                location: "Riverside Court", curriculum: .bonusShooting(minutes: 90),
                actualAttendeeIds: [bonusClient]))
        }
        // The second client gets two real private sessions: three days ago,
        // attended and charged; yesterday, attendance not marked.
        let client = studentIds[1]
        guard dm.students.contains(where: { $0.id == client }),
              !dm.sessionEvents.contains(where: { $0.attendeeIds.contains(client) && dm.eventIsPrivate($0) }) else { return }
        let cal = Calendar.current
        for (days, attended) in [(3, true), (1, false)] {
            let day = cal.date(byAdding: .day, value: -days, to: cal.startOfDay(for: Date())) ?? Date()
            let start = cal.date(bySettingHour: 16, minute: 0, second: 0, of: day) ?? day
            let result = dm.createSession(SessionCreation.Intent(
                group: .privateClient(client), start: start, durationMinutes: 60,
                location: "Riverside Court",
                actualAttendeeIds: attended ? [client] : []))
            if attended { dm.redeemPrivateAttendance(sessionId: result.session.id, studentId: client) }
        }
    }

    /// Deletes everything the sample wrote (its records carry fixed ids).
    private static func remove(_ dm: DataManager) {
        for session in dm.sessionEvents where session.programId == programId { dm.deleteSessionEvent(session) }
        if let program = dm.programs.first(where: { $0.id == programId }) { dm.deleteProgram(program) }
        for contract in dm.contracts where owns(student: contract.studentId) { dm.deleteContract(contract) }
        for student in dm.students where owns(student: student.id) { dm.deleteStudent(student) }
    }

    private static func write(_ dm: DataManager) {
        let cal = Calendar.current
        let now = Date()
        let today = cal.startOfDay(for: now)
        let started = cal.date(byAdding: .day, value: -33, to: today) ?? today

        // Staff and a venue.
        if !dm.staffCoaches.contains(where: { $0.id == coachIds[0] }) {
            dm.addStaffCoach(StaffCoach(id: coachIds[0], name: "Marcus Lee", chineseName: "李明",
                                        role: .head, accessLevel: .admin,
                                        specializations: ["Shooting", "Player development"], ageGroups: [.u10, .u12]))
            dm.addStaffCoach(StaffCoach(id: coachIds[1], name: "Anna Zhou", chineseName: "周安娜",
                                        role: .assistant, specializations: ["Footwork", "Defense"], ageGroups: [.u8, .u10]))
        }
        if !dm.locations.contains(where: { $0.id == venueId }) {
            dm.addLocation(Location(id: venueId, name: "Riverside Court", address: "88 Riverside Road",
                                    city: "Hangzhou", courtCount: 2))
        }

        // The athletes.
        for (i, a) in athletes.enumerated() where !dm.students.contains(where: { $0.id == studentIds[i] }) {
            var student = Student(id: studentIds[i], name: a.name, chineseName: a.chinese,
                                  avatarColor: AvatarColor.allCases[i % AvatarColor.allCases.count])
            student.setSchoolGrade(a.grade)
            // Five weeks ago a step lower on half the skills — so growth shows.
            var then = SkillsEvaluation()
            for (k, (axis, r)) in zip(DrillAttribute.allCases, a.ratings).enumerated() {
                then.setRating(max(1, r - (k + i) % 2), for: axis)
            }
            then.swept = true
            then.lastEvaluatedDate = cal.date(byAdding: .day, value: -35, to: now)
            var skills = SkillsEvaluation()
            for (axis, r) in zip(DrillAttribute.allCases, a.ratings) { skills.setRating(r, for: axis) }
            skills.swept = true
            skills.recordEvaluation(replacing: then, at: cal.date(byAdding: .day, value: -3, to: now) ?? now)
            let player = Player(studentId: student.id, jerseyNumber: 4 + i,
                                parentInfo: ParentInfo(name: a.guardian, relationship: "Parent",
                                                       phone: String(format: "138 0000 %04d", 1000 + i)),
                                skills: skills)
            dm.addStudent(student, player: player)
        }

        // The class.
        var program = Program(id: programId, name: className, ageGroup: .u10, durationWeeks: 12,
                              description: "Fundamentals and small-sided games for U10 players.",
                              coachId: coachIds[0], status: .active, colorHex: "#1F6FEB",
                              startDate: started, endDate: cal.date(byAdding: .day, value: 50, to: today),
                              recurringDays: [.tuesday, .thursday, .saturday],
                              defaultSessionTime: cal.date(bySettingHour: 17, minute: 0, second: 0, of: today),
                              defaultSessionDurationMinutes: 60,
                              locationId: venueId, locationName: "Riverside Court", usesPhases: false)
        program.enrolledStudentIds = []
        dm.addProgram(program)
        for sid in studentIds { dm.addStudentEnrollment(studentId: sid, programId: programId) }

        // A 24-session balance each, bought the day the class started.
        for (i, sid) in studentIds.enumerated() where !dm.contracts.contains(where: { $0.id == contractId(i) }) {
            let next = (dm.allContracts(for: sid).map(\.contractNumber).max() ?? 0) + 1
            dm.addContract(Contract(id: contractId(i), studentId: sid, contractNumber: next, kind: .group,
                                    enrollmentDate: started, pricePerSession: 150, bundleSize: 24,
                                    bundlePurchaseDate: started,
                                    payments: [ContractPayment(date: started, amount: 3600)],
                                    sessionMinutes: 60))
        }

        // Every Tue / Thu / Sat from the start to three weeks ahead.
        let weekdays: Set<Int> = [3, 5, 7]
        var day = started
        var n = 0
        let seriesId = id(3)
        while let end = cal.date(byAdding: .day, value: 21, to: today), day <= end {
            defer { day = cal.date(byAdding: .day, value: 1, to: day) ?? end.addingTimeInterval(86_400) }
            guard weekdays.contains(cal.component(.weekday, from: day)) else { continue }
            let hour = cal.component(.weekday, from: day) == 7 ? 10 : 17
            guard let start = cal.date(bySettingHour: hour, minute: 0, second: 0, of: day) else { continue }
            let past = start.addingTimeInterval(3600) < now
            var intent = SessionCreation.Intent(group: .program(programId), start: start, durationMinutes: 60,
                                                status: past ? .completed : .scheduled)
            intent.seriesId = seriesId
            var session = dm.createSession(intent).session
            n += 1
            guard past else { continue }

            // Who came: nearly everyone; a few excused or absent, varied.
            var states: [UUID: AttendanceTriState] = [:]
            for (i, sid) in studentIds.enumerated() {
                let r = (n * 7 + i * 3) % 23
                states[sid] = r == 0 ? .absent : r == 5 ? .excused : .present
            }
            let present = studentIds.filter { states[$0] == .present }
            session.games = [game(session.id, number: 1, players: present, seed: n * 2),
                             game(session.id, number: 2, players: present, seed: n * 2 + 1)]
            session.manOfTheMatchId = bestPlayer(in: session.games)
            session.rating = 3 + (n % 3)
            dm.updateSessionEvent(session, keepLiveFields: false)
            dm.setStudentAttendanceStates(sessionId: session.id, states: states)
        }
    }

    // MARK: Games

    /// A small deterministic random: the same season every time.
    private struct Dice {
        var state: UInt64
        mutating func next() -> Double {
            state = state &* 6364136223846793005 &+ 1442695040888963407
            return Double(state >> 33) / Double(1 << 31)
        }
    }

    private static func game(_ sessionId: UUID, number: Int, players: [UUID], seed: Int) -> SessionGame {
        var dice = Dice(state: UInt64(seed * 7919 + 17))
        // Two teams, dealt alternately from the list reordered by the seed.
        let shuffled = players.enumerated().sorted { ($0.offset * 5 + seed) % 7 < ($1.offset * 5 + seed) % 7 }.map(\.element)
        var black = GameTeam(name: "Black", colorHex: "#1C1C1E", playerIds: [])
        var white = GameTeam(name: "White", colorHex: "#F5F5F5", playerIds: [])
        for (i, p) in shuffled.enumerated() { if i % 2 == 0 { black.playerIds.append(p) } else { white.playerIds.append(p) } }
        black.starters = min(5, black.playerIds.count)
        white.starters = min(5, white.playerIds.count)
        let minutes = 8
        var g = SessionGame(sessionId: sessionId, gameNumber: number, gameType: .twoTeam, teams: [black, white],
                            durationMinutes: minutes, basketValue: 2, status: .completed)
        g.activeTeamIds = [black.id, white.id]
        g.tracksShots = true
        g.playersPerSide = 5

        var stats: [UUID: SessionPlayerStats] = [:]
        var seconds: [UUID: Int] = [:]
        for team in [black, white] {
            for (slot, p) in team.playerIds.enumerated() {
                stats[p] = SessionPlayerStats(playerId: p, gameId: g.id, teamId: team.id)
                // Starters play most of the game, the sixth man the rest.
                seconds[p] = slot < 5 ? Int(Double(minutes * 60) * (0.75 + 0.25 * dice.next())) : minutes * 20
            }
        }
        func profile(_ p: UUID) -> Athlete { athletes[studentIds.firstIndex(of: p) ?? 0] }

        // Baskets: each team gets 6–11 possessions that score.
        for team in [black, white] {
            let possessions = 6 + Int(dice.next() * 6)
            for _ in 0..<possessions {
                let scorer = pick(team.playerIds, &dice) { profile($0).scoring }
                let assisted = dice.next() < 0.45
                let assister = assisted ? pick(team.playerIds.filter { $0 != scorer }, &dice) { profile($0).passing } : nil
                let three = dice.next() < 0.12
                let points = three ? 3 : 2
                g.baskets.append(GameBasket(scorerId: scorer, assisterId: assister, points: points, teamId: team.id))
                stats[scorer]?.points += points
                if let assister { stats[assister]?.assists += 1 }
                g.teamScores[team.id, default: 0] += points
            }
            // Misses, rebounds, steals, blocks, turnovers, fouls.
            for p in team.playerIds {
                let a = profile(p)
                stats[p]?.misses = Int(dice.next() * (1 + 4 * a.scoring))
                stats[p]?.rebounds = Int(dice.next() * (1 + 5 * a.boards))
                stats[p]?.steals = dice.next() < 0.25 + 0.4 * a.defense ? 1 + Int(dice.next() * 2 * a.defense) : 0
                stats[p]?.blocks = dice.next() < 0.2 * a.defense + 0.1 * a.boards ? 1 : 0
                stats[p]?.turnovers = dice.next() < 0.45 ? 1 + Int(dice.next() * 1.6) : 0
                stats[p]?.fouls = dice.next() < 0.4 ? 1 + Int(dice.next() * 2) : 0
            }
        }
        g.playerStats = stats.values.sorted { $0.playerId.uuidString < $1.playerId.uuidString }
        g.secondsOnCourt = seconds
        let b = g.teamScores[black.id] ?? 0, w = g.teamScores[white.id] ?? 0
        g.winningTeamId = b == w ? nil : (b > w ? black.id : white.id)
        return g
    }

    /// Picks one of `ids`, weighted by `weight` (never zero).
    private static func pick(_ ids: [UUID], _ dice: inout Dice, weight: (UUID) -> Double) -> UUID {
        let weights = ids.map { max(0.05, weight($0)) }
        var r = dice.next() * weights.reduce(0, +)
        for (id, w) in zip(ids, weights) {
            r -= w
            if r <= 0 { return id }
        }
        return ids.last!
    }

    private static func bestPlayer(in games: [SessionGame]) -> UUID? {
        var total: [UUID: Int] = [:]
        for g in games { for s in g.playerStats { total[s.playerId, default: 0] += s.points + s.rebounds + 2 * s.assists } }
        return total.max { $0.value < $1.value }?.key
    }
}
#endif
