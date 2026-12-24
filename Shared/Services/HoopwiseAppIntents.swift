import AppIntents
import CoreSpotlight
import SwiftData
import Foundation

// MARK: - Siri & Shortcuts (12 Dec 2026, Luther)
//
// Athletes, classes, plays and drills are App Intents ENTITIES, so Siri and
// Shortcuts know them by name (their queries read the store). They are NOT
// associated with the Spotlight items: an associated item is drawn from the
// entity — a grey person icon — instead of its own thumbnail (seen on the
// iPad mini, 12 Dec 2026), and the face is the point. They stay
// IndexedEntity only so `SpotlightIndex` can remove entity entries a first
// build put there. The intents only OPEN a page (through AppRouter — the same
// way a link or a Spotlight tap does) or ANSWER in a sentence ("what's my next
// class"); nothing here writes to the store.
//
// The phrases are English: App Shortcut phrases in Chinese need a zh-Hans
// AppShortcuts strings file, and adding zh-Hans to the bundle changes the
// language iOS runs the app in for a Chinese-system phone (CLAUDE.md — the
// app's language is its own setting). Left for Luther to decide.

/// The store, loaded — Siri can launch the app without its window, before
/// SAMApp's own load has run.
@MainActor
enum IntentData {
    private static var loading: Task<Void, Never>?

    static func ready() async -> DataManager {
        let dm = DataManager.shared
        if dm.students.isEmpty && dm.programs.isEmpty && dm.drills.isEmpty {
            if loading == nil { loading = Task { await dm.loadAllData() } }
            await loading?.value
        }
        return dm
    }

    static var isChinese: Bool { LocalizationManager.shared.currentLanguage == .chinese }
}

/// Every word of a typed name somewhere in the fields (names follow
/// NameIndex: tones, spaces, pinyin and initials never matter).
private func intentMatches(_ query: String, _ fields: [String?]) -> Bool {
    let q = query.trimmingCharacters(in: .whitespaces)
    guard !q.isEmpty else { return true }
    return fields.contains { SearchText.matches($0 ?? "", q) }
}

// MARK: - Entities

nonisolated struct AthleteEntity: IndexedEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Athlete"
    static let defaultQuery = AthleteQuery()
    var id: UUID
    var name: String
    var detail: String
    /// Their face as Spotlight shows it (the drawn-face rule applies).
    var image: Data? = nil
    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(name)", subtitle: detail.isEmpty ? nil : "\(detail)",
                              image: image.map { DisplayRepresentation.Image(data: $0) })
    }
}

nonisolated struct AthleteQuery: EntityStringQuery {
    @MainActor
    private func all() async -> [AthleteEntity] {
        let dm = await IntentData.ready()
        let chinese = IntentData.isChinese
        let programs = Dictionary(dm.programs.map { ($0.id, $0.name) }, uniquingKeysWith: { a, _ in a })
        return dm.students
            .sorted { $0.primaryName(chinese: chinese) < $1.primaryName(chinese: chinese) }
            .map { s in
                let picture = SpotlightItems.picture(SpotlightItems.photo(of: s), name: s.name, chinese: s.chineseName,
                                                     backdropHex: dm.photoBackdropHex(for: s.id))
                return AthleteEntity(id: s.id, name: s.primaryName(chinese: chinese),
                                     detail: SpotlightItems.join([s.secondaryName(chinese: chinese),
                                                                  s.programId.flatMap { programs[$0] }]),
                                     image: SpotlightIndex.picture(picture))
            }
    }

    @MainActor
    func entities(for identifiers: [UUID]) async throws -> [AthleteEntity] {
        let wanted = Set(identifiers)
        return await all().filter { wanted.contains($0.id) }
    }

    @MainActor
    func entities(matching string: String) async throws -> [AthleteEntity] {
        let dm = await IntentData.ready()
        let ids = Set(dm.students.filter { $0.matchesSearch(string) }.map(\.id))
        return await all().filter { ids.contains($0.id) }
    }

    @MainActor
    func suggestedEntities() async throws -> [AthleteEntity] { await all() }
}

