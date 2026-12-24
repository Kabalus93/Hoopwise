import SwiftUI
import PhotosUI
import Photos

// THE SESSION'S MEDIA ON THE MAC (18 Dec 2026, Luther: "change the Note tab …
// into Media tab … a complete one stop tab for media"). The Notes tab became
// Media; the notes and reminders are a card at the foot of the Plan. In his
// order: recording (the iPhone or iPad films — the Mac says how), the game
// film, each athlete's photos, videos and highlights from this session, then
// the session's own photos and clips. Click opens, Select or ⌘-click starts a selection; Remove (⌫)
// asks — a highlight's stats stay unless he says otherwise — and Edit ▸ Undo
// puts everything back. Nothing is deleted from Photos.

struct SessionMediaPane: View {
    @EnvironmentObject private var data: DataManager
    @Environment(\.undoManager) private var undoManager
    @Environment(\.openWindow) private var openWindow
    let session: SessionEvent
    let filePhotos: () -> Void

    @State private var selection: Set<MediaPick> = []
    @State private var confirming = false
    @State private var opened: Opened?
    @State private var highlightRequest: HighlightRequest?
    @State private var selecting = false
    @State private var expandedPlayers: Set<UUID> = []
    /// Score a game from film (18 Dec 2026): pick the film and the game;
    /// a new game is set up first.
    private struct ScoreRequest: Identifiable {
        let id = UUID()
        let game: UUID?
    }
    @State private var scoreRequest: ScoreRequest?
    @State private var newGameFilm: UUID?

    struct Opened: Identifiable {
        let student: UUID
        let entry: VaultPhoto
        var id: UUID { entry.id }
    }

    private var zh: Bool { LocalizationManager.shared.currentLanguage == .chinese }
    private var films: [StudyFilm] { data.gameAngles(ofSession: session.id) }

    private var rows: [(student: Student, media: [VaultPhoto], plays: [GamePlay])] {
        let plays = GameAngles.plays(films)
        let roster = SessionRoster.ids(of: session, programs: data.programs)
        var order: [UUID] = []
        for id in roster + session.actualAttendeeIds where !order.contains(id) { order.append(id) }
        var out: [(student: Student, media: [VaultPhoto], plays: [GamePlay])] = []
        var seen = Set<UUID>()
        func add(_ s: Student) {
            guard seen.insert(s.id).inserted else { return }
            let media = VaultPhoto.ordered(s.mediaAssets.vault.filter { $0.sessionId == session.id })
            let theirs = GameAngles.plays(of: s.id, in: plays)
            if !media.isEmpty || !theirs.isEmpty { out.append((s, media, theirs)) }
        }
        order += plays.flatMap(\.players)
        for id in order { if let s = data.students.first(where: { $0.id == id }) { add(s) } }
        for s in data.students where s.mediaAssets.vault.contains(where: { $0.sessionId == session.id }) { add(s) }
        return out
    }

    var body: some View {
        let rows = rows
        let highlights = selection.filter(\.isHighlight)
        let stats = statCount(highlights)
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                if films.isEmpty { recording } else { filmSection }
                CoachingReviews(session: session.id)
                filmScoring
                if !rows.isEmpty { athletes(rows) }
                sessionSection
            }
            .padding(24)
            .frame(maxWidth: 980, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .task(id: session.id) { data.scheduleHighlightFrames() }
        .confirmationDialog(tr("Remove \(MediaRemoval.describe(selection, chinese: false)) from this session?",
                               "从这节课移出\(MediaRemoval.describe(selection, chinese: true))？"),
                            isPresented: $confirming, titleVisibility: .visible) {
            if highlights.isEmpty {
                Button(tr("Remove", "移出"), role: .destructive) { remove(alsoStats: false) }
            } else {
                Button(tr("Remove — Keep the Stats", "移出，保留数据")) { remove(alsoStats: false) }
                if stats > 0 {
                    Button(tr("Remove and Delete \(stats) Stat\(stats == 1 ? "" : "s")", "移出，并删除 \(stats) 条数据"),
                           role: .destructive) { remove(alsoStats: true) }
                }
            }
        } message: {
            Text(highlights.isEmpty
                 ? tr("They stay in your Photos library. Edit ▸ Undo puts them back.", "它们仍保留在“照片”App 中。编辑 ▸ 撤销可放回。")
                 : tr("Shared plays are removed for every tagged athlete. The recording stays intact. The stats stay unless you choose to delete them — that changes the score and the players' numbers. Edit ▸ Undo puts it all back.",
                      "将从所有相关球员中移出该回合，原录像保留。数据默认保留；删除数据会改变比分和球员数据。编辑 ▸ 撤销可全部放回。"))
        }
        .onChange(of: confirming) { _, shown in if !shown && !selecting { selection = [] } }
        .highlightPicker($highlightRequest, films: films, games: session.games, data: data) { openReel($0) }
        .sheet(item: $opened) { o in VaultItemPage(studentId: o.student, entry: o.entry).environmentObject(data) }
        .sheet(item: $scoreRequest) { request in
            ScoreFilmSetup(session: session, initial: nil, initialGame: request.game) { filmId, gameId in
                if let gameId { openFilmScore(filmId: filmId, gameId: gameId) } else { newGameFilm = filmId }
            }
            .environmentObject(data)
        }
        .sheet(isPresented: Binding(get: { newGameFilm != nil }, set: { if !$0 { newGameFilm = nil } })) {
            CreateGameSheet(session: session) { game in
                if let film = newGameFilm { openFilmScore(filmId: film, gameId: game.id, created: game) }
            }
            .environmentObject(data)
        }
        .accessibilityIdentifier("session.media")
    }

