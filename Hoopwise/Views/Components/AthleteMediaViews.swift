import SwiftUI
import PhotosUI
import Photos

// THE MEDIA VAULT ON SCREEN (26 Nov 2026). The athlete's photos — on the
// profile and in the Quick Peep — the whole vault, one photo, the post composer,
// and a class's "Photos from this class". Photos stay in Photos; the vault is
// the index (Models/AthleteVault.swift, Services/PhotoVault.swift).

private var isChinese: Bool { LocalizationManager.shared.currentLanguage == .chinese }

// MARK: - A thumbnail

struct VaultThumbnail: View {
    let asset: PHAsset
    var side: CGFloat = 220
    @State private var image: UIImage?

    var body: some View {
        Color(.tertiarySystemFill)
            .overlay {
                if let image {
                    Image(uiImage: image).resizable().scaledToFill()
                }
            }
            .clipped()
            .overlay(alignment: .bottomTrailing) {
                if asset.mediaType == .video {
                    HStack(spacing: 3) {
                        Image(systemName: "play.fill").font(.system(size: 9, weight: .bold))
                        Text(VideoTime.text(asset.duration)).font(.caption2.weight(.semibold).monospacedDigit())
                    }
                    .foregroundStyle(.white)
                    .padding(.horizontal, 6).padding(.vertical, 3)
                    .background(Capsule().fill(.black.opacity(0.55)))
                    .padding(5)
                }
            }
            .task(id: asset.localIdentifier) { image = await PhotoVault.image(asset, side: side) }
    }
}

// MARK: - The card on the profile / Quick Peep

struct AthleteMediaCard: View {
    let studentId: UUID
    @EnvironmentObject var dataManager: DataManager
    @State private var picked: [PhotosPickerItem] = []
    @State private var showingVault = false
    @State private var vaultSelecting = false
    @State private var opened: VaultPhoto?
    @State private var question: MediaRemoveQuestion?
    @State private var access = PhotoVault.hasAccess
    @State private var tick = 0
    /// "Make a post" straight from the card: their newest photo.
    @State private var postPhoto: UIImage?
    @State private var loadingPost = false

    private var student: Student? { dataManager.students.first { $0.id == studentId } }
    private var entries: [VaultPhoto] { VaultPhoto.ordered(student?.mediaAssets.vault ?? []) }

