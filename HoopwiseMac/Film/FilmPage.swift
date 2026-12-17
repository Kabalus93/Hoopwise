import SwiftUI
import SwiftData
import PhotosUI
import UniformTypeIdentifiers

// FILM (SPEC.md §4.12; LEDGER FLM-001…013, STU-001…009): shelves — CONTINUE
// EDITING (reels; New Reel), FILMS (frame, title, kind, length, clips cut;
// double-click opens the cutting window), PLAYERS STUDIED (→ their page in
// place), RECENTLY FILED — beside WHERE YOUR CLIPS LIVE (athletes, plays,
// drills with clips). Import from Photos or Files (named in Photos, never
// copied). Films and reels open in windows of their own.

struct FilmPage: View {
    @EnvironmentObject private var data: DataManager
    @Environment(\.openWindow) private var openWindow
    @Environment(\.undoManager) private var undoManager
    let model: WindowModel
    @SceneStorage("film.player") private var playerRaw = ""
    @State private var picked: [PhotosPickerItem] = []
    @State private var pickerShown = false
    @State private var importing = false
    @State private var addingPlayer = false
    @State private var deletingFilm: StudyFilm?
    @State private var sheetDrill: UUID?
    @State private var sheetPlay: SessionPlayRef?

    private var zh: Bool { LocalizationManager.shared.currentLanguage == .chinese }
    private var openPlayer: UUID? { UUID(uuidString: playerRaw).flatMap { id in data.studyPlayers.contains { $0.id == id } ? id : nil } }

