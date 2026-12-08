import Foundation

/// Where an athlete's DRAWN FACE stands in for their photo (step 4, 8 Dec
/// 2026, Luther: "let me toggle all the places their face happen to appear in
/// a special small menu"). Chosen per athlete in Edit Athlete's Drawn face
/// row; nothing is on until the coach turns it on, so every athlete keeps
/// their photo everywhere by default. Stored as raw values in the athlete's
/// synced media JSON (`MediaAssetStatus.drawnFacePlaces`).
nonisolated enum DrawnFacePlace: String, Codable, CaseIterable, Sendable {
    /// The player card's shared image and the A4 print sheets.
    case cardShared
    /// The progress report (PDF, image, print).
    case report
    /// Plays: the faces on the court (team plays) and on play sheets.
    case plays
    /// The home-screen widgets (seen on a lock screen).
    case widgets
    /// The player card in the app (profile, Quick Peep).
    case cardInApp
    /// Photo circles in the app: roster, lists, Home, the live game.
    case appPhotos

    /// Places whose picture leaves the device (shared, printed, on a widget).
    static let outward: [DrawnFacePlace] = [.cardShared, .report, .plays, .widgets]
    /// Places only seen inside the app.
    static let inApp: [DrawnFacePlace] = [.cardInApp, .appPhotos]

    func title(chinese: Bool) -> String {
        switch self {
        case .cardShared: return chinese ? "球员卡（分享图片和 A4 打印）" : "Player card — shared image and A4 sheets"
        case .report: return chinese ? "成长报告" : "Progress report"
        case .plays: return chinese ? "战术（球场上和战术单）" : "Plays — on the court and play sheets"
        case .widgets: return chinese ? "主屏幕小组件" : "Home screen widgets"
        case .cardInApp: return chinese ? "应用里的球员卡（学员页、快速查看）" : "Player card in the app (profile, Quick Peep)"
        case .appPhotos: return chinese ? "应用里的头像（名单、列表、首页、比赛）" : "Photos in the app (roster, lists, Home, live game)"
        }
    }
}

extension Student {
    /// The places this athlete's drawn face replaces their photo.
    var drawnFacePlaces: Set<DrawnFacePlace> {
        Set((mediaAssets.drawnFacePlaces ?? []).compactMap(DrawnFacePlace.init(rawValue:)))
    }

    func usesDrawnFace(_ place: DrawnFacePlace) -> Bool { drawnFacePlaces.contains(place) }

    /// The full photo for this place: the drawn face (a clear PNG, read as a
    /// cut-out — the level colour shows behind it) when the place uses it.
    func photoData(for place: DrawnFacePlace) -> Data? {
        usesDrawnFace(place) ? DrawnFace.cachedPNG(drawnFace, side: 800) : profileImageData
    }

    /// The small photo for this place.
    func thumbnailData(for place: DrawnFacePlace) -> Data? {
        usesDrawnFace(place) ? DrawnFace.cachedPNG(drawnFace, side: 240) : (thumbnailImageData ?? profileImageData)
    }

    /// A copy whose photos are the drawn face when this place uses it —
    /// for builders that read `profileImageData` themselves (the card).
    func showingDrawnFace(in place: DrawnFacePlace) -> Student {
        guard usesDrawnFace(place) else { return self }
        var copy = self
        copy.profileImageData = DrawnFace.cachedPNG(drawnFace, side: 800)
        copy.thumbnailImageData = DrawnFace.cachedPNG(drawnFace, side: 240)
        return copy
    }
}

extension DataManager {
    /// `student` with the drawn face and its places as STORED — a screen's
    /// copy may predate an edit made in Edit Athlete.
    func withStoredFace(_ student: Student) -> Student {
        guard let stored = students.first(where: { $0.id == student.id }) else { return student }
        var copy = student
        copy.mediaAssets.drawnFace = stored.mediaAssets.drawnFace
        copy.mediaAssets.drawnFacePlaces = stored.mediaAssets.drawnFacePlaces
        return copy
    }
}
