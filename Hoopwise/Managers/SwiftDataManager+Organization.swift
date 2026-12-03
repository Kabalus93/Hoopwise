import Foundation
import SwiftData
import Combine

// MARK: - The organization's identity (4 Dec 2026)
//
// One SDDrillMedia row with a fixed id and no drill holds it (see
// OrganizationIdentity). Two devices that both write before syncing make two
// rows with that id; the newest is read, and a write updates every one.
extension SwiftDataManager {

    private func organizationRows() -> [SDDrillMedia] {
        let id = OrganizationStore.recordId
        let descriptor = FetchDescriptor<SDDrillMedia>(predicate: #Predicate { $0.id == id })
        return ((try? modelContext.fetch(descriptor)) ?? []).sorted { $0.updatedAt > $1.updatedAt }
    }

    /// Reads the stored identity into OrganizationStore (and publishes a
    /// change). The first time, a name typed earlier for the Parent Guide
    /// (device-local) becomes the organization's name, so nothing is lost.
    func loadOrganization() {
        let row = organizationRows().first
        var identity = OrganizationIdentity.decode(caption: row?.caption) ?? OrganizationIdentity()
        let logo = OrganizationIdentity.decodeLogo(row?.remoteURL)
        if identity.name.isEmpty && identity.chineseName.isEmpty {
            let legacy = ProgramGuideStore.legacyAcademyName.trimmingCharacters(in: .whitespacesAndNewlines)
            if !legacy.isEmpty && !isEphemeralTestInstance {
                identity.name = legacy
                if !isDemoStore { saveOrganization(identity, logo: logo); return }
            }
        }
        let before = (OrganizationStore.identity, OrganizationStore.logoData)
        OrganizationStore.set(identity, logo: logo)
        if before.0 != identity || before.1 != logo { objectWillChange.send() }
    }

    /// THE writer.
    func saveOrganization(_ identity: OrganizationIdentity, logo: Data?) {
        let rows = organizationRows()
        let caption = identity.storedCaption
        let logoValue = OrganizationIdentity.storedLogo(logo)
        if rows.isEmpty {
            let row = SDDrillMedia(id: OrganizationStore.recordId, kind: .image,
                                   remoteURL: logoValue, caption: caption)
            modelContext.insert(row)
        } else {
            for row in rows {
                row.caption = caption
                row.remoteURL = logoValue
                row.updatedAt = Date()
            }
        }
        do { try modelContext.save() } catch { debugLog("❌ saveOrganization: \(error)") }
        OrganizationStore.set(identity, logo: logo)
        objectWillChange.send()
    }

    private var isDemoStore: Bool {
        #if DEBUG
        return ScreenshotStore.url != nil
        #else
        return false
        #endif
    }
}
