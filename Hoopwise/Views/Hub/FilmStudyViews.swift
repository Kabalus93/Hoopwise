import SwiftUI
import SwiftData
import PhotosUI
import Photos

// FILM STUDY ON SCREEN (10 Dec 2026, Luther — Models/FilmStudy.swift). The
// home: the films to cut (tap one to start cutting), what was filed last, and
// on the right "where your clips live" — Players (the studied players, as
// Player Study built them) · Athletes · Plays · Drills. Hub → Training and,
// on the Mac, the sidebar's Film Study place open it.

private var isChinese: Bool { LocalizationManager.shared.currentLanguage == .chinese }

/// The parts of "where your clips live".
enum FilmPlaceTab: String, CaseIterable, Identifiable {
    case players, athletes, plays, drills
    var id: String { rawValue }

    var title: String {
        switch self {
        case .players: return isChinese ? "球员" : "Players"
        case .athletes: return isChinese ? "学员" : "Athletes"
        case .plays: return isChinese ? "战术" : "Plays"
        case .drills: return isChinese ? "训练" : "Drills"
        }
    }
}

struct FilmStudyScreen: View {
    @EnvironmentObject var dataManager: DataManager
    @State private var picked: [PhotosPickerItem] = []
    @State private var showingPhotos = false
    @State private var importingFiles = false
    @State private var opened: StudyFilm?
    @State private var openedReel: StudyReel?
    @State private var access = PhotoVault.hasAccess
    @State private var width: CGFloat = 0