    var body: some View {
        Group {
            if let id = openPlayer {
                StudyPlayerPage(playerId: id, onDeleted: { playerRaw = "" }).id(id)
            } else {
                library
            }
        }
        .takingOpen(model) { route in
            switch route {
            case .studyPlayer(let id): playerRaw = id.uuidString; return true
            case .film(let id):
                if FilmDeskRouting.opensDesk {
                    openWindow(id: FilmWindow.id, value: FilmWindowTarget(film: id))
                } else if let session = data.studyFilm(id)?.game?.sessionId {
                    openWindow(id: GameFilmWindow.id, value: GameFilmTarget(session: session, film: id))
                } else if FilmDeskRouting.opensDesk {
                    openWindow(id: FilmWindow.id, value: FilmWindowTarget(film: id))
                } else {
                    openWindow(id: FilmCutWindow.id, value: FilmCutTarget(film: id, cut: nil))
                }
                return true
            case .reel(let id): openWindow(id: ReelEditorWindow.id, value: ReelTarget(reel: id)); return true
            default: return false
            }
        }
        .navigationTitle(openPlayer.flatMap { id in data.studyPlayers.first { $0.id == id }?.name } ?? tr("Film", "录像"))
        .toolbar {
            ToolbarItem(placement: .navigation) {
                if openPlayer != nil {
                    Button { playerRaw = "" } label: { Label(tr("Film", "录像"), systemImage: "chevron.left") }
                        .accessibilityIdentifier("film.back")
                }
            }
            ToolbarItem(placement: .primaryAction) {
                Menu {
                    Button(tr("From Photos…", "从照片…")) { pickerShown = true }
                    Button(tr("From Files…", "从文件…")) { importing = true }
                } label: { Label(tr("Import Film", "导入录像"), systemImage: "plus") }
                .help(tr("Import a film from Photos or Files", "从照片或文件导入录像"))
                .accessibilityIdentifier("film.import")
            }
            ToolbarItem(placement: .primaryAction) {
                Button { newReel() } label: { Label(tr("New Reel", "新剪辑"), systemImage: "film.stack") }
                    .help(tr("New Reel", "新剪辑"))
                    .accessibilityIdentifier("reel.new")
            }
        }
        .photosPicker(isPresented: $pickerShown, selection: $picked, matching: .videos, photoLibrary: .shared())
        .onChange(of: picked) { _, items in
            let ids = items.compactMap(\.itemIdentifier)
            picked = []
            add(ids)
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.movie], allowsMultipleSelection: true) { result in
            guard case .success(let urls) = result else { return }
            Task {
                let scoped = urls.map { ($0, $0.startAccessingSecurityScopedResource()) }
                let ids = await VaultFileImport.importIntoPhotos(urls)
                for (url, on) in scoped where on { url.stopAccessingSecurityScopedResource() }
                add(ids)
            }
        }
        .task { await debugOpen() }
        .sheet(isPresented: $addingPlayer) { StudyPlayerForm(player: nil) { playerRaw = $0.uuidString } }
        .sheet(item: Binding(get: { sheetDrill.map(IDBox.init) }, set: { sheetDrill = $0?.id })) { box in
            VStack(spacing: 0) {
                DrillPage(drillId: box.id)
                Divider()
                HStack { Spacer(); Button(tr("Done", "完成")) { sheetDrill = nil }.keyboardShortcut(.defaultAction) }.padding(12)
            }
            .frame(width: 820, height: 720)
        }
        .sheet(item: Binding(get: { sheetPlay.map(RefBox.init) }, set: { sheetPlay = $0?.ref })) { box in
            PlaySheetHost(ref: box.ref) { sheetPlay = nil }
        }
        .confirmationDialog(tr("Remove this film from Film?", "从录像中移除这段录像？"),
                            isPresented: Binding(get: { deletingFilm != nil }, set: { if !$0 { deletingFilm = nil } }),
                            titleVisibility: .visible, presenting: deletingFilm) { film in
            Button(tr("Remove", "移除"), role: .destructive) { data.deleteFilm(film.id) }
        } message: { _ in
            Text(tr("Its clips go too; the footage stays in Photos, and clips already filed keep their place.",
                    "它的片段一起移除；视频仍留在照片中，已归档的片段保留。"))
        }
    }

    private func debugOpen() async {
        #if DEBUG && HOOPWISE_MACDEV
        await MacFilmDemo.apply(data: data)
        await MacGameFilmDemo.apply(data: data)
        // HOOPWISE_MAC_FILM_OPEN=cut|desk|reel|player opens the demo's film, reel or player (once).
        guard !MacFilmDemo.opened, ProcessInfo.processInfo.environment["HOOPWISE_MAC_FILM_OPEN"] != nil else { return }
        MacFilmDemo.opened = true
        try? await Task.sleep(for: .seconds(1.5))   // after the scene's restored state
        switch ProcessInfo.processInfo.environment["HOOPWISE_MAC_FILM_OPEN"] {
        case "cut": openWindow(id: FilmCutWindow.id, value: FilmCutTarget(film: MacFilmDemo.filmId, cut: data.studyFilm(MacFilmDemo.filmId)?.cutsInOrder.first?.id))
        case "gamedesk": openWindow(id: FilmWindow.id, value: FilmWindowTarget(film: MacGameFilmDemo.gimbalId))
        case "desk": openWindow(id: FilmWindow.id, value: FilmWindowTarget(film: MacFilmDemo.filmId, reel: MacFilmDemo.reelId))
        case "reel": openWindow(id: ReelEditorWindow.id, value: ReelTarget(reel: MacFilmDemo.reelId))
        case "player": playerRaw = MacFilmDemo.playerId.uuidString
        default: break
        }
        #endif
    }

    private struct IDBox: Identifiable { let id: UUID }
    private struct RefBox: Identifiable { let ref: SessionPlayRef; var id: String { ref.key } }

    // MARK: - Library

    private var library: some View {
        let films = data.studyFilms
        return GeometryReader { geo in
            ScrollView {
                HStack(alignment: .top, spacing: 24) {
                    VStack(alignment: .leading, spacing: 26) {
                        Text(tr("Cut film, draw on it, send it to an athlete, a play, a drill or a player you study.",
                                "剪辑录像、在画面上标注，再发送给学员、战术、训练或你研究的球员。")).foregroundStyle(.secondary)
                        reels
                        filmsShelf(films)
                        players
                        recent(films)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    if geo.size.width >= 1000 {
                        places.frame(width: 300)
                    }
                }
                .padding(22)
            }
        }
        .accessibilityIdentifier("film.library")
    }

    private func header(_ title: String) -> some View {
        Text(title).font(.mac(.title3))
    }

    private var reels: some View {
        let list = data.studyReels.sorted { $0.createdAt > $1.createdAt }
        return VStack(alignment: .leading, spacing: 10) {
            header(tr("Continue Editing", "继续编辑"))
            if list.isEmpty {
                Text(tr("A reel puts clips end to end — from one film or several — to freeze, draw on, talk over and send.",
                        "剪辑把多个片段（也可以来自不同录像）连在一起，可以定格、标注、配旁白，再发送出去。")).foregroundStyle(.secondary)
            } else {
                ScrollView(.horizontal) {
                    HStack(spacing: 14) {
                        ForEach(list) { reel in
                            Button { openWindow(id: ReelEditorWindow.id, value: ReelTarget(reel: reel.id)) } label: { ReelTile(reel: reel) }
                                .buttonStyle(.plain)
                                .contextMenu {
                                    Button(tr("Open", "打开")) { openWindow(id: ReelEditorWindow.id, value: ReelTarget(reel: reel.id)) }
                                    Button(tr("Delete Reel", "删除剪辑"), role: .destructive) { deleteReel(reel) }
                                }
                                .accessibilityIdentifier("reel.card")
                        }
                    }
                    .padding(.bottom, 4)
                }
            }
        }
    }

    @ViewBuilder
    private func filmsShelf(_ films: [StudyFilm]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            header(tr("Films", "录像"))
            if films.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    Text(tr("Import a film from Photos — a game, a practice, a screen recording of a player, a reference clip. It stays in Photos and reaches your other devices through iCloud Photos. Open it to cut clips and file each one under a play, an athlete, a drill or a player you study.",
                            "从“照片”导入一段录像：比赛、训练、球员录屏或参考片段。录像留在“照片”里，通过 iCloud 照片在你的其他设备上也能看到。打开它就能剪出片段，并归到战术、学员、训练或你研究的球员下面。"))
                        .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    Button(tr("Import Film…", "导入录像…")) { pickerShown = true }
                        .buttonStyle(.borderedProminent)
                        .accessibilityIdentifier("film.import.empty")
                }
            } else {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 210), spacing: 16, alignment: .top)], spacing: 16) {
                    ForEach(films) { film in
                        FilmTile(film: film)
                            .onTapGesture(count: 2) { openCut(film) }
                            .onTapGesture { openCut(film) }
                            .contextMenu {
                                Button(tr("Cut Clips", "剪辑片段")) { openCut(film) }
                                Button(tr("Remove from Film…", "从录像中移除…"), role: .destructive) { deletingFilm = film }
                            }
                            .accessibilityIdentifier("film.card")
                    }
                }
            }
        }
    }

    private var players: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                header(tr("Players Studied", "研究的球员"))
                Spacer()
                Button(tr("Add a Player…", "添加球员…")) { addingPlayer = true }.accessibilityIdentifier("study.new")
            }
            let list = data.studyPlayers
            if list.isEmpty {
                Text(tr("Somebody you watch and learn from: their jump shot, their footwork — clips and what you take from them.",
                        "你观察和学习的球员：投篮、步伐——片段和你的心得。")).foregroundStyle(.secondary)
            } else {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 230), spacing: 12, alignment: .top)], spacing: 12) {
                    ForEach(list) { p in
                        Button { playerRaw = p.id.uuidString } label: { StudyPlayerTile(player: p) }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("study.row")
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func recent(_ films: [StudyFilm]) -> some View {
        let recent = FilmStudy.recent(films)
        if !recent.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                header(tr("Recently Filed", "最近归档"))
                ForEach(recent, id: \.cut.id) { item in
                    Button { openWindow(id: FilmCutWindow.id, value: FilmCutTarget(film: item.film.id, cut: item.cut.id)) } label: {
                        HStack(spacing: 10) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(item.cut.trimmedName ?? FilmStudy.label(item.cut.start)).lineLimit(1)
                                Text(item.film.title + " · " + FilmStudy.label(item.cut.start) + "–" + FilmStudy.label(item.cut.end))
                                    .font(.caption).foregroundStyle(.secondary).lineLimit(1)
                            }
                            Spacer()
                            ForEach(item.cut.tags.prefix(3)) { FilmTagChip(tag: $0, compact: true) }
                        }
                        .padding(.vertical, 4).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("film.recent")
                    Divider()
                }
            }
        }
    }

    // MARK: - Where your clips live

    private var places: some View {
        let films = data.studyFilms
        let athleteCounts = FilmStudy.counts(of: .athlete, in: films)
        let athletes = data.students.filter { athleteCounts[$0.id.uuidString] != nil }
        let playCounts = FilmStudy.counts(of: .play, in: films)
        let drills = data.drills.filter { !$0.clips.isEmpty }
        return VStack(alignment: .leading, spacing: 14) {
            header(tr("Where Your Clips Live", "片段归档在哪里"))
            group(tr("Athletes", "学员"), empty: tr("Clips filed under an athlete are copied into their media.", "归到学员的片段会复制到其媒体中。")) {
                ForEach(athletes) { s in
                    Button { openWindow(value: MacRoute.athlete(s.id)) } label: {
                        placeRow(s.primaryDisplayName, count: athleteCounts[s.id.uuidString] ?? 0)
                    }
                    .buttonStyle(.plain)
                }
            }
            group(tr("Plays", "战术"), empty: tr("Clips filed under a play appear as its game footage.", "归到战术的片段会出现在其比赛录像中。")) {
                ForEach(playCounts.keys.sorted(), id: \.self) { key in
                    Button { sheetPlay = SessionPlayRef(key: key, name: "") } label: {
                        placeRow(playName(key), count: playCounts[key] ?? 0)
                    }
                    .buttonStyle(.plain)
                }
            }
            group(tr("Drills", "训练"), empty: tr("Clips filed under a drill appear on its page.", "归到训练的片段会出现在其页面上。")) {
                ForEach(drills) { d in
                    Button { sheetDrill = d.id } label: { placeRow(d.localizedName, count: d.clips.count) }
                        .buttonStyle(.plain)
                }
            }
        }
        .padding(14)
        .background(Color.secondary.opacity(0.06), in: RoundedRectangle(cornerRadius: 12))
        .accessibilityIdentifier("film.places")
    }

    @Query private var plays: [JournalPlay]

    private func playName(_ key: String) -> String {
        plays.first { $0.planRef.key == key }?.name ?? tr("A play since deleted", "已删除的战术")
    }

    private func group<C: View>(_ title: String, empty: String, @ViewBuilder rows: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.headline)
            rows()
            Text(empty).font(.caption).foregroundStyle(.tertiary)
        }
    }

    private func placeRow(_ title: String, count: Int) -> some View {
        HStack {
            Text(title).lineLimit(1)
            Spacer()
            Text(tr(plural(count, "clip"), "\(count) 个片段")).font(.caption).foregroundStyle(.secondary)
        }
        .padding(.vertical, 2)
        .contentShape(Rectangle())
    }

    // MARK: - Actions

    private func openCut(_ film: StudyFilm) {
        // A game camera's film opens with every angle of its game.
        if FilmDeskRouting.opensDesk {
            openWindow(id: FilmWindow.id, value: FilmWindowTarget(film: film.id))
        } else if let session = film.game?.sessionId {
            openWindow(id: GameFilmWindow.id, value: GameFilmTarget(session: session, film: film.id))
        } else if FilmDeskRouting.opensDesk {
            openWindow(id: FilmWindow.id, value: FilmWindowTarget(film: film.id))
        } else {
            openWindow(id: FilmCutWindow.id, value: FilmCutTarget(film: film.id))
        }
    }

    private func add(_ localIds: [String]) {
        guard !localIds.isEmpty else { return }
        let entries = PhotoVault.entries(localIds: localIds)
        for entry in entries where !data.studyFilms.contains(where: { $0.media.localId == entry.localId }) {
            let shot = PhotoVault.assets(for: [entry]).first?.asset.creationDate
            data.addFilm(StudyFilm(media: entry, title: FilmStudy.defaultTitle(kind: .game, shot: shot, chinese: zh)))
        }
    }

    private func newReel() {
        let reel = StudyReel(title: Reels.defaultTitle(chinese: zh, count: data.studyReels.count))
        data.addReel(reel)
        let id = reel.id
        undoManager?.registerUndo(withTarget: data) { dm in dm.deleteReel(id) }
        undoManager?.setActionName(tr("New Reel", "新剪辑"))
        openWindow(id: ReelEditorWindow.id, value: ReelTarget(reel: reel.id))
    }

    private func deleteReel(_ reel: StudyReel) {
        let before = reel
        data.deleteReel(reel.id)
        undoManager?.registerUndo(withTarget: data) { dm in dm.addReel(before) }
        undoManager?.setActionName(tr("Delete Reel", "删除剪辑"))
    }
}