    var body: some View {
        let shown = access ? PhotoVault.assets(for: Array(entries.prefix(12))) : []
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label(isChinese ? "照片" : "Media", systemImage: "photo.stack").font(.headline)
                if !entries.isEmpty {
                    Text("\(entries.count)").font(.subheadline.monospacedDigit()).foregroundStyle(.secondary)
                }
                Spacer()
                if !entries.isEmpty && access {
                    Button { makePost() } label: {
                        if loadingPost { ProgressView() } else {
                            Label(isChinese ? "海报" : "Post", systemImage: "wand.and.stars")
                        }
                    }
                    .font(.subheadline.weight(.semibold))
                    .disabled(loadingPost)
                    .accessibilityIdentifier("media.quickPost")
                }
                if !entries.isEmpty {
                    Button(isChinese ? "全部" : "See all") { vaultSelecting = false; showingVault = true }
                        .font(.subheadline.weight(.semibold))
                        .accessibilityIdentifier("media.all")
                }
                VaultAddButton(picked: $picked,
                               matching: .any(of: [.images, .videos]), identifier: "media.add")
            }
            // The game highlights live in this card too (19 Dec 2026, Luther).
            if let student { GameHighlightsCard(student: student, embedded: true) }
            if !entries.isEmpty, let student, GameHighlightsCard.has(student, dataManager: dataManager) {
                Text(isChinese ? "照片和视频" : "Photos and videos").font(.subheadline.weight(.semibold))
            }
            if !access && !entries.isEmpty {
                Button {
                    Task { access = await PhotoVault.requestAccess() }
                } label: {
                    Label(isChinese ? "允许访问照片以查看" : "Allow access to Photos to see them", systemImage: "lock")
                        .font(.subheadline)
                }
            } else if entries.isEmpty {
                Text(isChinese ? "用 + 添加你给这位学员拍的照片和视频。" : "Add photos and videos of this athlete with +.")
                    .font(.subheadline).foregroundStyle(.secondary)
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(shown, id: \.entry.id) { item in
                            Button { opened = item.entry } label: {
                                VaultThumbnail(asset: item.asset)
                                    .frame(width: 96, height: 120)
                                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                            }
                            .buttonStyle(.plain)
                            .contextMenu {
                                Button(role: .destructive) {
                                    question = MediaRemoveQuestion(picks: [.vault(student: studentId, entry: item.entry.id)],
                                                                   from: fromWords)
                                } label: { Label(isChinese ? "移出（“照片”中保留）" : "Remove (stays in Photos)", systemImage: "minus.circle") }
                                Button { vaultSelecting = true; showingVault = true } label: {
                                    Label(isChinese ? "选择多个…" : "Select Several…", systemImage: "checkmark.circle")
                                }
                            }
                            .accessibilityIdentifier("media.photo")
                        }
                    }
                }
                if shown.count < min(entries.count, 12) {
                    Text(isChinese ? "有些照片还在同步或已从照片中删除。" : "Some photos are still syncing or were deleted from Photos.")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color(.secondarySystemGroupedBackground)))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("athlete.media")
        .onChange(of: picked) { _, items in add(items) }
        .sheet(isPresented: $showingVault) {
            NavigationStack { AthleteMediaVaultView(studentId: studentId, startSelecting: vaultSelecting) }
                .environmentObject(dataManager)
        }
        .mediaRemoveDialog($question, dataManager: dataManager)
        .sheet(item: $opened) { entry in
            NavigationStack { VaultPhotoView(studentId: studentId, entry: entry) }
                .environmentObject(dataManager)
        }
        .fullScreenCover(isPresented: Binding(get: { postPhoto != nil }, set: { if !$0 { postPhoto = nil } })) {
            if let postPhoto, let student {
                AthletePostComposer(student: student, photo: postPhoto).environmentObject(dataManager)
            }
        }
        .task { if !entries.isEmpty && !access { access = await PhotoVault.requestAccess() } }
        // The face index: each photo is looked at once, in the background, so
        // a poster already knows which photo holds the best close-up.
        .task(id: entries.filter { $0.facesChecked != true }.count) {
            guard access else { return }
            try? await Task.sleep(for: .seconds(1.5))
            await FaceIndex.index(studentId: studentId, vault: entries, dataManager: dataManager)
        }
    }

    private var fromWords: String {
        let name = student?.primaryDisplayName ?? ""
        return isChinese ? "\(name)的照片" : "\(name)'s media"
    }

    /// Their newest photo into the post composer.
    private func makePost() {
        guard let asset = PhotoVault.assets(for: entries).first(where: { $0.asset.mediaType == .image })?.asset else { return }
        loadingPost = true
        Task {
            postPhoto = await PhotoVault.fullImage(asset)
            loadingPost = false
        }
    }

    private func add(_ items: [PhotosPickerItem]) {
        let ids = items.compactMap(\.itemIdentifier)
        picked = []
        file(ids)
    }

    /// Photos already in the library (picked, or just imported from files).
    private func file(_ ids: [String]) {
        guard !ids.isEmpty else { return }
        Task {
            access = await PhotoVault.requestAccess()
            let entries = PhotoVault.entries(localIds: ids)
            dataManager.addToVaults(entries, studentIds: [studentId])
            if let name = student?.primaryDisplayName { PhotoVault.file(localIds: ids, inAlbumFor: name) }
        }
    }
}

// MARK: - The whole vault

/// Every photo and video of an athlete, grouped by the session it came from
/// (then what was added by hand). SELECT (18 Dec 2026, Luther: "I can only do
/// it one media at the time … change that"): tick any number — a whole
/// session's at once — then Remove or Move them to other athletes, with Undo.
struct AthleteMediaVaultView: View {
    let studentId: UUID
    var startSelecting = false
    @EnvironmentObject var dataManager: DataManager
    @Environment(\.dismiss) private var dismiss
    @State private var opened: VaultPhoto?
    @State private var selecting = false
    @State private var picked: Set<UUID> = []
    @State private var question: MediaRemoveQuestion?
    @State private var moving = false

    private var student: Student? { dataManager.students.first { $0.id == studentId } }
    private var vault: [VaultPhoto] { student?.mediaAssets.vault ?? [] }

