import Foundation
import AppIntents
import CoreSpotlight
import CryptoKit
import SwiftData
import SwiftUI
#if canImport(UIKit)
import UIKit
#else
import AppKit
#endif
import UniformTypeIdentifiers
import os

// MARK: - Spotlight & Siri (12 Dec 2026, Luther)
//
// "Index the full app, rich — typing a student's name must show their face."
// Everything a coach looks up is put in the ON-DEVICE Core Spotlight index:
// athletes (with their photo), private clients, classes, sessions (upcoming
// and the last 60 days), teams, coaches, plays (a drawn step), drills, the
// lexicon, studied players, films and reels. A result opens its page through
// AppRoute; athletes, classes, plays and drills are also App Intents
// entities (HoopwiseAppIntents.swift), so Siri and Shortcuts know them.
//
// NEVER IN THE INDEX: guardian names, phones or emails, money (prices,
// payments, balances in currency), medical notes, coach notes about a child,
// evaluations' words. A bundle's sessions left is a count, not money.
// Level names (coach-only words) go in as hidden keywords, never shown.
//
// A child's PHOTO follows the drawn-face places: a child shown with a drawn
// face in the app's photos OR on the widgets (both seen by other people) is
// drawn here too.
//
// Both organizations are indexed (Spotlight is the whole phone, like the
// widgets and notifications); the organization's name is a keyword.
//
// Fed after the cache refreshes (both refresh paths), debounced. A manifest
// of digests (Application Support/Spotlight/manifest.json) means only what
// changed is re-sent and what is gone is removed; a new `version` forces a
// full re-index when the item shape changes.

/// One record as Spotlight will hold it. Built by the pure `SpotlightItems`.
struct SpotlightItem: Equatable, Sendable {
    enum Kind: String, CaseIterable, Sendable {
        case athlete, privateClient, program, session, team, coach, play, drill, lexicon, studyPlayer, film, reel
    }

    /// How its picture is made (worked out only when the digest changed).
    enum Thumbnail: Equatable, Sendable {
        /// A photo (or drawn face) over the colour the app paints behind it.
        case photo(Data, backdropHex: String?)
        /// No photo: initials on that colour, as the app's avatars draw them.
        case initials(String, backdropHex: String?)
        /// A play's first drawn step — `digest` changes when the drawing does.
        case play(key: String, digest: String)
    }

    var kind: Kind
    var route: AppRoute
    var title: String
    var detail: String
    var keywords: [String] = []
    /// A session's start (Spotlight shows and sorts by it).
    var date: Date? = nil
    var thumbnail: Thumbnail? = nil

    var id: String { route.spotlightIdentifier }

    /// Everything that reaches Spotlight, folded into one string.
    var digest: String {
        var text = [kind.rawValue, id, title, detail, keywords.joined(separator: "\u{1F}"),
                    date.map { String($0.timeIntervalSince1970) } ?? ""].joined(separator: "\u{1E}")
        switch thumbnail {
        case .photo(let data, let hex):
            text += "|p" + SpotlightItems.hash(data) + (hex ?? "")
        case .initials(let letters, let hex):
            text += "|i" + letters + (hex ?? "")
        case .play(let key, let digest):
            text += "|y" + key + digest
        case nil:
            break
        }
        return SpotlightItems.hash(Data(text.utf8))
    }

    /// Every word a phone would show or search for (tests read it).
    var allText: String { ([title, detail] + keywords).joined(separator: " ") }
}

// MARK: - The builders (pure)

enum SpotlightItems {
    static func hash(_ data: Data) -> String {
        SHA256.hash(data: data).prefix(12).map { String(format: "%02x", $0) }.joined()
    }

    static func join(_ parts: [String?]) -> String {
        parts.compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .joined(separator: " · ")
    }

    /// Keywords without blanks or repeats, in order.
    static func keywords(_ words: [String?]) -> [String] {
        var seen = Set<String>()
        var out: [String] = []
        for word in words {
            guard let w = word?.trimmingCharacters(in: .whitespacesAndNewlines), !w.isEmpty else { continue }
            if seen.insert(w.lowercased()).inserted { out.append(w) }
        }
        return out
    }

