import SwiftUI
import Photos
import PhotosUI
import MultipeerConnectivity

// THE SESSION'S MEDIA TAB (18 Dec 2026, Luther: "a complete one stop tab for
// media … not a bloated page but one that is thoughtful"). REFINED 19 Dec 2026
// ("the record the game card should offer … record with this device, score
// with this device … Game Film … videos recorded using hoopwise or imported in
// for the game to be scored … a plus button to actually import … Session
// photos and videos … game highlight … and player highlight … let's aim for
// clean execution and no redundancy"):
//   1. RECORD THE GAME — Record with This Device (this device films) · Score
//      with This Device (the phone with this session open is called and opens
//      its camera; the game's setup opens here, and its Start starts the
//      camera). One line under them says what is linked (→ the camera panel).
//   2. GAME FILM (+ imports from Photos or Files) — every video of the game,
//      recorded with Hoopsidian or imported; a tap opens it (cut, credit
//      players); Score · Continue · Edit scores a game from it.
//   3. SESSION PHOTOS AND VIDEOS — GAME HIGHLIGHTS (every player's
//      highlights stitched into one reel) and PLAYER HIGHLIGHTS (a player's
//      own reel, one tap); then the roll-call photo, what this device shot and
//      nobody filed (File to Athletes), the session's clips.
// The "By athlete" list and the separate "Score a game from film" rows are
// gone: player highlights and each film's Score button do their work.

private var isChinese: Bool { LocalizationManager.shared.currentLanguage == .chinese }

struct SessionMediaTab: View {
    let session: SessionEvent
    let canEdit: Bool
    /// This device becomes the game camera (the page presents the screen).
    let onRecord: () -> Void
    /// Score with This Device: the phone is called, the game's setup opens
    /// (nil: the session has no games).
    var onScore: (() -> Void)? = nil
    /// "File to athletes": the session's photos sheet.
    let onFilePhotos: () -> Void
    /// A film's Score: choose the game to score from it.
    var onScoreFilm: ((UUID) -> Void)? = nil
    var onContinueFilmScore: ((FilmScoringTarget) -> Void)? = nil
    @Environment(\.horizontalSizeClass) private var sizeClass

    @EnvironmentObject var dataManager: DataManager
    @State private var camera = GameCameraController.shared
    @State private var showingPanel = false
    @State private var access = PhotoVault.hasAccess
    /// Shot during the session on this device and filed nowhere yet.
    @State private var unfiled: [PHAsset] = []
    // Importing a video (+).
    @State private var pickingPhoto = false
    @State private var pickedItem: PhotosPickerItem?
    @State private var pickingFile = false
    @State private var importing = false
    @State private var importProblem: String?
    // What opens over the page.
    @State private var openedFilm: Opened?
    @State private var angleViewer: Opened?
    @State private var openedReel: Opened?

    @State private var highlightRequest: HighlightRequest?
    @State private var removingPlay: String?
    @State private var expandedPlayers: Set<UUID> = []
    struct Opened: Identifiable { let id: UUID; var cut: UUID? = nil }

    // MARK: What there is

    private var films: [StudyFilm] { dataManager.gameAngles(ofSession: session.id) }
    private var plays: [GamePlay] { GameAngles.plays(films) }
    private var sessionClips: [SessionClip] { dataManager.clips(of: .session(session.id)) }
    private var regular: Bool { sizeClass == .regular }

    /// Players with highlights in this session: the roll call's order, then
    /// anyone else credited (a coach who played).
    private var playerReels: [(person: Student, count: Int)] {
        let plays = self.plays
        var order = session.actualAttendeeIds + AttendanceMath.expectedIds(of: session, programs: dataManager.programs)
        order += plays.flatMap(\.players)
        var seen = Set<UUID>()
        return order.filter { seen.insert($0).inserted }.compactMap { id in
            let count = GameAngles.plays(of: id, in: plays).count
            guard count > 0, let student = dataManager.students.first(where: { $0.id == id }) else { return nil }
            return (student, count)
        }
    }