    var body: some View {
        let resolved = Dictionary(PhotoVault.assets(for: vault).map { ($0.entry.id, $0.asset) }, uniquingKeysWith: { a, _ in a })
        let groups = MediaRemoval.groups(vault) { id in dataManager.sessionEvents.first { $0.id == id }?.startTime }
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 14, pinnedViews: []) {
                ForEach(groups) { group in
                    section(group, resolved: resolved)
                }
                let missing = vault.filter { resolved[$0.id] == nil }.count
                if missing > 0 {
                    Text(isChinese ? "还有 \(missing) 个不在这台设备的“照片”里（还在同步，或已从“照片”删除）。"
                                   : "\(missing) more not in Photos on this device (still syncing, or deleted from Photos).")
                        .font(.caption).foregroundStyle(.secondary)
                        .padding(.horizontal, 8)
                }
            }
            .padding(.vertical, 8)
            .padding(.bottom, selecting ? 70 : 0)
        }
        .navigationTitle(student.map { (isChinese ? "照片 · " : "Media · ") + $0.primaryDisplayName } ?? "")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) { Button(isChinese ? "完成" : "Done") { dismiss() } }
            ToolbarItem(placement: .topBarLeading) {
                Button(selecting ? (isChinese ? "取消" : "Cancel") : (isChinese ? "选择" : "Select")) {
                    selecting.toggle()
                    picked = []
                }
                .disabled(vault.isEmpty)
                .accessibilityIdentifier("media.select")
            }
        }
        .safeAreaInset(edge: .bottom) {
            if selecting {
                MediaSelectionBar(count: picked.count, total: vault.count, canMove: true,
                                  selectAll: { picked = Set(vault.map(\.id)) },
                                  selectNone: { picked = [] },
                                  move: { moving = true },
                                  remove: {
                                      question = MediaRemoveQuestion(
                                        picks: Set(picked.map { MediaPick.vault(student: studentId, entry: $0) }),
                                        from: fromWords)
                                  })
            }
        }
        .mediaRemoveDialog($question, dataManager: dataManager) { picked = []; selecting = false }
        .mediaUndoToast()
        .sheet(isPresented: $moving) {
            AthletePickerSheet(title: isChinese ? "移给哪些学员？" : "Move to which athletes?",
                               students: dataManager.students.filter { $0.id != studentId },
                               confirmLabel: isChinese ? "移过去" : "Move",
                               showSelectionCounter: false) { targets in
                guard !targets.isEmpty else { return }
                let count = picked.count
                let undo = dataManager.moveVaultEntries(picked, from: studentId, to: targets)
                let names = targets.compactMap { id in dataManager.students.first { $0.id == id }?.primaryDisplayName }
                    .joined(separator: isChinese ? "、" : ", ")
                MediaUndoCenter.shared.offer(undo, message: isChinese ? "已把 \(count) 项移给\(names)" : "Moved \(count) to \(names)",
                                             dataManager: dataManager)
                picked = []
                selecting = false
            }
            .environmentObject(dataManager)
        }
        .navigationDestination(item: $opened) { entry in
            VaultPhotoView(studentId: studentId, entry: entry, pushed: true)
        }
        .onAppear { if startSelecting { selecting = true } }
    }

    private var fromWords: String {
        let name = student?.primaryDisplayName ?? ""
        return isChinese ? "\(name)的照片" : "\(name)'s media"
    }

    @ViewBuilder
    private func section(_ group: MediaRemoval.VaultGroup, resolved: [UUID: PHAsset]) -> some View {
        let ids = Set(group.entries.map(\.id))
        let all = !ids.isEmpty && ids.isSubset(of: picked)
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(groupTitle(group)).font(.subheadline.weight(.semibold)).lineLimit(1)
                Text("\(group.entries.count)").font(.subheadline.monospacedDigit()).foregroundStyle(.secondary)
                Spacer()
                if selecting {
                    Button(all ? (isChinese ? "取消全选" : "Deselect") : (isChinese ? "全选这组" : "Select these")) {
                        if all { picked.subtract(ids) } else { picked.formUnion(ids) }
                    }
                    .font(.subheadline.weight(.semibold))
                    .accessibilityIdentifier("media.selectGroup")
                }
            }
            .padding(.horizontal, 8)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 110), spacing: 4)], spacing: 4) {
                ForEach(group.entries) { entry in
                    if let asset = resolved[entry.id] {
                        let on = picked.contains(entry.id)
                        Button {
                            if selecting {
                                if on { picked.remove(entry.id) } else { picked.insert(entry.id) }
                            } else {
                                opened = entry
                            }
                        } label: {
                            VaultThumbnail(asset: asset, side: 300)
                                .aspectRatio(1, contentMode: .fill)
                                .clipped()
                                .mediaSelectable(selecting, picked: on)
                        }
                        .buttonStyle(.plain)
                        .contextMenu {
                            if !selecting {
                                Button(role: .destructive) {
                                    question = MediaRemoveQuestion(picks: [.vault(student: studentId, entry: entry.id)], from: fromWords)
                                } label: { Label(isChinese ? "移出（“照片”中保留）" : "Remove (stays in Photos)", systemImage: "minus.circle") }
                                Button { selecting = true; picked = [entry.id] } label: {
                                    Label(isChinese ? "选择…" : "Select…", systemImage: "checkmark.circle")
                                }
                            }
                        }
                        .accessibilityIdentifier("media.vault.photo")
                    }
                }
            }
            .padding(.horizontal, 4)
        }
    }

    private func groupTitle(_ group: MediaRemoval.VaultGroup) -> String {
        guard let id = group.sessionId, let session = dataManager.sessionEvents.first(where: { $0.id == id }) else {
            return isChinese ? "手动添加" : "Added by hand"
        }
        let day = session.startTime.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated)
            .locale(Locale(identifier: isChinese ? "zh_CN" : "en_GB")))
        return session.title + " · " + day
    }
}

