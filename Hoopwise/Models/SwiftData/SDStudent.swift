import Foundation
import SwiftData

@Model
final class SDStudent {
    var id: UUID = UUID()
    var name: String = ""
    var chineseName: String?
    var avatarColorRaw: String = "blue"
    var attendanceStatusRaw: String = "present"
    var categoryId: UUID?
    var coachId: UUID?
    var programId: UUID?
    var birthdate: Date?
    var birthMonth: Int?  // 1-12, for month/year only input
    var birthYear: Int?   // For month/year only input
    var schoolGradeRaw: String?  // School grade for age estimation
    var profileImageUrl: String?
    @Attribute(.externalStorage) var profileImageData: Data?
    /// Small inline thumbnail (~120pt JPEG) used for list rows. Loaded with the row record so it renders synchronously.
    var thumbnailImageData: Data?
    var createdByCoachId: UUID?  // For access control
    var createdByCoachName: String?  // Snapshot of author display name at create time
    var lastModifiedByCoachId: UUID?
    var lastModifiedByCoachName: String?
    var lastModifiedAt: Date?
    var originBundleId: UUID?  // Non-nil if record was first introduced via an import bundle
    /// The organization this belongs to (11 Dec 2026, ORGANIZATIONS.md).
    /// EMPTY = the home organization (the one in Settings before there were
    /// two) — so nothing that existed before needed rewriting. Read it only
    /// through `OrganizationScope`; write it only through `setOrganization`
    /// (whole-record saves never touch it). SCHEMA CHANGE approved by Luther,
    /// 11 Dec 2026: optional, additive (rule 7).
    var organizationId: UUID?
    /// When true, this student is excluded from export bundles (Phase 2+).
    /// Use for private 1-on-1 clients whose roster shouldn't be shared with other coaches.
    var excludeFromExport: Bool = false
    var parentalTouchpointsData: Data?  // JSON encoded [ParentalTouchpoint]
    var lastParentContact: Date?
    var mediaAssetsData: Data?  // JSON encoded MediaAssetStatus
    var personalBestsData: Data?  // JSON encoded [String: Double]
    var performanceGradeRaw: String?  // Performance grade (A/B/C) manual override
    var gradeHistoryData: Data?  // JSON encoded [GradeHistoryEntry]
    var createdAt: Date = Date()
    var updatedAt: Date = Date()

    /// Get/set parentalTouchpoints as array
    var parentalTouchpoints: [ParentalTouchpoint] {
        get {
            guard let data = parentalTouchpointsData else { return [] }
            return (try? JSONDecoder().decode([ParentalTouchpoint].self, from: data)) ?? []
        }
        set {
            parentalTouchpointsData = try? JSONEncoder().encode(newValue)
        }
    }
    
    /// Get/set mediaAssets
    var mediaAssets: MediaAssetStatus {
        get {
            guard let data = mediaAssetsData else { return MediaAssetStatus() }
            return (try? JSONDecoder().decode(MediaAssetStatus.self, from: data)) ?? MediaAssetStatus()
        }
        set {
            mediaAssetsData = try? JSONEncoder().encode(newValue)
        }
    }
    
    /// Get/set personalBests
    var personalBests: [String: Double] {
        get {
            guard let data = personalBestsData else { return [:] }
            return (try? JSONDecoder().decode([String: Double].self, from: data)) ?? [:]
        }
        set {
            personalBestsData = try? JSONEncoder().encode(newValue)
        }
    }
    
    /// Get/set performanceGrade
    var performanceGrade: PerformanceGrade? {
        get {
            guard let raw = performanceGradeRaw else { return nil }
            return PerformanceGrade(rawValue: raw)
        }
        set {
            performanceGradeRaw = newValue?.rawValue
        }
    }
    
    /// Get/set gradeHistory
    var gradeHistory: [GradeHistoryEntry] {
        get {
            guard let data = gradeHistoryData else { return [] }
            return (try? JSONDecoder().decode([GradeHistoryEntry].self, from: data)) ?? []
        }
        set {
            gradeHistoryData = try? JSONEncoder().encode(newValue)
        }
    }
    
    // Relationships
    @Relationship(deleteRule: .cascade, inverse: \SDPlayer.student)
    var player: SDPlayer?
    
    @Relationship(deleteRule: .cascade, inverse: \SDContract.student)
    var contracts: [SDContract]?
    
    @Relationship(deleteRule: .nullify, inverse: \SDMeasurement.student)
    var measurements: [SDMeasurement]?
    
