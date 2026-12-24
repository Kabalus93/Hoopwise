import Foundation

// SOMEONE ELSE'S PHONE AS A GAME CAMERA (17 Dec 2026, Luther: "plan for the
// case where the second iphone is mine and the case where it's someone
// else's"). What each side keeps on the device — never synced, never in the
// coach's store on the guest's phone, never in the guest's Photos.
//
// · GuestKeys (the coach's iPad): the one-time keys it put in a QR code, per
//   session, good for 7 days. A guest is invited only with one of them.
// · GuestOffers (the coach's iPad): films a guest said it recorded and that
//   have not been filed yet — so a film that arrives later another way
//   (AirDrop into Photos) is still filed with the right timing.
// · GuestFilmStore (the guest's phone): its recordings in Hoopsidian's own
//   folder until the coach's iPad confirms it filed them; deleted after
//   7 days if they never reach it.

nonisolated enum GuestKeys {
    static let lifetime: TimeInterval = 7 * 24 * 3600
    private static let key = "gameCamera.guestKeys"

    private static func load(_ defaults: UserDefaults) -> [String: [String: Date]] {
        guard let data = defaults.data(forKey: key),
              let all = try? JSONDecoder().decode([String: [String: Date]].self, from: data) else { return [:] }
        return all
    }

    private static func save(_ all: [String: [String: Date]], _ defaults: UserDefaults) {
        if let data = try? JSONEncoder().encode(all) { defaults.set(data, forKey: key) }
    }

    /// A new key for a session's QR code.
    static func issue(session: UUID, now: Date = Date(), _ defaults: UserDefaults = .standard) -> GuestJoin {
        var all = load(defaults)
        var keys = all[session.uuidString] ?? [:]
        let join = GuestJoin(sessionId: session, key: GuestJoin.newKey())
        keys[join.key] = now
        all[session.uuidString] = keys
        save(pruned(all, now: now), defaults)
        return join
    }

    /// The keys still good for a session.
    static func valid(session: UUID, now: Date = Date(), _ defaults: UserDefaults = .standard) -> Set<String> {
        let keys = load(defaults)[session.uuidString] ?? [:]
        return Set(keys.filter { now.timeIntervalSince($0.value) < lifetime }.keys)
    }

    static func pruned(_ all: [String: [String: Date]], now: Date) -> [String: [String: Date]] {
        var out: [String: [String: Date]] = [:]
        for (session, keys) in all {
            let kept = keys.filter { now.timeIntervalSince($0.value) < lifetime }
            if !kept.isEmpty { out[session] = kept }
        }
        return out
    }
}

nonisolated enum GuestOffers {
    private static let key = "gameCamera.guestOffers"

    static func all(_ defaults: UserDefaults = .standard) -> [GuestFilmOffer] {
        guard let data = defaults.data(forKey: key),
              let list = try? JSONDecoder().decode([GuestFilmOffer].self, from: data) else { return [] }
        return list
    }

    static func of(session: UUID, _ defaults: UserDefaults = .standard) -> [GuestFilmOffer] {
        all(defaults).filter { $0.sessionId == session }
    }

    static func remember(_ offer: GuestFilmOffer, _ defaults: UserDefaults = .standard) {
        var list = all(defaults).filter { $0.id != offer.id }
        list.append(offer)
        save(list, defaults)
    }

    static func forget(_ id: UUID, _ defaults: UserDefaults = .standard) {
        save(all(defaults).filter { $0.id != id }, defaults)
    }

    private static func save(_ list: [GuestFilmOffer], _ defaults: UserDefaults) {
        if let data = try? JSONEncoder().encode(list) { defaults.set(data, forKey: key) }
    }
}

nonisolated enum GuestFilmStore {
    /// A recording waiting to reach the coach.
    struct Entry: Codable, Hashable, Identifiable {
        var offer: GuestFilmOffer
        var join: GuestJoin
        var recordedAt: Date
        var id: UUID { offer.id }
    }

    static let lifetime: TimeInterval = 7 * 24 * 3600
    private static let key = "gameCamera.guestFilms"

    static var folder: URL {
        let url = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("GuestFilm", isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    static func url(of offer: GuestFilmOffer) -> URL { folder.appendingPathComponent(offer.fileName) }

    static func all(_ defaults: UserDefaults = .standard) -> [Entry] {
        guard let data = defaults.data(forKey: key),
              let list = try? JSONDecoder().decode([Entry].self, from: data) else { return [] }
        return list
    }

    static func remember(_ entry: Entry, _ defaults: UserDefaults = .standard) {
        var list = all(defaults).filter { $0.id != entry.id }
        list.append(entry)
        save(list, defaults)
    }

    /// The film reached the coach (or the guest deleted it): file and entry go.
    static func remove(_ id: UUID, _ defaults: UserDefaults = .standard) {
        if let entry = all(defaults).first(where: { $0.id == id }) {
            try? FileManager.default.removeItem(at: url(of: entry.offer))
        }
        save(all(defaults).filter { $0.id != id }, defaults)
    }

    /// Entries older than 7 days, or whose file is gone, are removed.
    @discardableResult
    static func prune(now: Date = Date(), _ defaults: UserDefaults = .standard) -> Int {
        var removed = 0
        for entry in all(defaults) where now.timeIntervalSince(entry.recordedAt) >= lifetime
            || !FileManager.default.fileExists(atPath: url(of: entry.offer).path) {
            remove(entry.id, defaults)
            removed += 1
        }
        return removed
    }

    /// When an unsent film will be deleted.
    static func deletion(of entry: Entry) -> Date { entry.recordedAt.addingTimeInterval(lifetime) }

    private static func save(_ list: [Entry], _ defaults: UserDefaults) {
        if let data = try? JSONEncoder().encode(list) { defaults.set(data, forKey: key) }
    }
}