// MARK: - One photo

struct VaultPhotoView: View {
    let studentId: UUID
    let entry: VaultPhoto
    var pushed = false
    @EnvironmentObject var dataManager: DataManager
    @Environment(\.dismiss) private var dismiss
    @State private var image: UIImage?
    @State private var composing = false
    @State private var confirmingRemove = false
    /// Every face on this photo (the face index looks at it on the device).
    @State private var faces: [VaultFace] = []

    private var asset: PHAsset? { PhotoVault.assets(for: [entry]).first?.asset }
    /// The stored entry (it changes when a face is chosen).
    private var stored: VaultPhoto {
        dataManager.students.first { $0.id == studentId }?.mediaAssets.vault.first { $0.id == entry.id } ?? entry
    }

    var body: some View {
        if let asset, asset.mediaType == .video {
            VaultVideoView(studentId: studentId, entry: entry, asset: asset, pushed: pushed)
        } else {
            photoBody
        }
    }

    private var photoBody: some View {
        VStack(spacing: 16) {
            Group {
                if let image {
                    Image(uiImage: image).resizable().scaledToFit()
                        .overlay { faceMarks(image: image) }
                } else {
                    ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            if let date = entry.takenAt {
                Text(date.formatted(date: .abbreviated, time: .shortened)).font(.caption).foregroundStyle(.secondary)
            }
            if faces.count > 1 {
                Text(isChinese ? "点一下学员的脸——制作图片时会用它。" : "Tap the athlete's face — posters use it.")
                    .font(.footnote).foregroundStyle(.secondary)
                    .accessibilityIdentifier("media.face.hint")
            }
            Button { composing = true } label: {
                Label(isChinese ? "加上数据制作图片" : "Make a post with their stats", systemImage: "wand.and.stars")
                    .font(.headline).frame(maxWidth: .infinity, minHeight: 50)
            }
            .buttonStyle(.borderedProminent)
            .disabled(image == nil)
            .accessibilityIdentifier("media.makePost")
        }
        .padding()
        .navigationTitle(isChinese ? "照片" : "Photo")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if !pushed {
                ToolbarItem(placement: .confirmationAction) { Button(isChinese ? "完成" : "Done") { dismiss() } }
            }
            ToolbarItem(placement: .topBarLeading) {
                Menu {
                    if let image { ShareLink(item: Image(uiImage: image), preview: SharePreview("Photo", image: Image(uiImage: image))) }
                    Button(role: .destructive) { confirmingRemove = true } label: {
                        Label(isChinese ? "从照片库中移出（照片保留）" : "Remove from vault (stays in Photos)", systemImage: "minus.circle")
                    }
                } label: { Image(systemName: "ellipsis.circle") }
                .accessibilityIdentifier("media.photo.more")
            }
        }
        .confirmationDialog(isChinese ? "从这位学员的照片中移出？" : "Remove from this athlete's media?",
                            isPresented: $confirmingRemove, titleVisibility: .visible) {
            Button(isChinese ? "移出" : "Remove", role: .destructive) {
                let undo = dataManager.remove([.vault(student: studentId, entry: entry.id)])
                MediaUndoCenter.shared.offer(undo, message: isChinese ? "已移出 1 个照片或视频" : "Removed 1 photo or video",
                                             dataManager: dataManager)
                dismiss()
            }
        } message: {
            Text(isChinese ? "照片仍保留在“照片”App 中。" : "The photo stays in your Photos library.")
        }
        .task {
            if let asset { image = await PhotoVault.fullImage(asset) }
            if let cg = image?.uprightCGImage {
                faces = await Task.detached(priority: .userInitiated) { FaceIndex.faces(in: cg) }.value
            }
        }
        .fullScreenCover(isPresented: $composing) {
            if let image, let student = dataManager.students.first(where: { $0.id == studentId }) {
                AthletePostComposer(student: student, photo: image).environmentObject(dataManager)
            }
        }
    }
}

extension VaultPhotoView {
    /// The faces on the photo: the one used for posters ringed in the accent
    /// colour with the athlete's name; a tap on another makes it theirs (the
    /// face index otherwise takes the largest).
    @ViewBuilder
    func faceMarks(image: UIImage) -> some View {
        if faces.count > 1 {
            GeometryReader { geo in
                let chosen = stored.face?.rect ?? faces.first?.rect
                ForEach(faces.indices, id: \.self) { i in
                    let f = faces[i]
                    let r = CGRect(x: f.rect.minX * geo.size.width, y: f.rect.minY * geo.size.height,
                                   width: f.rect.width * geo.size.width, height: f.rect.height * geo.size.height)
                    let on = chosen.map { overlap($0, f.rect) > 0.5 } ?? false
                    Button { chooseFace(f, image: image) } label: {
                        RoundedRectangle(cornerRadius: r.width * 0.2)
                            .strokeBorder(on ? Color.accentColor : .white.opacity(0.85),
                                          style: StrokeStyle(lineWidth: on ? 3 : 1.5, dash: on ? [] : [5, 4]))
                            .background(Color.white.opacity(0.001))
                            .overlay(alignment: .bottom) {
                                if on, let name = dataManager.students.first(where: { $0.id == studentId })?.primaryDisplayName {
                                    Text(name).font(.caption2.weight(.semibold)).foregroundStyle(.white)
                                        .padding(.horizontal, 6).padding(.vertical, 2)
                                        .background(Capsule().fill(Color.accentColor))
                                        .fixedSize().offset(y: 22)
                                }
                            }
                    }
                    .buttonStyle(.plain)
                    .frame(width: r.width, height: r.height)
                    .position(x: r.midX, y: r.midY)
                    .accessibilityIdentifier(on ? "media.face.chosen" : "media.face")
                }
            }
        }
    }

