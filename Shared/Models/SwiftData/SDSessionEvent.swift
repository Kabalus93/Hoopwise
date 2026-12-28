import Foundation
import SwiftData

@Model
final class SDSessionEvent {
    var id: UUID = UUID()
    var microCycleId: UUID?
    var programId: UUID?
    /// Identity of the generated recurring series this session belongs to,
    /// stamped at generation (Phase 2.2). Optional and defaulted, so the
    /// CloudKit schema change is additive. Replaces the structural
    /// fingerprint that recognised a series by title + venue + weekday +
    /// time + duration.
    var seriesId: UUID?
    var sessionTypeRaw: String = "training"
    var title: String = ""
    var date: Date = Date()
    var startTime: Date = Date()
    var endTime: Date = Date()
    var location: String?
    var statusRaw: String = "scheduled"
    
    // Curriculum stored as JSON
    var curriculumData: Data?
    
    // In-session games stored as JSON
    var gamesData: Data?
    
    // Attendance
    var attendeeIds: [UUID] = []
    var actualAttendeeIds: [UUID] = []
    var excusedAbsences: [UUID] = []  // Students who notified absence in advance (session preserved)
    /// Students recorded as an unexcused absence — a no-show, or notice too
    /// late to excuse. Stored EXPLICITLY rather than inferred from "not in
    /// actualAttendeeIds", because that inference cannot tell a no-show from a
    /// student whose attendance simply has not been taken yet. Since an
    /// unexcused absence consumes a bundle session (agreement clause 4), that
    /// ambiguity would invent revenue.
    var unexcusedAbsences: [UUID] = []
    var attendancePhotoPath: String?
    
    // Notes
    var notes: String?
    var coachNotes: String?
    
    // Development focus (theme for phase-less programs)
    var developmentFocusRaw: [String] = []  // TrainingFocus raw values
    
    // Post-session data
    var manOfTheMatchId: UUID?
    var drillsCompleted: [UUID] = []
    var rating: Int?
    var createdByCoachId: UUID?  // For access control
    /// Header image for the session detail hero card. Persisted so the same
    /// session keeps the same image across loads — before this field
    /// existed, the round-trip through `toStruct()` regenerated a random
    /// URL every read.
    var headerImageURL: String?
    /// The organization of a session that belongs to NO class and NO team
    /// (a one-off). A class's or team's session leaves it empty and follows
    /// its class / team (11 Dec 2026, ORGANIZATIONS.md). `apply` never
    /// writes it.
    /// EMPTY = the home organization (the one in Settings before there were
    /// two) — so nothing that existed before needed rewriting. Read it only
    /// through `OrganizationScope`; write it only through `setOrganization`
    /// (whole-record saves never touch it). SCHEMA CHANGE approved by Luther,
    /// 11 Dec 2026: optional, additive (rule 7).
    var organizationId: UUID?
    var createdAt: Date = Date()
    var updatedAt: Date = Date()
    
    // Relationships
    var program: SDProgram?
    var microCycle: SDMicroCycle?
    
    init(
        id: UUID = UUID(),
        microCycleId: UUID? = nil,
        programId: UUID? = nil,
        sessionType: SessionType = .training,
        title: String,
        date: Date,
        startTime: Date,
        endTime: Date,
        location: String? = nil,
        status: SessionEventStatus = .scheduled,
        curriculum: SessionCurriculum = SessionCurriculum(),
        attendeeIds: [UUID] = [],
        actualAttendeeIds: [UUID] = [],
        excusedAbsences: [UUID] = [],
        unexcusedAbsences: [UUID] = [],
        attendancePhotoPath: String? = nil,
        notes: String? = nil,
        coachNotes: String? = nil,
        developmentFocus: [TrainingFocus] = [],
        manOfTheMatchId: UUID? = nil,
        drillsCompleted: [UUID] = [],
        rating: Int? = nil,
        createdByCoachId: UUID? = nil,
        createdAt: Date = Date(),
        updatedAt: Date = Date()
    ) {
        self.id = id
        self.microCycleId = microCycleId
        self.programId = programId
        self.sessionTypeRaw = sessionType.rawValue
        self.title = title
        self.date = date
        self.startTime = startTime
        self.endTime = endTime
        self.location = location
        self.statusRaw = status.rawValue
        self.curriculumData = try? JSONEncoder().encode(curriculum)
        self.gamesData = nil  // Set separately if needed
        self.attendeeIds = attendeeIds
        self.actualAttendeeIds = actualAttendeeIds
        self.excusedAbsences = excusedAbsences
        self.unexcusedAbsences = unexcusedAbsences
        self.attendancePhotoPath = attendancePhotoPath
        self.notes = notes
        self.coachNotes = coachNotes
        self.developmentFocusRaw = developmentFocus.map { $0.rawValue }
        self.manOfTheMatchId = manOfTheMatchId
        self.drillsCompleted = drillsCompleted
        self.rating = rating
        self.createdByCoachId = createdByCoachId
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }
    
    // Computed properties
    var sessionType: SessionType {
        get { SessionType(rawValue: sessionTypeRaw) ?? .training }
        set { sessionTypeRaw = newValue.rawValue }
    }
    
