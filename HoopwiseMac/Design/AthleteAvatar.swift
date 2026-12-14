import SwiftUI

/// An athlete's photo in a circle, as the app's own photo place shows it
/// (a drawn face where the athlete uses one there), over the level colour of
/// `program` behind a cut-out; initials without a photo. Thumbnails are
/// decoded once and kept.
struct AthleteAvatar: View {
    @EnvironmentObject private var data: DataManager
    let student: Student
    var program: UUID? = nil
    var size: CGFloat = 28

    var body: some View {
        let backdrop = Color(hex: data.photoBackdropHex(for: student.id, program: program))
        ZStack {
            Circle().fill(backdrop.opacity(0.9))
            if let image = AthleteThumbnails.image(for: student) {
                Image(nsImage: image).resizable().scaledToFill()
            } else {
                Text(student.initials)
                    .font(.system(size: size * 0.38, weight: .semibold))
                    .foregroundStyle(.white)
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
        .accessibilityHidden(true)
    }
}

/// Decoded thumbnails, keyed by the bytes' identity so a retaken photo shows.
@MainActor
enum AthleteThumbnails {
    private static let cache = NSCache<NSString, NSImage>()

    static func image(for student: Student) -> NSImage? {
        guard let data = student.thumbnailData(for: .appPhotos) else { return nil }
        let key = "\(student.id.uuidString)-\(data.count)-\(data.hashValue)" as NSString
        if let hit = cache.object(forKey: key) { return hit }
        guard let image = NSImage(data: data) else { return nil }
        cache.setObject(image, forKey: key)
        return image
    }
}