nonisolated struct ClassEntity: IndexedEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Class"
    static let defaultQuery = ClassQuery()
    var id: UUID
    var name: String
    var detail: String
    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(name)", subtitle: detail.isEmpty ? nil : "\(detail)")
    }
}

nonisolated struct ClassQuery: EntityStringQuery {
    @MainActor
    private func all() async -> [ClassEntity] {
        let dm = await IntentData.ready()
        return dm.programs.filter { $0.status != .archived }
            .sorted { $0.name < $1.name }
            .map { ClassEntity(id: $0.id, name: $0.name, detail: SpotlightItems.join([$0.ageGroup.displayName, $0.locationName])) }
    }

    @MainActor
    func entities(for identifiers: [UUID]) async throws -> [ClassEntity] {
        let dm = await IntentData.ready()
        let wanted = Set(identifiers)
        return dm.programs.filter { wanted.contains($0.id) }
            .map { ClassEntity(id: $0.id, name: $0.name, detail: SpotlightItems.join([$0.ageGroup.displayName, $0.locationName])) }
    }

    @MainActor
    func entities(matching string: String) async throws -> [ClassEntity] {
        await all().filter { intentMatches(string, [$0.name]) }
    }

    @MainActor
    func suggestedEntities() async throws -> [ClassEntity] { await all() }
}

nonisolated struct PlayEntity: IndexedEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Play"
    static let defaultQuery = PlayQuery()
    /// The play's plan key ("starter:<key>" / "created:<ms>").
    var id: String
    var name: String
    var detail: String
    /// Its first step, drawn.
    var image: Data? = nil
    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(name)", subtitle: detail.isEmpty ? nil : "\(detail)",
                              image: image.map { DisplayRepresentation.Image(data: $0) })
    }
}

nonisolated struct PlayQuery: EntityStringQuery {
    @MainActor
    private func all() async -> [PlayEntity] {
        let dm = await IntentData.ready()
        let plays = (try? dm.modelContext.fetch(FetchDescriptor<JournalPlay>(sortBy: [SortDescriptor(\.name)]))) ?? []
        return plays.map { play in
            let key = play.planRef.key
            let step = play.conceptPart?.sortedSteps.first?.diagramData
            let image = step.flatMap {
                SpotlightIndex.picture(.play(key: key, digest: SpotlightItems.hash($0)), plays: [key: play])
            }
            return PlayEntity(id: key, name: play.name, detail: jp(play.category.label), image: image)
        }
    }

    @MainActor
    func entities(for identifiers: [String]) async throws -> [PlayEntity] {
        let wanted = Set(identifiers)
        return await all().filter { wanted.contains($0.id) }
    }

    @MainActor
    func entities(matching string: String) async throws -> [PlayEntity] {
        await all().filter { intentMatches(string, [$0.name]) }
    }

    @MainActor
    func suggestedEntities() async throws -> [PlayEntity] { await all() }
}

nonisolated struct DrillEntity: IndexedEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Drill"
    static let defaultQuery = DrillQuery()
    var id: UUID
    var name: String
    var detail: String
    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(name)", subtitle: detail.isEmpty ? nil : "\(detail)")
    }
}

nonisolated struct DrillQuery: EntityStringQuery {
    @MainActor
    private static func entity(_ drill: DrillItem) -> DrillEntity {
        let where_ = drill.libraryEntry.map { SpotlightItems.join([$0.age.title, $0.block.title, $0.type.title]) }
        return DrillEntity(id: drill.id, name: drill.localizedName,
                           detail: where_ ?? (IntentData.isChinese ? "个人训练" : "Personal drill"))
    }

    @MainActor
    func entities(for identifiers: [UUID]) async throws -> [DrillEntity] {
        let dm = await IntentData.ready()
        let wanted = Set(identifiers)
        return dm.drills.filter { wanted.contains($0.id) }.map(Self.entity)
    }

    @MainActor
    func entities(matching string: String) async throws -> [DrillEntity] {
        let dm = await IntentData.ready()
        return dm.drills.filter { !$0.isHiddenFromLibrary && intentMatches(string, [$0.localizedName, $0.name]) }
            .prefix(50).map(Self.entity)
    }

    /// The coach's own drills (the library's 400 are found by name).
    @MainActor
    func suggestedEntities() async throws -> [DrillEntity] {
        let dm = await IntentData.ready()
        return dm.drills.filter { !$0.isHiddenFromLibrary && !$0.isLibraryDrill }
            .sorted { $0.localizedName < $1.localizedName }
            .map(Self.entity)
    }
}