    // MARK: The page

    var body: some View {
        mediaPage
            .filmRoomPage()
            .accessibilityIdentifier("session.media")
            .modifier(SessionMediaImporting(
                showingPanel: $showingPanel,
                pickingPhoto: $pickingPhoto,
                pickedItem: $pickedItem,
                pickingFile: $pickingFile,
                session: session,
                dataManager: dataManager,
                importVideo: { importVideo($0) }
            ))
            .highlightPicker($highlightRequest, films: films, games: session.games, data: dataManager) {
                openedReel = Opened(id: $0)
            }
            .confirmationDialog(tr("Remove this play for all tagged players?", "从所有相关球员中移出此回合？"),
                                isPresented: removingPlayPresented,
                                titleVisibility: .visible, presenting: removingPlay) { key in
                Button(tr("Remove highlight", "移出精彩片段"), role: .destructive) {
                    _ = dataManager.remove([.highlight(session: session.id, key: key)], alsoStats: false)
                }
            } message: { _ in Text(tr("The recording and game stats stay intact.", "保留原录像和比赛数据。")) }
            .modifier(SessionMediaOpening(
                openedFilm: $openedFilm,
                angleViewer: $angleViewer,
                openedReel: $openedReel,
                canEdit: canEdit,
                dataManager: dataManager
            ))
            .task(id: session.id) { await loadUnfiled() }
            // Highlights still without a picture, from footage this device holds.
            .task(id: session.id) { dataManager.scheduleHighlightFrames() }
            .onChange(of: allFiledIds) { _, _ in Task { await loadUnfiled() } }
    }

