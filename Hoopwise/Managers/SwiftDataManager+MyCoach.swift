import Foundation

/// YOUR PROFILE AND YOUR ROW IN ORGANIZATION ARE ONE PERSON (6 Dec 2026,
/// Luther: "shouldn't these both point to the same thing?" — Organization's
/// Edit Coach had 路德 and a photo, Settings → Edit Profile had neither).
/// They are two records (SDCoach and SDStaffCoach — merging them would be a
/// schema change), so the shared facts — name, Chinese name, email, phone,
/// photo — are copied BOTH ways here, and readers ask `myChineseName`.
/// A field is never blanked by a copy: an empty value on one side leaves
/// the other side's value alone.
extension SwiftDataManager {

    private static func folded(_ s: String) -> String {
        s.trimmingCharacters(in: .whitespacesAndNewlines)
            .folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
    }

    /// Your own row in Organization: the one with your profile's id, else the
    /// one with your name.
    var myStaffCoach: StaffCoach? {
        let me = coach
        if let byId = staffCoaches.first(where: { $0.id == me.id }) { return byId }
        let name = Self.folded(me.name)
        guard !name.isEmpty else { return nil }
        return staffCoaches.first { Self.folded($0.name) == name }
    }

    func isMe(_ staff: StaffCoach) -> Bool { myStaffCoach?.id == staff.id }

    /// Your Chinese name, wherever it was typed.
    var myChineseName: String? {
        func clean(_ s: String?) -> String? {
            guard let t = s?.trimmingCharacters(in: .whitespacesAndNewlines), !t.isEmpty else { return nil }
            return t
        }
        return clean(coach.chineseName) ?? clean(myStaffCoach?.chineseName)
    }

    /// Your photo, wherever it was set.
    var myPhotoData: Data? {
        if let data = coach.profileImageData, !data.isEmpty { return data }
        if let data = myStaffCoach?.profileImageData, !data.isEmpty { return data }
        return nil
    }

    /// After the profile is saved: your Organization row takes its facts.
    func copyProfileToMyStaffRow(_ profile: Coach) {
        guard var staff = myStaffCoach else { return }
        let before = staff
        let name = profile.name.trimmingCharacters(in: .whitespacesAndNewlines)
        if !name.isEmpty { staff.name = name }
        if let zh = profile.chineseName?.trimmingCharacters(in: .whitespacesAndNewlines), !zh.isEmpty {
            staff.chineseName = zh
        }
        if !profile.email.isEmpty { staff.email = profile.email }
        if let phone = profile.phone, !phone.isEmpty { staff.phone = phone }
        if let photo = profile.profileImageData, !photo.isEmpty { staff.profileImageData = photo }
        staff.coachingSpecializations = profile.specializations
        guard staff != before else { return }
        staff.updatedAt = Date()
        updateStaffCoach(staff)
    }

    /// After your Organization row is saved: your profile takes its facts.
    func copyMyStaffRowToProfile(_ staff: StaffCoach) {
        var profile = coach
        func facts(_ c: Coach) -> [String] {
            [c.name, c.chineseName ?? "", c.email, c.phone ?? "",
             String(c.profileImageData?.hashValue ?? 0)]
        }
        let before = facts(profile)
        let name = staff.name.trimmingCharacters(in: .whitespacesAndNewlines)
        if !name.isEmpty { profile.name = name }
        if let zh = staff.chineseName?.trimmingCharacters(in: .whitespacesAndNewlines), !zh.isEmpty {
            profile.chineseName = zh
        }
        if let email = staff.email, !email.isEmpty { profile.email = email }
        if let phone = staff.phone, !phone.isEmpty { profile.phone = phone }
        if let photo = staff.profileImageData, !photo.isEmpty { profile.profileImageData = photo }
        guard facts(profile) != before else { return }
        profile.updatedAt = Date()
        updateCoach(profile)
    }
}