    /// The ways a person's name is typed: as written, the Chinese name, its
    /// pinyin with and without tones, without spaces, and the initials.
    static func nameKeywords(name: String, chinese: String?) -> [String] {
        var words: [String?] = [name, chinese]
        let folded = name.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil)
        words.append(folded)
        words.append(folded.replacingOccurrences(of: " ", with: ""))
        if let chinese, !chinese.isEmpty {
            let pinyin = PinyinConverter.toPinyinPlain(chinese)
            words.append(pinyin)
            words.append(pinyin.replacingOccurrences(of: " ", with: ""))
            let initials = pinyin.split(separator: " ").compactMap(\.first).map(String.init).joined()
            if initials.count > 1 { words.append(initials) }
        }
        let initials = folded.split(separator: " ").compactMap(\.first).map(String.init).joined()
        if initials.count > 1 { words.append(initials) }
        return keywords(words)
    }

    /// The photo a child shows OUTSIDE the app: the drawn face wherever the
    /// app's photos or the widgets use it, else their photo.
    static func photo(of student: Student) -> Data? {
        usesDrawnFace(student) ? DrawnFace.cachedPNG(student.drawnFace, side: 240)
            : (student.thumbnailImageData ?? student.profileImageData)
    }

    /// The photo, else initials: a Chinese name's last character, else the
    /// first letters of the first two words.
    static func picture(_ photo: Data?, name: String, chinese: String?, backdropHex: String?) -> SpotlightItem.Thumbnail? {
        if let photo { return .photo(photo, backdropHex: backdropHex) }
        let letters = initials(name: name, chinese: chinese)
        return letters.isEmpty ? nil : .initials(letters, backdropHex: backdropHex)
    }

    static func initials(name: String, chinese: String?) -> String {
        if let chinese = chinese?.trimmingCharacters(in: .whitespaces), let last = chinese.last { return String(last) }
        return name.split(separator: " ").prefix(2).compactMap(\.first).map { String($0).uppercased() }.joined()
    }

    static func usesDrawnFace(_ student: Student) -> Bool {
        student.usesDrawnFace(.appPhotos) || student.usesDrawnFace(.widgets)
    }

    // MARK: People

    static func athlete(_ student: Student, className: String?, grade: String?, level: String?,
                        organization: String?, photo: Data?, backdropHex: String?, chinese: Bool) -> SpotlightItem {
        let kind = chinese ? "学员" : "Athlete"
        return SpotlightItem(
            kind: .athlete, route: .athlete(student.id),
            title: student.primaryName(chinese: chinese),
            detail: join([student.secondaryName(chinese: chinese), className, grade]),
            keywords: nameKeywords(name: student.name, chinese: student.chineseName)
                + keywords([className, grade, level, organization, kind, "Athlete", "学员"]),
            thumbnail: picture(photo, name: student.name, chinese: student.chineseName, backdropHex: backdropHex))
    }

    /// A private client: their contract card, with the sessions left on the
    /// bundle (a count — never a price or a payment).
    static func privateClient(contractId: UUID, student: Student, sessionsLeft: Int?, payPerSession: Bool,
                              organization: String?, photo: Data?, backdropHex: String?, chinese: Bool) -> SpotlightItem {
        let what: String
        if payPerSession {
            what = chinese ? "私教 · 按次付费" : "Pay as you go"
        } else {
            // The contract screens' words (ContractStanding.Line title · headline).
            let left = sessionsLeft ?? 0
            what = left == 0
                ? (chinese ? "私教课包 · 已用完" : "Private bundle · Used up")
                : (chinese ? "私教课包 · 剩余 \(left) 节" : "Private bundle · \(left) session\(left == 1 ? "" : "s") left")
        }
        return SpotlightItem(
            kind: .privateClient, route: .privateClient(contractId),
            title: student.primaryName(chinese: chinese),
            detail: what,
            keywords: nameKeywords(name: student.name, chinese: student.chineseName)
                + keywords([organization, "Private client", "私教学员", "bundle", "课时包"]),
            thumbnail: picture(photo, name: student.name, chinese: student.chineseName, backdropHex: backdropHex))
    }

    static func coach(_ coach: StaffCoach, organization: String?, chinese: Bool) -> SpotlightItem {
        let primary = chinese ? (coach.chineseName.flatMap { $0.isEmpty ? nil : $0 } ?? coach.name) : coach.name
        let secondary = chinese ? coach.name : coach.chineseName
        return SpotlightItem(
            kind: .coach, route: .coach(coach.id),
            title: primary,
            detail: join([secondary == primary ? nil : secondary, coach.role.localizedName]),
            keywords: nameKeywords(name: coach.name, chinese: coach.chineseName)
                + keywords([organization, "Coach", "教练"]),
            thumbnail: picture(coach.profileImageData, name: coach.name, chinese: coach.chineseName, backdropHex: nil))
    }

    // MARK: Classes and sessions

    static func program(_ program: Program, days: String?, time: String?, venue: String?,
                        nextSession: Date?, organization: String?, chinese: Bool) -> SpotlightItem {
        let next = nextSession.map {
            (chinese ? "下节 " : "Next ") + $0.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day().hour().minute()
                .locale(Locale(identifier: chinese ? "zh-Hans" : "en")))
        }
        let when = join([days, time]).replacingOccurrences(of: " · ", with: " ")
        return SpotlightItem(
            kind: .program, route: .program(program.id),
            title: program.name,
            detail: join([program.ageGroup.displayName, when.isEmpty ? nil : when, venue, next]),
            keywords: keywords([program.ageGroup.displayName, venue, days, organization,
                                "Class", "训练班", program.programType.displayName]))
    }

    static func session(_ session: SessionEvent, className: String?, organization: String?, chinese: Bool) -> SpotlightItem {
        let when = session.startTime.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day().hour().minute()
            .locale(Locale(identifier: chinese ? "zh-Hans" : "en")))
        return SpotlightItem(
            kind: .session, route: .session(session.id),
            title: session.title,
            detail: join([when, className == session.title ? nil : className, session.location]),
            keywords: keywords([className, session.location, organization, "Session", "课"]),
            date: session.startTime)
    }

    static func team(_ team: Team, players: Int, organization: String?, chinese: Bool) -> SpotlightItem {
        SpotlightItem(
            kind: .team, route: .team(team.id),
            title: team.name,
            detail: join([team.shortName == team.name ? nil : team.shortName,
                          chinese ? "\(players) 名球员" : "\(players) player\(players == 1 ? "" : "s")",
                          team.homeVenue]),
            keywords: keywords([team.shortName, team.homeVenue, organization, "Team", "球队"]))
    }

    // MARK: Library

    struct PlaySource: Sendable {
        var key: String
        var name: String
        var category: String
        var court: String
        var situation: String
        var concept: String
        /// The first step's drawing, as stored (nil = nothing drawn).
        var firstStep: Data?
    }

    static func play(_ play: PlaySource, chinese: Bool) -> SpotlightItem {
        SpotlightItem(
            kind: .play, route: .play(play.key),
            title: play.name,
            detail: join([play.category, play.court, play.concept.isEmpty ? play.situation : play.concept]),
            keywords: keywords([play.category, play.situation, "Play", "战术"]),
            thumbnail: play.firstStep.map { .play(key: play.key, digest: hash($0)) })
    }

    static func drill(_ drill: DrillItem, chinese: Bool) -> SpotlightItem {
        let library = drill.libraryEntry
        let where_: String? = library.map { join([$0.age.title, $0.block.title, $0.type.title]) }
        let personal = library == nil ? (chinese ? "个人训练" : "Personal drill") : nil
        let text = drill.localizedDescription.replacingOccurrences(of: "\n", with: " ")
        return SpotlightItem(
            kind: .drill, route: .drill(drill.id),
            title: drill.localizedName,
            detail: join([where_ ?? personal, String(text.prefix(140))]),
            keywords: keywords([drill.name, library?.nameZh, library?.age.rawValue, library?.type.title,
                                personal, "Drill", "训练"]))
    }

    static func lexicon(_ item: Lexicon.Located) -> SpotlightItem {
        SpotlightItem(
            kind: .lexicon, route: .lexicon(Lexicon.stableId(item)),
            title: item.entry.term,
            detail: join([item.section.title, String(item.entry.definition.prefix(160))]),
            keywords: keywords([item.entry.aka, item.section.title, "Glossary", "术语"]))
    }

    static func studyPlayer(_ player: StudyPlayer, portrait: Data?, chinese: Bool) -> SpotlightItem {
        let aspects = player.aspects.map(\.name)
        return SpotlightItem(
            kind: .studyPlayer, route: .studyPlayer(player.id),
            title: player.name,
            detail: join([player.detail, aspects.prefix(4).joined(separator: ", ")]),
            keywords: keywords(aspects + ["Film Study", "录像研究", "Player Study"]),
            thumbnail: portrait.map { .photo($0, backdropHex: nil) })
    }

    static func film(_ film: StudyFilm, chinese: Bool) -> SpotlightItem {
        let cuts = film.cuts.count
        return SpotlightItem(
            kind: .film, route: .film(film.id),
            title: film.title.isEmpty ? (chinese ? "录像" : "Film") : film.title,
            detail: join([chinese ? "录像" : "Film",
                          chinese ? "\(cuts) 段剪辑" : "\(cuts) clip\(cuts == 1 ? "" : "s")"]),
            keywords: keywords(film.cuts.map(\.name) + ["Film Study", "录像研究"]))
    }

    static func reel(_ reel: StudyReel, chinese: Bool) -> SpotlightItem {
        let clips = reel.clips.count
        return SpotlightItem(
            kind: .reel, route: .reel(reel.id),
            title: reel.title.isEmpty ? (chinese ? "集锦" : "Reel") : reel.title,
            detail: join([chinese ? "集锦" : "Reel",
                          chinese ? "\(clips) 段" : "\(clips) clip\(clips == 1 ? "" : "s")"]),
            keywords: keywords(["Film Study", "录像研究", "Reel"]))
    }

    /// Sessions worth finding: what is still ahead and the last 60 days, never
    /// one that did not happen.
    static func sessionsToIndex(_ sessions: [SessionEvent], now: Date) -> [SessionEvent] {
        let from = now.addingTimeInterval(-60 * 86_400)
        return sessions.filter { $0.startTime >= from && !SessionLifecycle.didNotHappen($0) }
    }
}