    var status: SessionEventStatus {
        get { SessionEventStatus(rawValue: statusRaw) ?? .scheduled }
        set { statusRaw = newValue.rawValue }
    }
    
    var curriculum: SessionCurriculum {
        get {
            guard let data = curriculumData else { return SessionCurriculum() }
            return (try? JSONDecoder().decode(SessionCurriculum.self, from: data)) ?? SessionCurriculum()
        }
        set {
            // Audit #6: never write over a stored plan this build cannot read
            // whole — it read as empty, and writing that back erased it.
            if let old = curriculumData, !StoredJSON.readsWhole(old, as: SessionCurriculum.self) {
                debugLog("⚠️ plan JSON of \(id) not readable by this build — kept, not overwritten")
                return
            }
            guard let encoded = try? JSONEncoder().encode(newValue) else { return }
            curriculumData = encoded
        }
    }
    
    var games: [SessionGame] {
        get {
            guard let data = gamesData else { 
                return [] 
            }
            do {
                let decoded = try JSONDecoder().decode([SessionGame].self, from: data)
                if !decoded.isEmpty {
                    debugLog("🎮 [DEBUG] SDSessionEvent.games GET: decoded \(decoded.count) games from \(data.count) bytes")
                }
                return decoded
            } catch {
                debugLog("❌ [DEBUG] SDSessionEvent.games GET decode error: \(error)")
                return []
            }
        }
        set { 
            // Audit #6: never write over stored games this build cannot read
            // whole (a newer build's format, or damage).
            if let old = gamesData, !StoredJSON.readsWhole(old, as: [SessionGame].self) {
                debugLog("⚠️ games JSON of \(id) not readable by this build — kept, not overwritten")
                return
            }
            do {
                let encoded = try JSONEncoder().encode(newValue)
                gamesData = encoded
                if !newValue.isEmpty {
                    debugLog("🎮 [DEBUG] SDSessionEvent.games SET: encoded \(newValue.count) games to \(encoded.count) bytes")
                }
            } catch {
                // Keep what was stored: an encode failure used to store nil.
                debugLog("❌ [DEBUG] SDSessionEvent.games SET encode error: \(error)")
            }
        }
    }
    
    var developmentFocus: [TrainingFocus] {
        get { developmentFocusRaw.compactMap { TrainingFocus(rawValue: $0) } }
        set { developmentFocusRaw = newValue.map { $0.rawValue } }
    }
    
    var belongsToPhase: Bool { microCycleId != nil }
    
    var attendanceRate: Double {
        guard !attendeeIds.isEmpty else { return 0 }
        return Double(actualAttendeeIds.count) / Double(attendeeIds.count)
    }
    
    var durationMinutes: Int { Int(endTime.timeIntervalSince(startTime) / 60) }
    var isUpcoming: Bool { date > Date() && status == .scheduled }
    var isPast: Bool { date < Date() || status == .completed }
    
    /// Convert to legacy SessionEvent struct
    func toStruct() -> SessionEvent {
        let event = SessionEvent(
            id: id,
            microCycleId: microCycleId,
            programId: programId,
            seriesId: seriesId,
            sessionType: sessionType,
            title: title,
            date: date,
            startTime: startTime,
            endTime: endTime,
            location: location,
            status: status,
            curriculum: curriculum,
            attendeeIds: attendeeIds,
            actualAttendeeIds: actualAttendeeIds,
            excusedAbsences: excusedAbsences,
            unexcusedAbsences: unexcusedAbsences,
            attendancePhotoPath: attendancePhotoPath,
            notes: notes,
            coachNotes: coachNotes,
            developmentFocus: developmentFocus,
            manOfTheMatchId: manOfTheMatchId,
            drillsCompleted: drillsCompleted,
            rating: rating,
            createdByCoachId: createdByCoachId,
            games: games,
            // Persist the header image so the hero card stays stable across
            // reloads. `SessionEvent.init` auto-generates a random URL when
            // we pass nil, so existing sessions without a stored URL still
            // get one — they just won't be sticky until the next save.
            headerImageURL: headerImageURL,
            createdAt: createdAt,
            updatedAt: updatedAt
        )
        // SessionEvent.init substitutes a random URL when the stored value
        // is nil; the view's `.onAppear` saves that URL back via
        // `setSessionHeaderImageURL` so the next load is sticky.
        var withOrganization = event
        withOrganization.organizationId = organizationId
        return withOrganization
    }

    /// Create from legacy SessionEvent struct
    static func from(_ event: SessionEvent) -> SDSessionEvent {
        // The initializer's required arguments are re-set by apply(); it is
        // the single writer of content.
        let sdEvent = SDSessionEvent(id: event.id,
                                     title: event.title,
                                     date: event.date,
                                     startTime: event.startTime,
                                     endTime: event.endTime)
        sdEvent.apply(event)
        sdEvent.createdAt = event.createdAt
        // Set on creation only; `apply` (every whole-record save) never
        // writes it — `setOrganization` does.
        sdEvent.organizationId = event.organizationId
        return sdEvent
    }

