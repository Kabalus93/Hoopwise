import SwiftUI
import Photos
import UniformTypeIdentifiers

// POSTS ON THE MAC (LEDGER MED-*, TMD-*): an athlete's post (game stats or a
// birthday) and a team's post (final score, game day, season) — the iPhone's
// own templates (Shared/Documents/*PostTemplates.swift), drawn at 1080 px. The
// photo is one of their media (read from Photos, never written), a file, or —
// for an athlete — their profile picture; the athlete is lifted out of it on
// this Mac (Vision) for the templates that stand them up. Saved as JPEG or
// shared.

/// A photo to choose: their media in Photos, read for the composer only.
private struct MediaChoice: Identifiable {
    let id: String
    let asset: PHAsset
}

/// Pick the post's picture: a row of their media, a file, or the profile photo.
private struct PostPhotoPicker: View {
    let vault: [VaultPhoto]
    var profile: Data? = nil
    let chose: (NSImage?) -> Void
    @State private var choices: [MediaChoice] = []
    @State private var thumbs: [String: NSImage] = [:]
    @State private var importing = false

    var body: some View {
        HStack(spacing: 8) {
            if let profile, let image = NSImage(data: profile) {
                Button { chose(image) } label: { thumb(image) }.buttonStyle(.plain).help(tr("Profile photo", "头像"))
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(choices) { c in
                        Button { load(c) } label: { thumb(thumbs[c.id]) }.buttonStyle(.plain)
                    }
                }
            }
            .frame(height: 56)
            Button(tr("Choose a File…", "选择文件…")) { importing = true }
                .accessibilityIdentifier("post.photo.file")
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.image]) { result in
            guard case .success(let url) = result else { return }
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            chose(NSImage(contentsOf: url))
        }
        .task {
            choices = PhotoVault.assets(for: Array(vault.suffix(24).reversed())).map { MediaChoice(id: $0.asset.localIdentifier, asset: $0.asset) }
            for c in choices {
                if let image = await PhotoVault.image(c.asset, side: 120) { thumbs[c.id] = image }
            }
        }
    }

    private func thumb(_ image: NSImage?) -> some View {
        Group {
            if let image { Image(nsImage: image).resizable().scaledToFill() } else { Color.secondary.opacity(0.15) }
        }
        .frame(width: 52, height: 52)
        .clipShape(RoundedRectangle(cornerRadius: 6))
    }

    private func load(_ c: MediaChoice) {
        Task { chose(await PhotoVault.fullImage(c.asset)) }
    }
}

/// The templates as small posts to click.
private struct TemplateStrip<T: Hashable & Identifiable, Thumb: View>: View {
    let items: [T]
    @Binding var selection: T
    let title: (T) -> String
    let aspect: AthletePostAspect
    @ViewBuilder let thumbnail: (T) -> Thumb

    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 10) {
                ForEach(items) { t in
                    Button { selection = t } label: {
                        VStack(spacing: 4) {
                            let w: CGFloat = 92
                            let scale = w / aspect.size.width
                            thumbnail(t)
                                .scaleEffect(scale, anchor: .topLeading)
                                .frame(width: w, height: aspect.size.height * scale, alignment: .topLeading)
                                .clipShape(RoundedRectangle(cornerRadius: 6))
                                .overlay(RoundedRectangle(cornerRadius: 6).stroke(t == selection ? Color.accentColor : .clear, lineWidth: 3))
                            Text(title(t)).font(.caption).lineLimit(1)
                        }
                        .frame(width: 92)
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("post.template")
                }
            }
            .padding(.vertical, 4)
        }
    }
}