    private func overlap(_ a: CGRect, _ b: CGRect) -> Double {
        let i = a.intersection(b)
        guard !i.isNull, a.width * a.height > 0 else { return 0 }
        return (i.width * i.height) / min(a.width * a.height, b.width * b.height)
    }

    private func chooseFace(_ face: VaultFace, image: UIImage) {
        var mine = face
        mine.byCoach = true
        // Pixels at the photo's own size.
        if let asset { mine.pixels = face.rect.height * Double(asset.pixelHeight) }
        dataManager.setVault(studentId: studentId) { list in
            guard let i = list.firstIndex(where: { $0.id == entry.id }) else { return }
            list[i].face = mine
            list[i].facesChecked = true
        }
    }
}

// MARK: - The post composer

struct AthletePostComposer: View {
    let student: Student
    let photo: UIImage
    @EnvironmentObject var dataManager: DataManager
    @Environment(\.dismiss) private var dismiss
    @State private var template: AthletePostTemplate = .gameLine
    @State private var source: AthletePostFacts.Source = .lastGame
    @State private var aspect: AthletePostAspect = .portrait
    @State private var cutout: UIImage?
    @State private var cutoutTried = false
    /// The athlete alone, cropped to them (Torn paper stands them up large).
    @State private var figure: UIImage?
    @State private var figureStands = true
    /// The best close-up of their face in the vault (Torn paper's half face).
    @State private var portrait: PostPortrait?
    @State private var sharing: [Any]?
    /// Game numbers, or a birthday wish (4 Dec 2026).
    @State private var kind: Kind = .stats
    enum Kind: Hashable { case stats, birthday }
    /// The age the birthday poster prints; nil = none. The coach's: a stored
    /// birthdate is usually a school grade's estimate.
    @State private var turning: Int?

    private var chinese: Bool { AreaLanguage.isChinese(.playerCard) }
    private var templates: [AthletePostTemplate] {
        kind == .birthday ? AthletePostTemplate.birthdayTemplates : AthletePostTemplate.statTemplates
    }

    private var facts: AthletePostFacts {
        let program = dataManager.programs.first { $0.id == student.programId }
        var made = AthletePostFacts.make(student: student, jersey: dataManager.player(for: student.id)?.jerseyNumber,
                                     colorHex: program?.colorHex ?? "#2A78D6",
                                     academy: ProgramGuideStore.academyName(for: dataManager.organizationScope.of(student)),
                                     sessions: dataManager.sessionEvents, source: source, chinese: chinese)
        made.age = turning
        made.organizationId = dataManager.organizationScope.of(student)
        return made
    }