    /// THE whole-record write. Every mutable column is copied here and
    /// NOWHERE else, so a field cannot be persisted on create but dropped on
    /// update — which is exactly what happened to unexcusedAbsences (the
    /// revenue-critical one), developmentFocus, headerImageURL and
    /// createdByCoachId: `updateSessionEvent` hand-listed 19 of the 23
    /// columns and silently lost the other four on every save.
    ///
    /// `id` and `createdAt` are identity, not content, so they are not
    /// touched. Adding a property to this @Model means adding it here;
    /// SessionRoundTripTests fails until you do.
    /// Only the fields that DIFFER are assigned (21 Nov 2026): a status
    /// change written from a device that had not yet received another
    /// device's plan used to rewrite the plan too — every column was
    /// assigned, so every column was changed and uploaded — and the newer
    /// plan (with its shooting results) was lost everywhere.
    func apply(_ event: SessionEvent) {
        if microCycleId != event.microCycleId { microCycleId = event.microCycleId }
        if programId != event.programId { programId = event.programId }
        if seriesId != event.seriesId { seriesId = event.seriesId }
        if sessionType != event.sessionType { sessionType = event.sessionType }
        if title != event.title { title = event.title }
        if date != event.date { date = event.date }
        if startTime != event.startTime { startTime = event.startTime }
        if endTime != event.endTime { endTime = event.endTime }
        if location != event.location { location = event.location }
        if status != event.status { status = event.status }
        if curriculum != event.curriculum { curriculum = event.curriculum }
        if games != event.games { games = event.games }
        if attendeeIds != event.attendeeIds { attendeeIds = event.attendeeIds }
        if actualAttendeeIds != event.actualAttendeeIds { actualAttendeeIds = event.actualAttendeeIds }
        if excusedAbsences != event.excusedAbsences { excusedAbsences = event.excusedAbsences }
        if unexcusedAbsences != event.unexcusedAbsences { unexcusedAbsences = event.unexcusedAbsences }
        if attendancePhotoPath != event.attendancePhotoPath { attendancePhotoPath = event.attendancePhotoPath }
        if notes != event.notes { notes = event.notes }
        if coachNotes != event.coachNotes { coachNotes = event.coachNotes }
        if developmentFocus != event.developmentFocus { developmentFocus = event.developmentFocus }
        if manOfTheMatchId != event.manOfTheMatchId { manOfTheMatchId = event.manOfTheMatchId }
        if drillsCompleted != event.drillsCompleted { drillsCompleted = event.drillsCompleted }
        if rating != event.rating { rating = event.rating }
        if createdByCoachId != event.createdByCoachId { createdByCoachId = event.createdByCoachId }
        if headerImageURL != event.headerImageURL { headerImageURL = event.headerImageURL }
        updatedAt = event.updatedAt
    }
}

/// Whether a stored JSON blob reads back WHOLE in this build (audit #6): it
/// decodes, and re-encoding the decoded value keeps every non-empty part of
/// the original — a list keeps its length, an object its non-empty members.
/// A member this build does not know at all (absent after re-encoding and not
/// in `optionalKeys`) is tolerated, so a field removed long ago never blocks
/// a write.
enum StoredJSON {
    /// Members written only when set, so absent after re-encoding when this
    /// build read them as nothing (games, plan, their parts).
    static let optionalKeys: Set<String> = [
        // SessionCurriculum
        "notes", "teamId", "gamePlan", "rules", "guide", "guideRatings", "clips", "prep", "refundedAthletes", "bonus",
        // SessionGame and its parts
        "startedAt", "endedAt", "winningTeamId", "playersPerSide", "plannedSubsDone", "tracksShots",
        "commonBench", "benchTeams", "secondsOnCourt", "plusMinus", "stealLog",
        "role", "starters", "misses", "turnovers", "assisterId", "more",
        "events", "periods", "clockSeconds", "quarterEnds", "floorOrder", "film",
    ]

    static func readsWhole<T: Codable>(_ data: Data, as type: T.Type) -> Bool {
        guard let value = try? JSONDecoder().decode(T.self, from: data),
              let again = try? JSONEncoder().encode(value),
              let original = try? JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed]),
              let reread = try? JSONSerialization.jsonObject(with: again, options: [.fragmentsAllowed])
        else { return false }
        return !lost(original, reread)
    }

    private static func isEmpty(_ v: Any) -> Bool {
        if v is NSNull { return true }
        if let a = v as? [Any] { return a.isEmpty }
        if let d = v as? [String: Any] { return d.isEmpty }
        return false
    }

    private static func lost(_ original: Any, _ reread: Any) -> Bool {
        if let o = original as? [String: Any] {
            guard let r = reread as? [String: Any] else { return !isEmpty(original) }
            for (key, value) in o where !isEmpty(value) {
                if let other = r[key] {
                    if lost(value, other) { return true }
                } else if optionalKeys.contains(key) {
                    return true
                }
            }
            return false
        }
        if let o = original as? [Any] {
            guard let r = reread as? [Any] else { return !o.isEmpty }
            guard o.count == r.count else { return true }
            return zip(o, r).contains { lost($0, $1) }
        }
        return false
    }
}