/// A 1080-wide post scaled into the space it has.
private struct PostPreview<Content: View>: View {
    let size: CGSize
    @ViewBuilder let content: Content
    var body: some View {
        GeometryReader { geo in
            let scale = min(geo.size.width / size.width, geo.size.height / size.height)
            content
                .scaleEffect(scale)
                .frame(width: size.width * scale, height: size.height * scale)
                .shadow(color: .black.opacity(0.25), radius: 12, y: 4)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}

// MARK: - An athlete's post

struct AthletePostSheet: View {
    @EnvironmentObject private var data: DataManager
    @Environment(\.dismiss) private var dismiss
    let studentId: UUID
    /// A photo to start from (one of their media, from the vault).
    var initialPhoto: NSImage? = nil

    @State private var photo: NSImage?
    @State private var template: AthletePostTemplate = .gameLine
    @State private var source: AthletePostFacts.Source = .lastGame
    @State private var aspect: AthletePostAspect = .portrait
    @State private var kind: Kind = .stats
    @State private var turning: Int?
    @State private var cutout: NSImage?
    @State private var figure: NSImage?
    @State private var figureStands = true
    @State private var portrait: PostPortrait?
    @State private var lifted: NSImage?
    @State private var exporting: Data?
    @State private var shareURL: URL?
    @State private var failed = false
    enum Kind: Hashable { case stats, birthday }

    private var chinese: Bool { AreaLanguage.isChinese(.playerCard) }
    private var zh: Bool { LocalizationManager.shared.currentLanguage == .chinese }
    private var student: Student? { data.students.first { $0.id == studentId } }
    private var templates: [AthletePostTemplate] { kind == .birthday ? AthletePostTemplate.birthdayTemplates : AthletePostTemplate.statTemplates }

    private var facts: AthletePostFacts? {
        guard let student else { return nil }
        let program = data.programs.first { $0.id == student.programId }
        var made = AthletePostFacts.make(student: student, jersey: data.player(for: student.id)?.jerseyNumber,
                                         colorHex: program?.colorHex ?? "#2A78D6",
                                         academy: ProgramGuideStore.academyName(for: data.organizationScope.of(student)),
                                         sessions: data.sessionEvents, source: source, chinese: chinese)
        made.age = turning
        made.organizationId = data.organizationScope.of(student)
        return made
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .top, spacing: 16) {
                ZStack {
                    Color(nsColor: .underPageBackgroundColor)
                    if let photo, let facts {
                        PostPreview(size: aspect.size) { canvas(template, facts, photo) }.padding(16)
                    } else {
                        ContentUnavailableView(tr("Choose a Photo", "选择照片"), systemImage: "photo",
                                               description: Text(tr("One of their media, a file, or their profile photo.", "选他们的媒体、一个文件或头像。")))
                    }
                }
                .accessibilityIdentifier("post.preview")
                Form {
                    Picker(tr("Post", "类型"), selection: $kind) {
                        Text(tr("Game stats", "比赛数据")).tag(Kind.stats)
                        Text(tr("Birthday", "生日")).tag(Kind.birthday)
                    }
                    .pickerStyle(.segmented)
                    .accessibilityIdentifier("post.kind")
                    if kind == .stats {
                        Picker(tr("Stats", "数据"), selection: $source) {
                            ForEach(AthletePostFacts.Source.allCases) { Text($0.title(chinese: zh)).tag($0) }
                        }
                        .accessibilityIdentifier("post.source")
                        if facts?.hasStats == false {
                            Text(tr("No game stats for this — try another range, or score a game first.", "这段时间没有比赛数据 — 换一个范围，或先记录比赛。"))
                                .font(.callout).foregroundStyle(.secondary)
                        }
                    } else {
                        Picker(tr("Turning", "几岁"), selection: $turning) {
                            Text(tr("No age", "不显示年龄")).tag(Int?.none)
                            ForEach(4...18, id: \.self) { Text("\($0)").tag(Int?.some($0)) }
                        }
                        .accessibilityIdentifier("post.age")
                    }
                    Picker(tr("Shape", "比例"), selection: $aspect) {
                        ForEach(AthletePostAspect.allCases) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    consentLine
                }
                .formStyle(.grouped)
                .frame(width: 300)
            }
            .frame(maxHeight: .infinity)
            if let photo, let facts {
                TemplateStrip(items: templates, selection: $template, title: { $0.title(chinese: zh) }, aspect: aspect) { t in
                    canvas(t, facts, photo)
                }
                .frame(height: 150)
                .padding(.horizontal, 12)
            }
            Divider()
            HStack {
                if let student {
                    PostPhotoPicker(vault: student.mediaAssets.vault, profile: student.profileImageData) { image in
                        if let image { use(image) }
                    }
                }
                Spacer()
                Button(tr("Save Image…", "存储图片…")) { save() }.disabled(photo == nil).accessibilityIdentifier("post.share")
                if let shareURL { ShareLink(item: shareURL) { Label(tr("Share…", "分享…"), systemImage: "square.and.arrow.up") } }
                Button(tr("Done", "完成")) { dismiss() }.keyboardShortcut(.defaultAction)
            }
            .padding(12)
        }
        .frame(width: 1060, height: 840)
        .onAppear {
            #if DEBUG
            if ProcessInfo.processInfo.environment["HOOPWISE_MAC_POST_IMAGE"] == "demo" { use(PostDemoPicture.make()); return }
            #endif
            if photo == nil, let initialPhoto { use(initialPhoto); return }
            if photo == nil, let d = student?.profileImageData, let image = NSImage(data: d) { use(image) }
        }
        .onChange(of: kind) { _, _ in if !templates.contains(template), let first = templates.first { template = first } }
        .onChange(of: template) { _, t in if t.liftsSubject { lift() } }
        .task(id: "\(template.rawValue)|\(source)|\(aspect.rawValue)|\(turning ?? 0)|\(photo.map { ObjectIdentifier($0).hashValue } ?? 0)|\(lifted != nil)") {
            shareURL = render().flatMap { ExportFiles.write($0, name: fileName) }
        }
        .fileExporter(isPresented: Binding(get: { exporting != nil }, set: { if !$0 { exporting = nil } }),
                      document: DataDocument(data: exporting ?? Data()), contentType: .jpeg, defaultFilename: fileName) { result in
            if case .failure = result { failed = true }
        }
        .alert(tr("The post could not be made", "无法生成图片"), isPresented: $failed) { Button(tr("OK", "好")) {} }
    }

    private var fileName: String { "\(student?.primaryDisplayName ?? "Athlete") \(template.rawValue).jpg" }

    private func canvas(_ t: AthletePostTemplate, _ facts: AthletePostFacts, _ photo: NSImage) -> AthletePostCanvas {
        AthletePostCanvas(template: t, facts: facts, photo: photo, cutout: cutout, aspect: aspect,
                          figure: figure, figureStands: figureStands, portrait: portrait)
    }

    private var consentLine: some View {
        let may = data.mayPublishMedia(for: studentId)
        return Label(may ? tr("Publication consent on record — fine to post publicly.", "已记录肖像发布同意，可以公开发布。")
                         : tr("No publication consent on record — share with the family, don't post publicly.", "没有记录肖像发布同意：只发给家长，不要公开发布。"),
                     systemImage: may ? "checkmark.seal" : "exclamationmark.triangle")
            .font(.callout).foregroundStyle(may ? Color.green : Color.orange)
            .accessibilityIdentifier("post.consent")
    }

    private func use(_ image: NSImage) {
        photo = image
        cutout = nil; figure = nil; portrait = nil; lifted = nil
        if template.liftsSubject { lift() }
    }

    /// The athlete lifted out of the photo (Vision, on this Mac) and their face
    /// for the half-face templates.
    private func lift() {
        guard lifted == nil, let cg = photo?.uprightCGImage else { return }
        Task {
            let face = await Task.detached(priority: .userInitiated) { FaceIndex.athleteFace(in: cg) }.value
            let out = await Task.detached(priority: .userInitiated) { PostLift.lift(cg, face: face) }.value
            if let out {
                cutout = NSImage(cgImage: out)
                if let t = PostLift.trimmedFigure(out) { figure = NSImage(cgImage: t.image); figureStands = !t.cutAtBottom }
                lifted = cutout
            } else {
                lifted = NSImage()
            }
            if let face { portrait = PostPortrait(image: NSImage(cgImage: out ?? cg), face: face.rect, lifted: out != nil) }
        }
    }

    private func render() -> Data? {
        guard let photo, let facts else { return nil }
        let renderer = ImageRenderer(content: canvas(template, facts, photo))
        renderer.scale = 1
        return renderer.nsImage?.jpegData(compressionQuality: 0.92)
    }

    private func save() {
        guard let jpeg = render() else { failed = true; return }
        exporting = jpeg
    }
}

// MARK: - A team's post

struct TeamPostSheet: View {
    @EnvironmentObject private var data: DataManager
    @Environment(\.dismiss) private var dismiss
    let teamId: UUID