// MARK: - Open intents

struct OpenAthleteIntent: OpenIntent {
    static let title: LocalizedStringResource = "Open Athlete"
    static let description = IntentDescription("Opens an athlete's profile in Hoopsidian.")
    @Parameter(title: "Athlete", requestValueDialog: "Which athlete?") var target: AthleteEntity

    @MainActor
    func perform() async throws -> some IntentResult {
        AppRouter.open(.athlete(target.id))
        return .result()
    }
}

struct OpenClassIntent: OpenIntent {
    static let title: LocalizedStringResource = "Open Class"
    static let description = IntentDescription("Opens a class in Hoopsidian.")
    @Parameter(title: "Class", requestValueDialog: "Which class?") var target: ClassEntity

    @MainActor
    func perform() async throws -> some IntentResult {
        AppRouter.open(.program(target.id))
        return .result()
    }
}

struct OpenPlayIntent: OpenIntent {
    static let title: LocalizedStringResource = "Show Play"
    static let description = IntentDescription("Opens a play from your library in Hoopsidian.")
    @Parameter(title: "Play", requestValueDialog: "Which play?") var target: PlayEntity

    @MainActor
    func perform() async throws -> some IntentResult {
        AppRouter.open(.play(target.id))
        return .result()
    }
}

struct OpenDrillIntent: OpenIntent {
    static let title: LocalizedStringResource = "Open Drill"
    static let description = IntentDescription("Opens a drill in Hoopsidian.")
    @Parameter(title: "Drill", requestValueDialog: "Which drill?") var target: DrillEntity

    @MainActor
    func perform() async throws -> some IntentResult {
        AppRouter.open(.drill(target.id))
        return .result()
    }
}

// MARK: - Answers

/// What Siri says and which session it means (pure, tested).
enum SessionAnswers {
    /// The next session to start: the one under way first, else the soonest
    /// ahead; never one that did not happen.
    static func next(_ sessions: [SessionEvent], now: Date) -> SessionEvent? {
        let live = sessions.filter { !SessionLifecycle.didNotHappen($0) && $0.startTime <= now && $0.endTime > now }
        if let current = live.min(by: { $0.startTime < $1.startTime }) { return current }
        return sessions.filter { !SessionLifecycle.didNotHappen($0) && $0.startTime > now }
            .min { $0.startTime < $1.startTime }
    }

    /// Today's session: the one under way, else the next today, else the
    /// last that ran today.
    static func today(_ sessions: [SessionEvent], now: Date, calendar: Calendar = .current) -> SessionEvent? {
        let todays = sessions.filter { calendar.isDate($0.startTime, inSameDayAs: now) && !SessionLifecycle.didNotHappen($0) }
        if let live = todays.first(where: { $0.startTime <= now && $0.endTime > now }) { return live }
        if let ahead = todays.filter({ $0.startTime > now }).min(by: { $0.startTime < $1.startTime }) { return ahead }
        return todays.max { $0.startTime < $1.startTime }
    }

    static func sentence(next session: SessionEvent?, className: String?, now: Date, chinese: Bool,
                         calendar: Calendar = .current) -> String {
        guard let session else {
            return chinese ? "接下来没有安排课程。" : "You have no sessions scheduled."
        }
        let locale = Locale(identifier: chinese ? "zh-Hans" : "en")
        let time = session.startTime.formatted(Date.FormatStyle().hour().minute().locale(locale))
        let name = className ?? session.title
        let place = session.location.flatMap { $0.isEmpty ? nil : $0 }
        if session.startTime <= now {
            let ends = session.endTime.formatted(Date.FormatStyle().hour().minute().locale(locale))
            return chinese ? "\(name) 正在进行，\(ends) 结束。" : "\(name) is on now, until \(ends)."
        }
        let day: String
        if calendar.isDate(session.startTime, inSameDayAs: now) {
            day = chinese ? "今天" : "today"
        } else if let tomorrow = calendar.date(byAdding: .day, value: 1, to: now),
                  calendar.isDate(session.startTime, inSameDayAs: tomorrow) {
            day = chinese ? "明天" : "tomorrow"
        } else {
            day = session.startTime.formatted(Date.FormatStyle().weekday(.wide).month(.wide).day().locale(locale))
        }
        if chinese {
            return "下一节课是\(name)，\(day) \(time)" + (place.map { "，在\($0)" } ?? "") + "。"
        }
        return "Your next class is \(name), \(day) at \(time)" + (place.map { " at \($0)" } ?? "") + "."
    }
}

