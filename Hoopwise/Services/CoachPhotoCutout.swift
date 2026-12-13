import Foundation
import CryptoKit

// COACHES' PHOTOS WITHOUT THEIR BACKGROUND (13 Dec 2026, Luther: "background
// should be removed for the coaches too"). Athletes' photos are cut out when
// they are taken; a coach's photo was saved as it came from Photos, so on the
// court, the recap and every avatar a coach stood in a room while the athletes
// stood on colour. Now:
//   · a photo picked in the coach form is cut out before it is saved, and
//   · once per photo, every organization coach's photo that still has its
//     background is cut out on the device (Vision; nothing leaves it) and
//     written to the coach — the original kept as a file on this device
//     (PhotoOriginals, as the athletes' batch does).
// The device setting "Remove Photo Backgrounds" (on unless switched off)
// governs both. A photo in which no person is found is left as it was, and
// is not tried again (the same photo is remembered by its fingerprint).
enum CoachPhotoCutout {
    private static func triedKey(_ data: Data) -> String {
        "coachPhoto.cutTried." + SHA256.hash(data: data).prefix(12).map { String(format: "%02x", $0) }.joined()
    }

    /// Cuts out every coach photo still showing its background.
    @MainActor
    static func run(_ dataManager: SwiftDataManager) async {
        guard ProfileBackgroundRemoval.isEnabled else { return }
        for coach in dataManager.staffCoaches {
            // The coach's own photo — for the coach signed in, the profile
            // photo stands in when the staff row has none (as everywhere).
            let source = coach.profileImageData
                ?? (coach.id == dataManager.loggedInCoachId ? dataManager.coach.profileImageData : nil)
            guard let data = source, !data.isEmpty,
                  !ProfilePhotoEncoding.isTransparent(data: data),
                  !UserDefaults.standard.bool(forKey: triedKey(data)) else { continue }
            UserDefaults.standard.set(true, forKey: triedKey(data))
            let cut = await Task.detached(priority: .utility) { ProfileBackgroundBatch.cutOut(data) }.value
            guard let cut, ProfileBackgroundBatch.keepOriginal(data, cutout: cut.photo, for: coach.id) else { continue }
            dataManager.setStaffCoachPhoto(coach.id, data: cut.photo)
        }
    }

    /// A photo just picked in the coach form: cut out when the setting is
    /// on and a person is found, else as it came.
    nonisolated static func prepared(_ data: Data, cutOut: Bool) -> Data {
        guard cutOut, let cut = ProfileBackgroundBatch.cutOut(data) else { return data }
        return cut.photo
    }
}