    // MARK: Recording

    private var recording: some View {
        HStack(spacing: 12) {
            Image(systemName: "video.fill").font(.title2).foregroundStyle(Color.accentColor)
            VStack(alignment: .leading, spacing: 2) {
                Text(tr("Record the game", "录下比赛")).font(.headline)
                Text(tr("Record from the iPhone or iPad: open this session's Media tab there and tap Record — on the gimbal or held. The film reaches this Mac through iCloud Photos.",
                        "在 iPhone 或 iPad 上录像：在那里打开这节课的“媒体”，点“录像”——装在云台上或手持。录像通过 iCloud 照片传到这台 Mac。"))
                    .font(.callout).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 10).fill(Color.secondary.opacity(0.06)))
    }

    // MARK: Game film

    private var filmSection: some View {
        let plays = GameAngles.plays(films)
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(tr("Game film", "比赛录像")).font(.title3)
                Spacer()
                if !plays.isEmpty {
                    Button(tr("Session highlights", "本节集锦")) {
                        highlightRequest = HighlightRequest(player: nil)
                    }.buttonStyle(.borderedProminent)
                }
            }
            PrepareClips(items: FilmEvidence.sessionClips(films))
            ForEach(films) { film in
                Button { openWindow(id: FilmWindow.id, value: FilmWindowTarget(film: film.id)) } label: {
                    HStack(spacing: 14) {
                        VaultThumb(entry: film.media.parts?.first?.media ?? film.media, side: 124).frame(width: 124, height: 70).clipped()
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                        VStack(alignment: .leading, spacing: 5) {
                            Text(film.title).font(.headline).lineLimit(2)
                            let date = film.game?.start ?? film.createdAt
                            Text(date.formatted(date: .omitted, time: .standard) + " · " + FilmStudy.length(film.duration))
                                .monospacedDigit().foregroundStyle(.secondary)
                        }
                        Spacer()
                        Label(tr("Cut clips", "剪片段"), systemImage: "scissors").foregroundStyle(Color.accentColor)
                    }.padding(10).background(.secondary.opacity(0.06), in: RoundedRectangle(cornerRadius: 10))
                    .contentShape(Rectangle())
                }.buttonStyle(.plain)
            }
        }
    }

    private func openReel(_ id: UUID?) {
        if let id { FilmDeskRouting.openReel(id, data: data, openWindow: openWindow) }
    }

    // MARK: Score from film

    @ViewBuilder
    private var filmScoring: some View {
        let scored = session.games.filter { $0.film != nil }
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(tr("Score from Film", "从录像记分")).font(.title3)
                Spacer()
                Button(tr("Score a Game from Film…", "从录像记一场比赛…")) { scoreRequest = ScoreRequest(game: nil) }
                    .controlSize(.small)
                    .accessibilityIdentifier("media.filmScore")
            }
            ForEach(scored) { g in
                HStack {
                    Image(systemName: "sportscourt.fill").foregroundStyle(.orange)
                    Text(tr("Game \(g.gameNumber)", "第 \(g.gameNumber) 场")).font(.headline)
                    Text(g.teams.map { "\(GameTeam.localizedColorName($0.name)) \(g.score(for: $0.id))" }.joined(separator: " – "))
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button(tr("Add recordings…", "添加录像…")) {
                        scoreRequest = ScoreRequest(game: g.id)
                    }
                    .accessibilityIdentifier("media.filmScore.addRecordings")
                    Button(g.status == .completed ? tr("Edit score", "修改记分") : tr("Continue scoring", "继续记分")) {
                        if let f = g.film { openFilmScore(filmId: f.filmId, gameId: g.id) }
                    }
                    .accessibilityIdentifier("media.filmScore.continue")
                }
                .padding(10)
                .background(RoundedRectangle(cornerRadius: 10).fill(Color.secondary.opacity(0.06)))
            }
        }
    }

    /// Opens the game window on the film; a game not yet set up for this
    /// film starts on it (its lineups now = the film's first second).
    private func openFilmScore(filmId: UUID, gameId: UUID, created: SessionGame? = nil) {
        guard let film = data.studyFilm(filmId),
              let game = created ?? data.sessionEvents.first(where: { $0.id == session.id })?.games.first(where: { $0.id == gameId })
        else { return }
        if game.film?.filmId != filmId {
            guard let begun = data.gameForScoring(game, on: film) else { return }
            data.updateSessionGame(inSessionId: session.id, game: begun)
        }
        openWindow(value: MacRoute.filmScore(session: session.id, game: gameId, film: filmId))
    }

    // MARK: By athlete

    private func athletes(_ rows: [(student: Student, media: [VaultPhoto], plays: [GamePlay])]) -> some View {
        let index = HighlightIndex(films: films, games: session.games)
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(tr("By Athlete", "按学员")).font(.title3)
                Spacer()
                if !selection.isEmpty {
                    Text(tr("\(selection.count) selected", "已选 \(selection.count) 项")).foregroundStyle(.secondary).monospacedDigit()
                    Button(tr("Remove…", "移出…"), role: .destructive) { confirming = true }
                        .keyboardShortcut(.delete, modifiers: [])
                        .accessibilityIdentifier("media.remove")
                    Button(tr("Deselect", "取消选择")) { selection = [] }
                }
                if selecting {
                    Button(tr("Select All", "全选")) {
                        var all = Set<MediaPick>()
                        for row in rows {
                            for e in row.media { all.insert(.vault(student: row.student.id, entry: e.id)) }
                            for p in row.plays { all.insert(.highlight(session: session.id, key: p.key)) }
                        }
                        selection = all
                    }
                }
                Button(selecting ? tr("Done", "完成") : tr("Select", "选择")) {
                    selection = []
                    selecting.toggle()
                }
            }
            .controlSize(.small)
            ForEach(rows, id: \.student.id) { row in
                let expanded = expandedPlayers.contains(row.student.id)
                HStack {
                    Button {
                        expandedPlayers.formSymmetricDifference([row.student.id])
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: expanded ? "chevron.down" : "chevron.right")
                                .font(.caption.bold()).foregroundStyle(.secondary).frame(width: 12)
                            AthleteAvatar(student: row.student, size: 32)
                            Text(row.student.primaryDisplayName).font(.headline)
                            Text(countLine(row.media.count, row.plays.count)).foregroundStyle(.secondary)
                            Spacer()
                        }.contentShape(Rectangle())
                    }.buttonStyle(.plain)
                    if !row.plays.isEmpty {
                        Button {
                            highlightRequest = HighlightRequest(player: row.student)
                        } label: { Label(tr("Player reel", "球员集锦"), systemImage: "play.fill") }
                    }
                }.padding(.vertical, 4)
                if expanded {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 164), spacing: 10, alignment: .topLeading)], spacing: 14) {
                        ForEach(row.plays) { play in highlightTile(play, player: row.student.id, index: index) }
                        ForEach(row.media) { entry in mediaTile(row.student, entry) }
                    }.padding(.bottom, 8)
                }
                Divider()
            }
        }
    }

    private func countLine(_ media: Int, _ plays: Int) -> String {
        var parts: [String] = []
        if plays > 0 { parts.append(tr(plays == 1 ? "1 highlight" : "\(plays) highlights", "\(plays) 个精彩片段")) }
        if media > 0 { parts.append(MediaRemoval.count(media, of: .media, chinese: zh)) }
        return parts.joined(separator: " · ")
    }

    private func mediaTile(_ student: Student, _ entry: VaultPhoto) -> some View {
        let pick = MediaPick.vault(student: student.id, entry: entry.id)
        return VaultThumb(entry: entry, side: 96)
            .overlay(selectionMark(pick))
            .contentShape(Rectangle())
            .onTapGesture { activate(pick) { opened = Opened(student: student.id, entry: entry) } }
            .contextMenu { tileMenu(pick, open: { opened = Opened(student: student.id, entry: entry) }) }
            .accessibilityIdentifier("media.athlete.photo")
    }

    private func highlightTile(_ play: GamePlay, player: UUID, index: HighlightIndex) -> some View {
        let pick = MediaPick.highlight(session: session.id, key: play.key)
        let film = data.studyFilm(play.chosen.filmId)
        let title = index.title(play.chosen.cut, chinese: zh, name: data.shortName)
        let open = { if let film { openWindow(id: FilmWindow.id, value: FilmWindowTarget(film: film.id, cut: play.chosen.cut.id)) } }
        return VStack(alignment: .leading, spacing: 5) {
            ZStack {
                HighlightPicture(play: play).id(play.chosen).frame(width: 164, height: 92).clipped()
                Image(systemName: "play.circle.fill").font(.title).foregroundStyle(.white).shadow(radius: 3)
            }.frame(width: 164, height: 92).background(.black).clipShape(RoundedRectangle(cornerRadius: 8))
            HighlightBadges(kinds: index.kinds(play, player: player))
            Text(title).font(.caption.weight(.semibold)).lineLimit(2, reservesSpace: true).help(title)
            Text(FilmStudy.label(play.chosen.cut.start) + " – " + FilmStudy.label(play.chosen.cut.end))
                .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
        }.frame(width: 164, alignment: .leading)
        .overlay(selectionMark(pick))
        .contentShape(Rectangle())
        .onTapGesture { activate(pick, open: open) }
        .overlay(alignment: .topTrailing) {
            if !selecting {
                Menu { tileMenu(pick, open: open) } label: {
                    Image(systemName: "ellipsis").foregroundStyle(.white).frame(width: 26, height: 24)
                        .background(.black.opacity(0.7), in: Capsule())
                }.menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize().padding(4)
                .accessibilityLabel(tr("Clip options", "片段选项"))
            }
        }
        .contextMenu { tileMenu(pick, open: open) }
        .accessibilityIdentifier("media.athlete.highlight")
    }

    private func selectionMark(_ pick: MediaPick) -> some View {
        let on = selection.contains(pick)
        return RoundedRectangle(cornerRadius: 8)
            .strokeBorder(on ? Color.accentColor : .clear, lineWidth: 3)
            .overlay(alignment: .topTrailing) {
                if on {
                    Image(systemName: "checkmark.circle.fill").symbolRenderingMode(.palette)
                        .foregroundStyle(.white, Color.accentColor).padding(4)
                }
            }
    }

    @ViewBuilder
    private func tileMenu(_ pick: MediaPick, open: @escaping () -> Void) -> some View {
        Button(pick.isHighlight ? tr("Trim and edit", "修剪和编辑") : tr("Open", "打开"), action: open)
        Divider()
        Button(selection.contains(pick) && selection.count > 1
               ? tr("Remove \(selection.count)…", "移出 \(selection.count) 项…")
               : tr("Remove…", "移出…"), role: .destructive) {
            if !selection.contains(pick) { selection = [pick] }
            confirming = true
        }
    }

    private func activate(_ pick: MediaPick, open: () -> Void) {
        guard selecting || NSEvent.modifierFlags.contains(.command) else { open(); return }
        selecting = true
        selection.formSymmetricDifference([pick])
    }

    // MARK: The session's photos and clips

    private var sessionSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(tr("Session Photos and Videos", "课堂照片和视频")).font(.title3)
                Spacer()
                Button(tr("File Photos to Athletes…", "把照片加给学员…"), action: filePhotos)
                    .controlSize(.small)
                    .accessibilityIdentifier("media.file")
            }
            ClipsList(owner: .session(session.id), canEdit: true)
        }
    }

    // MARK: Removing

    private func statCount(_ picks: Set<MediaPick>) -> Int {
        let keys = Set(picks.compactMap { p -> String? in if case .highlight(_, let k) = p { return k } else { return nil } })
        return keys.isEmpty ? 0 : data.highlightStats(keys: keys, session: session.id).count
    }

    private func remove(alsoStats: Bool) {
        let what = MediaRemoval.describe(selection, chinese: zh)
        let undo = data.remove(selection, alsoStats: alsoStats)
        data.registerMediaUndo(undo, undoManager: undoManager, name: zh ? "移出\(what)" : "Remove \(what)")
        selection = []
    }
}
