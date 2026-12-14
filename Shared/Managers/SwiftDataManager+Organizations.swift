import Foundation
import SwiftData

// MARK: - Which organization a record belongs to (11 Dec 2026, ORGANIZATIONS.md)
//
// THE writer of every `organizationId`. Whole-record saves (updateStudent,
// updateProgram, updateTeam, updateLocation, updateStaffCoach,
// updateSessionEvent / SDSessionEvent.apply) never write the field, so a
// stale copy saved from an open screen can never move a record back.
//
// The home organization is ALWAYS stored as nil: that is what every record
// made before there were two organizations holds, so "home" has one spelling.

/// A record that belongs to an organization of its own. Sessions of a class
/// or team, contracts, phases and reminders are NOT members — they follow
/// their class / team / athlete (`OrganizationScope`).
enum OrganizationMember: Hashable {
    case student(UUID)
    case program(UUID)
    case team(UUID)
    case location(UUID)
    case staffCoach(UUID)
    /// Only a session with no class and no team (a one-off).
    case session(UUID)
}

extension SwiftDataManager {

    /// The value stored for `organizationId`: nil for the home organization.
    nonisolated static func storedOrganization(_ id: UUID?) -> UUID? {
        guard let id, id != OrganizationStore.recordId else { return nil }
        return id
    }

    /// Puts each member in `organizationId` (nil or the home id = home), in
    /// one save. Returns how many records changed. Records that are already
    /// there are not touched (nothing is uploaded again for them).
    @discardableResult
    func setOrganization(_ organizationId: UUID?, of members: [OrganizationMember]) -> Int {
        let target = Self.storedOrganization(organizationId)
        var changed = 0
        func put<T: PersistentModel>(_ type: T.Type, _ id: UUID,
                                     _ read: (T) -> UUID?, _ write: (T, UUID?) -> Void,
                                     _ fetch: (UUID) -> T?) {
            guard let row = fetch(id), read(row) != target else { return }
            write(row, target)
            changed += 1
        }
        for member in members {
            switch member {
            case .student(let id):
                put(SDStudent.self, id, { $0.organizationId }, { $0.organizationId = $1; $0.updatedAt = Date() }) { id in
                    try? modelContext.fetch(FetchDescriptor<SDStudent>(predicate: #Predicate { $0.id == id })).first
                }
            case .program(let id):
                put(SDProgram.self, id, { $0.organizationId }, { $0.organizationId = $1; $0.updatedAt = Date() }) { id in
                    try? modelContext.fetch(FetchDescriptor<SDProgram>(predicate: #Predicate { $0.id == id })).first
                }
            case .team(let id):
                put(SDTeam.self, id, { $0.organizationId }, { $0.organizationId = $1; $0.updatedAt = Date() }) { id in
                    try? modelContext.fetch(FetchDescriptor<SDTeam>(predicate: #Predicate { $0.id == id })).first
                }
            case .location(let id):
                put(SDLocation.self, id, { $0.organizationId }, { $0.organizationId = $1; $0.updatedAt = Date() }) { id in
                    try? modelContext.fetch(FetchDescriptor<SDLocation>(predicate: #Predicate { $0.id == id })).first
                }
            case .staffCoach(let id):
                put(SDStaffCoach.self, id, { $0.organizationId }, { $0.organizationId = $1; $0.updatedAt = Date() }) { id in
                    try? modelContext.fetch(FetchDescriptor<SDStaffCoach>(predicate: #Predicate { $0.id == id })).first
                }
            case .session(let id):
                put(SDSessionEvent.self, id, { $0.organizationId }, { $0.organizationId = $1; $0.updatedAt = Date() }) { id in
                    try? modelContext.fetch(FetchDescriptor<SDSessionEvent>(predicate: #Predicate { $0.id == id })).first
                }
            }
        }
        if changed > 0 { saveAndRefresh() }
        return changed
    }

    @discardableResult
    func setOrganization(_ organizationId: UUID?, of member: OrganizationMember) -> Int {
        setOrganization(organizationId, of: [member])
    }
}
