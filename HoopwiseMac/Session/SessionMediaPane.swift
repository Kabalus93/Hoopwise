import SwiftUI

// THE SESSION'S MEDIA ON THE MAC (18 Dec 2026, Luther: "change the Note tab …
// into Media tab … a complete one stop tab for media"). The Notes tab became
// Media; the notes and reminders are a card at the foot of the Plan. In his
// order: recording (the iPhone or iPad films — the Mac says how), the game
// film, each athlete's photos, videos and highlights from this session, then
// the session's own photos and clips. Click selects, ⌘-click adds; Remove (⌫)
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
                recording
                if let first = films.first { filmSection(first) }
                if !rows.isEmpty { athletes(rows) }
                sessionSection
            }
            .padding(24)
            .frame(maxWidth: 980, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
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
                 : tr("The film stays in Photos. The stats stay unless you choose to delete them — that changes the score and the players' numbers. Edit ▸ Undo puts it all back.",
                      "录像仍在“照片”中。数据默认保留；删除数据会改变比分和球员数据。编辑 ▸ 撤销可全部放回。"))
        }
        .sheet(item: $opened) { o in VaultItemPage(studentId: o.student, entry: o.entry).environmentObject(data) }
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

    private func filmSection(_ first: StudyFilm) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(tr("Game Film", "比赛录像")).font(.title3)
            Button {
                openWindow(id: FilmWindow.id, value: FilmWindowTarget(film: first.id))
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: films.count > 1 ? "video.badge.plus" : "film.fill").foregroundStyle(.orange)
                    Text(films.count > 1
                         ? tr("\(films.count) angles · \(GameAngles.plays(films).count) highlights", "\(films.count) 个角度 · \(GameAngles.plays(films).count) 个精彩片段")
                         : tr("\(FilmStudy.length(first.duration)) · \(GameAngles.plays(films).count) highlights", "\(FilmStudy.length(first.duration)) · \(GameAngles.plays(films).count) 个精彩片段"))
                    Spacer()
                    Text(tr("Open", "打开")).foregroundStyle(Color.accentColor)
                }
                .padding(12)
                .background(RoundedRectangle(cornerRadius: 10).fill(Color.secondary.opacity(0.06)))
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
    }

    // MARK: By athlete

    private func athletes(_ rows: [(student: Student, media: [VaultPhoto], plays: [GamePlay])]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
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
                Button(tr("Select All", "全选")) {
                    var all = Set<MediaPick>()
                    for row in rows {
                        for e in row.media { all.insert(.vault(student: row.student.id, entry: e.id)) }
                        for p in row.plays { all.insert(.highlight(session: session.id, key: p.key)) }
                    }
                    selection = all
                }
            }
            .controlSize(.small)
            ForEach(rows, id: \.student.id) { row in
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 8) {
                        AthleteAvatar(student: row.student, size: 26)
                        Text(row.student.primaryDisplayName).font(.headline)
                        Text(countLine(row.media.count, row.plays.count)).foregroundStyle(.secondary)
                    }
                    ScrollView(.horizontal) {
                        HStack(spacing: 8) {
                            ForEach(row.plays) { play in highlightTile(play) }
                            ForEach(row.media) { entry in mediaTile(row.student, entry) }
                        }
                        .padding(.vertical, 2)
                    }
                }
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
            .onTapGesture(count: 2) { opened = Opened(student: student.id, entry: entry) }
            .onTapGesture { click(pick) }
            .contextMenu { tileMenu(pick, open: { opened = Opened(student: student.id, entry: entry) }) }
            .accessibilityIdentifier("media.athlete.photo")
    }

    private func highlightTile(_ play: GamePlay) -> some View {
        let pick = MediaPick.highlight(session: session.id, key: play.key)
        let film = films.first { $0.id == play.chosen.filmId } ?? films.first
        let title = film.map { GameHighlights.title(of: play.chosen.cut, in: $0, games: data.games(of: $0), chinese: zh, name: data.shortName) } ?? ""
        let open = { if let film { openWindow(id: FilmWindow.id, value: FilmWindowTarget(film: film.id, cut: play.chosen.cut.id)) } }
        return VStack(alignment: .leading, spacing: 4) {
            Image(systemName: "play.fill").font(.caption.weight(.bold))
            Spacer(minLength: 0)
            Text(title).font(.caption.weight(.semibold)).lineLimit(3)
        }
        .foregroundStyle(.white)
        .padding(8)
        .frame(width: 120, height: 96, alignment: .topLeading)
        .background(RoundedRectangle(cornerRadius: 8).fill(Color.orange.gradient))
        .overlay(selectionMark(pick))
        .contentShape(Rectangle())
        .onTapGesture(count: 2) { open() }
        .onTapGesture { click(pick) }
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
        Button(tr("Open", "打开"), action: open)
        Divider()
        Button(selection.contains(pick) && selection.count > 1
               ? tr("Remove \(selection.count)…", "移出 \(selection.count) 项…")
               : tr("Remove…", "移出…"), role: .destructive) {
            if !selection.contains(pick) { selection = [pick] }
            confirming = true
        }
    }

    private func click(_ pick: MediaPick) {
        if NSEvent.modifierFlags.contains(.command) {
            if selection.contains(pick) { selection.remove(pick) } else { selection.insert(pick) }
        } else {
            selection = selection == [pick] ? [] : [pick]
        }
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
