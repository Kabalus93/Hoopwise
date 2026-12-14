import Foundation
import SwiftUI

// MARK: - Curriculum Section
enum CurriculumSection: String, CaseIterable {
    case warmup = "WARMUP"
    case main = "SKILLS"
    case cooldown = "GAME"
    
    var displayName: String {
        switch self {
        case .warmup: return "Warmup"
        case .main: return "Skills"
        case .cooldown: return "Game"
        }
    }
    
    var icon: String {
        switch self {
        case .warmup: return "flame.fill"
        case .main: return "figure.basketball"
        case .cooldown: return "trophy.fill"
        }
    }
    
    var color: Color {
        switch self {
        case .warmup: return .orange
        case .main: return .blue
        case .cooldown: return .green
        }
    }
}

// MARK: - Session Access Mode
/// Single-coach app — every entry point has full CRUD. The two cases are
/// kept around for API compatibility with existing call sites and may still
/// affect chrome (e.g. which buttons are emphasised), but no permission
/// gating remains.
enum SessionAccessMode {
    case architect   // Accessed from Program/Phase view
    case execution   // Accessed from Calendar view

    var canCreate: Bool { true }
    var canDelete: Bool { true }
    var canEdit: Bool { true }
    var canTakeAttendance: Bool { true }
    var canAddNotes: Bool { true }
}

enum SessionType: String, Codable, CaseIterable {
    case training, scrimmage, gamePrep, recovery, assessment
    /// A practice of one of the coach's Teams (Hub → Teams, November 2026):
    /// roster from the team, never billed, opens on its Plan.
    case teamPractice
    /// A GAME of one of the coach's Teams against an opponent (23 Nov 2026 —
    /// Models/GamePlan.swift): scheduled and planned from the team page,
    /// roster from the team, never billed, scored against the opponent.
    case game

    /// Scrimmages, game prep and team practice can have organization coaches
    /// on the floor.
    var takesCoachesAsPlayers: Bool { self == .scrimmage || self == .gamePrep || self == .teamPractice || self == .game }
    
    var displayName: String {
        switch self {
        case .training: return "Training"
        case .scrimmage: return "Scrimmage"
        case .gamePrep: return "Game Prep"
        case .recovery: return "Recovery"
        case .assessment: return "Assessment"
        case .teamPractice: return "Team Practice"
        case .game: return "Game"
        }
    }
    
    var icon: String {
        switch self {
        case .training: return "figure.basketball"
        case .scrimmage: return "sportscourt"
        case .gamePrep: return "clipboard"
        case .recovery: return "heart.circle"
        case .assessment: return "checklist"
        case .teamPractice: return "person.3.sequence.fill"
        case .game: return "flag.checkered"
        }
    }
}

// MARK: - Session Curriculum
/// Represents the plan/curriculum for a session (Skills, Warmup, Game sections)
struct SessionCurriculum: Codable, Hashable {
    var warmupDrillIds: [UUID]
    var skillDrillIds: [UUID]
    var gameDrillIds: [UUID]
    var warmupMinutes: Int
    var skillsMinutes: Int
    var gameMinutes: Int
    var notes: String?
    /// Plays from the Hub's Plays library this session runs, in order
    /// (November 2026, Luther). Inside the curriculum JSON, so no schema
    /// change; a plan saved before this has none.
    var plays: [SessionPlayRef]
    /// Organization coaches taking part in a scrimmage or game prep session
    /// (November 2026, Luther): on its roster with a Coach tag and pickable
    /// for game teams, never charged, never in attendance or athlete stats.
    /// Inside the curriculum JSON, so no schema change.
    var coachIds: [UUID]
    /// The Team (Hub → Teams) a team practice belongs to. In the curriculum
    /// JSON — no schema change.
    var teamId: UUID?
    /// Tracked shooting drills' results (20 Nov 2026 — ShootingTest.swift):
    /// one run per tracked drill in the plan. In the curriculum JSON.
    var shooting: [ShootingRun] = []
    /// The coach's own tracked drills' results (23 Nov 2026 —
    /// CustomTracking.swift). Its own key, written by setSessionTracking.
    var tracked: [TrackedRun] = []
    /// A team GAME's plan (23 Nov 2026 — GamePlan.swift): opponent, lineup,
    /// keys, opponent notes. In the curriculum JSON; nil on everything else.
    var gamePlan: GamePlan? = nil
    /// Game RULES for this class — "3-second offense", "No dribble", "No
    /// steals", or one of the library's rule options (27 Nov 2026, Luther:
    /// "add here can be adding a rule or a play"). In the curriculum JSON,
    /// written only when there are some.
    var rules: [SessionRule] = []
    /// The Guide plan this session was filled from (1 Dec 2026 — GuideClass.
    /// swift): pathway, phase, session number and the keys it put in. In the
    /// curriculum JSON, written only when set; plans that move on carry it.
    var guide: GuideSessionRef? = nil
    /// The coach's Guide ratings in this session (2 Dec 2026 — GuideRating.
    /// swift): athlete × rung → not yet / sometimes / most of the time. Its
    /// own key, written only when there are some; setGuideRatings writes it.
    var guideRatings: [GuideRating] = []
    /// Clips for this session (3 Dec 2026 — SessionClips.swift): videos and
    /// photos in the coach's Photos library, named, never copied. Its own
    /// key, written only when there are some; setSessionClips writes it.
    var clips: [SessionClip] = []
    /// GAME PREP (4 Dec 2026): the game this session prepares for — a team's
    /// game on the calendar, or an opponent typed in. Its own key, written
    /// only when set; it stays with its session when plans move on.
    var prep: GamePrep? = nil
    /// Athletes the coach REFUNDED for this session (audit #1): redemption
    /// never charges them for it again. Its own key, written only when there
    /// are some; only refundAndRemember writes it, and whole-session saves
    /// keep the stored list.
    var refundedAthletes: [UUID] = []
    /// A BONUS SHOOTING SESSION (12 Dec 2026, Luther: "bonus shooting sessions
    /// that last an hour or an hour and a half … aren't deducted from the
    /// bundle"): never charged, never pay-per-session revenue, tagged Bonus.
    /// Its own key, written only when true; set at creation and kept by every
    /// save, Regenerate and a plan that moves on (it is the session's, not the
    /// plan's). An older build ignores it and would charge a mark made there.
    var bonus = false
    
    init(warmupDrillIds: [UUID] = [], skillDrillIds: [UUID] = [], gameDrillIds: [UUID] = [],
         warmupMinutes: Int = 30, skillsMinutes: Int = 30, gameMinutes: Int = 30, notes: String? = nil,
         plays: [SessionPlayRef] = [], coachIds: [UUID] = [], teamId: UUID? = nil) {
        self.teamId = teamId
        self.warmupDrillIds = warmupDrillIds
        self.skillDrillIds = skillDrillIds
        self.gameDrillIds = gameDrillIds
        self.warmupMinutes = warmupMinutes
        self.skillsMinutes = skillsMinutes
        self.gameMinutes = gameMinutes
        self.notes = notes
        self.plays = plays
        self.coachIds = coachIds
    }

    private enum CodingKeys: String, CodingKey {
        case warmupDrillIds, skillDrillIds, gameDrillIds, warmupMinutes, skillsMinutes, gameMinutes, notes, plays
        case coachIds, teamId, shooting, tracked, gamePlan, rules, guide, guideRatings, clips, prep, refundedAthletes, bonus
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        warmupDrillIds = try c.decode([UUID].self, forKey: .warmupDrillIds)
        skillDrillIds = try c.decode([UUID].self, forKey: .skillDrillIds)
        gameDrillIds = try c.decode([UUID].self, forKey: .gameDrillIds)
        warmupMinutes = try c.decode(Int.self, forKey: .warmupMinutes)
        skillsMinutes = try c.decode(Int.self, forKey: .skillsMinutes)
        gameMinutes = try c.decode(Int.self, forKey: .gameMinutes)
        notes = try c.decodeIfPresent(String.self, forKey: .notes)
        plays = try c.decodeIfPresent([SessionPlayRef].self, forKey: .plays) ?? []
        coachIds = try c.decodeIfPresent([UUID].self, forKey: .coachIds) ?? []
        teamId = try c.decodeIfPresent(UUID.self, forKey: .teamId)
        shooting = (try? c.decodeIfPresent([ShootingRun].self, forKey: .shooting)) ?? []
        tracked = (try? c.decodeIfPresent([TrackedRun].self, forKey: .tracked)) ?? []
        gamePlan = try? c.decodeIfPresent(GamePlan.self, forKey: .gamePlan)
        rules = (try? c.decodeIfPresent([SessionRule].self, forKey: .rules)) ?? []
        guide = try? c.decodeIfPresent(GuideSessionRef.self, forKey: .guide)
        guideRatings = (try? c.decodeIfPresent([GuideRating].self, forKey: .guideRatings)) ?? []
        clips = (try? c.decodeIfPresent([SessionClip].self, forKey: .clips)) ?? []
        prep = try? c.decodeIfPresent(GamePrep.self, forKey: .prep)
        refundedAthletes = (try? c.decodeIfPresent([UUID].self, forKey: .refundedAthletes)) ?? []
        bonus = (try? c.decodeIfPresent(Bool.self, forKey: .bonus)) ?? false
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(warmupDrillIds, forKey: .warmupDrillIds)
        try c.encode(skillDrillIds, forKey: .skillDrillIds)
        try c.encode(gameDrillIds, forKey: .gameDrillIds)
        try c.encode(warmupMinutes, forKey: .warmupMinutes)
        try c.encode(skillsMinutes, forKey: .skillsMinutes)
        try c.encode(gameMinutes, forKey: .gameMinutes)
        try c.encodeIfPresent(notes, forKey: .notes)
        try c.encode(plays, forKey: .plays)
        try c.encode(coachIds, forKey: .coachIds)
        try c.encodeIfPresent(teamId, forKey: .teamId)
        try c.encode(shooting, forKey: .shooting)
        try c.encode(tracked, forKey: .tracked)
        try c.encodeIfPresent(gamePlan, forKey: .gamePlan)
        if !rules.isEmpty { try c.encode(rules, forKey: .rules) }
        try c.encodeIfPresent(guide, forKey: .guide)
        if !guideRatings.isEmpty { try c.encode(guideRatings, forKey: .guideRatings) }
        if !clips.isEmpty { try c.encode(clips, forKey: .clips) }
        if let prep, !prep.isEmpty { try c.encode(prep, forKey: .prep) }
        if !refundedAthletes.isEmpty { try c.encode(refundedAthletes, forKey: .refundedAthletes) }
        if bonus { try c.encode(true, forKey: .bonus) }
    }