    var body: some View {
        let f = facts
        NavigationStack {
            VStack(spacing: 14) {
                Picker("", selection: $kind) {
                    Text(isChinese ? "比赛数据" : "Game stats").tag(Kind.stats)
                    Text(isChinese ? "生日" : "Birthday").tag(Kind.birthday)
                }
                .pickerStyle(.segmented)
                .accessibilityIdentifier("post.kind")
                GeometryReader { geo in
                    let size = aspect.size
                    let scale = min(geo.size.width / size.width, geo.size.height / size.height)
                    AthletePostCanvas(template: template, facts: f, photo: photo, cutout: cutout, aspect: aspect,
                                      figure: figure, figureStands: figureStands, portrait: portrait)
                        .scaleEffect(scale)
                        .frame(width: size.width * scale, height: size.height * scale)
                        .shadow(color: .black.opacity(0.25), radius: 12, y: 4)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                .accessibilityIdentifier("post.preview")
                .contentShape(.rect)
                .modifier(PostSwipe(count: templates.count, index: Binding(
                    get: { templates.firstIndex(of: template) ?? 0 },
                    set: { template = templates[$0] })))
                if !f.hasStats, kind == .stats {
                    Text(isChinese ? "这段时间没有比赛数据 — 换一个范围，或先记录比赛。"
                                   : "No game stats for this — try another range, or score a game first.")
                        .font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center)
                }
                // Swipe the preview, or open the grid (28 Nov 2026).
                PostTemplateBar(items: templates, selection: $template,
                                title: { $0.title(chinese: isChinese) }, symbol: { $0.symbol },
                                thumbnail: { t in
                                    ScaledPost(size: aspect.size) {
                                        AthletePostCanvas(template: t, facts: f, photo: photo, cutout: cutout, aspect: aspect,
                                                          figure: figure, figureStands: figureStands, portrait: portrait)
                                    }
                                },
                                thumbnailAspect: aspect.size.width / aspect.size.height)
                HStack {
                    if kind == .birthday {
                        // The age is the coach's to give; none prints no number.
                        Menu {
                            Button(isChinese ? "不显示年龄" : "No age") { turning = nil }
                            ForEach(4...18, id: \.self) { n in
                                Button(isChinese ? "\(n) 岁" : "\(n)") { turning = n }
                            }
                        } label: {
                            HStack(spacing: 6) {
                                Text(isChinese ? "几岁" : "Turning").foregroundStyle(.secondary)
                                Text(turning.map { "\($0)" } ?? (isChinese ? "不显示" : "No age")).fontWeight(.semibold)
                                Image(systemName: "chevron.up.chevron.down").font(.footnote).foregroundStyle(.secondary)
                            }
                            .padding(.horizontal, 14).frame(maxWidth: .infinity, minHeight: 32)
                            .background(RoundedRectangle(cornerRadius: 8).fill(Color(.tertiarySystemFill)))
                        }
                        .accessibilityIdentifier("post.age")
                    } else {
                    Picker(isChinese ? "数据" : "Stats", selection: $source) {
                        ForEach(AthletePostFacts.Source.allCases) { Text($0.title(chinese: isChinese)).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .accessibilityIdentifier("post.source")
                    }
                    Picker("", selection: $aspect) {
                        ForEach(AthletePostAspect.allCases) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .frame(width: 120)
                }
                consentLine
                Button(action: share) {
                    Label(isChinese ? "分享图片" : "Share image", systemImage: "square.and.arrow.up")
                        .font(.headline).frame(maxWidth: .infinity, minHeight: 50)
                }
                .buttonStyle(.borderedProminent)
                .accessibilityIdentifier("post.share")
            }
            .padding()
            .navigationTitle(isChinese ? "制作图片" : "Make a post")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(isChinese ? "完成" : "Done") { dismiss() } }
            }
            .sheet(isPresented: Binding(get: { sharing != nil }, set: { if !$0 { sharing = nil } })) {
                if let sharing { ShareSheet(items: sharing) }
            }
            .onChange(of: template) { _, t in if t.liftsSubject { liftSubject() } }
            .onChange(of: kind) { _, _ in
                if !templates.contains(template), let first = templates.first { template = first }
            }
            .onAppear { if template.liftsSubject { liftSubject() } }
        }
    }

    /// Who may see it: anyone they choose for the family; publicly only with
    /// publication consent recorded on their contract.
    private var consentLine: some View {
        let mayPost = dataManager.mayPublishMedia(for: student.id)
        return Label(mayPost ? (isChinese ? "已记录肖像发布同意，可以公开发布。" : "Publication consent on record — fine to post publicly.")
                             : (isChinese ? "没有记录肖像发布同意：只发给家长，不要公开发布。" : "No publication consent on record — share with the family, don't post publicly."),
                     systemImage: mayPost ? "checkmark.seal" : "exclamationmark.triangle")
            .font(.footnote)
            .foregroundStyle(mayPost ? Color.green : Color.orange)
            .accessibilityIdentifier("post.consent")
    }

    /// The poster lifts the athlete out of the photo (Vision, on the device):
    /// the person with the largest face, a teammate leaning in left out. Then
    /// the half face: the sharpest close-up in their vault (the face index),
    /// else this photo, else their profile picture.
    private func liftSubject() {
        guard !cutoutTried, let cg = photo.uprightCGImage else { return }
        cutoutTried = true
        let vault = student.mediaAssets.vault
        let studentId = student.id
        let profile = student.profileImageData
        Task {
            let face = await Task.detached(priority: .userInitiated) { FaceIndex.athleteFace(in: cg) }.value
            let lifted = await Task.detached(priority: .userInitiated) { PostLift.lift(cg, face: face) }.value
            if let lifted {
                cutout = UIImage(cgImage: lifted)
                if let t = PostLift.trimmedFigure(lifted) { figure = UIImage(cgImage: t.image); figureStands = !t.cutAtBottom }
            }
            portrait = await makePortrait(mainFace: face, mainLifted: lifted, main: cg,
                                          vault: vault, studentId: studentId, profile: profile)
        }
    }

    private func makePortrait(mainFace: VaultFace?, mainLifted: CGImage?, main: CGImage,
                              vault: [VaultPhoto], studentId: UUID, profile: Data?) async -> PostPortrait? {
        await FaceIndex.index(studentId: studentId, vault: vault, dataManager: dataManager)
        let indexed = dataManager.students.first { $0.id == studentId }?.mediaAssets.vault ?? vault
        // This photo at its own resolution vs the best in the vault.
        let mainScore = mainFace.map { var f = $0; f.pixels = $0.height * Double(main.height); return f.score } ?? 0
        if let best = FaceIndex.bestFace(in: indexed), let face = best.face, face.score > mainScore,
           let asset = PhotoVault.assets(for: [best]).first?.asset,
           let image = await PhotoVault.fullImage(asset), let cg = image.uprightCGImage {
            // Find it again on this copy (a coach's pick keeps its rectangle).
            let here = face.byCoach == true ? face : (await Task.detached { FaceIndex.athleteFace(in: cg) }.value ?? face)
            let lifted = await Task.detached(priority: .userInitiated) { PostLift.lift(cg, face: here) }.value
            return PostPortrait(image: UIImage(cgImage: lifted ?? cg), face: here.rect, lifted: lifted != nil)
        }
        if let mainFace, mainScore > 0 {
            return PostPortrait(image: UIImage(cgImage: mainLifted ?? main), face: mainFace.rect, lifted: mainLifted != nil)
        }
        if let profile, let image = UIImage(data: profile), let cg = image.uprightCGImage,
           let face = await Task.detached(priority: .userInitiated, operation: { FaceIndex.athleteFace(in: cg) }).value {
            return PostPortrait(image: UIImage(cgImage: cg), face: face.rect,
                                lifted: ProfilePhotoEncoding.isTransparent(cg))
        }
        return nil
    }

    private func share() {
        let renderer = ImageRenderer(content: AthletePostCanvas(template: template, facts: facts, photo: photo,
                                                                cutout: cutout, aspect: aspect,
                                                                figure: figure, figureStands: figureStands, portrait: portrait))
        renderer.scale = 1
        guard let image = renderer.uiImage, let data = image.jpegData(compressionQuality: 0.92) else { return }
        let name = student.primaryDisplayName.replacingOccurrences(of: "/", with: "-")
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(name) \(template.rawValue).jpg")
        try? data.write(to: url)
        sharing = [url]
    }
}

// MARK: - Photos from a class

/// The photos shot during a class: pick some, then who is in them. Only the
/// class's athletes are offered — present ones once roll call started.
struct SessionPhotosSheet: View {
    let session: SessionEvent
    @EnvironmentObject var dataManager: DataManager
    @Environment(\.dismiss) private var dismiss
    @State private var access = PhotoVault.hasAccess
    @State private var assets: [PHAsset] = []
    @State private var loaded = false
    @State private var picked: Set<String> = []
    @State private var who: Set<UUID> = []
    @State private var filed: String?
    /// Photos picked from the whole library (27 Nov 2026, Luther: "how do I
    /// add pictures here?" — only photos shot during the class showed, and
    /// none meant a dead end).
    @State private var libraryPick: [PhotosPickerItem] = []