    var body: some View {
        let films = dataManager.studyFilms
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                Text(isChinese ? "剪辑录像、在画面上标注，再发送给学员、战术、训练或你研究的球员。"
                               : "Cut film, draw on it, send it to an athlete, a play, a drill or a player you study.")
                    .font(.subheadline).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                if width >= 900 {
                    HStack(alignment: .top, spacing: 22) {
                        mainColumn(films).frame(maxWidth: .infinity, alignment: .leading)
                        FilmPlacesPanel().frame(width: 340)
                    }
                } else {
                    mainColumn(films)
                    FilmPlacesPanel()
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
            .frame(maxWidth: 1240, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .filmRoomPage()
        .navigationTitle(isChinese ? "录像研究" : "Film Study")
        .toolbar {
            ToolbarItem(placement: .primaryAction) { importButton }
        }
        .photosPicker(isPresented: $showingPhotos, selection: $picked, matching: .videos, photoLibrary: .shared())
        .onChange(of: picked) { _, items in
            let ids = items.compactMap(\.itemIdentifier)
            picked = []
            add(ids)
        }
        .vaultFileImport(isPresented: $importingFiles) { ids in add(ids) }
        .navigationDestination(item: $opened) { film in FilmCutScreen(filmId: film.id) }
        .navigationDestination(item: $openedReel) { reel in ReelScreen(reelId: reel.id) }
        .task { if !access && !films.isEmpty { access = await PhotoVault.requestAccess() } }
        #if DEBUG
        // HOOPWISE_FILM_DEMO=1 (demo store only): the newest library video as a
        // film with two cuts; =clear removes it. HOOPWISE_FILM_OPEN=1 opens it.
        .task {
            guard ScreenshotStore.isActive else { return }
            let env = ProcessInfo.processInfo.environment
            if env["HOOPWISE_REEL_EXPORT_CHECK"] == "1" { await ReelExportCheck.run(); return }
            if let demo = env["HOOPWISE_FILM_DEMO"] { await FilmStudyDemo.run(demo, dataManager: dataManager) }
            access = PhotoVault.hasAccess
            if env["HOOPWISE_FILM_OPEN"] == "1", let first = dataManager.studyFilms.first {
                try? await Task.sleep(for: .seconds(0.6))
                opened = first
            }
            if env["HOOPWISE_REEL_OPEN"] == "1", let first = dataManager.studyReels.first(where: { $0.title == FilmStudyDemo.reelTitle }) {
                try? await Task.sleep(for: .seconds(0.6))
                openedReel = first
            }
        }
        #endif
    }

    @ViewBuilder
    private var importButton: some View {
        if FilmRoom.isOn {
            Menu {
                Button { showingPhotos = true } label: {
                    Label(isChinese ? "从照片添加…" : "From Photos…", systemImage: "photo.on.rectangle")
                }
                Button { importingFiles = true } label: {
                    Label(isChinese ? "从文件添加…" : "From Files…", systemImage: "folder")
                }
            } label: {
                Label(isChinese ? "导入录像" : "Import film", systemImage: "plus")
            }
            .accessibilityIdentifier("film.import")
        } else {
            Button { showingPhotos = true } label: {
                Label(isChinese ? "导入录像" : "Import film", systemImage: "plus")
            }
            .accessibilityIdentifier("film.import")
        }
    }

    @ViewBuilder
    private func mainColumn(_ films: [StudyFilm]) -> some View {
        VStack(alignment: .leading, spacing: 22) {
            if films.isEmpty {
                VStack(alignment: .leading, spacing: 12) {
                    Label(isChinese ? "还没有录像" : "No films yet", systemImage: "film.stack")
                        .font(.title3.weight(.semibold))
                    Text(isChinese
                         ? "从“照片”导入一段录像：比赛、训练、球员录屏或参考片段。录像留在“照片”里，通过 iCloud 照片在你的其他设备上也能看到。打开它就能剪出片段，并归到战术、学员、训练或你研究的球员下面。"
                         : "Import a film from Photos — a game, a practice, a screen recording of a player, a reference clip. It stays in Photos and reaches your other devices through iCloud Photos. Open it to cut clips and file each one under a play, an athlete, a drill or a player you study.")
                        .font(.subheadline).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Button { if FilmRoom.isOn { importingFiles = false }; showingPhotos = true } label: {
                        Label(isChinese ? "导入录像" : "Import film", systemImage: "plus")
                    }
                    .buttonStyle(.borderedProminent)
                    .accessibilityIdentifier("film.import.empty")
                }
                .padding(18)
                .frame(maxWidth: .infinity, alignment: .leading)
                .filmGlass(.regular, in: .rect(cornerRadius: 22))
            } else {
                reelsSection
                sectionHeader(isChinese ? "录像 · 点一段开始剪辑" : "FILMS · TAP ONE TO START CUTTING")
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 200), spacing: 14, alignment: .top)], spacing: 16) {
                    ForEach(films) { film in
                        Button { opened = film } label: { FilmCard(film: film, access: access) }
                            .buttonStyle(.plain)
                            .accessibilityElement(children: .combine)
                            .accessibilityIdentifier("film.card")
                    }
                }
                let recent = FilmStudy.recent(films)
                if !recent.isEmpty {
                    sectionHeader(isChinese ? "最近归档" : "RECENTLY FILED")
                    VStack(spacing: 0) {
                        ForEach(recent, id: \.cut.id) { item in
                            Button { opened = item.film } label: { recentRow(item.film, item.cut) }
                                .buttonStyle(.plain)
                            if item.cut.id != recent.last?.cut.id { Divider().padding(.leading, 14) }
                        }
                    }
                    .filmGlass(.regular, in: .rect(cornerRadius: 18))
                    .accessibilityElement(children: .contain)
                    .accessibilityIdentifier("film.recent")
                }
            }
        }
    }

    /// The reels to keep editing, and a new one.
    @ViewBuilder
    private var reelsSection: some View {
        let reels = dataManager.studyReels
        HStack {
            sectionHeader(isChinese ? "继续编辑" : "CONTINUE EDITING")
            Spacer()
            Button { newReel() } label: { Label(isChinese ? "新剪辑" : "New reel", systemImage: "plus") }
                .font(.footnote.weight(.semibold))
                .accessibilityIdentifier("reel.new")
        }
        if reels.isEmpty {
            Text(isChinese ? "剪辑把多个片段（也可以来自不同录像）连在一起，可以定格、标注、配旁白，再发送出去。"
                           : "A reel puts clips end to end — from one film or several — to freeze, draw on, talk over and send.")
                .font(.footnote).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        } else {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: 12) {
                    ForEach(reels) { reel in
                        Button { openedReel = reel } label: { ReelCard(reel: reel, access: access) }
                            .buttonStyle(.plain)
                            .accessibilityElement(children: .combine)
                            .accessibilityIdentifier("reel.card")
                    }
                }
            }
        }
    }

    private func newReel() {
        let reel = StudyReel(title: Reels.defaultTitle(chinese: isChinese, count: dataManager.studyReels.count))
        dataManager.addReel(reel)
        openedReel = reel
    }

    private func sectionHeader(_ text: String) -> some View {
        Text(text).font(.caption.weight(.bold)).foregroundStyle(.secondary).tracking(0.6)
    }

    private func recentRow(_ film: StudyFilm, _ cut: FilmCut) -> some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(cut.trimmedName ?? (isChinese ? "片段" : "Clip")).font(.subheadline.weight(.semibold)).lineLimit(1)
                Text("\(film.title) · \(FilmStudy.label(cut.start))–\(FilmStudy.label(cut.end))")
                    .font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer(minLength: 8)
            if cut.tags.isEmpty {
                Text(isChinese ? "未归档" : "Not filed").font(.caption).foregroundStyle(.tertiary)
            } else {
                HStack(spacing: 4) {
                    ForEach(cut.tags.prefix(2)) { tag in FilmTagChip(tag: tag, compact: true) }
                    if cut.tags.count > 2 { Text("+\(cut.tags.count - 2)").font(.caption2.weight(.semibold)).foregroundStyle(.secondary) }
                }
            }
        }
        .padding(.horizontal, 14).padding(.vertical, 10)
        .contentShape(Rectangle())
    }

    /// Picked videos become films (a photo is not a film); one alone opens.
    private func add(_ ids: [String]) {
        guard !ids.isEmpty else { return }
        Task {
            access = await PhotoVault.requestAccess()
            let assets = PHAsset.fetchAssets(withLocalIdentifiers: ids, options: nil)
            var lengths: [String: Double] = [:]
            assets.enumerateObjects { asset, _, _ in
                if asset.mediaType == .video { lengths[asset.localIdentifier] = asset.duration }
            }
            var made: [StudyFilm] = []
            for entry in PhotoVault.entries(localIds: ids) where lengths[entry.localId] != nil {
                let film = StudyFilm(media: entry,
                                     title: FilmStudy.defaultTitle(kind: .game, shot: entry.takenAt, chinese: isChinese),
                                     kind: .game, duration: lengths[entry.localId] ?? 0)
                dataManager.addFilm(film)
                made.append(film)
            }
            if made.count == 1 { opened = made[0] }
        }
    }
}