    /// The bonus shooting plan: 5-Spot Threes, 5-Spot Twos and Free Throws
    /// as Skills for the whole length.
    static func bonusShooting(minutes: Int) -> SessionCurriculum {
        var plan = SessionCurriculum(skillDrillIds: [ShootingDrill.threes, .twos, .freeThrows].map(\.drillId),
                                     warmupMinutes: 0, skillsMinutes: minutes, gameMinutes: 0)
        plan.bonus = true
        return plan
    }
    
    var totalDrillCount: Int { warmupDrillIds.count + skillDrillIds.count + gameDrillIds.count }
    var totalMinutes: Int { warmupMinutes + skillsMinutes + gameMinutes }
}

/// One game rule in a session's plan: the coach's own words, or a library
/// rule option (its key, so it reads in the app's language and keeps its
/// "how it runs").
struct SessionRule: Codable, Hashable, Identifiable {
    var id = UUID()
    var text: String
    var libraryKey: String? = nil

    var activity: LibraryActivity? {
        libraryKey.flatMap { key in ActivityLibrary.shared.items.first { $0.key == key } }
    }
    var title: String { activity?.displayName ?? text }
    var detail: String? { activity?.localizedHowItRuns }

    /// Constraints a coach often puts on a game, in the app's language (both
    /// apps' rule sheets).
    static func common(chinese: Bool) -> [String] {
        chinese ? ["进攻3秒内出手", "不许运球", "不许抢断", "每人必须触球才能投篮", "只能用弱侧手运球", "投篮前至少传3次"]
                : ["3-second offense", "No dribble", "No steals", "Everyone touches the ball before a shot",
                   "Weak hand only", "Three passes before a shot"]
    }
}

enum SessionEventStatus: String, Codable, CaseIterable {
    case scheduled, inProgress, completed, cancelled, skipped
    
    var displayName: String {
        switch self {
        case .scheduled: return "Scheduled"
        case .inProgress: return "In Progress"
        case .completed: return "Completed"
        case .cancelled: return "Cancelled"
        case .skipped: return "Skipped"
        }
    }
    
    var color: String {
        switch self {
        case .scheduled: return "blue"
        case .inProgress: return "orange"
        case .completed: return "green"
        case .cancelled: return "red"
        case .skipped: return "gray"
        }
    }
}


// MARK: - Session Game Models

/// Type of in-session game
enum SessionGameType: String, Codable, CaseIterable {
    case twoTeam = "twoTeam"              // Traditional 2 teams, winner stays on
    case continuousFullCourt = "continuous" // 3 teams: one attacks, two defend each basket
    case battleRoyal = "battleRoyal"      // 1v all - individual competition, no teams
    
    var displayName: String {
        switch self {
        case .twoTeam: return "Regular"
        case .continuousFullCourt: return "Continuous"
        case .battleRoyal: return "Battle Royal"
        }
    }
    
    var localizedName: String {
        let isChinese = LocalizationManager.shared.currentLanguage == .chinese
        switch self {
        case .twoTeam: return isChinese ? "常规赛" : "Regular"
        case .continuousFullCourt: return isChinese ? "全场轮转" : "Continuous"
        case .battleRoyal: return isChinese ? "大乱斗" : "Battle Royal"
        }
    }
    
    var description: String {
        switch self {
        case .twoTeam: return "2 teams on court, winner stays, loser rotates out"
        case .continuousFullCourt: return "3 teams: one attacks, two defend each basket"
        case .battleRoyal: return "1 vs All - ball holder attacks, everyone else defends"
        }
    }
    
    var localizedDescription: String {
        let isChinese = LocalizationManager.shared.currentLanguage == .chinese
        switch self {
        case .twoTeam: return isChinese ? "两队上场，赢的留下，输的轮换" : "2 teams on court, winner stays"
        case .continuousFullCourt: return isChinese ? "3队轮转：1队进攻，2队防守" : "3 teams rotate: 1 attacks, 2 defend"
        case .battleRoyal: return isChinese ? "一人对所有人，持球者进攻" : "1 vs All - ball holder attacks"
        }
    }
    
    var icon: String {
        switch self {
        case .twoTeam: return "person.2.fill"
        case .continuousFullCourt: return "arrow.triangle.2.circlepath"
        case .battleRoyal: return "crown.fill"
        }
    }
    
    var requiredTeams: Int {
        switch self {
        case .twoTeam: return 2
        case .continuousFullCourt: return 3
        case .battleRoyal: return 0  // No teams needed
        }
    }
    
    /// Whether this game type uses teams or individual players
    var isIndividual: Bool {
        self == .battleRoyal
    }
    
    /// Whether assists are tracked for this game type
    var tracksAssists: Bool {
        self != .battleRoyal  // No assists in 1v all
    }
}

/// Team role in continuous full court game
enum TeamRole: String, Codable {
    case attacking    // Team with the ball, attacks both baskets
    case defendingA   // Defends basket A
    case defendingB   // Defends basket B
    case waiting      // Off-court, waiting to play
    
    var displayName: String {
        let isChinese = LocalizationManager.shared.currentLanguage == .chinese
        switch self {
        case .attacking: return isChinese ? "进攻" : "Attacking"
        case .defendingA: return isChinese ? "防守A" : "Defense A"
        case .defendingB: return isChinese ? "防守B" : "Defense B"
        case .waiting: return isChinese ? "等待" : "Waiting"
        }
    }
}

/// A team created for an in-session scrimmage game
struct GameTeam: Codable, Hashable, Identifiable {
    let id: UUID
    var name: String
    var colorHex: String
    var playerIds: [UUID]
    var role: TeamRole?           // For continuous full court games
    var wins: Int                 // Track wins for winner-stays-on
    var losses: Int               // Track losses
    /// How many of the first playerIds START (20 Nov 2026 — the setup
    /// page's starter slots); the rest are the bench. nil = older games.
    var starters: Int? = nil
    
    init(id: UUID = UUID(), name: String, colorHex: String, playerIds: [UUID] = [], 
         role: TeamRole? = nil, wins: Int = 0, losses: Int = 0) {
        self.id = id
        self.name = name
        self.colorHex = colorHex
        self.playerIds = playerIds
        self.role = role
        self.wins = wins
        self.losses = losses
    }
    
    // Custom decoder for backward compatibility (wins/losses may be missing)
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        name = try container.decode(String.self, forKey: .name)
        colorHex = try container.decode(String.self, forKey: .colorHex)
        playerIds = try container.decode([UUID].self, forKey: .playerIds)
        role = try container.decodeIfPresent(TeamRole.self, forKey: .role)
        wins = try container.decodeIfPresent(Int.self, forKey: .wins) ?? 0
        losses = try container.decodeIfPresent(Int.self, forKey: .losses) ?? 0
        starters = try? container.decodeIfPresent(Int.self, forKey: .starters)
    }
    
    private enum CodingKeys: String, CodingKey {
        case id, name, colorHex, playerIds, role, wins, losses, starters
    }
    
    /// Common shirt colors first (the ones you'd actually see on a court),
    /// then less common picks. Order matters: addTeam picks the next unused.
    static let presetColors: [(name: String, hex: String)] = [
        ("Black",  "#1A1A1A"),
        ("White",  "#F5F5F5"),
        ("Yellow", "#F5C518"),
        ("Red",    "#E74C3C"),
        ("Blue",   "#3B82F6"),
        ("Green",  "#22C55E"),
        ("Orange", "#F59E0B"),
        ("Purple", "#8B5CF6"),
        ("Pink",   "#EC4899"),
        ("Cyan",   "#06B6D4")
    ]
    
    /// The team's name as shown: a preset colour's name reads as its animal
    /// ("Red" → "Red Dragons" / 红龙队, TeamMascot — 8 Dec 2026); a name the
    /// coach typed stays as typed.
    static func localizedColorName(_ englishName: String) -> String {
        let isChinese = LocalizationManager.shared.currentLanguage == .chinese
        if let mascot = TeamMascot(colorName: englishName) { return mascot.name(chinese: isChinese) }
        return englishName
    }
}

/// Stored team configuration for remembering player assignments between games
struct SavedTeamConfiguration: Codable, Hashable, Identifiable {
    let id: UUID
    var programId: UUID?           // Associate with program for reuse
    var sessionId: UUID?           // Or specific session
    var teams: [GameTeam]
    var gameType: SessionGameType
    var lastUsed: Date
    var name: String?              // Optional name for the configuration
    
