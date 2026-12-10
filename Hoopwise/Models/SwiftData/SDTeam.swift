import Foundation
import SwiftData

@Model
final class SDTeam {
    var id: UUID = UUID()
    var name: String = ""
    var shortName: String = ""
    var colorHex: String = "#E94560"
    var secondaryColorHex: String = "#1A1A2E"
    var logoSystemImage: String = "basketball.fill"
    var mascotTypeRaw: String?  // Stores TeamMascotType.rawValue
    var playerIds: [UUID] = []
    var coachId: UUID?          // Assigned coach from Organization
    var coachName: String?
    var homeVenue: String?
    var createdByCoachId: UUID? // For access control
    /// The team's playbook (TeamPlaybook JSON) — Hub → Teams, November 2026.
    /// SCHEMA CHANGE approved by Luther (10 Nov 2026): optional, additive;
    /// rides the pending Development → Production deploy (rule 7d/7e).
    var playbookData: Data?
    /// The organization this belongs to (11 Dec 2026, ORGANIZATIONS.md).
    /// EMPTY = the home organization (the one in Settings before there were
    /// two) — so nothing that existed before needed rewriting. Read it only
    /// through `OrganizationScope`; write it only through `setOrganization`
    /// (whole-record saves never touch it). SCHEMA CHANGE approved by Luther,
    /// 11 Dec 2026: optional, additive (rule 7).
    var organizationId: UUID?
    var createdAt: Date = Date()
    var updatedAt: Date = Date()
    
    init(
        id: UUID = UUID(),
        name: String,
        shortName: String,
        colorHex: String = "#E94560",
        secondaryColorHex: String = "#1A1A2E",
        logoSystemImage: String = "basketball.fill",
        mascotTypeRaw: String? = nil,
        playerIds: [UUID] = [],
        coachId: UUID? = nil,
        coachName: String? = nil,
        homeVenue: String? = nil,
        createdByCoachId: UUID? = nil,
        createdAt: Date = Date(),
        updatedAt: Date = Date(),
        playbookData: Data? = nil
    ) {
        self.playbookData = playbookData
        self.id = id
        self.name = name
        self.shortName = shortName
        self.colorHex = colorHex
        self.secondaryColorHex = secondaryColorHex
        self.logoSystemImage = logoSystemImage
        self.mascotTypeRaw = mascotTypeRaw
        self.playerIds = playerIds
        self.coachId = coachId
        self.coachName = coachName
        self.homeVenue = homeVenue
        self.createdByCoachId = createdByCoachId
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }
    
    // MARK: - Conversion Methods
    static func from(_ team: Team) -> SDTeam {
        let sd = SDTeam(
            id: team.id,
            name: team.name,
            shortName: team.shortName,
            colorHex: team.colorHex,
            secondaryColorHex: team.secondaryColorHex,
            logoSystemImage: team.logoSystemImage,
            mascotTypeRaw: team.mascotTypeRaw,
            playerIds: team.playerIds,
            coachId: team.coachId,
            coachName: team.coachName,
            homeVenue: team.homeVenue,
            createdByCoachId: team.createdByCoachId,
            createdAt: team.createdAt,
            updatedAt: team.updatedAt,
            playbookData: team.playbookData
        )
        sd.organizationId = team.organizationId
        return sd
    }
    
    func toTeam() -> Team {
        var team = Team(
            id: id,
            name: name,
            shortName: shortName,
            colorHex: colorHex,
            secondaryColorHex: secondaryColorHex,
            logoSystemImage: logoSystemImage,
            playerIds: playerIds,
            coachId: coachId,
            coachName: coachName,
            homeVenue: homeVenue,
            createdByCoachId: createdByCoachId,
            createdAt: createdAt,
            updatedAt: updatedAt
        )
        team.mascotTypeRaw = mascotTypeRaw
        team.playbookData = playbookData
        team.organizationId = organizationId
        return team
    }
}