/// A reel to keep editing: its first clip's picture, name and counts.
private struct ReelCard: View {
    let reel: StudyReel
    let access: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ZStack {
                Color(.tertiarySystemFill)
                if access, let media = reel.clips.first?.media, let asset = PhotoVault.assets(for: [media]).first?.asset {
                    VaultThumbnail(asset: asset, side: 420)
                } else {
                    Image(systemName: "film.stack").font(.title2).foregroundStyle(.tertiary)
                }
            }
            .frame(width: 220, height: 124)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(alignment: .bottomTrailing) {
                if reel.duration > 0 {
                    Text(FilmStudy.length(reel.duration)).font(.caption2.weight(.bold).monospacedDigit()).foregroundStyle(.white)
                        .padding(.horizontal, 6).padding(.vertical, 2)
                        .background(RoundedRectangle(cornerRadius: 5).fill(.black.opacity(0.62))).padding(6)
                }
            }
            Text(reel.title).font(.subheadline.weight(.semibold)).lineLimit(1)
            Text(line).font(.caption).foregroundStyle(.secondary).lineLimit(1)
        }
        .frame(width: 220, alignment: .leading)
        .contentShape(Rectangle())
        .filmRoomHover(cornerRadius: 12)
    }

    private var line: String {
        let n = reel.clips.count, d = reel.drawingCount
        if isChinese { return "\(n) 个片段 · \(d) 个标注" + (reel.voice != nil ? " · 旁白" : "") }
        return "\(n) \(n == 1 ? "clip" : "clips") · \(d) \(d == 1 ? "drawing" : "drawings")" + (reel.voice != nil ? " · voice-over" : "")
    }
}