    init(id: UUID = UUID(), programId: UUID? = nil, sessionId: UUID? = nil,
         teams: [GameTeam], gameType: SessionGameType = .twoTeam,
         lastUsed: Date = Date(), name: String? = nil) {
        self.id = id
        self.programId = programId
        self.sessionId = sessionId
        self.teams = teams
        self.gameType = gameType
        self.lastUsed = lastUsed
        self.name = name
    }
}

/// Individual player stats for a single in-session game
struct SessionPlayerStats: Codable, Hashable, Identifiable {
    let id: UUID
    var playerId: UUID
    var gameId: UUID
    var teamId: UUID
    var points: Int
    var rebounds: Int
    var assists: Int
    var steals: Int
    var blocks: Int
    /// MISSED SHOTS (28 Nov 2026, Luther: "make shooting percentage a toggle
    /// … in the pregame settings"). Counted only in a game set up to track
    /// them (`SessionGame.tracksShots`); 0 everywhere else. Written only when
    /// above zero, and read by nothing but the shooting line — points, levels
    /// and every other number are untouched.
    var misses: Int = 0
    /// TURNOVERS (5 Dec 2026, Luther: "that gives the defender a steal and the
    /// ball-handler a turnover … add a separate TO button"): the ball lost —
    /// to a steal (the live screen's drag from STL onto who lost it) or on
    /// their own (the TO button). Written only when above zero; games played
    /// before it have none, and are never read as "no turnovers".
    var turnovers: Int = 0
    /// PERSONAL FOULS (6 Dec 2026, Luther: "add a foul button … consider what
    /// fouls means to our trove of data"). Recorded from the live screen's
    /// island (FOUL dragged onto a player). The `fouls` key was always written
    /// (as 0 from 26 Nov 2026, when nothing recorded them — a build from
    /// before then requires it), so older builds read the real count too.
    /// Games that recorded none are never read as "no fouls" (`countsFouls`).
    var fouls: Int = 0
    /// MISSES BY THE SHOT'S VALUE (13 Dec 2026, Luther: "when 1 is selected a
    /// missed shot is a missed free throw, a missed 2 when 2 pts is selected
    /// and a missed 3 when 3pts"): "1" / "2" / "3" → count. `misses` stays the
    /// total (older builds read it); misses logged before this have no value
    /// here and are read at the game's standard value. Written only when set.
    var missesByValue: [String: Int]? = nil

    init(id: UUID = UUID(), playerId: UUID, gameId: UUID, teamId: UUID,
         points: Int = 0, rebounds: Int = 0, assists: Int = 0,
         steals: Int = 0, blocks: Int = 0) {
        self.id = id
        self.playerId = playerId
        self.gameId = gameId
        self.teamId = teamId
        self.points = points
        self.rebounds = rebounds
        self.assists = assists
        self.steals = steals
        self.blocks = blocks
    }

    private enum CodingKeys: String, CodingKey {
        case id, playerId, gameId, teamId, points, rebounds, assists, steals, blocks, fouls, misses, turnovers
        case missesByValue
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        playerId = try c.decode(UUID.self, forKey: .playerId)
        gameId = try c.decode(UUID.self, forKey: .gameId)
        teamId = try c.decode(UUID.self, forKey: .teamId)
        points = try c.decodeIfPresent(Int.self, forKey: .points) ?? 0
        rebounds = try c.decodeIfPresent(Int.self, forKey: .rebounds) ?? 0
        assists = try c.decodeIfPresent(Int.self, forKey: .assists) ?? 0
        steals = try c.decodeIfPresent(Int.self, forKey: .steals) ?? 0
        blocks = try c.decodeIfPresent(Int.self, forKey: .blocks) ?? 0
        misses = (try? c.decodeIfPresent(Int.self, forKey: .misses)) ?? 0
        turnovers = (try? c.decodeIfPresent(Int.self, forKey: .turnovers)) ?? 0
        fouls = (try? c.decodeIfPresent(Int.self, forKey: .fouls)) ?? 0
        missesByValue = try? c.decodeIfPresent([String: Int].self, forKey: .missesByValue)
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(playerId, forKey: .playerId)
        try c.encode(gameId, forKey: .gameId)
        try c.encode(teamId, forKey: .teamId)
        try c.encode(points, forKey: .points)
        try c.encode(rebounds, forKey: .rebounds)
        try c.encode(assists, forKey: .assists)
        try c.encode(steals, forKey: .steals)
        try c.encode(blocks, forKey: .blocks)
        try c.encode(fouls, forKey: .fouls)   // always written: builds from before 26 Nov 2026 require it
        if misses > 0 { try c.encode(misses, forKey: .misses) }
        if turnovers > 0 { try c.encode(turnovers, forKey: .turnovers) }
        if let missesByValue, !missesByValue.isEmpty { try c.encode(missesByValue, forKey: .missesByValue) }
    }
    
    var hasStats: Bool { points > 0 || rebounds > 0 || assists > 0 || steals > 0 || blocks > 0 || misses > 0 || turnovers > 0 || fouls > 0 }
}

/// A GAME IN QUARTERS (13 Dec 2026, Luther). By TIME: `count` quarters of
/// `minutes` each — the clock stops at the end of each one. By POINTS: a
/// quarter ends when a team reaches the next milestone (`points` × quarter —
/// 30, 60, 90, 120), and the first team to `points` × `count` wins.
nonisolated struct GamePeriods: Codable, Hashable, Sendable {
    enum Mode: String, Codable, CaseIterable { case time, points }
    var mode: Mode
    var count: Int = 4
    var minutes: Int = 10
    var points: Int = 30

    init(mode: Mode, count: Int = 4, minutes: Int = 10, points: Int = 30) {
        self.mode = mode
        self.count = max(1, count)
        self.minutes = max(1, minutes)
        self.points = max(1, points)
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        mode = (try? c.decode(Mode.self, forKey: .mode)) ?? .time
        count = max(1, (try? c.decode(Int.self, forKey: .count)) ?? 4)
        minutes = max(1, (try? c.decode(Int.self, forKey: .minutes)) ?? 10)
        points = max(1, (try? c.decode(Int.self, forKey: .points)) ?? 30)
    }

    /// The winning total in a game played to points ("first to 120").
    var target: Int { points * count }
    var quarterSeconds: Int { minutes * 60 }

    /// The quarter being played: by time from the clock's seconds, by points
    /// from the highest score. Past the last one it stays the last.
    func quarter(clock seconds: Int, topScore: Int) -> Int {
        switch mode {
        case .time: return min(count, seconds / quarterSeconds + 1)
        case .points: return min(count, topScore / points + 1)
        }
    }

    /// Played to points and a team has reached the winning total.
    func finished(topScore: Int) -> Bool { mode == .points && topScore >= target }

    /// The milestone the quarter being played ends at (points only).
    func milestone(topScore: Int) -> Int { min(target, quarter(clock: 0, topScore: topScore) * points) }

    /// "Q2" — or the quarter's name in Chinese ("第2节").
    static func label(_ q: Int, chinese: Bool) -> String { chinese ? "第\(q)节" : "Q\(q)" }

    /// What the settings chip says: "4 × 10 min", "To 120 · 30 a quarter".
    func summary(chinese: Bool) -> String {
        switch mode {
        case .time: return chinese ? "\(count) 节 × \(minutes) 分钟" : "\(count) × \(minutes) min"
        case .points: return chinese ? "先到 \(target) 分 · 每节 \(points)" : "To \(target) · \(points) a quarter"
        }
    }
}

/// Each team's score when a quarter ended (14 Dec 2026).
struct QuarterEnd: Codable, Hashable {
    var quarter: Int
    var scores: [UUID: Int]
}

/// Shots of one kind: made of taken.
struct ShotTally: Hashable {
    var made = 0
    var attempts = 0
    static func + (a: ShotTally, b: ShotTally) -> ShotTally { ShotTally(made: a.made + b.made, attempts: a.attempts + b.attempts) }
    /// "3/7".
    var text: String { "\(made)/\(attempts)" }
}

/// One steal with the player it was taken from (5 Dec 2026): who stole the
/// ball, who lost it, and their teams. Only steals the coach attributed are
/// logged — a loose ball or a deflection is a steal with no entry here.
struct GameSteal: Codable, Hashable, Identifiable {
    var id = UUID()
    var stealerId: UUID
    var loserId: UUID
    /// The stealer's team, and the team that lost the ball.
    var teamId: UUID
    var loserTeamId: UUID
}

/// One basket in a game's log: who scored, who passed (nil = made on his
/// own), how many points, for which team. The TIME of the basket is no
/// longer kept (26 Nov 2026 — nothing read it); the `at` key is still
/// written, as a fixed date, because a build from before this requires it.
struct GameBasket: Codable, Hashable, Identifiable {
    let id: UUID
    var scorerId: UUID
    var assisterId: UUID?
    var points: Int
    var teamId: UUID

    init(id: UUID = UUID(), scorerId: UUID, assisterId: UUID? = nil, points: Int, teamId: UUID) {
        self.id = id
        self.scorerId = scorerId
        self.assisterId = assisterId
        self.points = points
        self.teamId = teamId
    }