// MARK: - The indexer

@MainActor
enum SpotlightIndex {
    /// Bump when an item's shape changes: the next refresh re-sends all.
    static let version = 3
    static let enabledKey = "spotlight.enabled"

    /// "Show in Spotlight & Siri" (Profile → Preferences). On by default.
    static var isEnabled: Bool {
        #if HOOPWISE_MACDEV
        // The native Mac dev build opens a COPY of real data: it never puts
        // it in this Mac's Spotlight (decisions.md D3).
        return false
        #else
        UserDefaults.standard.object(forKey: enabledKey) as? Bool ?? true
        #endif
    }

    static func setEnabled(_ on: Bool, dataManager: DataManager) {
        UserDefaults.standard.set(on, forKey: enabledKey)
        if on {
            Task { await refreshNow(dataManager: dataManager) }
        } else {
            pending?.cancel()
            pending = nil
            Task { await clear() }
        }
    }

    private static var pending: Task<Void, Never>?

    static func scheduleRefresh(dataManager: DataManager) {
        guard isEnabled else { return }
        #if DEBUG
        if SwiftDataManager.isRunningUnitTests { return }
        #endif
        // Coalesced, never restarted: the caches refresh after every save,
        // and a debounce that restarts can wait forever on a busy launch.
        // The waiting refresh reads whatever is current when it runs.
        guard pending == nil else { return }
        pending = Task { @MainActor [weak dataManager] in
            try? await Task.sleep(nanoseconds: 4_000_000_000)
            pending = nil
            guard !Task.isCancelled, let dataManager else { return }
            await refreshNow(dataManager: dataManager)
        }
    }

