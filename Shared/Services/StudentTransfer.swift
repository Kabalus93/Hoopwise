import Foundation

// MARK: - Bundle Format
/// Versioned wire format for sharing student data between Hoopsidian installs.
/// Every per-student entity travels with the student so the recipient gets
/// a complete record, including profile photo bytes (Data is base64 in JSON).
struct StudentTransferBundle: Codable {
    static let currentSchemaVersion = 1
    static let fileExtension = "hoopwise"

    let schemaVersion: Int
    let exportedAt: Date
    let exportedBy: String?
    let students: [Student]
    let players: [Player]
    let contracts: [Contract]
    let measurements: [PlayerMeasurement]
    let auditEntries: [ProfileAuditEntry]
}

extension StudentTransferBundle {
    /// The bundle for these athletes: their profiles, contracts, measurements
    /// and audit entries travel with them.
    @MainActor
    static func make(students chosen: [Student], dataManager: DataManager) -> StudentTransferBundle {
        let chosenIds = Set(chosen.map(\.id))
        return StudentTransferBundle(
            schemaVersion: StudentTransferBundle.currentSchemaVersion,
            exportedAt: Date(),
            exportedBy: dataManager.coach.name,
            students: chosen,
            players: dataManager.players.filter { chosenIds.contains($0.studentId) },
            contracts: dataManager.contracts.filter { chosenIds.contains($0.studentId) },
            measurements: dataManager.measurements.filter { chosenIds.contains($0.studentId) },
            auditEntries: chosen.flatMap { AuditLogger.shared.entries(for: $0.id) }
        )
    }

    static func encode(_ bundle: StudentTransferBundle) -> Data? {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try? encoder.encode(bundle)
    }

    static func decode(_ data: Data) throws -> StudentTransferBundle {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode(StudentTransferBundle.self, from: data)
    }

    /// "Hoopsidian-Students-<yyyy-MM-dd>.hoopwise.json"
    static func fileName(now: Date = Date()) -> String {
        let stamp = ISO8601DateFormatter().string(from: now).prefix(10)
        return "Hoopsidian-Students-\(stamp).\(StudentTransferBundle.fileExtension).json"
    }
}

extension DataManager {
    /// Imports a bundle into the organization shown: athletes already here
    /// (same id) are skipped; profiles, contracts and measurements not yet
    /// here are added. The caller checks an organization is chosen first.
    @MainActor
    @discardableResult
    func importStudentBundle(_ bundle: StudentTransferBundle) -> (added: Int, skipped: Int) {
        let existingStudentIds = Set(students.map(\.id))
        let existingPlayerIds = Set(players.map(\.id))
        let existingContractIds = Set(contracts.map(\.id))
        let existingMeasurementIds = Set(measurements.map(\.id))

        var added = 0
        var skipped = 0

        for student in bundle.students {
            if existingStudentIds.contains(student.id) {
                skipped += 1
                continue
            }
            let pairedPlayer = bundle.players.first(where: { $0.studentId == student.id })
            // Into the organization shown here — an id from the sender's app
            // means nothing on this one (ORGANIZATIONS.md).
            var arriving = student
            arriving.organizationId = SwiftDataManager.storedOrganization(organizationForNewRecords)
            addStudent(arriving, player: pairedPlayer)
            added += 1
        }

        // Players that weren't paired with a student already-added (e.g., the
        // student was skipped). Add any additional players that aren't yet on device.
        for player in bundle.players where !existingPlayerIds.contains(player.id) {
            // If we already added the student with this player above, addStudent
            // already inserted the player; skip duplicates by id.
            if players.contains(where: { $0.id == player.id }) { continue }
            addPlayer(player)
        }

        for contract in bundle.contracts where !existingContractIds.contains(contract.id) {
            addContract(contract)
        }

        for m in bundle.measurements where !existingMeasurementIds.contains(m.id) {
            addMeasurement(m)
        }
        return (added, skipped)
    }
}