    private enum CodingKeys: String, CodingKey { case id, scorerId, assisterId, points, teamId, at }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        scorerId = try c.decode(UUID.self, forKey: .scorerId)
        assisterId = try c.decodeIfPresent(UUID.self, forKey: .assisterId)
        points = try c.decode(Int.self, forKey: .points)
        teamId = try c.decode(UUID.self, forKey: .teamId)
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(scorerId, forKey: .scorerId)
        try c.encodeIfPresent(assisterId, forKey: .assisterId)
        try c.encode(points, forKey: .points)
        try c.encode(teamId, forKey: .teamId)
        try c.encode(Date(timeIntervalSinceReferenceDate: 0), forKey: .at)   // for builds from before 26 Nov 2026
    }
}

enum SessionGameStatus: String, Codable, CaseIterable {
    case setup, ready, inProgress, paused, completed
    
    var displayName: String {
        switch self {
        case .setup: return "Setup"
        case .ready: return "Ready"
        case .inProgress: return "In Progress"
        case .paused: return "Paused"
        case .completed: return "Completed"
        }
    }
}

enum StatType {
    case points(Int), rebound, assist, steal, block, miss, turnover, foul
}

/// A single scrimmage game within a session
struct SessionGame: Codable, Hashable, Identifiable {
    let id: UUID
    var sessionId: UUID
    var gameNumber: Int
    var gameType: SessionGameType     // Type of game (2-team or continuous)
    var teams: [GameTeam]
    var activeTeamIds: [UUID]         // Teams currently on court (2 for twoTeam, 3 for continuous)
    var teamScores: [UUID: Int]
    var playerStats: [SessionPlayerStats]
    var durationMinutes: Int
    /// What a basket is worth by default in this game (1, 2 or 3), chosen on
    /// the setup page — the coach changes it with the drill's focus. Stored
    /// inside the session's games JSON, so not a SwiftData column; games
    /// saved before it existed read 2.
    var basketValue: Int = 2
    /// UserDefaults key for the last standard value the coach chose.
    static let basketValueDefaultsKey = "game.standardBasketValue"
    var roundNumber: Int              // Current round within this game series
    var status: SessionGameStatus
    var startedAt: Date?
    var endedAt: Date?
    var winningTeamId: UUID?
    var notes: String?
    var createdAt: Date
    var updatedAt: Date
    /// Every basket as it was scored — scorer, passer, points (14 Nov 2026,
    /// Luther: "who assists who … gets his shots from assists or generates
    /// his own"). The stat lines keep only counts; this log is what lets the
    /// app read creation and chemistry. Inside the games JSON (no schema
    /// change); games scored before it have none and simply say nothing.
    var baskets: [GameBasket] = []
    /// The format — players a side on the floor (2 for 2v2 … 5 for 5v5),
    /// chosen on the setup page (20 Nov 2026, Luther). Each team's first
    /// `playersPerSide` playerIds are its STARTERS, the rest its bench.
    /// Inside the games JSON (no schema change); older games have none.
    var playersPerSide: Int? = nil
    /// Everyone who came ON or went OFF in a substitution once the game had
    /// started (20 Nov 2026) — they stepped on the floor, so they played.
    var subbedIds: [UUID] = []
    /// A team game's PLANNED SUBS (GamePlan.subs) already made or skipped,
    /// by id — carried to the next period so none is asked for twice.
    /// Optional in the games JSON; nil = none.
    var plannedSubsDone: [UUID]?
    /// This game counts MISSED shots too, so it has a shooting percentage
    /// (chosen on the setup page; nil / false = makes only, as before).
    var tracksShots: Bool?
    /// A COMMON BENCH (28 Nov 2026, Luther: "a common bench puts all the
    /// non-starters on a bench that makes them available to be subbed in for
    /// any team"): the players waiting, on no team. nil = each team keeps
    /// its own bench in its `playerIds`, as before.
    var commonBench: [UUID]?
    /// With a common bench: the team a player was on when they went back to
    /// the bench — they played for it, and are on no team's list any more.
    var benchTeams: [UUID: UUID]?
    /// TIME ON THE COURT (29 Nov 2026, Luther: "let MIN be how long the
    /// player is on the court during games while the in-game clock is
    /// running"): seconds each player spent on the floor with the clock
    /// running, counted on the live screen. Games JSON, optional — games
    /// played before it have none (their minutes are unknown, never guessed).
    var secondsOnCourt: [UUID: Int]?
    /// ON-COURT PLUS-MINUS (29 Nov 2026): every point scored while a player
    /// was on the floor — + for their team's, − for the other's — once the
    /// game had started. Games JSON, optional.
    var plusMinus: [UUID: Int]?
    /// WHO LOST THE BALL (5 Dec 2026): the steals the coach attributed —
    /// stealer and the player it was taken from. Games JSON, optional, written
    /// only when there are some. The counts live on the stat lines (`steals`,
    /// `turnovers`); this log is what links the two.
    var stealLog: [GameSteal]?
    /// THE GAME'S HISTORY (6 Dec 2026, Luther: "tap and hold should open
    /// the entire history allowing me to delete or change events"): every
    /// stat logged on the live screen, oldest first. Games JSON, optional —
    /// what Undo and the history sheet reverse or edit, so it survives the
    /// screen closing. Older games have none.
    var events: [GameStatAction]?
    /// QUARTERS (13 Dec 2026, Luther: "some games are played to a set amount
    /// of points per quarter … 30, 60, 90, 120 … first to 120. Some games are
    /// time based"). nil = one game, as before. Games JSON, written only when
    /// set; an older build plays it as one game.
    var periods: GamePeriods?
    /// THE GAME CLOCK (14 Dec 2026): its seconds as they stood when last
    /// written, so a game paused at a quarter's end reopens in that quarter
    /// (it restarted at 0:00 — Q1 again). Games JSON, optional.
    var clockSeconds: Int?
    /// EACH TEAM'S SCORE AT EACH QUARTER'S END (14 Dec 2026) — what splits a
    /// team without players (the Game Day score pad) by quarter. Games JSON,
    /// optional, only in games with quarters.
    var quarterEnds: [QuarterEnd]?
    /// HOW THE FLOOR IS ORDERED on the live screen (14 Dec 2026, Luther: a
    /// choice in the setup — "fixed (doesn't change during the game) or
    /// dynamic (continues predicting and arranging)"): a `FloorOrder` raw
    /// value. nil = fixed (what games made before the choice did). Games
    /// JSON, optional.
    var floorOrder: String?
    
    init(id: UUID = UUID(), sessionId: UUID, gameNumber: Int = 1,
         gameType: SessionGameType = .twoTeam, teams: [GameTeam] = [], 
         activeTeamIds: [UUID]? = nil, teamScores: [UUID: Int] = [:],
         playerStats: [SessionPlayerStats] = [], durationMinutes: Int = 10,
         basketValue: Int = 2,
         roundNumber: Int = 1, status: SessionGameStatus = .setup, 
         startedAt: Date? = nil, endedAt: Date? = nil,
         winningTeamId: UUID? = nil, notes: String? = nil,
         createdAt: Date = Date(), updatedAt: Date = Date()) {
        self.id = id
        self.sessionId = sessionId
        self.gameNumber = gameNumber
        self.gameType = gameType
        self.teams = teams
        // Default active teams to first N teams based on game type
        self.activeTeamIds = activeTeamIds ?? Array(teams.prefix(gameType.requiredTeams).map { $0.id })
        self.teamScores = teamScores
        self.playerStats = playerStats
        self.durationMinutes = durationMinutes
        self.basketValue = min(3, max(1, basketValue))
        self.roundNumber = roundNumber
        self.status = status
        self.startedAt = startedAt
        self.endedAt = endedAt
        self.winningTeamId = winningTeamId
        self.notes = notes
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }
    