    private static var index: CSSearchableIndex { CSSearchableIndex.default() }

    // MARK: Manifest

    private struct Manifest: Codable {
        var version: Int
        var digests: [String: String]
    }

    private static var manifestURL: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return base.appendingPathComponent("Spotlight", isDirectory: true).appendingPathComponent("manifest.json")
    }

    private static func loadManifest() -> Manifest? {
        guard let data = try? Data(contentsOf: manifestURL) else { return nil }
        return try? JSONDecoder().decode(Manifest.self, from: data)
    }

    private static func saveManifest(_ manifest: Manifest) {
        let url = manifestURL
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        if let data = try? JSONEncoder().encode(manifest) { try? data.write(to: url, options: .atomic) }
    }

    // MARK: Refresh

    private static var running = false
    private static var parametersSent = false

    /// Re-sends what changed and removes what is gone.
    static func refreshNow(dataManager: DataManager) async {
        guard isEnabled, CSSearchableIndex.isIndexingAvailable(), !running else { return }
        running = true
        defer { running = false }
        let items = self.items(dataManager: dataManager)
        log("refresh: \(items.count) items")
        var manifest = loadManifest() ?? Manifest(version: version, digests: [:])
        if manifest.version != version {
            try? await index.deleteAllSearchableItems()
            await deleteEntityEntries()
            manifest = Manifest(version: version, digests: [:])
        }
        var digests: [String: String] = [:]
        var changed: [SpotlightItem] = []
        for item in items {
            let digest = item.digest
            digests[item.id] = digest
            if manifest.digests[item.id] != digest { changed.append(item) }
        }
        let gone = Set(manifest.digests.keys).subtracting(digests.keys)
        if !gone.isEmpty {
            try? await index.deleteSearchableItems(withIdentifiers: Array(gone))
        }
        var plays: [String: JournalPlay] = [:]
        if changed.contains(where: { $0.kind == .play }) {
            for play in (try? dataManager.modelContext.fetch(FetchDescriptor<JournalPlay>())) ?? [] {
                plays[play.planRef.key] = play
            }
        }
        log("refresh: \(changed.count) changed, \(gone.count) gone")
        var sent = 0
        for chunk in stride(from: 0, to: changed.count, by: 100).map({ Array(changed[$0..<min($0 + 100, changed.count)]) }) {
            let searchable = chunk.map { searchableItem($0, plays: plays) }
            do {
                try await index.indexSearchableItems(searchable)
                sent += chunk.count
            } catch {
                // Not recorded: the next refresh sends them again.
                for item in chunk { digests[item.id] = nil }
            }
            guard isEnabled else { return }
        }
        saveManifest(Manifest(version: version, digests: digests))
        #if DEBUG
        await debugQueryIfAsked()
        #endif
        if sent > 0 || !gone.isEmpty || !parametersSent {
            // Siri's parameter phrases ("Open <athlete>") learn the new names
            // (and once a launch, so a new build's entities are known).
            parametersSent = true
            HoopwiseShortcuts.updateAppShortcutParameters()
            log("spotlight indexed \(sent), removed \(gone.count), total \(digests.count)")
        }
    }

    /// Entity entries (a build that associated items with App Intents
    /// entities left these; Spotlight draws them as a grey person).
    private static func deleteEntityEntries() async {
        try? await index.deleteAppEntities(ofType: AthleteEntity.self)
        try? await index.deleteAppEntities(ofType: ClassEntity.self)
        try? await index.deleteAppEntities(ofType: PlayEntity.self)
        try? await index.deleteAppEntities(ofType: DrillEntity.self)
    }

    #if DEBUG
    /// DEBUG HOOPWISE_SPOTLIGHT_QUERY="sun,wang": after a refresh, asks
    /// Spotlight for this app's items matching each word and writes what came
    /// back (title, detail, thumbnail bytes) to Library/Caches/spotlight-query.txt.
    static func debugQueryIfAsked() async {
        guard let words = ProcessInfo.processInfo.environment["HOOPWISE_SPOTLIGHT_QUERY"] else { return }
        var lines: [String] = []
        for word in words.split(separator: ",").map(String.init) {
            let context = CSSearchQueryContext()
            context.fetchAttributes = ["title", "contentDescription", "thumbnailData", "keywords"]
            let query = CSSearchQuery(queryString: "(title == \"\(word)*\"cdw || keywords == \"\(word)*\"cdw)",
                                      queryContext: context)
            var found: [String] = []
            do {
                for try await result in query.results {
                    let set = result.item.attributeSet
                    found.append("  \(result.item.uniqueIdentifier) | \(set.title ?? "") | \(set.contentDescription ?? "") | thumb \(set.thumbnailData?.count ?? 0)")
                    if found.count >= 12 { break }
                }
            } catch {
                found.append("  error \(error)")
            }
            lines.append("\(word): \(found.count)")
            lines.append(contentsOf: found)
        }
        let url = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("spotlight-query.txt")
        try? lines.joined(separator: "\n").write(to: url, atomically: true, encoding: .utf8)
    }
    #endif

    /// Empties Hoopsidian's part of Spotlight (the switch turned off).
    static func clear() async {
        try? await index.deleteAllSearchableItems()
        await deleteEntityEntries()
        try? FileManager.default.removeItem(at: manifestURL)
        log("spotlight cleared")
    }

    private static let logger = Logger(subsystem: "hoopwise.spotlight", category: "index")

    private static func log(_ message: String) {
        logger.log("\(message, privacy: .public)")
    }

    // MARK: Items from the store

    static func items(dataManager dm: DataManager, now: Date = Date()) -> [SpotlightItem] {
        let chinese = LocalizationManager.shared.currentLanguage == .chinese
        let several = OrganizationStore.hasSeveral
        let scope = dm.organizationScope
        func org(_ id: UUID?) -> String? {
            guard several, let id else { return nil }
            let name = OrganizationStore.identity(for: id).name
            return name.isEmpty ? nil : name
        }
        let programs = Dictionary(dm.programs.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        var items: [SpotlightItem] = []

        // Athletes.
        for student in dm.students {
            let className = student.programId.flatMap { programs[$0]?.name }
            let grade = student.currentSchoolGrade().map { $0.shortName(chinese: chinese) }
            let level = dm.skillTier(for: student.id)?.title(chinese: chinese)
            items.append(SpotlightItems.athlete(
                student, className: className, grade: grade, level: level,
                organization: org(scope.of(student)), photo: SpotlightItems.photo(of: student),
                backdropHex: dm.photoBackdropHex(for: student.id), chinese: chinese))
        }

        // Private clients: an active private contract.
        let studentsById = Dictionary(dm.students.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        for contract in dm.contracts where contract.status == .active
            && (contract.kind == .privateBundle || contract.kind == .privatePayPerSession) {
            guard let student = studentsById[contract.studentId] else { continue }
            items.append(SpotlightItems.privateClient(
                contractId: contract.id, student: student, sessionsLeft: contract.bundleRedemptionsRemaining,
                payPerSession: contract.kind == .privatePayPerSession, organization: org(scope.of(contract)),
                photo: SpotlightItems.photo(of: student), backdropHex: dm.photoBackdropHex(for: student.id),
                chinese: chinese))
        }

        // Classes, with their next session.
        var nextByProgram: [UUID: Date] = [:]
        for session in dm.sessionEvents where session.startTime >= now && !SessionLifecycle.didNotHappen(session) {
            guard let pid = session.programId else { continue }
            if let known = nextByProgram[pid], known <= session.startTime { continue }
            nextByProgram[pid] = session.startTime
        }
        let timeFormat = Date.FormatStyle().hour().minute().locale(Locale(identifier: chinese ? "zh-Hans" : "en"))
        for program in dm.programs where program.status != .archived {
            let days = program.recurringDays.isEmpty ? nil
                : program.recurringDays.map { chinese ? $0.title : $0.shortTitle }.joined(separator: chinese ? "、" : ", ")
            items.append(SpotlightItems.program(
                program, days: days, time: program.defaultSessionTime.map { $0.formatted(timeFormat) },
                venue: program.locationName, nextSession: nextByProgram[program.id],
                organization: org(scope.of(program)), chinese: chinese))
        }

        // Sessions: upcoming and the last 60 days.
        for session in SpotlightItems.sessionsToIndex(dm.sessionEvents, now: now) {
            items.append(SpotlightItems.session(
                session, className: session.programId.flatMap { programs[$0]?.name },
                organization: org(scope.of(session)), chinese: chinese))
        }

        for team in dm.teams {
            items.append(SpotlightItems.team(team, players: team.playerIds.count,
                                             organization: org(scope.of(team)), chinese: chinese))
        }
        for coach in dm.staffCoaches where coach.isActive {
            items.append(SpotlightItems.coach(coach, organization: org(scope.of(coach)), chinese: chinese))
        }

        // Plays.
        for play in (try? dm.modelContext.fetch(FetchDescriptor<JournalPlay>())) ?? [] {
            let source = SpotlightItems.PlaySource(
                key: play.planRef.key, name: play.name, category: jp(play.category.label),
                court: play.court == .full ? (chinese ? "全场" : "Full court") : (chinese ? "半场" : "Half court"),
                situation: play.situation, concept: play.concept,
                firstStep: play.conceptPart?.sortedSteps.first?.diagramData)
            items.append(SpotlightItems.play(source, chinese: chinese))
        }

        for drill in dm.drills where !drill.isHiddenFromLibrary {
            items.append(SpotlightItems.drill(drill, chinese: chinese))
        }
        for entry in Lexicon.shared.all {
            items.append(SpotlightItems.lexicon(entry))
        }
        for player in PlayerStudyStore.shared.players {
            items.append(SpotlightItems.studyPlayer(player, portrait: PlayerStudyStore.shared.portraits[player.id],
                                                    chinese: chinese))
        }
        for film in FilmStudyStore.shared.films { items.append(SpotlightItems.film(film, chinese: chinese)) }
        for reel in ReelStore.shared.reels { items.append(SpotlightItems.reel(reel, chinese: chinese)) }

        // One item an id (a record seen twice keeps its first reading).
        var seen = Set<String>()
        return items.filter { seen.insert($0.id).inserted }
    }

    // MARK: Core Spotlight

    private static func searchableItem(_ item: SpotlightItem, plays: [String: JournalPlay]) -> CSSearchableItem {
        let set = CSSearchableItemAttributeSet(contentType: .content)
        set.title = item.title
        set.displayName = item.title
        set.contentDescription = item.detail
        set.keywords = item.keywords
        set.contentURL = item.route.url
        if let date = item.date {
            set.startDate = date
            set.contentCreationDate = date
        }
        set.thumbnailData = picture(item.thumbnail, plays: plays)
        let searchable = CSSearchableItem(uniqueIdentifier: item.id, domainIdentifier: item.kind.rawValue,
                                          attributeSet: set)
        searchable.expirationDate = .distantFuture
        return searchable
    }

    /// The pictures made so far, by what they were made from — the entities
    /// Siri and the App Shortcuts show ask for the same ones.
    private static let pictures = NSCache<NSString, NSData>()

    static func picture(_ thumbnail: SpotlightItem.Thumbnail?, plays: [String: JournalPlay] = [:]) -> Data? {
        guard let thumbnail else { return nil }
        let key: String
        switch thumbnail {
        case .photo(let data, let hex): key = "p" + SpotlightItems.hash(data) + (hex ?? "")
        case .initials(let letters, let hex): key = "i" + letters + (hex ?? "")
        case .play(let playKey, let digest): key = "y" + playKey + digest
        }
        if let cached = pictures.object(forKey: key as NSString) { return cached as Data }
        let made: Data?
        switch thumbnail {
        case .photo(let data, let hex): made = self.thumbnail(photo: data, backdropHex: hex)
        case .initials(let letters, let hex): made = self.thumbnail(initials: letters, backdropHex: hex)
        case .play(let playKey, _): made = plays[playKey].flatMap { self.thumbnail(play: $0) }
        }
        if let made { pictures.setObject(made as NSData, forKey: key as NSString) }
        return made
    }

    /// A square picture for Spotlight: the photo filling it over the colour
    /// the app paints behind a cut-out or a drawn face.
    #if canImport(UIKit)
    static func thumbnail(photo data: Data, backdropHex: String?, side: CGFloat = 180) -> Data? {
        guard let image = UIImage(data: data) else { return nil }
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let size = CGSize(width: side, height: side)
        let picture = UIGraphicsImageRenderer(size: size, format: format).image { context in
            UIColor(Color(hex: backdropHex ?? PhotoPalette.unranked)).setFill()
            context.fill(CGRect(origin: .zero, size: size))
            let scale = max(side / max(image.size.width, 1), side / max(image.size.height, 1))
            let w = image.size.width * scale, h = image.size.height * scale
            image.draw(in: CGRect(x: (side - w) / 2, y: (side - h) / 2, width: w, height: h))
        }
        return picture.jpegData(compressionQuality: 0.82)
    }

    /// Initials in white on the colour, a square like the photos.
    static func thumbnail(initials: String, backdropHex: String?, side: CGFloat = 180) -> Data? {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let size = CGSize(width: side, height: side)
        let picture = UIGraphicsImageRenderer(size: size, format: format).image { context in
            UIColor(Color(hex: backdropHex ?? PhotoPalette.unranked)).setFill()
            context.fill(CGRect(origin: .zero, size: size))
            let font = UIFont.systemFont(ofSize: side * (initials.count > 1 ? 0.36 : 0.44), weight: .semibold)
            let text = NSAttributedString(string: initials, attributes: [.font: font, .foregroundColor: UIColor.white])
            let bounds = text.size()
            text.draw(at: CGPoint(x: (side - bounds.width) / 2, y: (side - bounds.height) / 2))
        }
        return picture.jpegData(compressionQuality: 0.85)
    }

    #else
    static func thumbnail(photo data: Data, backdropHex: String?, side: CGFloat = 180) -> Data? {
        guard let image = NSImage(data: data) else { return nil }
        let size = CGSize(width: side, height: side)
        let picture = MacBitmap.image(size: size, opaque: true) { context in
            context.setFillColor(NSColor(Color(hex: backdropHex ?? PhotoPalette.unranked)).cgColor)
            context.fill(CGRect(origin: .zero, size: size))
            let scale = max(side / max(image.size.width, 1), side / max(image.size.height, 1))
            let w = image.size.width * scale, h = image.size.height * scale
            image.draw(in: CGRect(x: (side - w) / 2, y: (side - h) / 2, width: w, height: h),
                       from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
        }
        return picture?.jpegData(compressionQuality: 0.82)
    }

    /// Initials in white on the colour, a square like the photos.
    static func thumbnail(initials: String, backdropHex: String?, side: CGFloat = 180) -> Data? {
        let size = CGSize(width: side, height: side)
        let picture = MacBitmap.image(size: size, opaque: true) { context in
            context.setFillColor(NSColor(Color(hex: backdropHex ?? PhotoPalette.unranked)).cgColor)
            context.fill(CGRect(origin: .zero, size: size))
            let font = NSFont.systemFont(ofSize: side * (initials.count > 1 ? 0.36 : 0.44), weight: .semibold)
            let text = NSAttributedString(string: initials, attributes: [.font: font, .foregroundColor: NSColor.white])
            let bounds = text.size()
            text.draw(at: CGPoint(x: (side - bounds.width) / 2, y: (side - bounds.height) / 2))
        }
        return picture?.jpegData(compressionQuality: 0.85)
    }

    #endif

    /// A play's first step, drawn as the library draws it. The drawing lives
    /// with each app's views, so each app hands it in at launch.
    nonisolated(unsafe) static var playPicture: (@MainActor (JournalPlay) -> Data?)?

    static func thumbnail(play: JournalPlay) -> Data? {
        playPicture?(play)
    }

    // MARK: Lookups the router and the intents share

    static func play(key: String, in dm: DataManager) -> JournalPlay? {
        let plays = (try? dm.modelContext.fetch(FetchDescriptor<JournalPlay>())) ?? []
        let ref = SessionPlayRef(key: key, name: "")
        return plays.first { $0.planRef.key == key } ?? plays.first { $0.isNamed(by: ref) }
    }
}