/// A film in the list: its picture, kind, length, title and how much was cut.
private struct FilmCard: View {
    let film: StudyFilm
    let access: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            ZStack {
                Color(.tertiarySystemFill)
                if access, let asset = PhotoVault.assets(for: [film.media]).first?.asset {
                    VaultThumbnail(asset: asset, side: 420)
                } else {
                    Image(systemName: "film").font(.title2).foregroundStyle(.tertiary)
                }
            }
            .aspectRatio(16 / 9, contentMode: .fit)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(alignment: .topLeading) { badge(film.kind.title(chinese: isChinese)).padding(6) }
            .overlay(alignment: .bottomTrailing) {
                if film.duration > 0 { badge(FilmStudy.length(film.duration)).padding(6) }
            }
            Text(film.title).font(.subheadline.weight(.semibold)).lineLimit(1)
            Text(cutLine).font(.caption).foregroundStyle(.secondary).lineLimit(1)
        }
        .contentShape(Rectangle())
        .filmRoomHover(cornerRadius: 12)
    }

    private var cutLine: String {
        let n = film.cuts.count
        if n == 0 { return isChinese ? "还没剪" : "Not cut yet" }
        return isChinese ? "已剪 \(n) 个片段" : (n == 1 ? "1 clip cut" : "\(n) clips cut")
    }

    private func badge(_ text: String) -> some View {
        Text(text)
            .font(.caption2.weight(.bold).monospacedDigit())
            .foregroundStyle(.white)
            .padding(.horizontal, 6).padding(.vertical, 2)
            .background(RoundedRectangle(cornerRadius: 5).fill(.black.opacity(0.62)))
    }
}

/// A place a cut is filed under, as a small coloured chip.
struct FilmTagChip: View {
    @EnvironmentObject var dataManager: DataManager
    let tag: FilmTag
    var compact = false

    var body: some View {
        Text(compact ? name : kindWord + " · " + name)
            .font((compact ? Font.caption2 : Font.caption).weight(.semibold))
            .lineLimit(1)
            .foregroundStyle(FilmTagChip.ink(tag.kind))
            .padding(.horizontal, compact ? 7 : 10)
            .frame(height: compact ? 22 : 30)
            .background(Capsule().fill(FilmTagChip.ink(tag.kind).opacity(0.16)))
    }

    private var kindWord: String { FilmTagChip.word(tag.kind) }

    /// The place's name now (an athlete renamed shows the new name).
    private var name: String {
        switch tag.kind {
        case .athlete:
            if let id = tag.uuid, let student = dataManager.students.first(where: { $0.id == id }) { return student.primaryDisplayName }
        case .drill:
            if let id = tag.uuid, let drill = dataManager.drills.first(where: { $0.id == id }) { return drill.localizedName }
        case .study:
            if let id = tag.uuid, let player = dataManager.studyPlayer(id) {
                let aspect = tag.aspect.flatMap { player.aspect($0)?.name }
                return aspect.map { "\(player.name) · \($0)" } ?? player.name
            }
        case .play: break
        }
        return tag.label
    }

    static func word(_ kind: FilmTag.Kind) -> String {
        switch kind {
        case .play: return isChinese ? "战术" : "Play"
        case .athlete: return isChinese ? "学员" : "Athlete"
        case .drill: return isChinese ? "训练" : "Drill"
        case .study: return isChinese ? "球员" : "Player"
        }
    }

    static func ink(_ kind: FilmTag.Kind) -> Color {
        switch kind {
        case .play: return .blue
        case .athlete: return .green
        case .drill: return .orange
        case .study: return .gray
        }
    }
}

/// Where the clips live: the studied players, the athletes, the plays and the
/// drills that have footage.
private struct FilmPlacesPanel: View {
    @EnvironmentObject var dataManager: DataManager
    @AppStorage("film.places.tab") private var tabRaw = FilmPlaceTab.plays.rawValue
    @State private var creatingPlayer = false
    @State private var playsWithFootage: [(play: JournalPlay, count: Int)] = []