    // Custom decoder to handle missing gameType (for backward compatibility)
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        sessionId = try container.decode(UUID.self, forKey: .sessionId)
        gameNumber = try container.decode(Int.self, forKey: .gameNumber)
        // Default to .twoTeam if gameType is missing (backward compatibility)
        gameType = try container.decodeIfPresent(SessionGameType.self, forKey: .gameType) ?? .twoTeam
        teams = try container.decode([GameTeam].self, forKey: .teams)
        activeTeamIds = try container.decodeIfPresent([UUID].self, forKey: .activeTeamIds) ?? []
        teamScores = try container.decode([UUID: Int].self, forKey: .teamScores)
        playerStats = try container.decode([SessionPlayerStats].self, forKey: .playerStats)
        durationMinutes = try container.decode(Int.self, forKey: .durationMinutes)
        basketValue = min(3, max(1, try container.decodeIfPresent(Int.self, forKey: .basketValue) ?? 2))
        roundNumber = try container.decodeIfPresent(Int.self, forKey: .roundNumber) ?? 1
        status = try container.decode(SessionGameStatus.self, forKey: .status)
        startedAt = try container.decodeIfPresent(Date.self, forKey: .startedAt)
        endedAt = try container.decodeIfPresent(Date.self, forKey: .endedAt)
        winningTeamId = try container.decodeIfPresent(UUID.self, forKey: .winningTeamId)
        notes = try container.decodeIfPresent(String.self, forKey: .notes)
        createdAt = try container.decodeIfPresent(Date.self, forKey: .createdAt) ?? Date()
        updatedAt = try container.decodeIfPresent(Date.self, forKey: .updatedAt) ?? Date()
        baskets = (try? container.decodeIfPresent([GameBasket].self, forKey: .baskets)) ?? []
        playersPerSide = try? container.decodeIfPresent(Int.self, forKey: .playersPerSide)
        subbedIds = (try? container.decodeIfPresent([UUID].self, forKey: .subbedIds)) ?? []
        plannedSubsDone = try? container.decodeIfPresent([UUID].self, forKey: .plannedSubsDone)
        tracksShots = try? container.decodeIfPresent(Bool.self, forKey: .tracksShots)
        commonBench = try? container.decodeIfPresent([UUID].self, forKey: .commonBench)
        benchTeams = try? container.decodeIfPresent([UUID: UUID].self, forKey: .benchTeams)
        secondsOnCourt = try? container.decodeIfPresent([UUID: Int].self, forKey: .secondsOnCourt)
        plusMinus = try? container.decodeIfPresent([UUID: Int].self, forKey: .plusMinus)
        stealLog = try? container.decodeIfPresent([GameSteal].self, forKey: .stealLog)
        events = try? container.decodeIfPresent([GameStatAction].self, forKey: .events)
        periods = try? container.decodeIfPresent(GamePeriods.self, forKey: .periods)
        clockSeconds = try? container.decodeIfPresent(Int.self, forKey: .clockSeconds)
        quarterEnds = try? container.decodeIfPresent([QuarterEnd].self, forKey: .quarterEnds)
        floorOrder = try? container.decodeIfPresent(String.self, forKey: .floorOrder)
    }
    
    private enum CodingKeys: String, CodingKey {
        case id, sessionId, gameNumber, gameType, teams, activeTeamIds, teamScores
        case playerStats, durationMinutes, basketValue, roundNumber, status, startedAt, endedAt
        case winningTeamId, notes, createdAt, updatedAt, baskets, playersPerSide, subbedIds
        case plannedSubsDone, tracksShots, commonBench, benchTeams, secondsOnCourt, plusMinus, stealLog, events
        case periods, clockSeconds, quarterEnds, floorOrder
    }

    /// Turnovers were recorded in this game (any player). A game with none is
    /// one where nobody counted them — never "nobody lost the ball".
    var countsTurnovers: Bool { playerStats.contains { $0.turnovers > 0 } }

    /// Fouls were recorded in this game (any player). A game with none is one
    /// where nobody counted them — never "nobody fouled".
    var countsFouls: Bool { playerStats.contains { $0.fouls > 0 } }

    /// A team's fouls in this game (a game is a period on the live screen).
    func teamFouls(_ teamId: UUID) -> Int {
        playerStats.filter { $0.teamId == teamId }.reduce(0) { $0 + $1.fouls }
    }

    /// A steal with the player it was taken from: the steal, their turnover,
    /// and the link between the two.
    mutating func addSteal(_ steal: GameSteal) {
        addStat(.steal, for: steal.stealerId, teamId: steal.teamId)
        addStat(.turnover, for: steal.loserId, teamId: steal.loserTeamId)
        stealLog = (stealLog ?? []) + [steal]
    }

    mutating func removeSteal(id: UUID) {
        guard let steal = stealLog?.first(where: { $0.id == id }) else { return }
        removeStat(.steal, for: steal.stealerId, teamId: steal.teamId)
        removeStat(.turnover, for: steal.loserId, teamId: steal.loserTeamId)
        stealLog?.removeAll { $0.id == id }
        if stealLog?.isEmpty == true { stealLog = nil }
    }

    /// A turnover tied to a steal already counted (the phone asks "taken
    /// from?" after the steal): the turnover and the link, not a second steal.
    mutating func attributeSteal(_ steal: GameSteal) {
        addStat(.turnover, for: steal.loserId, teamId: steal.loserTeamId)
        stealLog = (stealLog ?? []) + [steal]
    }

    mutating func removeAttribution(id: UUID) {
        guard let steal = stealLog?.first(where: { $0.id == id }) else { return }
        removeStat(.turnover, for: steal.loserId, teamId: steal.loserTeamId)
        stealLog?.removeAll { $0.id == id }
        if stealLog?.isEmpty == true { stealLog = nil }
    }

    /// After a steal or a turnover was taken back by hand (a hold on the
    /// button): the log never names more steals than a player has, nor more
    /// lost balls than they have turnovers. A steal taken back takes its
    /// latest attributed turnover with it; a turnover taken back only drops
    /// the link (the steal stays — the ball was still won).
    mutating func reconcileStealLog() {
        guard var log = stealLog, !log.isEmpty else { return }
        for stealer in Set(log.map(\.stealerId)) {
            let have = stats(for: stealer)?.steals ?? 0
            var mine = log.filter { $0.stealerId == stealer }
            while mine.count > have, let last = mine.popLast() {
                log.removeAll { $0.id == last.id }
                removeStat(.turnover, for: last.loserId, teamId: last.loserTeamId)
            }
        }
        for loser in Set(log.map(\.loserId)) {
            let have = stats(for: loser)?.turnovers ?? 0
            var mine = log.filter { $0.loserId == loser }
            while mine.count > have, let last = mine.popLast() { log.removeAll { $0.id == last.id } }
        }
        stealLog = log.isEmpty ? nil : log
    }

    /// Who is on the floor right now, player → team: each team on court's
    /// first `starters` players (everyone on a team set up before starters).
    /// Nobody in a game without teams.
    var floorPlayers: [UUID: UUID] {
        guard !gameType.isIndividual else { return [:] }
        var out: [UUID: UUID] = [:]
        let onCourt = activeTeamIds.isEmpty ? teams : teams.filter { activeTeamIds.contains($0.id) }
        for team in onCourt {
            for p in team.playerIds.prefix(min(team.starters ?? team.playerIds.count, team.playerIds.count)) { out[p] = team.id }
        }
        return out
    }

    /// A player's minutes on the court in this game, when it was timed.
    func minutesOnCourt(_ playerId: UUID) -> Double? {
        guard let s = secondsOnCourt, !s.isEmpty else { return nil }
        return Double(s[playerId] ?? 0) / 60
    }

    /// The seconds the clock ran with players on the floor (the most any
    /// player was on): the timed length of the game.
    var timedSeconds: Int { secondsOnCourt?.values.max() ?? 0 }

    /// The points scored with these players on the floor, per team (live
    /// screen): + for the scoring team's floor, − for every other team's.
    mutating func recordScoreChange(team: UUID, by delta: Int) {
        guard delta != 0 else { return }
        let floor = floorPlayers
        guard !floor.isEmpty else { return }
        var pm = plusMinus ?? [:]
        for (p, t) in floor { pm[p, default: 0] += t == team ? delta : -delta }
        plusMinus = pm
    }

    /// Seconds of running clock for everyone on the floor.
    mutating func addCourtSeconds(_ seconds: [UUID: Int]) {
        guard !seconds.isEmpty else { return }
        var all = secondsOnCourt ?? [:]
        for (p, s) in seconds { all[p, default: 0] += s }
        secondsOnCourt = all
    }
    
    /// WHO PLAYED, player → team (20 Nov 2026, Luther: a player who took
    /// part without a stat must still count the game). Everyone with a stat
    /// line; in a team game also the players ON THE FLOOR of the teams that
    /// played (each team's starters — everyone on a team set up before
    /// starters existed) and everyone in a substitution after the start.
    /// A bench player who never came on is not here.
    var participants: [UUID: UUID] {
        var out: [UUID: UUID] = [:]
        for line in playerStats { out[line.playerId] = line.teamId }
        guard !gameType.isIndividual else { return out }
        let played = activeTeamIds.isEmpty ? teams : teams.filter { activeTeamIds.contains($0.id) }
        for team in played {
            let onFloor = min(team.starters ?? team.playerIds.count, team.playerIds.count)
            for p in team.playerIds.prefix(onFloor) where out[p] == nil { out[p] = team.id }
        }
        for p in subbedIds where out[p] == nil {
            if let team = teams.first(where: { $0.playerIds.contains(p) }) {
                out[p] = team.id
            } else if let team = benchTeams?[p] {
                // Back on the common bench: they played for this team.
                out[p] = team
            }
        }
        return out
    }

    /// A player's FIELD GOALS in this game, when it counts misses: made and
    /// taken, free throws left out (13 Dec 2026 — +1 is a free throw in a
    /// game whose standard basket is 2 or 3). Nil in a game that only
    /// counts makes.
    func shooting(for playerId: UUID) -> (made: Int, attempts: Int)? {
        guard let byValue = shotsByValue(for: playerId) else { return nil }
        let field = byValue.filter { !($0.key == 1 && oneIsFreeThrow) }.values
        return (field.reduce(0) { $0 + $1.made }, field.reduce(0) { $0 + $1.attempts })
    }

    /// Free throws made and taken (nil when +1 is not a free throw here, or
    /// the game does not count misses).
    func freeThrows(for playerId: UUID) -> ShotTally? {
        guard oneIsFreeThrow, let byValue = shotsByValue(for: playerId) else { return nil }
        return byValue[1] ?? ShotTally()
    }

    /// Three-point shots made and taken (nil when the game does not count misses).
    func threes(for playerId: UUID) -> ShotTally? {
        shotsByValue(for: playerId).map { $0[3] ?? ShotTally() }
    }

    /// Whether anyone in this game took a shot of this value.
    func anyoneShot(_ value: Int) -> Bool {
        playerStats.contains { (shotsByValue(for: $0.playerId)?[value]?.attempts ?? 0) > 0 }
    }

    /// A player's shots BY VALUE (1 = a free throw when the game's standard
    /// basket is 2 or 3; else a 1-point shot), when the game counts misses:
    /// value → made and attempted. Made = the basket log's baskets of that
    /// value (no log: points ÷ the standard value, all at the standard);
    /// missed = the misses logged at that value, and misses with no value
    /// (logged before 13 Dec 2026) at the standard. Only values shot appear.
    func shotsByValue(for playerId: UUID) -> [Int: ShotTally]? {
        guard tracksShots == true else { return nil }
        let line = stats(for: playerId)
        let standard = min(3, max(1, basketValue))
        var made: [Int: Int] = [:]
        let logged = baskets.filter { $0.scorerId == playerId }
        if logged.isEmpty {
            let n = (line?.points ?? 0) / standard
            if n > 0 { made[standard] = n }
        } else {
            for b in logged { made[min(3, max(1, b.points)), default: 0] += 1 }
        }
        var missed: [Int: Int] = [:]
        var valued = 0
        for (key, n) in line?.missesByValue ?? [:] {
            guard let v = Int(key), n > 0 else { continue }
            missed[min(3, max(1, v)), default: 0] += n
            valued += n
        }
        let unvalued = max(0, (line?.misses ?? 0) - valued)
        if unvalued > 0 { missed[standard, default: 0] += unvalued }
        var out: [Int: ShotTally] = [:]
        for v in Set(made.keys).union(missed.keys) {
            let m = made[v] ?? 0
            out[v] = ShotTally(made: m, attempts: m + (missed[v] ?? 0))
        }
        return out
    }

    /// Whether a 1-point shot in this game is a free throw (the standard
    /// basket is worth 2 or 3).
    var oneIsFreeThrow: Bool { basketValue >= 2 }

    /// Logs (or takes back) one miss at a value on a player's line.
    mutating func noteMissValue(_ value: Int, for playerId: UUID, delta: Int) {
        guard let index = playerStats.firstIndex(where: { $0.playerId == playerId }) else { return }
        let key = String(min(3, max(1, value)))
        var map = playerStats[index].missesByValue ?? [:]
        if delta < 0, (map[key] ?? 0) == 0 {
            // Taken back with none at that value: from any value logged.
            guard let other = map.first(where: { $0.value > 0 })?.key else { return }
            map[other] = (map[other] ?? 0) - 1
        } else {
            map[key] = max(0, (map[key] ?? 0) + delta)
        }
        map = map.filter { $0.value > 0 }
        playerStats[index].missesByValue = map.isEmpty ? nil : map
    }

    /// Every participant's stat line — an empty one for those who played
    /// without recording anything.
    var participantLines: [SessionPlayerStats] {
        let have = Set(playerStats.map(\.playerId))
        let missing = participants.filter { !have.contains($0.key) }
            .sorted { $0.key.uuidString < $1.key.uuidString }
            .map { SessionPlayerStats(playerId: $0.key, gameId: id, teamId: $0.value) }
        return playerStats + missing
    }

    /// Get teams currently on court
    var activeTeams: [GameTeam] {
        teams.filter { activeTeamIds.contains($0.id) }
    }
    
    /// Get teams waiting off court
    var waitingTeams: [GameTeam] {
        teams.filter { !activeTeamIds.contains($0.id) }
    }
    
    /// Rotate teams for winner-stays-on (2-team game)
    mutating func rotateTeamsForWinner(winnerId: UUID) {
        guard gameType == .twoTeam, teams.count > 2 else { return }
        
        // Find the losing team (the other active team)
        let losingTeamId = activeTeamIds.first { $0 != winnerId }
        
        // Find next waiting team
        if let nextTeam = waitingTeams.first {
            // Replace losing team with waiting team
            if let losingId = losingTeamId {
                activeTeamIds = activeTeamIds.map { $0 == losingId ? nextTeam.id : $0 }
            }
        }
        
        // Update win/loss records
        if let winnerIndex = teams.firstIndex(where: { $0.id == winnerId }) {
            teams[winnerIndex].wins += 1
        }
        if let losingId = losingTeamId, let loserIndex = teams.firstIndex(where: { $0.id == losingId }) {
            teams[loserIndex].losses += 1
        }
        
        roundNumber += 1
        updatedAt = Date()
    }
    
    /// Rotate teams for continuous full court (3-team game)
    mutating func rotateTeamsForContinuous(scoringTeamId: UUID) {
        guard gameType == .continuousFullCourt else { return }
        
        // In continuous: scoring team becomes defending, defending team that got scored on goes to attack
        // The other defending team stays
        // This creates a rotation based on who scores
        
        for i in teams.indices {
            if teams[i].id == scoringTeamId {
                // Scorer moves to defense
                teams[i].role = teams[i].role == .attacking ? .defendingA : .attacking
            }
        }
        
        roundNumber += 1
        updatedAt = Date()
    }
    
    func score(for teamId: UUID) -> Int { teamScores[teamId] ?? 0 }
    func stats(for playerId: UUID) -> SessionPlayerStats? { playerStats.first { $0.playerId == playerId } }
    
    /// For Battle Royal: get individual player score (uses playerId as pseudo-teamId)
    func individualScore(for playerId: UUID) -> Int {
        guard gameType.isIndividual else { return 0 }
        return playerStats.first { $0.playerId == playerId }?.points ?? 0
    }
    
    /// For Battle Royal: get all players sorted by score (leaderboard)
    var individualLeaderboard: [(playerId: UUID, points: Int)] {
        guard gameType.isIndividual else { return [] }
        return playerStats
            .map { ($0.playerId, $0.points) }
            .sorted { $0.points > $1.points }
    }
    
    /// All player IDs participating in this game (for Battle Royal where there are no teams)
    var allPlayerIds: [UUID] {
        if gameType.isIndividual {
            return playerStats.map { $0.playerId }
        } else {
            return teams.flatMap { $0.playerIds }
        }
    }
    
    mutating func addStat(_ stat: StatType, for playerId: UUID, teamId: UUID) {
        if let index = playerStats.firstIndex(where: { $0.playerId == playerId }) {
            switch stat {
            case .points(let pts): playerStats[index].points += pts; teamScores[teamId, default: 0] += pts
            case .rebound: playerStats[index].rebounds += 1
            case .assist: playerStats[index].assists += 1
            case .steal: playerStats[index].steals += 1
            case .block: playerStats[index].blocks += 1
            case .miss: playerStats[index].misses += 1
            case .turnover: playerStats[index].turnovers += 1
            case .foul: playerStats[index].fouls += 1
            }
        } else {
            var newStats = SessionPlayerStats(playerId: playerId, gameId: id, teamId: teamId)
            switch stat {
            case .points(let pts): newStats.points = pts; teamScores[teamId, default: 0] += pts
            case .rebound: newStats.rebounds = 1
            case .assist: newStats.assists = 1
            case .steal: newStats.steals = 1
            case .block: newStats.blocks = 1
            case .miss: newStats.misses = 1
            case .turnover: newStats.turnovers = 1
            case .foul: newStats.fouls = 1
            }
            playerStats.append(newStats)
        }
        updatedAt = Date()
    }
    
    /// Remove a stat (undo mistakenly awarded stat)
    mutating func removeStat(_ stat: StatType, for playerId: UUID, teamId: UUID) {
        guard let index = playerStats.firstIndex(where: { $0.playerId == playerId }) else { return }
        switch stat {
        case .points(let pts):
            let newPoints = max(0, playerStats[index].points - pts)
            let diff = playerStats[index].points - newPoints
            playerStats[index].points = newPoints
            teamScores[teamId, default: 0] = max(0, (teamScores[teamId] ?? 0) - diff)
        case .rebound: playerStats[index].rebounds = max(0, playerStats[index].rebounds - 1)
        case .assist: playerStats[index].assists = max(0, playerStats[index].assists - 1)
        case .steal: playerStats[index].steals = max(0, playerStats[index].steals - 1)
        case .block: playerStats[index].blocks = max(0, playerStats[index].blocks - 1)
        case .miss: playerStats[index].misses = max(0, playerStats[index].misses - 1)
        case .turnover: playerStats[index].turnovers = max(0, playerStats[index].turnovers - 1)
        case .foul: playerStats[index].fouls = max(0, playerStats[index].fouls - 1)
        }
        updatedAt = Date()
    }
}

