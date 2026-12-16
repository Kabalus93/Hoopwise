import Foundation
import SwiftUI
#if canImport(UIKit)
import UIKit
#else
import AppKit
#endif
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
    /// WHAT THE BACK OF A PLAYER CARD SHOWS (15 Dec 2026): `CardBackStyle`
    /// raw value, "" = Progress (the child against their own past). One for
    /// both organizations, on the home record, like the rating preset.
    var cardBack: String = ""

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        func s(_ k: CodingKeys) -> String { (try? c.decodeIfPresent(String.self, forKey: k)) ?? "" }
        name = s(.name); chineseName = s(.chineseName); shortName = s(.shortName)
        tagline = s(.tagline); colorHex = s(.colorHex); address = s(.address)
        city = s(.city); phone = s(.phone); email = s(.email)
        website = s(.website); wechat = s(.wechat); notes = s(.notes)
        ratingPreset = s(.ratingPreset)
        cardBack = s(.cardBack)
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
        plain.cardBack = ""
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

/// One organization this device knows: its identity and logo.
nonisolated struct OrganizationEntry: Equatable, Sendable, Identifiable {
    let id: UUID
    var identity: OrganizationIdentity
    var logoData: Data?

    var isHome: Bool { id == OrganizationStore.recordId }

    /// "KX" for a row tag: the short name, else the name's first letters.
    func tag(chinese: Bool) -> String {
        let short = identity.shortName.trimmingCharacters(in: .whitespacesAndNewlines)
        if !short.isEmpty { return short }
        let name = identity.displayName(chinese: chinese)
        if chinese { return String(name.prefix(2)) }
        let letters = name.split(separator: " ").compactMap(\.first).prefix(3)
        return letters.isEmpty ? String(name.prefix(3)) : String(letters).uppercased()
    }
}

/// What this device knows of the organizations right now — read by every
/// renderer (cards and posters are drawn off screen, where the store is not
/// at hand). Filled by the manager when it loads and when the coach saves.
///
/// TWO ORGANIZATIONS (11 Dec 2026, ORGANIZATIONS.md): the HOME organization
/// is the original record (`recordId`); a second one is another record of
/// the same kind with its own id. `identity` / `logo` stay the HOME one; an
/// output drawn for a given organization asks `identity(for:)` /
/// `logo(for:)`, or runs inside `printing(for:)`.
nonisolated enum OrganizationStore {
    /// The HOME organization's record id (fixed, so every device writes the
    /// same record). Records with an empty organization belong to it.
    static let recordId = UUID(uuidString: "0A6A11E5-0000-4000-8000-0000000000C1")!

    private static let lock = NSLock()
    nonisolated(unsafe) private static var _entries: [OrganizationEntry] = [OrganizationEntry(id: recordId, identity: OrganizationIdentity())]
    nonisolated(unsafe) private static var _logos: [UUID: PlatformImage] = [:]

    /// The organization an output is being drawn for (`printing(for:)`).
    @TaskLocal static var printingFor: UUID?

    /// Every organization, home first.
    static var organizations: [OrganizationEntry] {
        lock.lock(); defer { lock.unlock() }
        return _entries
    }

    static var hasSeveral: Bool { organizations.count > 1 }

    static func entry(for id: UUID?) -> OrganizationEntry {
        let entries = organizations
        let wanted = id ?? printingFor ?? recordId
        return entries.first { $0.id == wanted } ?? entries.first { $0.id == recordId } ?? entries[0]
    }

    /// The organization drawn for (inside `printing(for:)`), else home.
    static var identity: OrganizationIdentity { entry(for: nil).identity }
    static var logoData: Data? { entry(for: nil).logoData }
    static var logo: PlatformImage? { logo(for: nil) }

    static func identity(for id: UUID?) -> OrganizationIdentity { entry(for: id).identity }
    static func logo(for id: UUID?) -> PlatformImage? {
        let e = entry(for: id)
        lock.lock(); defer { lock.unlock() }
        return _logos[e.id]
    }

    /// The HOME organization's identity, whatever is being drawn (the rating
    /// preset is one for both organizations — Luther, 11 Dec 2026).
    static var homeIdentity: OrganizationIdentity { entry(for: recordId).identity }

    /// Draws `body` as for `organization`: every `identity`, `logo` and
    /// `AcademyLogo` read inside it is that organization's.
    static func printing<T>(for organization: UUID?, _ body: () throws -> T) rethrows -> T {
        try $printingFor.withValue(organization ?? recordId, operation: body)
    }

    /// The home organization only (kept for the callers from before).
    static func set(_ identity: OrganizationIdentity, logo: Data?) {
        var entries = organizations
        if let i = entries.firstIndex(where: { $0.id == recordId }) {
            entries[i].identity = identity
            entries[i].logoData = logo
        } else {
            entries.insert(OrganizationEntry(id: recordId, identity: identity, logoData: logo), at: 0)
        }
        setAll(entries)
    }

    static func setAll(_ entries: [OrganizationEntry]) {
        var entries = entries
        if !entries.contains(where: { $0.id == recordId }) {
            entries.insert(OrganizationEntry(id: recordId, identity: OrganizationIdentity()), at: 0)
        }
        entries.sort { a, b in a.isHome != b.isHome ? a.isHome : a.identity.name < b.identity.name }
        lock.lock(); defer { lock.unlock() }
        var logos: [UUID: PlatformImage] = [:]
        for e in entries {
            if let old = _entries.first(where: { $0.id == e.id }), old.logoData == e.logoData, let image = _logos[e.id] {
                logos[e.id] = image
            } else if let data = e.logoData {
                logos[e.id] = PlatformImage(data: data)
            }
        }
        _entries = entries
        _logos = logos
    }
}

/// The organization a page or card is drawn for (ORGANIZATIONS.md): set it
/// at the root of anything that names the academy, so `AcademyLogo` draws
/// that organization's logo. nil = the one being printed for, else home.
private struct AcademyOrganizationKey: EnvironmentKey {
    static let defaultValue: UUID? = nil
}

extension EnvironmentValues {
    var academyOrganization: UUID? {
        get { self[AcademyOrganizationKey.self] }
        set { self[AcademyOrganizationKey.self] = newValue }
    }
}

/// The organization's logo at a given height, or nothing when there is none.
struct AcademyLogo: View {
    var height: CGFloat
    @Environment(\.academyOrganization) private var organization

    var body: some View {
        if let logo = OrganizationStore.logo(for: organization) {
            Image(platformImage: logo)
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