// MARK: - Tiles

struct FilmTile: View {
    let film: StudyFilm
    @State private var hovering = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ZStack(alignment: .bottomTrailing) {
                VaultThumb(entry: film.media, side: 210).frame(width: 210, height: 118).clipped()
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                if film.duration > 0 {
                    Text(FilmStudy.length(film.duration)).font(.caption2.weight(.semibold)).foregroundStyle(.white)
                        .padding(3).background(.black.opacity(0.55), in: RoundedRectangle(cornerRadius: 3)).padding(5)
                }
            }
            .frame(width: 210, height: 118)
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(hovering ? Color.accentColor : .clear, lineWidth: 2))
            Text(film.title).font(.headline).lineLimit(1)
            Text(film.kind.title(chinese: LocalizationManager.shared.currentLanguage == .chinese)
                 + " · " + tr(plural(film.cuts.count, "clip"), "\(film.cuts.count) 个片段"))
                .font(.caption).foregroundStyle(.secondary)
        }
        .frame(width: 210, alignment: .leading)
        .contentShape(Rectangle())
        .onHover { hovering = $0 }
        .accessibilityElement(children: .combine)
    }
}

struct ReelTile: View {
    @EnvironmentObject private var data: DataManager
    let reel: StudyReel

    var body: some View {
        let length = reel.duration
        VStack(alignment: .leading, spacing: 6) {
            ZStack {
                RoundedRectangle(cornerRadius: 8).fill(Color.accentColor.opacity(0.14))
                if let first = reel.clips.first {
                    VaultThumb(entry: first.media, side: 200).frame(width: 200, height: 112).clipped()
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                } else {
                    Image(systemName: "film.stack").font(.largeTitle).foregroundStyle(Color.accentColor)
                }
            }
            .frame(width: 200, height: 112)
            Text(reel.title).font(.headline).lineLimit(1)
            Text(tr(plural(reel.clips.count, "clip"), "\(reel.clips.count) 个片段") + " · " + FilmStudy.length(length))
                .font(.caption).foregroundStyle(.secondary)
        }
        .frame(width: 200, alignment: .leading)
        .contentShape(Rectangle())
    }
}