struct SessionEvent: Identifiable, Codable, Hashable {
    let id: UUID
    /// The organization (ORGANIZATIONS.md). nil = the home organization.
    /// Read through `OrganizationScope`; written only by `setOrganization`.
    var organizationId: UUID? = nil
    var microCycleId: UUID?      // Parent Phase (required for architect flow)
    var programId: UUID?          // Parent Program (for quick lookup)
    /// The generated recurring series this session belongs to (Phase 2.2),
    /// stamped when a series is generated. nil for one-offs and for records
    /// created before the field existed.
    var seriesId: UUID?
    var sessionType: SessionType
    var title: String
    var date: Date                // Required timestamp for calendar query
    var startTime: Date
    var endTime: Date
    var location: String?
    var status: SessionEventStatus
    
    // Curriculum (Plan tab)
    var curriculum: SessionCurriculum
    
    // Attendance
    var attendeeIds: [UUID]       // Expected attendees (from program enrollment)
    var actualAttendeeIds: [UUID] // Who actually showed up
    var excusedAbsences: [UUID]   // Students who notified absence in advance (session preserved)
    /// Explicitly recorded unexcused absence. Distinct from "not marked yet".
    var unexcusedAbsences: [UUID]
    var attendancePhotoPath: String? // Local path to compressed attendance photo
    
    // Notes
    var notes: String?            // Pre-session notes/plan
    var coachNotes: String?       // Post-session coach reflections
    
    // Development focus (theme for phase-less programs)
    var developmentFocus: [TrainingFocus]  // Training focus for this session (e.g., Shooting, Defense)
    
