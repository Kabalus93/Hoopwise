import SwiftUI
import Photos

// THE SESSION'S MEDIA TAB (18 Dec 2026, Luther: "change the Note tab … into
// Media tab … a place to see videos from the session in general or clips
// attributed to each student during that session's game … a complete one stop
// tab for media … the button to record a game … and links to the ipad. Not a
// bloated page but one that is thoughtful"). In his order:
//   1. RECORD — this device as the game camera (on the gimbal or not: the
//      camera screen asks where it stands), and the devices linked to it.
//   2. GAME FILM — every angle, its highlights.
//   3. BY ATHLETE — each athlete's photos, videos and highlights from this
//      session.
//   4. THE SESSION'S PHOTOS AND VIDEOS — the roll-call photo, what was shot
//      during the session and not filed yet, the session's clips.
// Empty sections do not show. Select picks across athletes and highlights;
// Remove asks (a highlight's stat stays unless the coach says otherwise) and
// offers Undo. Nothing is ever deleted from Photos.

private var isChinese: Bool { LocalizationManager.shared.currentLanguage == .chinese }

struct SessionMediaTab: View {
    let session: SessionEvent
    let canEdit: Bool
    /// This device becomes the game camera (the page presents the screen).
    let onRecord: () -> Void
    /// "File to athletes": the session's photos sheet.
    let onFilePhotos: () -> Void
    /// SCORE A GAME FROM FILM (18 Dec 2026): pick the film and the game;
    /// go on with a game already scored from a film. Regular width only.
    var onScoreFromFilm: (() -> Void)? = nil
    var onContinueFilmScore: ((FilmScoringTarget) -> Void)? = nil
    @Environment(\.horizontalSizeClass) private var sizeClass

    @EnvironmentObject var dataManager: DataManager
    @State private var camera = GameCameraController.shared
    @State private var showingPanel = false
    @State private var selecting = false
    @State private var picked: Set<MediaPick> = []
    @State private var question: MediaRemoveQuestion?
    @State private var openedPhoto: OpenedPhoto?
    @State private var playing: PlayingClip?
    @State private var access = PhotoVault.hasAccess
    /// Shot during the session on this device and filed nowhere yet.
    @State private var unfiled: [PHAsset] = []

    struct OpenedPhoto: Identifiable {
        let student: UUID
        let entry: VaultPhoto
        var id: UUID { entry.id }
    }
    struct PlayingClip: Identifiable {
        let play: GamePlay
        let films: [StudyFilm]
        var id: String { play.key }
    }

    // MARK: What there is

    private var films: [StudyFilm] { dataManager.gameAngles(ofSession: session.id) }
    private var plays: [GamePlay] { GameAngles.plays(films) }

    /// Athletes with something from this session: their media and the plays
    /// that credit them, roster order (present first), then anyone else.
    private var athleteRows: [(student: Student, media: [VaultPhoto], plays: [GamePlay])] {
        let plays = self.plays
        let roster = AttendanceMath.expectedIds(of: session, programs: dataManager.programs) + session.actualAttendeeIds
        var order: [UUID] = []
        for id in roster where !order.contains(id) { order.append(id) }
        var out: [(student: Student, media: [VaultPhoto], plays: [GamePlay])] = []
        var seen = Set<UUID>()
        func add(_ s: Student) {
            guard seen.insert(s.id).inserted else { return }
            let media = VaultPhoto.ordered(s.mediaAssets.vault.filter { $0.sessionId == session.id })
            let theirs = GameAngles.plays(of: s.id, in: plays)
            if !media.isEmpty || !theirs.isEmpty { out.append((s, media, theirs)) }
        }
        for id in order { if let s = dataManager.students.first(where: { $0.id == id }) { add(s) } }
        for s in dataManager.students where s.mediaAssets.vault.contains(where: { $0.sessionId == session.id }) { add(s) }
        return out
    }

    private var sessionClips: [SessionClip] { dataManager.clips(of: .session(session.id)) }

    /// Every pick the page can make (Select All).
    private var allPicks: Set<MediaPick> {
        var out = Set<MediaPick>()
        for row in athleteRows {
            for e in row.media { out.insert(.vault(student: row.student.id, entry: e.id)) }
        }
        for play in plays { out.insert(.highlight(session: session.id, key: play.key)) }
        return out
    }

    // MARK: The page