    private var mediaPage: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 18) {
                recordCard
                if canEdit, let onScoreFilm, let first = films.first {
                    Button { onScoreFilm(first.id) } label: {
                        Label(isChinese ? "从录像记分" : "Score from film", systemImage: "film.stack")
                    }.buttonStyle(.borderedProminent)
                }
                gameFilmSection
                if canEdit { PrepareClips(items: FilmEvidence.sessionClips(films)) }
                if canEdit { CoachingReviews(session: session.id) }
                sessionSection
                Spacer(minLength: 100)
            }
            .padding(.horizontal, 16)
            .padding(.top, 12)
            .frame(maxWidth: 900)
            .frame(maxWidth: .infinity)
        }
    }

    private var removingPlayPresented: Binding<Bool> {
        Binding(get: { removingPlay != nil }, set: { if !$0 { removingPlay = nil } })
    }

    private func header(_ title: String) -> some View {
        Text(title).font(.caption.weight(.heavy)).foregroundStyle(.secondary)
    }

    // MARK: 1. Record the game

    private var recordCard: some View {
        let layout = regular ? AnyLayout(HStackLayout(spacing: 10)) : AnyLayout(VStackLayout(spacing: 10))
        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Image(systemName: "video.fill").font(.title3)
                    .foregroundStyle(camera.remoteRecording ? .red : Color.accentColor)
                VStack(alignment: .leading, spacing: 2) {
                    Text(isChinese ? "录下比赛" : "Record the game").font(.headline)
                    Text(isChinese ? "用这台设备录像，或者在这里记分、让手机录像。"
                                   : "Film with this device, or score here while your phone films.")
                        .font(.caption).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            layout {
                Button(action: onRecord) {
                    Label(isChinese ? "用这台设备录像" : "Record with This Device", systemImage: "record.circle")
                        .font(.body.weight(.semibold))
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(.borderedProminent)
                .tint(.red)
                .accessibilityIdentifier("media.record")
                if canEdit, let onScore {
                    Button(action: onScore) {
                        Label(isChinese ? "用这台设备记分" : "Score with This Device", systemImage: "sportscourt")
                            .font(.body.weight(.semibold))
                            .frame(maxWidth: .infinity, minHeight: 44)
                    }
                    .buttonStyle(.borderedProminent)
                    .accessibilityIdentifier("media.score")
                }
            }
            linkLine
        }
        .padding(16)
        .background(Color.filmCard, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("media.recordCard")
    }

    /// What is linked, in one line; a tap opens the camera panel (each
    /// camera, a guest's QR code, the recording settings).
    private var linkLine: some View {
        let cameras = camera.cameraConnected ? camera.cameras : []
        return Button { showingPanel = true } label: {
            HStack(spacing: 8) {
                Image(systemName: cameras.isEmpty ? "iphone" : "dot.radiowaves.left.and.right")
                    .foregroundStyle(cameras.isEmpty ? Color.secondary : Color.green)
                    .frame(width: 18)
                Group {
                    if !cameras.isEmpty {
                        TimelineView(.periodic(from: .now, by: 1)) { _ in
                            Text(cameras.map { cameraLine($0) }.joined(separator: " · "))
                        }
                    } else if camera.callingCamera {
                        Text(camera.phones.isEmpty
                             ? (isChinese ? "正在找你的手机：在手机上打开这节课。" : "Looking for your phone — open this session on it.")
                             : (isChinese ? "正在打开 \(camera.phones[0].displayName) 的相机…" : "Opening the camera on \(camera.phones[0].displayName)…"))
                    } else if let phone = camera.phones.first {
                        Text(isChinese ? "\(phone.displayName) 已准备好录像" : "\(phone.displayName) is ready to film")
                    } else {
                        Text(isChinese ? "在手机上打开这节课，它就能为这里录像。" : "Open this session on your phone and it can film for this device.")
                    }
                }
                .font(.caption.monospacedDigit())
                .foregroundStyle(.secondary)
                .lineLimit(2)
                .multilineTextAlignment(.leading)
                Spacer(minLength: 4)
                Image(systemName: "chevron.right").font(.caption2.weight(.semibold)).foregroundStyle(.tertiary)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("media.linked")
    }

    private func cameraLine(_ camera: GameCameraController.RemoteCamera) -> String {
        let name = camera.label(chinese: isChinese)
        guard let status = camera.status else { return name }
        if status.saving { return name + (isChinese ? " 保存中" : " saving") }
        if status.recording { return name + " ● REC" }
        return name + (isChinese ? " 就绪" : " ready")
    }

    // MARK: 2. Game film

    @ViewBuilder
    private var gameFilmSection: some View {
        let films = self.films
        if !films.isEmpty || canEdit {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    header(isChinese ? "比赛录像" : "GAME FILM")
                    Spacer()
                    if importing { ProgressView().controlSize(.small) }
                    if canEdit {
                        Menu {
                            Button { pickingPhoto = true } label: {
                                Label(isChinese ? "从“照片”导入" : "From Photos", systemImage: "photo.on.rectangle")
                            }
                            .accessibilityIdentifier("media.film.import.photos")
                            Button { pickingFile = true } label: {
                                Label(isChinese ? "从“文件”导入" : "From Files", systemImage: "folder")
                            }
                            .accessibilityIdentifier("media.film.import.files")
                        } label: {
                            Image(systemName: "plus")
                                .font(.subheadline.weight(.bold))
                                .frame(width: 30, height: 30)
                                .background(Color.accentColor.opacity(0.15), in: Circle())
                        }
                        .accessibilityLabel(isChinese ? "导入比赛录像" : "Import game film")
                        .accessibilityIdentifier("media.film.import")
                    }
                }
                if films.isEmpty {
                    Text(isChinese ? "用 Hoopsidian 录的比赛会出现在这里；随手拍的视频用 + 导入，就能在这里记分。"
                                   : "Games filmed with Hoopsidian appear here. Import any other video of the game with + to score it here.")
                        .font(.caption).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(14)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color.filmCard, in: RoundedRectangle(cornerRadius: 14))
                } else {
                    VStack(spacing: 0) {
                        ForEach(films) { film in
                            filmRow(film)
                            if film.id != films.last?.id { Divider().padding(.leading, 86) }
                        }
                    }
                    .background(Color.filmCard, in: RoundedRectangle(cornerRadius: 14))
                }
                if let importProblem {
                    Text(importProblem).font(.caption).foregroundStyle(.orange)
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("media.film")
        }
    }

    private func filmRow(_ film: StudyFilm) -> some View {
        let first = plays.first { $0.chosen.filmId == film.id }
        let scored = session.games.first { $0.film?.filmId == film.id }
        let layout = regular ? AnyLayout(HStackLayout(spacing: 12)) : AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
        return layout {
            Button {
                if canEdit { openedFilm = Opened(id: film.id) }
                else { angleViewer = Opened(id: film.id) }
            } label: {
                HStack(spacing: 12) {
                    Group {
                        if let first {
                            HighlightRowPicture(play: first, width: 62, height: 40)
                        } else {
                            Image(systemName: "film.fill").font(.title3).foregroundStyle(.orange)
                                .frame(width: 62, height: 40)
                                .background(Color.orange.opacity(0.12), in: RoundedRectangle(cornerRadius: 6))
                        }
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        Text(filmTitle(film)).font(.subheadline.weight(.semibold)).lineLimit(1)
                        Text(filmLine(film, scored: scored)).font(.caption).foregroundStyle(.secondary).lineLimit(2)
                    }
                    Spacer(minLength: 4)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .contextMenu {
                if canEdit {
                    Button { angleViewer = Opened(id: film.id) } label: {
                        Label(isChinese ? "机位与回合" : "Camera angles and plays", systemImage: "video")
                    }
                    Button(role: .destructive) { removeFilm(film) } label: {
                        Label(isChinese ? "移除这段视频（原视频保留）" : "Remove Video (the original stays)", systemImage: "minus.circle")
                    }
                }
            }
            .accessibilityIdentifier("media.film.open")
            if canEdit, let onScoreFilm {
                Button {
                    if let scored, let f = scored.film {
                        onContinueFilmScore?(FilmScoringTarget(filmId: f.filmId, gameId: scored.id))
                    } else {
                        onScoreFilm(film.id)
                    }
                } label: {
                    Text(scored == nil ? (isChinese ? "记分" : "Score")
                         : scored?.status == .completed ? (isChinese ? "修改记分" : "Edit score") : (isChinese ? "继续记分" : "Continue scoring"))
                        .font(.subheadline.weight(.semibold))
                        .padding(.horizontal, 6)
                        .frame(maxWidth: regular ? nil : .infinity, minHeight: 32)
                }
                .buttonStyle(.bordered)
                .accessibilityIdentifier("media.film.score")
            }
        }
        .padding(.horizontal, 12).padding(.vertical, 10)
    }

    /// "Gimbal · iPhone 17" for a film Hoopsidian recorded, "Imported video"
    /// for one brought in.
    private func filmTitle(_ film: StudyFilm) -> String {
        guard let info = film.game, info.sequence == nil else { return film.title }
        // Brought in with + (placed by the video's own date, no camera).
        if info.alignedBy == "date" || info.cameraName.isEmpty { return film.title }
        let place = info.cameraAngle.label(chinese: isChinese)
        return info.cameraName == place ? place : place + " · " + info.cameraName
    }

    private func filmLine(_ film: StudyFilm, scored: SessionGame?) -> String {
        var parts = [(film.game?.start ?? film.createdAt).formatted(date: .omitted, time: .standard), FilmStudy.length(film.duration)]
        let count = plays.filter { $0.angle(in: film.id) != nil }.count
        if count > 0 { parts.append(isChinese ? "\(count) 个精彩片段" : (count == 1 ? "1 highlight" : "\(count) highlights")) }
        if let scored {
            let score = scored.teams.map { "\(GameTeam.localizedColorName($0.name)) \(scored.score(for: $0.id))" }.joined(separator: " – ")
            parts.append((isChinese ? "第 \(scored.gameNumber) 场 " : "Game \(scored.gameNumber) ") + score)
        }
        return parts.joined(separator: " · ")
    }

    /// A video out of the game film: its clips and highlights go with it,
    /// the stats stay, the video itself stays in Photos or Files. The page's
    /// Undo toast puts it all back.
    private func removeFilm(_ film: StudyFilm) {
        let store = dataManager
        guard let removed = store.removeFilm(film.id) else { return }
        MediaUndoCenter.shared.offer(isChinese ? "已移除视频，原视频仍保留" : "Video removed — the original stays in Photos") {
            store.restoreFilm(removed)
        }
    }

    private func importVideo(_ work: @escaping () async throws -> UUID) {
        importProblem = nil
        importing = true
        Task {
            defer { importing = false }
            do { _ = try await work() } catch {
                importProblem = (isChinese ? "这段视频导入不了：" : "That video could not be imported: ") + error.localizedDescription
            }
        }
    }

    // MARK: 3. Session photos and videos

    @ViewBuilder
    private var sessionSection: some View {
        let reels = playerReels
        let hasRollCall = session.attendancePhotoPath != nil
        let hasPhotos = hasRollCall || !unfiled.isEmpty
        if !plays.isEmpty || hasPhotos || !sessionClips.isEmpty || canEdit {
            VStack(alignment: .leading, spacing: 10) {
                header(isChinese ? "课堂照片和视频" : "SESSION PHOTOS AND VIDEOS")
                if !plays.isEmpty { highlightsCard(reels) }
                if hasPhotos || canEdit { photosCard(hasRollCall: hasRollCall) }
                if !sessionClips.isEmpty || canEdit {
                    ClipsCard(owner: .session(session.id), canEdit: canEdit)
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("media.session")
        }
    }

    /// Game highlights (every player's, one reel) and each player's own.
    private func highlightsCard(_ reels: [(person: Student, count: Int)]) -> some View {
        let lead = plays.first { HighlightPicture.has($0) } ?? plays[0]
        return VStack(alignment: .leading, spacing: 14) {
            Button { openSessionReel() } label: {
                ZStack(alignment: .bottomLeading) {
                    HighlightPicture(play: lead)
                        .frame(height: regular ? 180 : 150)
                        .frame(maxWidth: .infinity)
                        .clipped()
                        .overlay(LinearGradient(colors: [.clear, .black.opacity(0.75)], startPoint: .center, endPoint: .bottom))
                    HStack(alignment: .bottom) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(tr("Session highlights", "本节集锦")).font(.headline)
                            Text(isChinese ? "从 \(plays.count) 个回合中选择" : "Choose from \(plays.count) plays")
                                .font(.caption)
                        }
                        Spacer()
                        Image(systemName: "play.circle.fill").font(.system(size: 34))
                    }
                    .foregroundStyle(.white)
                    .shadow(color: .black.opacity(0.5), radius: 2)
                    .padding(12)
                }
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("media.gameHighlights")

            if !reels.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Text(isChinese ? "球员集锦" : "Player highlights").font(.subheadline.weight(.semibold))
                    let index = HighlightIndex(films: films, games: session.games)
                    VStack(spacing: 10) {
                        ForEach(reels, id: \.person.id) { reel in
                            let id = reel.person.id
                            let expanded = expandedPlayers.contains(id)
                            HStack {
                                Button {
                                    expandedPlayers.formSymmetricDifference([id])
                                } label: {
                                    HStack {
                                        if canEdit { Image(systemName: expanded ? "chevron.down" : "chevron.right").font(.caption) }
                                        StudentAvatarView(student: reel.person, size: 38)
                                        Text(reel.person.primaryDisplayName).font(.subheadline.bold()).lineLimit(2)
                                        Text("\(reel.count)").foregroundStyle(.secondary)
                                        Spacer(minLength: 0)
                                    }.contentShape(Rectangle())
                                }.buttonStyle(.plain).disabled(!canEdit)
                                Button { openPlayerReel(reel.person) } label: {
                                    Label(tr("Player reel", "球员集锦"), systemImage: "play.fill").font(.subheadline)
                                }.buttonStyle(.bordered).accessibilityIdentifier("media.playerHighlights")
                            }
                            if canEdit && expanded { playerClips(reel.person, index: index) }
                            Divider()
                        }
                    }
                }
            }
        }
        .padding(14)
        .background(Color.filmCard, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("media.highlights")
    }

    private func playerClips(_ player: Student, index: HighlightIndex) -> some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 136), alignment: .topLeading)], spacing: 12) {
            ForEach(GameAngles.plays(of: player.id, in: plays)) { play in
                VStack(alignment: .leading, spacing: 4) {
                    Button {
                        openedFilm = Opened(id: play.chosen.filmId, cut: play.chosen.cut.id)
                    } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            Color.black.aspectRatio(16/9, contentMode: .fit)
                                .overlay { HighlightPicture(play: play).id(play.chosen) }
                                .clipShape(RoundedRectangle(cornerRadius: 8))
                                .overlay { Image(systemName: "play.circle.fill").foregroundStyle(.white).shadow(radius: 2) }
                            HighlightBadges(kinds: index.kinds(play, player: player.id))
                            Text(index.title(play.chosen.cut, chinese: isChinese, name: dataManager.shortName))
                                .font(.caption).lineLimit(2, reservesSpace: true)
                        }.contentShape(Rectangle())
                    }.buttonStyle(.plain)
                    HStack {
                        Text(FilmStudy.label(play.chosen.cut.start)).font(.caption.monospacedDigit())
                        Spacer()
                        Menu {
                            Button(tr("Remove highlight…", "移出精彩片段…"), role: .destructive) { removingPlay = play.key }
                        } label: { Image(systemName: "ellipsis").frame(width: 44, height: 36) }
                        .accessibilityLabel(tr("Clip options", "片段选项"))
                    }
                }
            }
        }
    }

    private func openSessionReel() { highlightRequest = HighlightRequest(player: nil) }
    private func openPlayerReel(_ student: Student) { highlightRequest = HighlightRequest(player: student) }

    /// The roll-call photo and what this device shot during the session and
    /// nobody filed yet; File to Athletes.
    private func photosCard(hasRollCall: Bool) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            if !unfiled.isEmpty || hasRollCall {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        if let stored = session.attendancePhotoPath { rollCallTile(stored) }
                        ForEach(unfiled.prefix(20), id: \.localIdentifier) { asset in
                            VaultThumbnail(asset: asset)
                                .frame(width: 84, height: 104)
                                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        }
                    }
                }
            }
            HStack {
                Text(unfiled.isEmpty
                     ? (isChinese ? "把课堂照片和视频加给照片里的学员。" : "File the session's photos and videos under the athletes in them.")
                     : (isChinese ? "这台设备在课上拍了 \(unfiled.count) 个，还没加给学员。"
                                  : "\(unfiled.count) shot on this device during the session, not filed yet."))
                    .font(.caption).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 8)
                if canEdit {
                    Button(isChinese ? "加给学员" : "File to Athletes", action: onFilePhotos)
                        .font(.subheadline.weight(.semibold))
                        .buttonStyle(.bordered)
                        .accessibilityIdentifier("media.file")
                }
            }
        }
        .padding(14)
        .background(Color.filmCard, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    private func rollCallTile(_ stored: String) -> some View {
        RollCallPhotoLoader(stored: stored) { image in
            Image(uiImage: image).resizable().scaledToFill()
        } placeholder: { _ in
            Color(.tertiarySystemFill)
        }
        .frame(width: 84, height: 104)
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(alignment: .bottomLeading) {
            Text(isChinese ? "点名" : "Roll call").font(.caption2.weight(.semibold)).foregroundStyle(.white)
                .padding(.horizontal, 6).padding(.vertical, 2)
                .background(Capsule().fill(.black.opacity(0.55))).padding(5)
        }
    }

    /// Everything already filed from this session (athletes' media, its
    /// clips, its game films) — what "not filed yet" leaves out.
    private var allFiledIds: Set<String> {
        var out = Set<String>()
        for s in dataManager.students { for e in s.mediaAssets.vault where e.sessionId == session.id { out.insert(e.localId) } }
        for c in sessionClips { out.insert(c.media.localId) }
        for f in films { out.insert(f.media.localId) }
        return out
    }

    private func loadUnfiled() async {
        guard PhotoVault.hasAccess else { access = false; return }
        access = true
        let filed = allFiledIds
        unfiled = PhotoVault.photos(during: session).filter { !filed.contains($0.localIdentifier) }
    }
}