    init(
        id: UUID = UUID(),
        name: String,
        chineseName: String? = nil,
        avatarColor: AvatarColor = .blue,
        attendanceStatus: AttendanceStatus = .present,
        categoryId: UUID? = nil,
        coachId: UUID? = nil,
        programId: UUID? = nil,
        birthdate: Date? = nil,
        profileImageUrl: String? = nil,
        profileImageData: Data? = nil,
        createdByCoachId: UUID? = nil,
        parentalTouchpointsData: Data? = nil,
        lastParentContact: Date? = nil,
        mediaAssetsData: Data? = nil,
        personalBestsData: Data? = nil,
        createdAt: Date = Date(),
        updatedAt: Date = Date()
    ) {
        self.id = id
        self.name = name
        self.chineseName = chineseName
        self.avatarColorRaw = avatarColor.rawValue
        self.attendanceStatusRaw = attendanceStatus.rawValue
        self.categoryId = categoryId
        self.coachId = coachId
        self.programId = programId
        self.birthdate = birthdate
        self.profileImageUrl = profileImageUrl
        self.profileImageData = profileImageData
        self.createdByCoachId = createdByCoachId
        self.parentalTouchpointsData = parentalTouchpointsData
        self.lastParentContact = lastParentContact
        self.mediaAssetsData = mediaAssetsData
        self.personalBestsData = personalBestsData
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }
    
    // Computed properties
    var avatarColor: AvatarColor {
        get { AvatarColor(rawValue: avatarColorRaw) ?? .blue }
        set { avatarColorRaw = newValue.rawValue }
    }
    
    var attendanceStatus: AttendanceStatus {
        get { AttendanceStatus(rawValue: attendanceStatusRaw) ?? .present }
        set { attendanceStatusRaw = newValue.rawValue }
    }
    
    var schoolGrade: SchoolGrade? {
        get {
            guard let raw = schoolGradeRaw else { return nil }
            return SchoolGrade(rawValue: raw)
        }
        set {
            schoolGradeRaw = newValue?.rawValue
        }
    }
    
    var initials: String {
        let parts = name.split(separator: " ")
        if parts.count >= 2 {
            return String(parts[0].prefix(1) + parts[1].prefix(1)).uppercased()
        }
        return String(name.prefix(2)).uppercased()
    }
    
    var age: Int? {
        guard let birthdate else { return nil }
        return Calendar.current.dateComponents([.year], from: birthdate, to: Date()).year
    }
    
    /// Convert to legacy Student struct for compatibility
    func toStruct() -> Student {
        var student = Student(
            id: id,
            name: name,
            chineseName: chineseName,
            avatarColor: avatarColor,
            attendanceStatus: attendanceStatus,
            categoryId: categoryId,
            coachId: coachId,
            programId: programId,
            birthdate: birthdate,
            birthMonth: birthMonth,
            birthYear: birthYear,
            schoolGrade: schoolGrade,
            profileImageUrl: profileImageUrl,
            profileImageData: profileImageData,
            thumbnailImageData: thumbnailImageData,
            createdByCoachId: createdByCoachId,
            createdAt: createdAt,
            updatedAt: updatedAt,
            parentalTouchpoints: parentalTouchpoints,
            lastParentContact: lastParentContact,
            mediaAssets: mediaAssets,
            personalBests: personalBests
        )
        student.organizationId = organizationId
        return student
    }
    
    /// Create from legacy Student struct
    static func from(_ student: Student) -> SDStudent {
        let sd = SDStudent(
            id: student.id,
            name: student.name,
            chineseName: student.chineseName,
            avatarColor: student.avatarColor,
            attendanceStatus: student.attendanceStatus,
            categoryId: student.categoryId,
            coachId: student.coachId,
            programId: student.programId,
            birthdate: student.birthdate,
            profileImageUrl: student.profileImageUrl,
            profileImageData: student.profileImageData,
            createdByCoachId: student.createdByCoachId,
            createdAt: student.createdAt,
            updatedAt: student.updatedAt
        )
        sd.birthMonth = student.birthMonth
        sd.birthYear = student.birthYear
        sd.schoolGrade = student.schoolGrade
        sd.thumbnailImageData = student.thumbnailImageData
        sd.parentalTouchpoints = student.parentalTouchpoints
        sd.lastParentContact = student.lastParentContact
        sd.mediaAssets = student.mediaAssets
        sd.personalBests = student.personalBests
        sd.organizationId = student.organizationId
        return sd
    }
}