    var body: some View {
        let rows = athleteRows
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 18) {
                recordCard
                if !films.isEmpty || (canEdit && sizeClass == .regular && onScoreFromFilm != nil) {
                    section(isChinese ? "比赛录像" : "GAME FILM") {
                        VStack(spacing: 8) {
                            SessionGameFilmsSection(sessionId: session.id)
                            filmScoring
                        }
                    }
                }
                if !rows.isEmpty { athletesSection(rows) }
                sessionSection
                Spacer(minLength: 100)
            }
            .padding(.horizontal, 16)
            .padding(.top, 12)
            .frame(maxWidth: 900)
            .frame(maxWidth: .infinity)
        }
        .filmRoomPage()
        .accessibilityIdentifier("session.media")
        .mediaRemoveDialog($question, dataManager: dataManager) { picked = []; selecting = false }
        .sheet(isPresented: $showingPanel) {
            GameCameraPanel(sessionId: session.id).presentationDetents([.medium, .large])
        }
        .sheet(item: $openedPhoto) { opened in
            NavigationStack { VaultPhotoView(studentId: opened.student, entry: opened.entry) }
                .environmentObject(dataManager)
        }
        .sheet(item: $playing) { clip in
            GameClipSheet(play: clip.play, films: clip.films).environmentObject(dataManager)
        }
        .task(id: session.id) { await loadUnfiled() }
        // Highlights still without a picture, from footage this device holds.
        .task(id: session.id) { dataManager.scheduleHighlightFrames() }
        .onChange(of: allFiledIds) { _, _ in Task { await loadUnfiled() } }
    }

    private func section<Content: View>(_ title: String, trailing: AnyView? = nil,
                                         @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(title).font(.caption.weight(.heavy)).foregroundStyle(.secondary)
                Spacer()
                if let trailing { trailing }
            }
            content()
        }
    }

    // MARK: 1. Record

    private var recordCard: some View {
        let cameras = camera.cameraConnected ? camera.cameras : []
        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Image(systemName: "video.fill").font(.title3)
                    .foregroundStyle(camera.remoteRecording ? .red : Color.accentColor)
                VStack(alignment: .leading, spacing: 2) {
                    Text(isChinese ? "录下比赛" : "Record the game").font(.headline)
                    Text(isChinese ? "这台设备当相机——装在云台上或手持；打开后选它放在哪里。"
                                   : "This device becomes the camera — on the gimbal or held. It asks where it stands when it opens.")
                        .font(.caption).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            #if !targetEnvironment(macCatalyst)
            Button(action: onRecord) {
                Label(isChinese ? "用这台设备录像" : "Record with This Device", systemImage: "record.circle")
                    .font(.body.weight(.semibold))
                    .frame(maxWidth: .infinity, minHeight: 44)
            }
            .buttonStyle(.borderedProminent)
            .tint(.red)
            .accessibilityIdentifier("media.record")
            #endif
            linkedDevices(cameras)
        }
        .padding(16)
        .background(Color.filmCard, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("media.recordCard")
    }

    /// The other devices: the cameras this one controls, or how to link one.
    @ViewBuilder
    private func linkedDevices(_ cameras: [GameCameraController.RemoteCamera]) -> some View {
        Button { showingPanel = true } label: {
            HStack(spacing: 10) {
                Image(systemName: cameras.isEmpty ? "ipad.and.iphone" : "dot.radiowaves.left.and.right")
                    .foregroundStyle(cameras.isEmpty ? Color.secondary : Color.green)
                    .frame(width: 22)
                VStack(alignment: .leading, spacing: 2) {
                    if cameras.isEmpty {
                        Text(isChinese ? "连接的设备" : "Linked devices").font(.subheadline.weight(.semibold))
                        Text(isChinese ? "在另一台设备上打开这节课：手机录像，iPad 记分，它们会自动连上。"
                                       : "Open this session on the other device: the phone films, the iPad scores — they link by themselves.")
                            .font(.caption).foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    } else {
                        Text(isChinese ? "已连接 \(cameras.count) 台相机" : (cameras.count == 1 ? "1 camera linked" : "\(cameras.count) cameras linked"))
                            .font(.subheadline.weight(.semibold))
                        TimelineView(.periodic(from: .now, by: 1)) { _ in
                            Text(cameras.map { cameraLine($0) }.joined(separator: " · "))
                                .font(.caption.monospacedDigit()).foregroundStyle(.secondary).lineLimit(2)
                        }
                    }
                }
                Spacer(minLength: 4)
                Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(.tertiary)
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

    // MARK: Score from film

    /// The games scored from a film (go on with one) and "Score a game from film".
    @ViewBuilder
    private var filmScoring: some View {
        if canEdit, sizeClass == .regular, let onScoreFromFilm {
            ForEach(session.games.filter { $0.film != nil }) { g in
                Button {
                    if let f = g.film { onContinueFilmScore?(FilmScoringTarget(filmId: f.filmId, gameId: g.id)) }
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: "sportscourt.fill").foregroundStyle(.orange)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(isChinese ? "第 \(g.gameNumber) 场 · 从录像记分" : "Game \(g.gameNumber) · scored from film")
                                .font(.subheadline.weight(.semibold))
                            Text(g.teams.map { "\(GameTeam.localizedColorName($0.name)) \(g.score(for: $0.id))" }.joined(separator: " – ")
                                 + (g.status == .completed ? (isChinese ? " · 已结束" : " · final") : ""))
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Text(g.status == .completed ? (isChinese ? "修改" : "Edit") : (isChinese ? "继续" : "Continue"))
                            .font(.subheadline.weight(.semibold)).foregroundStyle(Color.accentColor)
                    }
                    .padding(.horizontal, 14).padding(.vertical, 10)
                    .background(Color.filmCard, in: RoundedRectangle(cornerRadius: 14))
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("media.filmScore.continue")
            }
            Button(action: onScoreFromFilm) {
                HStack(spacing: 12) {
                    Image(systemName: "sportscourt").foregroundStyle(Color.accentColor)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(isChinese ? "从录像记分" : "Score a game from film").font(.subheadline.weight(.semibold))
                        Text(isChinese ? "看着录像记下每一球：比分、上场时间、正负值和精彩片段都会跟着更新。"
                                       : "Log each play while the film runs: the score, minutes, plus-minus and highlights follow.")
                            .font(.caption).foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer()
                    Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(.tertiary)
                }
                .padding(.horizontal, 14).padding(.vertical, 10)
                .background(Color.filmCard, in: RoundedRectangle(cornerRadius: 14))
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("media.filmScore")
        }
    }

    // MARK: 3. By athlete

    private func athletesSection(_ rows: [(student: Student, media: [VaultPhoto], plays: [GamePlay])]) -> some View {
        let all = allPicks
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(isChinese ? "按学员" : "BY ATHLETE").font(.caption.weight(.heavy)).foregroundStyle(.secondary)
                Spacer()
                if canEdit {
                    Button(selecting ? (isChinese ? "取消" : "Cancel") : (isChinese ? "选择" : "Select")) {
                        selecting.toggle()
                        picked = []
                    }
                    .font(.subheadline.weight(.semibold))
                    .accessibilityIdentifier("media.select")
                }
            }
            if selecting {
                MediaSelectionBar(count: picked.count, total: all.count,
                                  selectAll: { picked = all }, selectNone: { picked = [] },
                                  remove: {
                                      question = MediaRemoveQuestion(picks: picked, from: isChinese ? "这节课" : "this session")
                                  })
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
            VStack(spacing: 0) {
                ForEach(rows, id: \.student.id) { row in
                    athleteRow(row.student, media: row.media, plays: row.plays)
                    if row.student.id != rows.last?.student.id { Divider().padding(.leading, 60) }
                }
            }
            .background(Color.filmCard, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("media.athletes")
    }

    private func athleteRow(_ student: Student, media: [VaultPhoto], plays: [GamePlay]) -> some View {
        let resolved = access ? Dictionary(PhotoVault.assets(for: media).map { ($0.entry.id, $0.asset) }, uniquingKeysWith: { a, _ in a }) : [:]
        let theirs = Set(media.map { MediaPick.vault(student: student.id, entry: $0.id) })
            .union(plays.map { MediaPick.highlight(session: session.id, key: $0.key) })
        let allOn = !theirs.isEmpty && theirs.isSubset(of: picked)
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                StudentAvatarView(student: student, size: 36)
                VStack(alignment: .leading, spacing: 1) {
                    Text(student.primaryDisplayName).font(.subheadline.weight(.semibold)).lineLimit(1)
                    Text(countLine(media: media, plays: plays.count)).font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                if selecting {
                    Button(allOn ? (isChinese ? "取消" : "None") : (isChinese ? "全选" : "All")) {
                        if allOn { picked.subtract(theirs) } else { picked.formUnion(theirs) }
                    }
                    .font(.subheadline.weight(.semibold))
                    .accessibilityIdentifier("media.athlete.all")
                }
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(plays) { play in highlightTile(play) }
                    ForEach(media) { entry in
                        if let asset = resolved[entry.id] { mediaTile(student, entry, asset) }
                    }
                }
            }
        }
        .padding(12)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("media.athlete")
    }

    private func countLine(media: [VaultPhoto], plays: Int) -> String {
        var parts: [String] = []
        if plays > 0 { parts.append(isChinese ? "\(plays) 个精彩片段" : (plays == 1 ? "1 highlight" : "\(plays) highlights")) }
        if !media.isEmpty { parts.append(MediaRemoval.count(media.count, of: .media, chinese: isChinese)) }
        return parts.joined(separator: " · ")
    }

    private func mediaTile(_ student: Student, _ entry: VaultPhoto, _ asset: PHAsset) -> some View {
        let pick = MediaPick.vault(student: student.id, entry: entry.id)
        let on = picked.contains(pick)
        return Button {
            if selecting { toggle(pick) } else { openedPhoto = OpenedPhoto(student: student.id, entry: entry) }
        } label: {
            VaultThumbnail(asset: asset)
                .frame(width: 84, height: 104)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .mediaSelectable(selecting, picked: on)
        }
        .buttonStyle(.plain)
        .contextMenu {
            if canEdit && !selecting {
                Button(role: .destructive) {
                    question = MediaRemoveQuestion(picks: [pick], from: isChinese ? "\(student.primaryDisplayName)的照片" : "\(student.primaryDisplayName)'s media")
                } label: { Label(isChinese ? "移出（“照片”中保留）" : "Remove (stays in Photos)", systemImage: "minus.circle") }
                Button { selecting = true; picked = [pick] } label: {
                    Label(isChinese ? "选择多个…" : "Select Several…", systemImage: "checkmark.circle")
                }
            }
        }
        .accessibilityIdentifier("media.athlete.photo")
    }

    private func highlightTile(_ play: GamePlay) -> some View {
        let pick = MediaPick.highlight(session: session.id, key: play.key)
        let on = picked.contains(pick)
        let film = films.first { $0.id == play.chosen.filmId } ?? films.first
        let title = film.map { GameHighlights.title(of: play.chosen.cut, in: $0, games: dataManager.games(of: $0),
                                                    chinese: isChinese, name: dataManager.shortName) } ?? ""
        return Button {
            if selecting { toggle(pick) } else { playing = PlayingClip(play: play, films: films) }
        } label: {
            // The play's frame from the film (19 Dec 2026), else the orange card.
            let pictured = HighlightPicture.has(play)
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Image(systemName: "play.fill").font(.caption.weight(.bold))
                    Spacer()
                    if !selecting { Text(ClipTime.label(play.chosen.cut.length)).font(.caption2.monospacedDigit()) }
                }
                Spacer(minLength: 0)
                Text(title).font(.caption.weight(.semibold)).lineLimit(3).multilineTextAlignment(.leading)
            }
            .foregroundStyle(.white)
            .shadow(color: pictured ? .black.opacity(0.6) : .clear, radius: 2)
            .padding(8)
            .frame(width: 124, height: 104, alignment: .topLeading)
            .background {
                HighlightPicture(play: play)
                    .frame(width: 124, height: 104)
                    .overlay {
                        if pictured {
                            LinearGradient(stops: [.init(color: .black.opacity(0.35), location: 0),
                                                   .init(color: .clear, location: 0.3),
                                                   .init(color: .clear, location: 0.45),
                                                   .init(color: .black.opacity(0.75), location: 1)],
                                           startPoint: .top, endPoint: .bottom)
                        }
                    }
            }
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .mediaSelectable(selecting, picked: on)
        }
        .buttonStyle(.plain)
        .contextMenu {
            if canEdit && !selecting {
                Button(role: .destructive) {
                    question = MediaRemoveQuestion(picks: [pick], from: isChinese ? "比赛录像" : "the game film")
                } label: { Label(isChinese ? "从比赛录像移出…" : "Remove from the Game Film…", systemImage: "minus.circle") }
                Button { selecting = true; picked = [pick] } label: {
                    Label(isChinese ? "选择多个…" : "Select Several…", systemImage: "checkmark.circle")
                }
            }
        }
        .accessibilityIdentifier("media.athlete.highlight")
    }

    private func toggle(_ pick: MediaPick) {
        if picked.contains(pick) { picked.remove(pick) } else { picked.insert(pick) }
    }

    // MARK: 4. The session's photos and videos

    @ViewBuilder
    private var sessionSection: some View {
        let hasRollCall = session.attendancePhotoPath != nil
        if hasRollCall || !unfiled.isEmpty || !sessionClips.isEmpty || canEdit {
            VStack(alignment: .leading, spacing: 10) {
                Text(isChinese ? "课堂照片和视频" : "SESSION PHOTOS AND VIDEOS").font(.caption.weight(.heavy)).foregroundStyle(.secondary)
                if hasRollCall || !unfiled.isEmpty || canEdit {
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
                if !sessionClips.isEmpty || canEdit {
                    ClipsCard(owner: .session(session.id), canEdit: canEdit)
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("media.session")
        }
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