private struct SessionMediaImporting: ViewModifier {
    @Binding var showingPanel: Bool
    @Binding var pickingPhoto: Bool
    @Binding var pickedItem: PhotosPickerItem?
    @Binding var pickingFile: Bool
    let session: SessionEvent
    let dataManager: DataManager
    let importVideo: (@escaping () async throws -> UUID) -> Void

    func body(content: Content) -> some View {
        content
            .sheet(isPresented: $showingPanel) {
                GameCameraPanel(sessionId: session.id).presentationDetents([.medium, .large])
            }
            .photosPicker(isPresented: $pickingPhoto, selection: $pickedItem, matching: .videos, photoLibrary: .shared())
            .onChange(of: pickedItem) { _, item in
                guard let id = item?.itemIdentifier else { return }
                pickedItem = nil
                importVideo { try await GameFilmImport.fromPhotos(id, session: session, data: dataManager) }
            }
            .fileImporter(isPresented: $pickingFile, allowedContentTypes: FilmFiles.types) { result in
                guard case .success(let url) = result else { return }
                importVideo { try await GameFilmImport.fromFiles(url, session: session, data: dataManager) }
            }
    }
}

private struct SessionMediaOpening: ViewModifier {
    @Binding var openedFilm: SessionMediaTab.Opened?
    @Binding var angleViewer: SessionMediaTab.Opened?
    @Binding var openedReel: SessionMediaTab.Opened?
    let canEdit: Bool
    let dataManager: DataManager

