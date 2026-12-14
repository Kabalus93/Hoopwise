import Foundation
import SwiftData

@Model
final class SDLocation {
    var id: UUID = UUID()
    var name: String = ""
    var address: String?
    var city: String?
    var courtCount: Int = 1
    var courtTypeRaw: String = "indoor"
    var hasIndoor: Bool = true
    var amenities: [String] = []
    var maxCapacity: Int?
    var contactPhone: String?
    var notes: String?
    var isActive: Bool = true
    /// The organization this belongs to (11 Dec 2026, ORGANIZATIONS.md).
    /// EMPTY = the home organization (the one in Settings before there were
    /// two) — so nothing that existed before needed rewriting. Read it only
    /// through `OrganizationScope`; write it only through `setOrganization`
    /// (whole-record saves never touch it). SCHEMA CHANGE approved by Luther,
    /// 11 Dec 2026: optional, additive (rule 7).
    var organizationId: UUID?
    var createdAt: Date = Date()
    var updatedAt: Date = Date()
    
    var courtType: CourtType {
        get { CourtType(rawValue: courtTypeRaw) ?? .indoor }
        set { courtTypeRaw = newValue.rawValue }
    }
    
    init(
        id: UUID = UUID(),
        name: String,
        address: String? = nil,
        city: String? = nil,
        courtCount: Int = 1,
        courtType: CourtType = .indoor,
        hasIndoor: Bool = true,
        amenities: [String] = [],
        maxCapacity: Int? = nil,
        contactPhone: String? = nil,
        notes: String? = nil,
        isActive: Bool = true,
        createdAt: Date = Date(),
        updatedAt: Date = Date()
    ) {
        self.id = id
        self.name = name
        self.address = address
        self.city = city
        self.courtCount = courtCount
        self.courtTypeRaw = courtType.rawValue
        self.hasIndoor = hasIndoor
        self.amenities = amenities
        self.maxCapacity = maxCapacity
        self.contactPhone = contactPhone
        self.notes = notes
        self.isActive = isActive
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }
    
    // MARK: - Conversion Methods
    static func from(_ location: Location) -> SDLocation {
        let sd = SDLocation(
            id: location.id,
            name: location.name,
            address: location.address,
            city: location.city,
            courtCount: location.courtCount,
            courtType: location.courtType,
            hasIndoor: location.hasIndoor,
            amenities: location.amenities,
            maxCapacity: location.maxCapacity,
            contactPhone: location.contactPhone,
            notes: location.notes,
            isActive: location.isActive,
            createdAt: location.createdAt,
            updatedAt: location.updatedAt
        )
        sd.organizationId = location.organizationId
        return sd
    }
    
    func toLocation() -> Location {
        var location = Location(
            id: id,
            name: name,
            address: address,
            city: city,
            courtCount: courtCount,
            courtType: courtType,
            hasIndoor: hasIndoor,
            amenities: amenities,
            maxCapacity: maxCapacity,
            contactPhone: contactPhone,
            notes: notes,
            isActive: isActive,
            createdAt: createdAt,
            updatedAt: updatedAt
        )
        location.organizationId = organizationId
        return location
    }
}
