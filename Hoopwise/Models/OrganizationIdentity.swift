import Foundation
import SwiftUI
import UIKit
import ImageIO
import UniformTypeIdentifiers

/// THE ORGANIZATION'S IDENTITY (4 Dec 2026, Luther: "in organisation, I want
/// to add a place to add assets for the organisation … organisation name,
/// logo (PNG that the app can reuse in other places like stat cards, posters
/// etc) and other details that might be useful").
///
/// Who the coach works for: names, a tagline, the brand colour, the logo and
/// how to reach them. The name is what every card, poster, report and sheet
/// already printed as "the academy" (ProgramGuideStore.academyName now reads
/// it first); the logo stands beside that name wherever it is drawn
/// (`AcademyLogo`).
///
/// SYNCED WITHOUT A SCHEMA CHANGE: one SDDrillMedia row with a fixed id and no
/// drill (`OrganizationStore.recordId`) — the identity as JSON in `caption`
/// ("hoopwise-org:" + base64), the logo as a PNG in `remoteURL`
/// ("hoopwise-logo:" + base64, ≤ 300 KB). Media rows are only ever read
/// through their drill, so no screen of this or an older build lists it.
nonisolated struct OrganizationIdentity: Codable, Equatable, Sendable {
    var name: String = ""
    var chineseName: String = ""
    /// For tight places (a poster's corner, a badge): "KX".
    var shortName: String = ""
    var tagline: String = ""
    var colorHex: String = ""
    var address: String = ""
    var city: String = ""
    var phone: String = ""
    var email: String = ""
    var website: String = ""
    var wechat: String = ""
    var notes: String = ""
    /// THE RATING PRESET (5 Dec 2026): how far data may move a rating —
    /// `SkillBlend.Preset` raw value, "" = Balanced. One per organization:
    /// it lives here so every device of the organization reads the same one.
    /// An older build ignores the key (and drops it if it saves this record).
    var ratingPreset: String = ""

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        func s(_ k: CodingKeys) -> String { (try? c.decodeIfPresent(String.self, forKey: k)) ?? "" }
        name = s(.name); chineseName = s(.chineseName); shortName = s(.shortName)
        tagline = s(.tagline); colorHex = s(.colorHex); address = s(.address)
        city = s(.city); phone = s(.phone); email = s(.email)
        website = s(.website); wechat = s(.wechat); notes = s(.notes)
        ratingPreset = s(.ratingPreset)
    }

    /// The name to print: the one in the reader's language when there is one.
    func displayName(chinese: Bool) -> String {
        let en = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let zh = chineseName.trimmingCharacters(in: .whitespacesAndNewlines)
        if chinese { return zh.isEmpty ? en : zh }
        return en.isEmpty ? zh : en
    }

    /// Nothing about the organization is filled in (the rating preset is a
    /// setting, not part of who the organization is).
    var isEmpty: Bool {
        var plain = self
        plain.ratingPreset = ""
        return plain == OrganizationIdentity()
    }

    var brandColor: Color? {
        let hex = colorHex.trimmingCharacters(in: .whitespaces)
        return hex.isEmpty ? nil : Color(hex: hex)
    }

    // MARK: Stored form

    static let identityPrefix = "hoopwise-org:"
    static let logoPrefix = "hoopwise-logo:"

    var storedCaption: String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        return Self.identityPrefix + ((try? encoder.encode(self)) ?? Data()).base64EncodedString()
    }

    static func decode(caption: String?) -> OrganizationIdentity? {
        guard let caption, caption.hasPrefix(identityPrefix),
              let data = Data(base64Encoded: String(caption.dropFirst(identityPrefix.count))) else { return nil }
        return try? JSONDecoder().decode(OrganizationIdentity.self, from: data)
    }

    static func storedLogo(_ png: Data?) -> String? {
        guard let png, !png.isEmpty else { return nil }
        return logoPrefix + png.base64EncodedString()
    }

    static func decodeLogo(_ stored: String?) -> Data? {
        guard let stored, stored.hasPrefix(logoPrefix) else { return nil }
        return Data(base64Encoded: String(stored.dropFirst(logoPrefix.count)))
    }

    // MARK: Logo preparation

    /// The largest stored logo (the record syncs through CloudKit, where a
    /// field has to stay well under 1 MB).
    static let maxLogoBytes = 300_000

    /// Any picked image as the stored logo: a PNG (transparency kept), its
    /// long side at most 1024 px, made smaller until it fits `maxLogoBytes`.
    static func preparedLogo(from data: Data) -> Data? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        for side in [1024, 768, 512, 384, 256] {
            let options: [CFString: Any] = [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: side,
            ]
            guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }
            let out = NSMutableData()
            guard let dest = CGImageDestinationCreateWithData(out, UTType.png.identifier as CFString, 1, nil) else { return nil }
            CGImageDestinationAddImage(dest, image, nil)
            guard CGImageDestinationFinalize(dest) else { return nil }
            if out.length <= maxLogoBytes { return out as Data }
        }
        return nil
    }
}

/// What this device knows of the organization right now — read by every
/// renderer (cards and posters are drawn off screen, where the store is not
/// at hand). Filled by the manager when it loads and when the coach saves.
nonisolated enum OrganizationStore {
    /// The one record's id (fixed, so every device writes the same record).
    static let recordId = UUID(uuidString: "0A6A11E5-0000-4000-8000-0000000000C1")!

    private static let lock = NSLock()
    nonisolated(unsafe) private static var _identity = OrganizationIdentity()
    nonisolated(unsafe) private static var _logoData: Data?
    nonisolated(unsafe) private static var _logo: UIImage?

    static var identity: OrganizationIdentity {
        lock.lock(); defer { lock.unlock() }
        return _identity
    }

    static var logoData: Data? {
        lock.lock(); defer { lock.unlock() }
        return _logoData
    }

    static var logo: UIImage? {
        lock.lock(); defer { lock.unlock() }
        return _logo
    }

    static func set(_ identity: OrganizationIdentity, logo: Data?) {
        lock.lock(); defer { lock.unlock() }
        _identity = identity
        if logo != _logoData {
            _logoData = logo
            _logo = logo.flatMap { UIImage(data: $0) }
        }
    }
}

/// The organization's logo at a given height, or nothing when there is none.
struct AcademyLogo: View {
    var height: CGFloat

    var body: some View {
        if let logo = OrganizationStore.logo {
            Image(uiImage: logo)
                .resizable()
                .interpolation(.high)
                .scaledToFit()
                .frame(maxWidth: height * 3, maxHeight: height)
                .accessibilityHidden(true)
        }
    }
}

extension View {
    /// This line with the organization's logo before it (when there is one).
    func withAcademyLogo(_ height: CGFloat, spacing: CGFloat? = nil) -> some View {
        HStack(spacing: spacing ?? height * 0.35) {
            AcademyLogo(height: height)
            self
        }
    }
}