    func body(content: Content) -> some View {
        content
            .fullScreenCover(item: $openedFilm) { film in
                FilmDeskHost(target: FilmWindowTarget(film: film.id, cut: film.cut)).environmentObject(dataManager)
            }
            .sheet(item: $angleViewer) { film in
                NavigationStack {
                    GameFilmScreen(filmId: film.id)
                        .toolbar { ToolbarItem(placement: .cancellationAction) { Button(isChinese ? "完成" : "Done") { angleViewer = nil } } }
                }
                .environmentObject(dataManager)
            }
            .fullScreenCover(item: Binding(get: { canEdit ? openedReel : nil }, set: { openedReel = $0 })) { reel in
                FilmDeskHost(target: .reel(reel.id, data: dataManager)).environmentObject(dataManager)
            }
            .sheet(item: Binding(get: { canEdit ? nil : openedReel }, set: { openedReel = $0 })) { reel in
                NavigationStack {
                    ReelWatchScreen(reelId: reel.id)
                        .navigationTitle(dataManager.studyReel(reel.id)?.title ?? "")
                        .navigationBarTitleDisplayMode(.inline)
                        .toolbar { ToolbarItem(placement: .cancellationAction) { Button(isChinese ? "完成" : "Done") { openedReel = nil } } }
                }
                .environmentObject(dataManager)
            }
    }
}