    // Post-session data
    var manOfTheMatchId: UUID?
    var drillsCompleted: [UUID]
    var rating: Int?
    var createdByCoachId: UUID?   // Coach who created this session (for access control)
    
    // In-session games (scrimmages with team assignments and stats)
    var games: [SessionGame]
    
    // Header image URL — legacy (old builds stored stock-photo URLs);
    // nothing renders it since October 2026.
    var headerImageURL: String?
    
    var createdAt: Date
    var updatedAt: Date
    
    init(id: UUID = UUID(), microCycleId: UUID? = nil, programId: UUID? = nil,
         seriesId: UUID? = nil,
         sessionType: SessionType = .training, title: String, date: Date, startTime: Date, endTime: Date,
         location: String? = nil, status: SessionEventStatus = .scheduled,
         curriculum: SessionCurriculum = SessionCurriculum(),
         attendeeIds: [UUID] = [], actualAttendeeIds: [UUID] = [], excusedAbsences: [UUID] = [], unexcusedAbsences: [UUID] = [], attendancePhotoPath: String? = nil,
         notes: String? = nil, coachNotes: String? = nil,
         developmentFocus: [TrainingFocus] = [],
         manOfTheMatchId: UUID? = nil, drillsCompleted: [UUID] = [], rating: Int? = nil,
         createdByCoachId: UUID? = nil, games: [SessionGame] = [],
         headerImageURL: String? = nil,
         createdAt: Date = Date(), updatedAt: Date = Date()) {
        self.id = id
        self.microCycleId = microCycleId
        self.programId = programId
        self.seriesId = seriesId
        self.sessionType = sessionType
        self.title = title
        self.date = date
        self.startTime = startTime
        self.endTime = endTime
        self.location = location
        self.status = status
        self.curriculum = curriculum
        self.attendeeIds = attendeeIds
        self.actualAttendeeIds = actualAttendeeIds
        self.excusedAbsences = excusedAbsences
        self.unexcusedAbsences = unexcusedAbsences
        self.attendancePhotoPath = attendancePhotoPath
        self.notes = notes
        self.coachNotes = coachNotes
        self.developmentFocus = developmentFocus
        self.manOfTheMatchId = manOfTheMatchId
        self.drillsCompleted = drillsCompleted
        self.rating = rating
        self.createdByCoachId = createdByCoachId
        self.games = games
        // No random default. A session with no header image has none —
        // minting a random Unsplash URL nobody asked for made every session
        // carry a stock photo, and (before headerImageURL was persisted)
        // regenerated a different one on every read.
        self.headerImageURL = headerImageURL
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }
    
    var durationMinutes: Int { Int(endTime.timeIntervalSince(startTime) / 60) }
    var isUpcoming: Bool { date > Date() && status == .scheduled }
    var isPast: Bool { date < Date() || status == .completed }
    
    static let samples: [SessionEvent] = {
        let cal = Calendar.current
        let today = Date()
        return [
            SessionEvent(title: "U12 Skills Training",
                        date: cal.date(byAdding: .day, value: -1, to: today)!,
                        startTime: cal.date(bySettingHour: 16, minute: 0, second: 0, of: cal.date(byAdding: .day, value: -1, to: today)!)!,
                        endTime: cal.date(bySettingHour: 17, minute: 30, second: 0, of: cal.date(byAdding: .day, value: -1, to: today)!)!,
                        location: "Main Gym", status: .completed, rating: 4),
            SessionEvent(title: "U14 Team Practice", date: today,
                        startTime: cal.date(bySettingHour: 18, minute: 0, second: 0, of: today)!,
                        endTime: cal.date(bySettingHour: 19, minute: 30, second: 0, of: today)!,
                        location: "Court A", status: .scheduled),
            SessionEvent(title: "U10 Fundamentals",
                        date: cal.date(byAdding: .day, value: 1, to: today)!,
                        startTime: cal.date(bySettingHour: 15, minute: 0, second: 0, of: cal.date(byAdding: .day, value: 1, to: today)!)!,
                        endTime: cal.date(bySettingHour: 16, minute: 0, second: 0, of: cal.date(byAdding: .day, value: 1, to: today)!)!,
                        location: "Training Center", status: .scheduled),
            SessionEvent(title: "Elite Scrimmage",
                        date: cal.date(byAdding: .day, value: 3, to: today)!,
                        startTime: cal.date(bySettingHour: 17, minute: 0, second: 0, of: cal.date(byAdding: .day, value: 3, to: today)!)!,
                        endTime: cal.date(bySettingHour: 19, minute: 0, second: 0, of: cal.date(byAdding: .day, value: 3, to: today)!)!,
                        location: "Main Gym", status: .scheduled)
        ]
    }()
}

// MARK: - Training Session Stats (for Parent Reports)
/// Aggregated stats from in-session scrimmage games for a student
struct TrainingSessionStats {
    let studentId: UUID
    let gamesPlayed: Int
    let totalPoints: Int
    let totalRebounds: Int
    let totalAssists: Int
    let totalSteals: Int
    let totalBlocks: Int
    
    var ppg: Double { gamesPlayed > 0 ? Double(totalPoints) / Double(gamesPlayed) : 0 }
    var rpg: Double { gamesPlayed > 0 ? Double(totalRebounds) / Double(gamesPlayed) : 0 }
    var apg: Double { gamesPlayed > 0 ? Double(totalAssists) / Double(gamesPlayed) : 0 }
    var spg: Double { gamesPlayed > 0 ? Double(totalSteals) / Double(gamesPlayed) : 0 }
    var bpg: Double { gamesPlayed > 0 ? Double(totalBlocks) / Double(gamesPlayed) : 0 }

    /// Effort composite — non-scoring per-game contribution (rebounds + assists + steals + blocks).
    /// Single source of truth used by the in-app card, the printable card, and the radar.
    /// Labelled "EFRT" in UI to disambiguate from NBA Efficiency (which includes points).
    var efrt: Double { rpg + apg + spg + bpg }

    var hasStats: Bool { gamesPlayed > 0 }

    /// Calculate training session stats for a student from all sessions.
    /// - Parameter dateRange: Optional window to constrain games included (used for monthly radar overlay).
    static func calculate(
        for studentId: UUID,
        from sessions: [SessionEvent],
        in dateRange: ClosedRange<Date>? = nil
    ) -> TrainingSessionStats {
        var gamesPlayed = 0
        var totalPoints = 0
        var totalRebounds = 0
        var totalAssists = 0
        var totalSteals = 0
        var totalBlocks = 0

        // The same games the Games tab and the profile count (October 2026):
        // played games — not only ones someone pressed "end" on — in sessions
        // that happened.
        for item in GameStatsReport.playerGames(studentId, in: sessions, in: dateRange) {
            let stats = item.line
            gamesPlayed += 1
            totalPoints += stats.points
            totalRebounds += stats.rebounds
            totalAssists += stats.assists
            totalSteals += stats.steals
            totalBlocks += stats.blocks
        }

        return TrainingSessionStats(
            studentId: studentId,
            gamesPlayed: gamesPlayed,
            totalPoints: totalPoints,
            totalRebounds: totalRebounds,
            totalAssists: totalAssists,
            totalSteals: totalSteals,
            totalBlocks: totalBlocks
        )
    }
}

// MARK: - Program Relative Radar Metrics
/// Radar chart values based on relative performance within program + coach evaluation
/// Standard model: 8 points from program percentile + 2 points from coach evaluation (except Effort)
struct ProgramRelativeRadarMetrics {
    let scoring: Double      // 0-10
    let playmaking: Double   // 0-10
    let rebounding: Double   // 0-10
    let defense: Double      // 0-10
    let athleticism: Double  // 0-10
    let effort: Double       // 0-10
    let hasGameData: Bool
    let gamesPlayed: Int
    
    /// Normalized values for radar chart (0-1 scale)
    var normalizedValues: [Double] {
        [scoring / 10, playmaking / 10, rebounding / 10, defense / 10, athleticism / 10, effort / 10]
    }
    
    /// Compute radar metrics for a student relative to their program peers
    /// - Parameters:
    ///   - studentId: The student to compute metrics for
    ///   - programId: The program to compare against (nil = all students)
    ///   - sessions: All session events containing game data
    ///   - allStudentIds: All student IDs in the program for comparison
    ///   - skills: Coach's skill evaluation for this student
    static func compute(
        for studentId: UUID,
        programId: UUID?,
        sessions: [SessionEvent],
        allStudentIds: [UUID],
        skills: SkillsEvaluation
    ) -> ProgramRelativeRadarMetrics {
        // Calculate stats for target student
        let studentStats = TrainingSessionStats.calculate(for: studentId, from: sessions)
        
        // Calculate stats for all peers in program
        let peerStats = allStudentIds.map { ($0, TrainingSessionStats.calculate(for: $0, from: sessions)) }
        return compute(studentStats: studentStats, peerStats: peerStats, skills: skills)
    }

