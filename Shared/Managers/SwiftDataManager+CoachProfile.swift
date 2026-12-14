import Foundation

// THE writer of the signed-in coach's own profile (14 Dec 2026, lifted from
// the iPhone/iPad Edit Profile sheet so the native Mac app saves it the same
// way). One person, two records: the profile (Coach) and their row in the
// organization's staff (StaffCoach) — the staff row takes the profile's facts.
extension SwiftDataManager {
    /// Saves `profile` (already holding the edited fields). `photo`, when
    /// given, replaces the profile picture; without one a profile with no
    /// picture takes the staff row's.
    func saveCoachProfile(_ profile: Coach, photo: Data?) {
        var updated = profile
        updated.updatedAt = Date()
        if photo == nil, (updated.profileImageData ?? Data()).isEmpty, let staffPhoto = myPhotoData {
            updated.profileImageData = staffPhoto
        }
        if let photo {
            updated.profileImageData = photo
            if let url = Self.writeCoachPhoto(photo, coachId: coach.id) {
                updated.profileImageUrl = url
            }
        }
        updateCoach(updated)

        guard !updated.name.isEmpty else { return }
        if myStaffCoach != nil {
            copyProfileToMyStaffRow(updated)
        } else {
            addStaffCoach(StaffCoach(
                id: updated.id,
                organizationId: nil,
                name: updated.name,
                chineseName: updated.chineseName,
                email: updated.email,
                phone: updated.phone,
                role: .head,
                specializations: updated.specializations,
                ageGroups: AgeGroup.allCases,
                avatarColor: .purple,
                isActive: true,
                hireDate: updated.createdAt,
                notes: "Main app profile coach",
                profileImageData: updated.profileImageData
            ))
        }
    }

    /// The picture as a file in Documents (an older reader still opens it by
    /// URL); nil when it could not be written.
    private static func writeCoachPhoto(_ data: Data, coachId: UUID) -> String? {
        guard let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first else { return nil }
        let url = documents.appendingPathComponent("coach_profile_\(coachId.uuidString).jpg")
        do { try data.write(to: url); return url.absoluteString } catch {
            debugLog("Error saving profile image: \(error)")
            return nil
        }
    }
}