    private var athletes: [Student] {
        let present = Set(session.actualAttendeeIds)
        let ids = present.isEmpty ? AttendanceMath.expectedIds(of: session, programs: dataManager.programs) : Array(present)
        return dataManager.students.filter { ids.contains($0.id) }.sorted { $0.primaryDisplayName < $1.primaryDisplayName }
    }

    var body: some View {
        NavigationStack {
            Group {
                if !access {
                    ContentUnavailableView {
                        Label(isChinese ? "需要访问照片" : "Photos access needed", systemImage: "photo.on.rectangle")
                    } description: {
                        Text(isChinese ? "Hoopsidian 读取这节课期间拍的照片，照片本身留在“照片”App 中。"
                                       : "Hoopsidian reads the photos shot during this session; they stay in your Photos library.")
                    } actions: {
                        Button(isChinese ? "允许访问" : "Allow access") { Task { await load(asking: true) } }
                            .buttonStyle(.borderedProminent)
                    }
                } else if loaded && assets.isEmpty {
                    ContentUnavailableView {
                        Label(isChinese ? "这节课期间没有照片" : "No photos from this session", systemImage: "photo")
                    } description: {
                        Text(isChinese ? "开始前 30 分钟到结束后 1 小时内用这台设备拍的照片和视频会自动出现在这里。也可以从照片图库里选。"
                                       : "Photos and videos shot on this device from 30 minutes before to an hour after the session appear here by themselves. You can also choose any from your library.")
                    } actions: {
                        libraryButton.buttonStyle(.borderedProminent)
                    }
                } else {
                    content
                }
            }
            .navigationTitle(isChinese ? "把课堂照片加给学员" : "Add Session Photos to Athletes")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(isChinese ? "完成" : "Done") { dismiss() } }
                if access && !(loaded && assets.isEmpty) {
                    ToolbarItem(placement: .primaryAction) { libraryButton }
                }
            }
            .task { await load(asking: false) }
            .onChange(of: libraryPick) { _, items in
                let ids = items.compactMap(\.itemIdentifier)
                guard !ids.isEmpty else { return }
                let fetched = PHAsset.fetchAssets(withLocalIdentifiers: ids, options: nil)
                var extra: [PHAsset] = []
                fetched.enumerateObjects { a, _, _ in extra.append(a) }
                let known = Set(assets.map(\.localIdentifier))
                assets = extra.filter { !known.contains($0.localIdentifier) } + assets
                picked.formUnion(ids)
                libraryPick = []
            }
        }
    }