    /// The same metrics from stats already worked out — a caller ranking a
    /// whole group computes each student's stats ONCE instead of once per
    /// student it compares (StudentPerformanceGrader was quadratic in the
    /// group's size, and the athlete card waited ~0.6 s for it).
    static func compute(
        studentStats: TrainingSessionStats,
        peerStats: [(UUID, TrainingSessionStats)],
        skills: SkillsEvaluation
    ) -> ProgramRelativeRadarMetrics {
        let allPeerStats: [(id: UUID, stats: TrainingSessionStats)] = peerStats
            .filter { $0.1.hasStats }
            .map { (id: $0.0, stats: $0.1) }
        
        // If no peer data or student has no stats, fall back to coach evaluation only
        guard studentStats.hasStats, allPeerStats.count > 0 else {
            return fromCoachEvaluationOnly(skills: skills)
        }
        
        // Calculate percentiles (0-1 where 1 = top performer)
        let ppgPercentile = percentile(value: studentStats.ppg, in: allPeerStats.map { $0.stats.ppg })
        let apgPercentile = percentile(value: studentStats.apg, in: allPeerStats.map { $0.stats.apg })
        let rpgPercentile = percentile(value: studentStats.rpg, in: allPeerStats.map { $0.stats.rpg })
        let defenseValue = studentStats.spg + studentStats.bpg
        let defensePercentile = percentile(value: defenseValue, in: allPeerStats.map { $0.stats.spg + $0.stats.bpg })
        
        // Scoring: 8 from percentile + 2 from coach
        let scoringRelative = ppgPercentile * 8.0
        let scoringCoach = Double(skills.scoring) / 5.0  // 1-10 scaled to 0-2
        let scoring = min(10, scoringRelative + scoringCoach)
        
        // Playmaking: 8 from percentile + 2 from coach
        let playmakingRelative = apgPercentile * 8.0
        let playmakingCoach = Double(skills.playmaking) / 5.0
        let playmaking = min(10, playmakingRelative + playmakingCoach)
        
        // Rebounding: 8 from percentile + 2 from coach
        let reboundingRelative = rpgPercentile * 8.0
        let reboundingCoach = Double(skills.rebounding) / 5.0
        let rebounding = min(10, reboundingRelative + reboundingCoach)
        
        // Defense: 8 from percentile + 2 from coach
        let defenseRelative = defensePercentile * 8.0
        let defenseCoach = Double(skills.defense) / 5.0
        let defense = min(10, defenseRelative + defenseCoach)
        
        // Athleticism: No tangible stat, use coach evaluation scaled to 10
        // 8 points from coach athleticism + 2 bonus for having game data
        let athleticism = min(10, Double(skills.athleticism) * 0.8 + 2.0)
        
        // Effort: 6 from coach (intangibles) + 4 from aggregate stats
        let coachEffort = Double(skills.intangibles) / 10.0 * 6.0
        let aggregatePercentile = (ppgPercentile + rpgPercentile + apgPercentile + defensePercentile) / 4.0
        let statsEffort = aggregatePercentile * 4.0
        let effort = min(10, coachEffort + statsEffort)
        
        return ProgramRelativeRadarMetrics(
            scoring: scoring,
            playmaking: playmaking,
            rebounding: rebounding,
            defense: defense,
            athleticism: athleticism,
            effort: effort,
            hasGameData: true,
            gamesPlayed: studentStats.gamesPlayed
        )
    }
    
    /// Fallback when no game data exists - uses coach evaluation only
    private static func fromCoachEvaluationOnly(skills: SkillsEvaluation) -> ProgramRelativeRadarMetrics {
        // Scale coach ratings (1-10) directly, with slight reduction since no game validation
        return ProgramRelativeRadarMetrics(
            scoring: Double(skills.scoring) * 0.8,
            playmaking: Double(skills.playmaking) * 0.8,
            rebounding: Double(skills.rebounding) * 0.8,
            defense: Double(skills.defense) * 0.8,
            athleticism: Double(skills.athleticism) * 0.8,
            effort: Double(skills.intangibles) * 0.8,
            hasGameData: false,
            gamesPlayed: 0
        )
    }
    
    /// Calculate percentile rank (0-1) of a value within a distribution
    private static func percentile(value: Double, in values: [Double]) -> Double {
        guard !values.isEmpty else { return 0.5 }
        if values.count == 1 { return 0.5 } // Solo student gets neutral
        
        let sorted = values.sorted()
        let belowCount = sorted.filter { $0 < value }.count
        let equalCount = sorted.filter { $0 == value }.count
        
        // Percentile = (below + 0.5 * equal) / total
        return (Double(belowCount) + 0.5 * Double(equalCount)) / Double(values.count)
    }
}

// MARK: - Student Performance Grader (A/B/C)
/// Computes performance grades by comparing students within the same school grade
struct StudentPerformanceGrader {
    
    /// Minimum games required for auto-grading
    static let minimumGamesRequired = 2
    
    /// Minimum peers with sufficient games for valid comparison
    static let minimumPeersRequired = 3
    
    /// Get effective grade string for a student: the grade they are in NOW
    /// (promoted every September from the one the coach entered), else the
    /// grade their age puts them in. Both come from SchoolGrade, so an
    /// entered P5 and a 10-year-old with only a birthdate are the same peers.
    static func effectiveGradeKey(for student: Student) -> String? {
        if student.schoolGrade != nil {
            return student.currentSchoolGrade()?.rawValue
        }
        guard let age = student.ageAtSchoolYearStart() else { return nil }
        return SchoolGrade.forAgeAtSchoolYearStart(age)?.rawValue
    }
    
    // The A/B/C grade computed here is gone (25 Nov 2026): the skill level
    // (SkillTier) is the one rating.
}


// MARK: - Names on screen, in the app's language (4 Dec 2026)
// `displayName` stays English (logs, the connector, stored-value tests);
// screens read `title`.
extension SessionType {
    var title: String {
        guard LocalizationManager.shared.currentLanguage == .chinese else { return displayName }
        switch self {
        case .training: return "训练"
        case .scrimmage: return "对抗赛"
        case .gamePrep: return "赛前准备"
        case .recovery: return "恢复"
        case .assessment: return "测评"
        case .teamPractice: return "球队训练"
        case .game: return "比赛"
        }
    }
}

extension SessionEventStatus {
    var title: String {
        guard LocalizationManager.shared.currentLanguage == .chinese else { return displayName }
        switch self {
        case .scheduled: return "已安排"
        case .inProgress: return "进行中"
        case .completed: return "已完成"
        case .cancelled: return "已取消"
        case .skipped: return "已跳过"
        }
    }
}

extension SessionGameStatus {
    var title: String {
        guard LocalizationManager.shared.currentLanguage == .chinese else { return displayName }
        switch self {
        case .setup: return "设置中"
        case .ready: return "就绪"
        case .inProgress: return "进行中"
        case .paused: return "暂停"
        case .completed: return "已结束"
        }
    }
}

// MARK: - What each kind of session does (4 Dec 2026, Luther: "their
// differences should be in their functions")
extension SessionType {
    /// The kinds a coach picks for a session of their own (Add Session, Edit
    /// Details). A team practice is made from Add Session but belongs to its
    /// team; a game only from the team's Game Day.
    static var ownTypes: [SessionType] { [.training, .scrimmage, .gamePrep, .recovery, .assessment] }

    /// One line saying what the kind DOES in the app.
    var purpose: String {
        let zh = LocalizationManager.shared.currentLanguage == .chinese
        switch self {
        case .training:
            return zh ? "常规技能课：热身 + 技能，可以生成计划。" : "Skills session: warm-up and skills, with a generated plan."
        case .scrimmage:
            return zh ? "对抗赛：打开就是比赛页，计划只有热身，教练也可以上场。" : "Opens on the games; the plan is a warm-up only; coaches can play."
        case .gamePrep:
            return zh ? "赛前课：选一场比赛，计划页显示对手、要点和战术，计划偏向比赛阅读和防守。" : "For a coming game: its opponent, keys and plays on the plan; the plan leans to game IQ, defense and plays."
        case .recovery:
            return zh ? "恢复课：短而轻，计划只用常规、步伐和灵活性练习；没有比赛，不计入阶段的课次。" : "Short and light: routine, footwork and mobility only; no games; not counted in the phase's sessions."
        case .assessment:
            return zh ? "测评课：计划就是测试（阶段测试、投篮测试、你的追踪练习），课后逐个评估学员。" : "A testing day: the plan is the tests, and afterwards you evaluate everyone, one after another."
        case .teamPractice:
            return zh ? "你执教的球队的训练（不计费）" : "A practice of a team you coach — never billed"
        case .game:
            return zh ? "球队的正式比赛" : "A team's game against an opponent"
        }
    }

    /// The plan has a Skills block and a balance target.
    var hasSkillsBlock: Bool { self != .scrimmage && self != .recovery && self != .game }
    /// The session has a Games tab.
    var hasGames: Bool { self != .recovery }
    /// Counts in its phase's "Session N of M".
    var countsInPhase: Bool { self != .recovery }
}

/// What a GAME PREP session prepares for (4 Dec 2026). Either a team's game
/// on the calendar (`gameId` — its opponent, keys, calls and notes are read
/// from that game's plan) or an opponent typed in, with the coach's own keys
/// and notes. Tolerant JSON.
struct GamePrep: Codable, Hashable {
    var gameId: UUID? = nil
    var opponent: String = ""
    var keys: [String] = []
    var notes: String = ""

    var isEmpty: Bool { gameId == nil && opponent.isEmpty && keys.isEmpty && notes.isEmpty }

    init(gameId: UUID? = nil, opponent: String = "", keys: [String] = [], notes: String = "") {
        self.gameId = gameId; self.opponent = opponent; self.keys = keys; self.notes = notes
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        gameId = try? c.decodeIfPresent(UUID.self, forKey: .gameId)
        opponent = (try? c.decodeIfPresent(String.self, forKey: .opponent)) ?? ""
        keys = (try? c.decodeIfPresent([String].self, forKey: .keys)) ?? []
        notes = (try? c.decodeIfPresent(String.self, forKey: .notes)) ?? ""
    }
}