struct NextClassIntent: AppIntent {
    static let title: LocalizedStringResource = "Next Class"
    static let description = IntentDescription("Tells you your next class in Hoopsidian.")

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog & ReturnsValue<String> {
        let dm = await IntentData.ready()
        let now = Date()
        let session = SessionAnswers.next(dm.sessionEvents, now: now)
        let className = session?.programId.flatMap { id in dm.programs.first { $0.id == id }?.name }
        let sentence = SessionAnswers.sentence(next: session, className: className, now: now, chinese: IntentData.isChinese)
        return .result(value: sentence, dialog: IntentDialog(stringLiteral: sentence))
    }
}

struct OpenTodaysSessionIntent: AppIntent {
    static let title: LocalizedStringResource = "Open Today's Session"
    static let description = IntentDescription("Opens today's session in Hoopsidian.")
    static let supportedModes: IntentModes = .foreground

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let dm = await IntentData.ready()
        guard let session = SessionAnswers.today(dm.sessionEvents, now: Date()) else {
            let none = IntentData.isChinese ? "今天没有课。" : "You have no session today."
            return .result(dialog: IntentDialog(stringLiteral: none))
        }
        AppRouter.open(.session(session.id))
        return .result(dialog: IntentDialog(stringLiteral: session.title))
    }
}

// MARK: - App Shortcuts
//
// NO NAME INSIDE A PHRASE (12 Dec 2026, seen on the iPad mini): a phrase
// with a parameter ("Open \(\.$target) in …") makes Spotlight list every
// athlete, class, play and drill as a SHORTCUT row — the shortcut's grey
// symbol, no detail line — in place of the rich Spotlight row with the face,
// class and grade. So these phrases ask: "Open an athlete in Hoopsidian" →
// Siri asks "Which athlete?" and the answer is matched by name
// (EntityStringQuery: pinyin, tones and spaces never matter).

struct HoopwiseShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: NextClassIntent(), phrases: [
            "What's my next class in \(.applicationName)",
            "When is my next class in \(.applicationName)",
            "What's my next session in \(.applicationName)",
            "Next class in \(.applicationName)",
        ], shortTitle: "Next Class", systemImageName: "calendar")
        AppShortcut(intent: OpenTodaysSessionIntent(), phrases: [
            "Open today's session in \(.applicationName)",
            "Show today's session in \(.applicationName)",
            "Open today's class in \(.applicationName)",
        ], shortTitle: "Today's Session", systemImageName: "sportscourt")
        AppShortcut(intent: OpenAthleteIntent(), phrases: [
            "Open an athlete in \(.applicationName)",
            "Show an athlete in \(.applicationName)",
            "Find an athlete in \(.applicationName)",
        ], shortTitle: "Open Athlete", systemImageName: "person.fill")
        AppShortcut(intent: OpenPlayIntent(), phrases: [
            "Show a play in \(.applicationName)",
            "Open a play in \(.applicationName)",
        ], shortTitle: "Show Play", systemImageName: "point.topleft.down.to.point.bottomright.curvepath")
        AppShortcut(intent: OpenClassIntent(), phrases: [
            "Open a class in \(.applicationName)",
            "Show a class in \(.applicationName)",
        ], shortTitle: "Open Class", systemImageName: "rectangle.stack.fill")
        AppShortcut(intent: OpenDrillIntent(), phrases: [
            "Open a drill in \(.applicationName)",
            "Show a drill in \(.applicationName)",
        ], shortTitle: "Open Drill", systemImageName: "figure.basketball")
    }
}
