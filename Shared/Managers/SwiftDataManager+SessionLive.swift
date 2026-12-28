import Foundation
import SwiftData

/// Independent, immutable CloudKit rows for live edits. The session remains
/// readable by earlier clients. A clear/delete is itself a value, so a late
/// session snapshot cannot bring a removed photo, mark or game back.
enum SessionLiveEdit: Codable, Equatable {
    case attendance(UUID, AttendanceTriState)
    case game(UUID, SessionGame?)
    case photo(String?)

    enum Key: Hashable {
        case attendance(UUID), game(UUID), photo
    }

    var key: Key {
        switch self {
        case .attendance(let id, _): .attendance(id)
        case .game(let id, _): .game(id)
        case .photo: .photo
        }
    }

    struct State {
        var marks: [UUID: AttendanceTriState] = [:]
        var games: [UUID: SessionGame] = [:]
        var photo: String?

        init(_ session: SDSessionEvent? = nil) {
            guard let session else { return }
            for id in session.unexcusedAbsences { marks[id] = .absent }
            for id in session.excusedAbsences { marks[id] = .excused }
            for id in session.actualAttendeeIds { marks[id] = .present }
            for game in session.games { games[game.id] = game }
            photo = session.attendancePhotoPath
        }

        func changes(to next: State) -> [SessionLiveEdit] {
            var edits = [SessionLiveEdit]()
            for id in Set(marks.keys).union(next.marks.keys) where marks[id] != next.marks[id] {
                edits.append(.attendance(id, next.marks[id] ?? .unmarked))
            }
            for id in Set(games.keys).union(next.games.keys) where games[id] != next.games[id] {
                edits.append(.game(id, next.games[id]))
            }
            if photo != next.photo { edits.append(.photo(next.photo)) }
            return edits
        }
    }

    /// Ties (including timestamps rounded during sync) resolve identically
    /// on every device. Never rebuild an entire roster from a partial import.
    @discardableResult
    static func merge(_ rows: [SDEntityRevision], into session: SDSessionEvent) -> Bool {
        var seen = Set<Key>()
        var changed = false
        var games = session.games
        let original = games
        for row in rows.sorted(by: {
            $0.createdAt == $1.createdAt ? $0.id.uuidString > $1.id.uuidString : $0.createdAt > $1.createdAt
        }) {
            guard let edit = try? JSONDecoder().decode(Self.self, from: row.snapshotData),
                  seen.insert(edit.key).inserted else { continue }
            switch edit {
            case .attendance(let id, let mark):
                func adjusted(_ ids: [UUID], _ target: AttendanceTriState) -> [UUID] {
                    if ids.contains(id) == (mark == target) { return ids }
                    return mark == target ? ids + [id] : ids.filter { $0 != id }
                }
                let present = adjusted(session.actualAttendeeIds, .present)
                let excused = adjusted(session.excusedAbsences, .excused)
                let absent = adjusted(session.unexcusedAbsences, .absent)
                if session.actualAttendeeIds != present { session.actualAttendeeIds = present; changed = true }
                if session.excusedAbsences != excused { session.excusedAbsences = excused; changed = true }
                if session.unexcusedAbsences != absent { session.unexcusedAbsences = absent; changed = true }
            case .game(let id, let game):
                if let game {
                    if let index = games.firstIndex(where: { $0.id == id }) {
                        games[index] = game
                    } else {
                        let index = games.firstIndex { $0.gameNumber > game.gameNumber } ?? games.endIndex
                        games.insert(game, at: index)
                    }
                } else {
                    games.removeAll { $0.id == id }
                }
            case .photo(let path):
                if session.attendancePhotoPath != path { session.attendancePhotoPath = path; changed = true }
            }
        }
        if games != original { session.games = games; changed = true }
        return changed
    }
}

extension SwiftDataManager {
    func liveRows(for id: UUID) throws -> [SDEntityRevision] {
        let kind = RevisionEntityType.sessionLive.rawValue
        return try modelContext.fetch(FetchDescriptor<SDEntityRevision>(
            predicate: #Predicate { $0.entityTypeRaw == kind && $0.entityId == id }))
    }

    /// Replace only observed predecessors of the same key. Concurrent edits
    /// on another device have distinct IDs and survive CloudKit mirroring.
    /// The separate ten human restore points are never pruned here.
    func recordLiveChanges(from before: SessionLiveEdit.State, to session: SDSessionEvent) {
        let edits = before.changes(to: .init(session))
        guard !edits.isEmpty else { return }
        do {
            let encoded = try edits.map { try JSONEncoder().encode($0) }
            let keys = Set(edits.map(\.key))
            var stamp = Date()
            for row in try liveRows(for: session.id) {
                guard let old = try? JSONDecoder().decode(SessionLiveEdit.self, from: row.snapshotData),
                      keys.contains(old.key) else { continue }
                stamp = max(stamp, row.createdAt.addingTimeInterval(0.001))
                modelContext.delete(row)
            }
            for data in encoded {
                modelContext.insert(SDEntityRevision(entityId: session.id, entityType: .sessionLive,
                    reason: .manualEdit, createdAt: stamp, snapshotData: data))
            }
        } catch {
            errorMessage = "Could not record session changes for sync: \(error.localizedDescription)"
        }
    }

    /// Called at startup and after CloudKit imports, before publishing the
    /// cache. A repair is idempotent and never generates another live edit.
    func mergeLiveChanges(into sessions: [SDSessionEvent]) throws {
        let kind = RevisionEntityType.sessionLive.rawValue
        let rows = try modelContext.fetch(FetchDescriptor<SDEntityRevision>(
            predicate: #Predicate { $0.entityTypeRaw == kind }))
        let groups = Dictionary(grouping: rows, by: \.entityId)
        var repaired = false
        for session in sessions {
            guard let changes = groups[session.id] else { continue }
            if SessionLiveEdit.merge(changes, into: session) { repaired = true }
        }
        if repaired { try modelContext.save() }
    }
}