    private var libraryButton: some View {
        PhotosPicker(selection: $libraryPick, matching: .any(of: [.images, .videos]), photoLibrary: .shared()) {
            Label(isChinese ? "从图库选择" : "Choose from Library", systemImage: "photo.badge.plus")
        }
        .accessibilityIdentifier("classPhotos.library")
    }

    private var content: some View {
        VStack(spacing: 0) {
            Text(isChinese ? "选出照片，再选照片里的学员——它们会出现在学员资料的“媒体”里。照片本身留在“照片”App 中。"
                           : "Pick the photos, then who is in them — they appear in each athlete's Media. The photos stay in your Photos library.")
                .font(.footnote).foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal).padding(.vertical, 10)
            ScrollView {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 100), spacing: 4)], spacing: 4) {
                    ForEach(assets, id: \.localIdentifier) { asset in
                        let on = picked.contains(asset.localIdentifier)
                        Button {
                            if on { picked.remove(asset.localIdentifier) } else { picked.insert(asset.localIdentifier) }
                        } label: {
                            VaultThumbnail(asset: asset, side: 260)
                                .aspectRatio(1, contentMode: .fill)
                                .clipped()
                                .overlay(alignment: .topTrailing) {
                                    Image(systemName: on ? "checkmark.circle.fill" : "circle")
                                        .font(.title3).foregroundStyle(on ? Color.accentColor : .white)
                                        .shadow(radius: 2).padding(6)
                                }
                                .opacity(on ? 1 : 0.85)
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("classPhotos.photo")
                    }
                }
                .padding(4)
            }
            VStack(alignment: .leading, spacing: 10) {
                Text(isChinese ? "照片里有谁？" : "Who's in them?").font(.subheadline.weight(.semibold))
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        ForEach(athletes) { s in
                            let on = who.contains(s.id)
                            Button {
                                if on { who.remove(s.id) } else { who.insert(s.id) }
                            } label: {
                                VStack(spacing: 4) {
                                    StudentAvatarView(student: s, size: 46)
                                        .overlay(Circle().strokeBorder(on ? Color.accentColor : .clear, lineWidth: 3).padding(-3))
                                    Text(s.primaryDisplayName).font(.caption2).lineLimit(1).frame(width: 64)
                                }
                            }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("classPhotos.athlete")
                        }
                    }
                    .padding(.vertical, 4)
                }
                if let filed {
                    Label(filed, systemImage: "checkmark.circle.fill").font(.footnote).foregroundStyle(.green)
                }
                Button(action: file) {
                    Text(isChinese ? "把 \(picked.count) 张照片加入 \(who.count) 位学员" : "Add \(picked.count) photo\(picked.count == 1 ? "" : "s") to \(who.count) athlete\(who.count == 1 ? "" : "s")")
                        .font(.headline).frame(maxWidth: .infinity, minHeight: 48)
                }
                .buttonStyle(.borderedProminent)
                .disabled(picked.isEmpty || who.isEmpty)
                .accessibilityIdentifier("classPhotos.add")
            }
            .padding()
            .background(.bar)
        }
    }

    private func load(asking: Bool) async {
        if asking || PhotoVault.hasAccess { access = await PhotoVault.requestAccess() }
        guard access else { return }
        assets = PhotoVault.photos(during: session)
        loaded = true
    }

    private func file() {
        let ids = assets.map(\.localIdentifier).filter { picked.contains($0) }
        let entries = PhotoVault.entries(localIds: ids, sessionId: session.id)
        dataManager.addToVaults(entries, studentIds: Array(who))
        for s in athletes where who.contains(s.id) { PhotoVault.file(localIds: ids, inAlbumFor: s.primaryDisplayName) }
        filed = isChinese ? "已加入 \(who.count) 位学员的照片" : "Added to \(who.count) athlete\(who.count == 1 ? "" : "s")"
        picked = []
        who = []
    }
}
