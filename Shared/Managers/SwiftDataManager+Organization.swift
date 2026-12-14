import Foundation
import SwiftData
import Combine

// MARK: - The organizations' identities (4 Dec 2026; two organizations 11 Dec 2026)
//
// Each organization is one SDDrillMedia row with no drill (see
// OrganizationIdentity): the HOME organization is the original fixed-id row,
// a second organization a row of the same kind with its own id. Two devices
// that both write before syncing make two rows with one id; the newest is
// read, and a write updates every one.
extension SwiftDataManager {

    /// Every organization row, newest first.
    private func organizationRows() -> [SDDrillMedia] {
        let kind = DrillMediaKind.image.rawValue
        let descriptor = FetchDescriptor<SDDrillMedia>(predicate: #Predicate { $0.kindRaw == kind })
        let rows = (try? modelContext.fetch(descriptor)) ?? []
        return rows
            .filter { $0.drill == nil && ($0.id == OrganizationStore.recordId
                                          || ($0.caption ?? "").hasPrefix(OrganizationIdentity.identityPrefix)) }
            .sorted { $0.updatedAt > $1.updatedAt }
    }

    private func organizationRows(id: UUID) -> [SDDrillMedia] {
        organizationRows().filter { $0.id == id }
    }

    /// Reads every stored organization into OrganizationStore (and publishes a
    /// change). The first time, a name typed earlier for the Parent Guide
    /// (device-local) becomes the home organization's name, so nothing is lost.
    func loadOrganization() {
        var byId: [UUID: OrganizationEntry] = [:]
        for row in organizationRows() where byId[row.id] == nil {   // newest first
            let identity = OrganizationIdentity.decode(caption: row.caption) ?? OrganizationIdentity()
            byId[row.id] = OrganizationEntry(id: row.id, identity: identity,
                                             logoData: OrganizationIdentity.decodeLogo(row.remoteURL))
        }
        var home = byId[OrganizationStore.recordId]
            ?? OrganizationEntry(id: OrganizationStore.recordId, identity: OrganizationIdentity())
        if home.identity.name.isEmpty && home.identity.chineseName.isEmpty {
            let legacy = ProgramGuideStore.legacyAcademyName.trimmingCharacters(in: .whitespacesAndNewlines)
            if !legacy.isEmpty && !isEphemeralTestInstance {
                home.identity.name = legacy
                if !isDemoStore { saveOrganization(home.identity, logo: home.logoData) }
            }
        }
        byId[home.id] = home
        let before = OrganizationStore.organizations
        OrganizationStore.setAll(Array(byId.values))
        // A selection naming an organization deleted elsewhere goes back to
        // Both — it must never hand its dead id to new records.
        let known = Set(OrganizationStore.organizations.map(\.id))
        if organizationSelection.normalized(known: known) != organizationSelection {
            OrganizationSelection.store(.all)
            organizationSelection = .all
            organizationProjectionStale = true
        }
        if before != OrganizationStore.organizations {
            objectWillChange.send()
            organizationProjectionStale = true
            NotificationCenter.default.post(name: .hoopwiseOrganizationChanged, object: nil)
        }
    }

    /// THE writer of an organization's identity (the home one by default).
    func saveOrganization(_ identity: OrganizationIdentity, logo: Data?, id: UUID = OrganizationStore.recordId) {
        let rows = organizationRows(id: id)
        let caption = identity.storedCaption
        let logoValue = OrganizationIdentity.storedLogo(logo)
        if rows.isEmpty {
            let row = SDDrillMedia(id: id, kind: .image, remoteURL: logoValue, caption: caption)
            modelContext.insert(row)
        } else {
            for row in rows {
                row.caption = caption
                row.remoteURL = logoValue
                row.updatedAt = Date()
            }
        }
        do { try modelContext.save() } catch { debugLog("❌ saveOrganization: \(error)") }
        var entries = OrganizationStore.organizations.filter { $0.id != id }
        entries.append(OrganizationEntry(id: id, identity: identity, logoData: logo))
        OrganizationStore.setAll(entries)
        objectWillChange.send()
        organizationProjectionStale = true
        NotificationCenter.default.post(name: .hoopwiseOrganizationChanged, object: nil)
    }

    /// A new organization. Returns its id. Nothing belongs to it yet.
    @discardableResult
    func addOrganization(_ identity: OrganizationIdentity, logo: Data? = nil) -> UUID {
        let id = UUID()
        saveOrganization(identity, logo: logo, id: id)
        return id
    }

    /// How many records belong to an organization of their own (athletes,
    /// classes, teams, venues, staff coaches other than you, one-off
    /// sessions). Sessions of a class, contracts and phases follow their class.
    func organizationMemberCount(_ id: UUID) -> Int {
        let scope = organizationScope
        var n = cachedStudents.filter { scope.of($0) == id }.count
        n += cachedPrograms.filter { scope.of($0) == id }.count
        n += teams.filter { scope.of($0) == id }.count
        n += locations.filter { scope.of($0) == id }.count
        n += staffCoaches.filter { scope.of($0) == id }.count
        n += cachedSessionEvents.filter { $0.programId == nil && $0.curriculum.teamId == nil && scope.of($0) == id }.count
        return n
    }

    /// Removes an organization — never the home one, and only when nothing
    /// belongs to it (ORGANIZATIONS.md rule 4). Returns whether it went.
    @discardableResult
    func deleteOrganization(_ id: UUID) -> Bool {
        guard id != OrganizationStore.recordId, organizationMemberCount(id) == 0 else { return false }
        for row in organizationRows(id: id) { modelContext.delete(row) }
        do { try modelContext.save() } catch { debugLog("❌ deleteOrganization: \(error)"); return false }
        OrganizationStore.setAll(OrganizationStore.organizations.filter { $0.id != id })
        if organizationSelection == .only(id) { setOrganizationSelection(.all) }
        objectWillChange.send()
        organizationProjectionStale = true
        NotificationCenter.default.post(name: .hoopwiseOrganizationChanged, object: nil)
        return true
    }

    // MARK: - Which organization, and what the screens show

    /// THE authority, built from the COMPLETE lists.
    var organizationScope: OrganizationScope {
        OrganizationScope(known: Set(OrganizationStore.organizations.map(\.id)),
                          students: cachedStudents, programs: cachedPrograms, teams: teams,
                          sessions: cachedSessionEvents,
                          ownStaffIds: Set([myStaffCoach?.id, cachedCoach.id].compactMap { $0 }))
    }

    /// Which organization this device shows. Writes nothing to the store.
    func setOrganizationSelection(_ selection: OrganizationSelection) {
        let normalized = selection.normalized(known: Set(OrganizationStore.organizations.map(\.id)))
        OrganizationSelection.store(normalized)
        guard normalized != organizationSelection else { return }
        organizationSelection = normalized
        organizationProjectionStale = true
        NotificationCenter.default.post(name: .hoopwiseOrganizationChanged, object: nil)
    }

    /// The screens' projection, from the complete lists and the selection.
    func rebuildOrganizationView() {
        organizationProjectionStale = false
        organizationProjection = OrganizationProjection.make(
            selection: organizationSelection, scope: organizationScope,
            students: cachedStudents, programs: cachedPrograms, sessionEvents: cachedSessionEvents,
            contracts: cachedContracts, microCycles: cachedMicroCycles, staffCoaches: staffCoaches,
            locations: locations, teams: teams, reminders: reminders)
    }

    /// The organization a new record should go in when nothing else decides:
    /// the one shown, else — with Both shown — nil (the caller must ask when
    /// there are several; with one organization it is home).
    var organizationForNewRecords: UUID? {
        if let id = organizationSelection.organization {
            return OrganizationStore.organizations.contains { $0.id == id } ? id : nil
        }
        return OrganizationStore.hasSeveral ? nil : OrganizationStore.recordId
    }

    private var isDemoStore: Bool {
        #if DEBUG
        return ScreenshotStore.url != nil
        #else
        return false
        #endif
    }
}