    @State private var photo: NSImage?
    @State private var kind: TeamPostFacts.Kind = .final
    @State private var template: TeamPostTemplate = .scoreBar
    @State private var gameId: UUID?
    @State private var aspect: AthletePostAspect = .portrait
    @State private var cutout: NSImage?
    @State private var exporting: Data?
    @State private var shareURL: URL?
    @State private var failed = false

    private var zh: Bool { LocalizationManager.shared.currentLanguage == .chinese }
    private var chinese: Bool { AreaLanguage.isChinese(.playerCard) }
    private var team: Team? { data.teams.first { $0.id == teamId } }
    private var scored: [SessionEvent] { team.map { TeamPostFacts.scored(of: $0, in: data.sessionEvents) } ?? [] }
    private var upcoming: [SessionEvent] { team.map { TeamPostFacts.upcoming(of: $0, in: data.sessionEvents) } ?? [] }
    private var games: [SessionEvent] { kind == .final ? scored : (kind == .gameDay ? upcoming : []) }
    private var game: SessionEvent? { games.first { $0.id == gameId } ?? games.first }

    private var facts: TeamPostFacts? {
        guard let team else { return nil }
        var f = TeamPostFacts.make(kind: kind, team: team, game: game, sessions: data.sessionEvents,
                                   academy: ProgramGuideStore.academyName(for: data.organizationScope.of(team)), chinese: chinese)
        f.organizationId = data.organizationScope.of(team)
        return f
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .top, spacing: 16) {
                ZStack {
                    Color(nsColor: .underPageBackgroundColor)
                    if let facts, facts.hasData {
                        PostPreview(size: aspect.size) {
                            TeamPostCanvas(template: template, facts: facts, photo: photo, cutout: cutout, aspect: aspect)
                        }
                        .padding(16)
                    } else {
                        ContentUnavailableView(emptyTitle, systemImage: "sportscourt", description: Text(emptyDetail))
                    }
                }
                .accessibilityIdentifier("teamPost.preview")
                Form {
                    Picker(tr("Post", "类型"), selection: $kind) {
                        ForEach(TeamPostFacts.Kind.allCases) { Text($0.title(chinese: zh)).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .accessibilityIdentifier("teamPost.kind")
                    if games.count > 1 {
                        Picker(tr("Game", "比赛"), selection: Binding(get: { game?.id }, set: { gameId = $0 })) {
                            ForEach(games) { g in
                                let plan = g.curriculum.gamePlan ?? GamePlan()
                                Text((plan.isHome ? "vs " : "@ ") + plan.opponentName(chinese: zh) + " · "
                                     + g.startTime.formatted(.dateTime.day().month(.abbreviated))).tag(Optional(g.id))
                            }
                        }
                        .accessibilityIdentifier("teamPost.game")
                    }
                    Picker(tr("Shape", "比例"), selection: $aspect) {
                        ForEach(AthletePostAspect.allCases) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    Text(tr("Without a photo the team's colour stands in.", "没有照片时用球队颜色。")).font(.callout).foregroundStyle(.secondary)
                }
                .formStyle(.grouped)
                .frame(width: 300)
            }
            .frame(maxHeight: .infinity)
            if let facts, facts.hasData {
                TemplateStrip(items: TeamPostTemplate.of(kind), selection: $template, title: { $0.title(chinese: zh) }, aspect: aspect) { t in
                    TeamPostCanvas(template: t, facts: facts, photo: photo, cutout: cutout, aspect: aspect)
                }
                .frame(height: 150)
                .padding(.horizontal, 12)
            }
            Divider()
            HStack {
                if let team {
                    PostPhotoPicker(vault: team.playbook.media) { image in
                        photo = image; cutout = nil
                        if template.liftsSubject { lift() }
                    }
                }
                Spacer()
                Button(tr("Save Image…", "存储图片…")) { save() }.disabled(facts?.hasData != true).accessibilityIdentifier("teamPost.share")
                if let shareURL { ShareLink(item: shareURL) { Label(tr("Share…", "分享…"), systemImage: "square.and.arrow.up") } }
                Button(tr("Done", "完成")) { dismiss() }.keyboardShortcut(.defaultAction)
            }
            .padding(12)
        }
        .frame(width: 1060, height: 840)
        .onAppear {
            if scored.isEmpty { kind = upcoming.isEmpty ? .season : .gameDay }
            template = TeamPostTemplate.of(kind).first ?? .scoreBar
            #if DEBUG
            if ProcessInfo.processInfo.environment["HOOPWISE_MAC_POST_IMAGE"] == "demo" { photo = PostDemoPicture.make() }
            #endif
        }
        .onChange(of: kind) { _, k in
            gameId = nil
            if template.kind != k { template = TeamPostTemplate.of(k).first ?? template }
        }
        .onChange(of: template) { _, t in if t.liftsSubject { lift() } }
        .task(id: "\(template.rawValue)|\(kind)|\(aspect.rawValue)|\(gameId?.uuidString ?? "")|\(photo.map { ObjectIdentifier($0).hashValue } ?? 0)|\(cutout != nil)") {
            shareURL = render().flatMap { ExportFiles.write($0, name: fileName) }
        }
        .fileExporter(isPresented: Binding(get: { exporting != nil }, set: { if !$0 { exporting = nil } }),
                      document: DataDocument(data: exporting ?? Data()), contentType: .jpeg, defaultFilename: fileName) { result in
            if case .failure = result { failed = true }
        }
        .alert(tr("The post could not be made", "无法生成图片"), isPresented: $failed) { Button(tr("OK", "好")) {} }
    }

    private var fileName: String { "\(team?.name ?? "Team") \(template.rawValue).jpg" }

    private var emptyTitle: String {
        switch kind {
        case .final: tr("No score yet", "还没有比分")
        case .gameDay: tr("No game coming up", "没有即将到来的比赛")
        case .season: tr("No finished games yet", "还没有打完的比赛")
        }
    }
    private var emptyDetail: String {
        switch kind {
        case .final: tr("Score a game from Game Day and its final score can be posted here.", "在比赛日记录一场比赛的比分后，这里就能做比分海报。")
        case .gameDay: tr("Schedule a game from the team page's Game Day.", "在球队页的“比赛日”里安排一场比赛。")
        case .season: tr("Finished games make up the season record.", "打完的比赛会算进赛季战绩。")
        }
    }

    /// Every player lifted out of the photo (Vision, on this Mac).
    private func lift() {
        guard cutout == nil, let cg = photo?.uprightCGImage else { return }
        Task {
            let t = await Task.detached(priority: .userInitiated) { () -> CGImage? in
                guard let c = ProfileBackgroundRemoval.cutOutAll(cg), let full = ProfileBackgroundRemoval.transparent(c) else { return nil }
                return PostLift.trimmed(full)
            }.value
            if let t { cutout = NSImage(cgImage: t) }
        }
    }

    private func render() -> Data? {
        guard let facts, facts.hasData else { return nil }
        let renderer = ImageRenderer(content: TeamPostCanvas(template: template, facts: facts, photo: photo, cutout: cutout, aspect: aspect))
        renderer.scale = 1
        return renderer.nsImage?.jpegData(compressionQuality: 0.92)
    }

    private func save() {
        guard let jpeg = render() else { failed = true; return }
        exporting = jpeg
    }
}

#if DEBUG
/// A drawn stand-in photo (a figure on a court) for checking posts without
/// touching Photos.
enum PostDemoPicture {
    static func make() -> NSImage {
        MacBitmap.image(size: CGSize(width: 1200, height: 1500)) { cg in
            let colors = [NSColor(red: 0.95, green: 0.55, blue: 0.25, alpha: 1).cgColor, NSColor(red: 0.2, green: 0.25, blue: 0.45, alpha: 1).cgColor]
            if let gradient = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: colors as CFArray, locations: [0, 1]) {
                cg.drawLinearGradient(gradient, start: .zero, end: CGPoint(x: 0, y: 1500), options: [])
            }
            cg.setFillColor(NSColor(white: 0.12, alpha: 1).cgColor)
            cg.fillEllipse(in: CGRect(x: 500, y: 330, width: 200, height: 230))
            cg.fill(CGRect(x: 430, y: 560, width: 340, height: 600))
            cg.fill(CGRect(x: 460, y: 1160, width: 110, height: 340))
            cg.fill(CGRect(x: 630, y: 1160, width: 110, height: 340))
            cg.setFillColor(NSColor.orange.cgColor)
            cg.fillEllipse(in: CGRect(x: 760, y: 600, width: 150, height: 150))
        } ?? NSImage()
    }
}
#endif