struct StudyPlayerTile: View {
    let player: StudyPlayer

    var body: some View {
        let clips = player.aspects.reduce(0) { $0 + $1.clips.count }
        HStack(spacing: 12) {
            StudyPortrait(player: player, size: 52)
            VStack(alignment: .leading, spacing: 2) {
                Text(player.name).font(.headline).lineLimit(1)
                if !player.detail.isEmpty { Text(player.detail).font(.caption).foregroundStyle(.secondary).lineLimit(1) }
                Text(tr(plural(player.aspects.count, "aspect") + " · " + plural(clips, "clip"),
                        "\(player.aspects.count) 个方面 · \(clips) 个片段")).font(.caption).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .padding(10)
        .background(Color.secondary.opacity(0.07), in: RoundedRectangle(cornerRadius: 10))
        .contentShape(Rectangle())
    }
}

struct StudyPortrait: View {
    let player: StudyPlayer
    var size: CGFloat = 52

    var body: some View {
        ZStack {
            Circle().fill(Color.accentColor.opacity(0.18))
            if let image = PlayerStudyStore.shared.image(for: player.id) {
                Image(nsImage: image).resizable().scaledToFill()
            } else {
                Text(PlayerStudy.initials(player.name)).font(.system(size: size * 0.36, weight: .semibold)).foregroundStyle(Color.accentColor)
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
    }
}

/// A play's page in a sheet (a film's "where it lives" row).
struct PlaySheetHost: View {
    @Query private var plays: [JournalPlay]
    let ref: SessionPlayRef
    let done: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            if let play = plays.first(where: { $0.isNamed(by: ref) || $0.planRef.key == ref.key }) {
                PlayDetail(play: play)
            } else {
                ContentUnavailableView(tr("Not in the Library", "不在战术库中"), systemImage: "sportscourt")
            }
            Divider()
            HStack { Spacer(); Button(tr("Done", "完成"), action: done).keyboardShortcut(.defaultAction) }.padding(12)
        }
        .frame(width: 1000, height: 760)
    }
}