    private var tab: FilmPlaceTab { FilmPlaceTab(rawValue: tabRaw) ?? .plays }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(isChinese ? "片段归在哪里" : "WHERE YOUR CLIPS LIVE")
                .font(.caption.weight(.bold)).foregroundStyle(.secondary).tracking(0.6)
            Picker("", selection: $tabRaw) {
                ForEach(FilmPlaceTab.allCases) { Text($0.title).tag($0.rawValue) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .accessibilityIdentifier("film.places.tab")
            switch tab {
            case .players: players
            case .athletes: athletes
            case .plays: plays
            case .drills: drills
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .filmGlass(.regular, in: .rect(cornerRadius: 22))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("film.places")
        .sheet(isPresented: $creatingPlayer) { StudyPlayerForm(playerId: nil).environmentObject(dataManager) }
        .task(id: PlayFootageStore.shared.records.count) { loadPlays() }
    }

    // MARK: The four lists

    @ViewBuilder
    private var players: some View {
        let list = dataManager.studyPlayers
        if list.isEmpty {
            empty(isChinese ? "还没有研究的球员。添加一位你欣赏的球员，按技术分类整理他们的片段。"
                            : "No players yet. Add a player you admire and file their clips by aspect of the game.")
        }
        ForEach(list) { player in
            NavigationLink(destination: StudyPlayerPage(playerId: player.id)) {
                row(icon: AnyView(StudyPortrait(playerId: player.id, name: player.name, size: 34)),
                    title: player.name, detail: clipWord(player.clipCount) + aspectLine(player))
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("film.places.player")
        }
        Button { creatingPlayer = true } label: {
            Label(isChinese ? "添加球员" : "Add a player", systemImage: "plus").font(.subheadline.weight(.semibold))
        }
        .buttonStyle(.plain)
        .foregroundStyle(Color.accentColor)
        .padding(.top, 4)
        .accessibilityIdentifier("study.new")
    }

    @ViewBuilder
    private var athletes: some View {
        let counts = FilmStudy.counts(of: .athlete, in: dataManager.studyFilms)
        let list = dataManager.students.filter { counts[$0.id.uuidString] != nil }
            .sorted { $0.primaryDisplayName.localizedStandardCompare($1.primaryDisplayName) == .orderedAscending }
        if list.isEmpty {
            empty(isChinese ? "剪辑时给片段标上学员，片段会存进他们的媒体库。"
                            : "Tag a clip with an athlete while cutting and it goes into their media.")
        }
        ForEach(list) { student in
            NavigationLink(destination: StudentDetailView(student: student)) {
                row(icon: AnyView(StudentAvatarView(student: student, size: 34)),
                    title: student.primaryDisplayName, detail: clipWord(counts[student.id.uuidString] ?? 0))
            }
            .buttonStyle(.plain)
        }
    }

    @ViewBuilder
    private var plays: some View {
        if playsWithFootage.isEmpty {
            empty(isChinese ? "剪辑时给片段标上战术，片段会出现在战术页面的比赛录像里。"
                            : "Tag a clip with a play while cutting and it shows in the play's game footage.")
        }
        ForEach(playsWithFootage, id: \.play.persistentModelID) { item in
            NavigationLink(destination: JournalPlayScreen(play: item.play)) {
                row(icon: AnyView(glyph("sportscourt", .blue)), title: item.play.name, detail: clipWord(item.count))
            }
            .buttonStyle(.plain)
        }
    }

    @ViewBuilder
    private var drills: some View {
        let list = dataManager.drills.filter { !$0.clips.isEmpty }
            .sorted { $0.localizedName.localizedStandardCompare($1.localizedName) == .orderedAscending }
        if list.isEmpty {
            empty(isChinese ? "剪辑时给片段标上训练，片段会出现在训练页面上。"
                            : "Tag a clip with a drill while cutting and it shows on the drill's page.")
        }
        ForEach(list) { drill in
            NavigationLink(destination: DrillDetailView(drill: drill)) {
                row(icon: AnyView(glyph("figure.basketball", .orange)), title: drill.localizedName, detail: clipWord(drill.clips.count))
            }
            .buttonStyle(.plain)
        }
    }

    // MARK: Pieces

    private func row(icon: AnyView, title: String, detail: String) -> some View {
        HStack(spacing: 10) {
            icon
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(.primary).lineLimit(1)
                Text(detail).font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer(minLength: 6)
            Image(systemName: "chevron.right").font(.caption2.weight(.semibold)).foregroundStyle(.tertiary)
        }
        .padding(.vertical, 6)
        .contentShape(Rectangle())
        .filmRoomHover(cornerRadius: 10)
    }

    private func glyph(_ symbol: String, _ color: Color) -> some View {
        Image(systemName: symbol)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(color)
            .frame(width: 34, height: 34)
            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(color.opacity(0.16)))
    }

    private func empty(_ text: String) -> some View {
        Text(text).font(.footnote).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
    }

    private func clipWord(_ n: Int) -> String {
        isChinese ? "\(n) 个片段" : (n == 1 ? "1 clip" : "\(n) clips")
    }

    private func aspectLine(_ player: StudyPlayer) -> String {
        let names = player.aspects.map(\.name).prefix(3).joined(separator: " · ")
        return names.isEmpty ? "" : " · " + names
    }

    private func loadPlays() {
        let records = PlayFootageStore.shared.records
        guard !records.isEmpty else { playsWithFootage = []; return }
        let all = (try? dataManager.modelContext.fetch(FetchDescriptor<JournalPlay>())) ?? []
        playsWithFootage = all.compactMap { play in
            let n = PlayFootage.clips(for: play.planRef.key, in: records).count
            return n > 0 ? (play, n) : nil
        }
        .sorted { $0.play.name.localizedStandardCompare($1.play.name) == .orderedAscending }
    }
}

#if DEBUG
/// HOOPWISE_FILM_DEMO=1 (demo store): the newest library video as a film with
/// two cuts; =clear removes it.
enum FilmStudyDemo {
    static let title = "Demo film"
    static let reelTitle = "Demo reel"

    static func run(_ mode: String, dataManager: DataManager) async {
        let existing = dataManager.studyFilms.filter { $0.title == title }
        if mode == "clear" {
            for film in existing { dataManager.deleteFilm(film.id) }
            for reel in dataManager.studyReels where reel.title == reelTitle { dataManager.deleteReel(reel.id) }
            return
        }
        if mode == "1", let film = existing.first, !dataManager.studyReels.contains(where: { $0.title == reelTitle }) {
            addReel(from: film, dataManager: dataManager)
        }
        guard mode == "1", existing.isEmpty, await PhotoVault.requestAccess() else { return }
        let options = PHFetchOptions()
        options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]
        options.fetchLimit = 1
        var found: PHAsset?
        PHAsset.fetchAssets(with: .video, options: options).enumerateObjects { asset, _, _ in found = asset }
        guard let asset = found, let entry = PhotoVault.entries(localIds: [asset.localIdentifier]).first else { return }
        let length = asset.duration
        let film = StudyFilm(media: entry, title: title, kind: .game, duration: length, cuts: [
            FilmCut(name: "Feet set", start: 0.4, end: min(length, 1.6), result: .make),
            FilmCut(name: "Release", start: min(length, 2.0), end: min(length, 3.4)),
        ])
        dataManager.addFilm(film)
        addReel(from: film, dataManager: dataManager)
    }

    /// A reel of the demo film's two clips: a freeze stop with an arrow and a
    /// note, a spotlight over the moving film, a moment.
    static func addReel(from film: StudyFilm, dataManager: DataManager) {
        var clips = film.cutsInOrder.map { ReelClip(cut: $0, of: film) }
        guard !clips.isEmpty else { return }
        let freezeAt = (clips[0].start + clips[0].end) / 2
        clips[0].freezes = [ReelFreeze(at: freezeAt, hold: 2, drawings: [
            ReelDrawing(kind: .arrow, points: [ReelPoint(0.2, 0.75), ReelPoint(0.42, 0.62), ReelPoint(0.62, 0.42)], arrow: .cut),
            ReelDrawing(kind: .text, points: [ReelPoint(0.6, 0.2)], color: ReelColors.white, text: "Reads X5 up high"),
        ])]
        if clips.count > 1 { clips[1].speed = 0.5 }
        let reel = StudyReel(title: reelTitle, clips: clips,
                             moments: [ReelMoment(name: "Feet set", time: 0.4)],
                             drawings: [ReelDrawing(kind: .spotlight, points: [ReelPoint(0.36, 0.5), ReelPoint(0.5, 0.75)],
                                                    start: 0.1, end: 0.9)])
        dataManager.addReel(reel)
    }
}
#endif
