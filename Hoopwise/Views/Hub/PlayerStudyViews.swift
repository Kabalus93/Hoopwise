import SwiftUI
import UIKit
import PhotosUI
import Photos

// PLAYER STUDY ON SCREEN (9 Dec 2026, Luther — Models/PlayerStudy.swift).
// Hub → Player Study: the players the coach studies; a player's page — who
// they are and what makes their game theirs, then one section an ASPECT of
// their game: its clips first (the shared ClipsCard → ClipViewer → coaching
// player, each clip with its own "what to look for"), its cues under them
// (the observations about the category, one short line each).

private var isChinese: Bool { LocalizationManager.shared.currentLanguage == .chinese }

private func studyCounts(_ player: StudyPlayer) -> String {
    let aspects = player.aspects.count
    let clips = player.clipCount
    // Moments (step 2) are counted once there are some.
    let moments = player.momentCount
    if isChinese {
        return "\(aspects) 个方面 · \(clips) 个片段" + (moments > 0 ? " · \(moments) 个标记" : "")
    }
    let aspectWord = aspects == 1 ? "aspect" : "aspects"
    let clipWord = clips == 1 ? "clip" : "clips"
    let momentWord = moments == 1 ? "moment" : "moments"
    return "\(aspects) \(aspectWord) · \(clips) \(clipWord)" + (moments > 0 ? " · \(moments) \(momentWord)" : "")
}

/// The caps line that opens a card, as on the clips card.
private struct StudyCardTitle: View {
    let title: String
    let symbol: String
    var count: Int = 0

    var body: some View {
        HStack(spacing: 6) {
            Label {
                Text(title.uppercased()).font(.caption2.weight(.bold)).monospaced()
            } icon: {
                Image(systemName: symbol).font(.caption)
            }
            .foregroundStyle(Color.accentColor)
            if count > 0 {
                Text("· \(count)").font(.caption2.weight(.bold)).monospaced().foregroundStyle(Color.accentColor)
            }
            Spacer()
        }
    }
}

// MARK: - Portraits

/// A round portrait, or the name's initials when there is none.
struct StudyPortraitCircle: View {
    let image: UIImage?
    let name: String
    var size: CGFloat = 56

    var body: some View {
        ZStack {
            Color(.tertiarySystemFill)
            if let image {
                Image(uiImage: image).resizable().scaledToFill()
            } else {
                Text(PlayerStudy.initials(name))
                    .font(.system(size: size * 0.38, weight: .semibold, design: .rounded))
                    .foregroundStyle(.secondary)
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
        .accessibilityHidden(true)
    }
}

/// A studied player's stored portrait.
struct StudyPortrait: View {
    let playerId: UUID
    let name: String
    var size: CGFloat = 56

    var body: some View {
        StudyPortraitCircle(image: PlayerStudyStore.shared.image(for: playerId), name: name, size: size)
    }
}

// MARK: - The list

struct PlayerStudyScreen: View {
    @EnvironmentObject var dataManager: DataManager
    @State private var creating = false

    var body: some View {
        let players = dataManager.studyPlayers
        ScrollView {
            if players.isEmpty {
                ContentUnavailableView {
                    Label(isChinese ? "还没有研究的球员" : "No players yet", systemImage: "person.crop.rectangle.stack")
                } description: {
                    Text(isChinese
                         ? "添加一位你欣赏的球员，按技术分类整理他们的片段：跳投、脚步、终结……每个片段写下要看什么，每一类写下你总结的要点。"
                         : "Add a player you admire and file their clips by aspect of the game: jump shot, footwork, finishing… Write what to look for on each clip, and the cues you take from each aspect.")
                } actions: {
                    Button(isChinese ? "添加球员" : "Add a Player") { creating = true }
                        .buttonStyle(.borderedProminent)
                        .accessibilityIdentifier("study.new.empty")
                }
                .padding(.top, 60)
            } else {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 300), spacing: 16)], spacing: 16) {
                    ForEach(players) { player in
                        // The glass goes on the LINK, never inside its label.
                        NavigationLink(destination: StudyPlayerPage(playerId: player.id)) {
                            StudyPlayerCard(player: player)
                        }
                        .buttonStyle(.plain)
                        .filmGlass(.regular.interactive(), in: .rect(cornerRadius: 22))
                        .accessibilityElement(children: .combine)
                        .accessibilityIdentifier("study.row")
                    }
                }
                .padding(16)
            }
        }
        .filmRoomPage()
        .navigationTitle(isChinese ? "球员研究" : "Player Study")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button { creating = true } label: { Image(systemName: "plus") }
                    .accessibilityLabel(isChinese ? "添加球员" : "Add a Player")
                    .accessibilityIdentifier("study.new")
            }
        }
        .sheet(isPresented: $creating) {
            StudyPlayerForm(playerId: nil).environmentObject(dataManager)
        }
        #if DEBUG
        // HOOPWISE_STUDY_DEMO=1 (demo store only): a made-up studied player
        // with two aspects, cues and the newest library videos as clips
        // (=bare: no clips, Photos never asked); =clear removes it.
        .task {
            guard ScreenshotStore.isActive,
                  let demo = ProcessInfo.processInfo.environment["HOOPWISE_STUDY_DEMO"] else { return }
            await PlayerStudyDemo.run(demo, dataManager: dataManager)
        }
        #endif
    }
}

/// A studied player in the list: portrait, name, the line under it, counts
/// and which aspects are filed.
private struct StudyPlayerCard: View {
    let player: StudyPlayer

    var body: some View {
        let detail = player.detail.trimmingCharacters(in: .whitespacesAndNewlines)
        let aspects = player.aspects.map(\.name).joined(separator: " · ")
        HStack(spacing: 14) {
            StudyPortrait(playerId: player.id, name: player.name, size: 64)
            VStack(alignment: .leading, spacing: 3) {
                Text(player.name).font(.title3.weight(.bold)).foregroundStyle(.primary).lineLimit(1)
                if !detail.isEmpty {
                    Text(detail).font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
                }
                Text(studyCounts(player)).font(.caption.weight(.semibold)).foregroundStyle(.secondary).lineLimit(1)
                if !aspects.isEmpty {
                    Text(aspects).font(.caption).foregroundStyle(.tertiary).lineLimit(1)
                }
            }
            Spacer(minLength: 8)
            Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(.tertiary)
        }
        .padding(16)
        .frame(maxWidth: .infinity, minHeight: 96, alignment: .leading)
        .contentShape(.rect(cornerRadius: 22))
    }
}

// MARK: - A player's page

/// Which aspect the aspect form opens on (nil = a new one).
private struct StudyAspectTarget: Identifiable {
    let id = UUID()
    let aspectId: UUID?
}

struct StudyPlayerPage: View {
    let playerId: UUID
    @EnvironmentObject var dataManager: DataManager
    @Environment(\.dismiss) private var dismiss
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @State private var editing = false
    @State private var aspectForm: StudyAspectTarget?
    @State private var deletingAspect: StudyAspect?
    @State private var confirmingDelete = false

    private var wide: Bool { horizontalSizeClass == .regular }

    var body: some View {
        Group {
            if let player = dataManager.studyPlayer(playerId) {
                page(player)
            } else {
                ContentUnavailableView(isChinese ? "这位球员已不在这里" : "This player is no longer here",
                                       systemImage: "person.crop.circle.badge.questionmark")
            }
        }
        .filmRoomPage()
    }

    private func page(_ player: StudyPlayer) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 26) {
                header(player)
                ForEach(player.aspects) { aspect in
                    StudyAspectSection(
                        playerId: playerId, aspect: aspect,
                        isFirst: player.aspects.first?.id == aspect.id,
                        isLast: player.aspects.last?.id == aspect.id,
                        onEdit: { aspectForm = StudyAspectTarget(aspectId: aspect.id) },
                        onMove: { step in move(aspect.id, by: step) },
                        onDelete: { deletingAspect = aspect })
                }
                addAspectCard(player)
            }
            .padding(.horizontal, wide ? 28 : 16)
            .padding(.vertical, 16)
            .frame(maxWidth: 900, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .navigationTitle(player.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Menu {
                    Button { editing = true } label: {
                        Label(isChinese ? "编辑球员" : "Edit player", systemImage: "pencil")
                    }
                    Button(role: .destructive) { confirmingDelete = true } label: {
                        Label(isChinese ? "删除球员" : "Delete player", systemImage: "trash")
                    }
                } label: { Image(systemName: "ellipsis.circle") }
                .accessibilityIdentifier("study.player.more")
            }
        }
        .sheet(isPresented: $editing) {
            StudyPlayerForm(playerId: playerId).environmentObject(dataManager)
        }
        .sheet(item: $aspectForm) { target in
            StudyAspectForm(playerId: playerId, aspectId: target.aspectId).environmentObject(dataManager)
        }
        .confirmationDialog(isChinese ? "删除这个方面？" : "Delete this aspect?",
                            isPresented: Binding(get: { deletingAspect != nil },
                                                 set: { if !$0 { deletingAspect = nil } }),
                            titleVisibility: .visible, presenting: deletingAspect) { aspect in
            Button(isChinese ? "删除" : "Delete", role: .destructive) { delete(aspect.id) }
        } message: { aspect in
            Text(isChinese ? "“\(aspect.name)”的要点和片段列表会被删除。视频仍保留在“照片”App 中。"
                           : "The cues and the list of clips under “\(aspect.name)” are removed. The footage stays in your Photos library.")
        }
        .confirmationDialog(isChinese ? "删除这位球员？" : "Delete this player?",
                            isPresented: $confirmingDelete, titleVisibility: .visible) {
            Button(isChinese ? "删除" : "Delete", role: .destructive) {
                dataManager.deleteStudyPlayer(playerId)
                dismiss()
            }
        } message: {
            Text(isChinese ? "这位球员的所有方面、要点和片段列表都会被删除。视频仍保留在“照片”App 中。"
                           : "Every aspect, cue and list of clips of this player is removed. The footage stays in your Photos library.")
        }
    }

    // MARK: Header

    private func header(_ player: StudyPlayer) -> some View {
        let detail = player.detail.trimmingCharacters(in: .whitespacesAndNewlines)
        let signature = player.signature.trimmingCharacters(in: .whitespacesAndNewlines)
        return HStack(alignment: .top, spacing: 16) {
            StudyPortrait(playerId: player.id, name: player.name, size: wide ? 96 : 76)
            VStack(alignment: .leading, spacing: 6) {
                Text(player.name).font(.title2.weight(.bold))
                if !detail.isEmpty {
                    Text(detail).font(.subheadline).foregroundStyle(.secondary)
                }
                Text(studyCounts(player)).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                if signature.isEmpty {
                    Button { editing = true } label: {
                        Text(isChinese ? "写下是什么让这位球员与众不同" : "Add what makes this player's game theirs")
                            .font(.subheadline)
                            .foregroundStyle(Color.accentColor)
                    }
                    .buttonStyle(.plain)
                    .padding(.top, 2)
                    .accessibilityIdentifier("study.signature.add")
                } else {
                    Text(signature)
                        .font(.body)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 2)
                        .accessibilityIdentifier("study.signature")
                }
            }
            Spacer(minLength: 0)
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .filmGlass(.regular, in: .rect(cornerRadius: 22))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("study.header")
    }

    // MARK: Adding an aspect

    private func addAspectCard(_ player: StudyPlayer) -> some View {
        let suggestions = PlayerStudy.suggestions(for: player)
        return VStack(alignment: .leading, spacing: 12) {
            StudyCardTitle(title: isChinese ? "添加一个方面" : "Add an aspect", symbol: "plus.square.on.square")
            if player.aspects.isEmpty {
                Text(isChinese ? "选出你想研究的部分：每个方面有自己的片段和要点。"
                               : "Pick the parts of this player's game you want to study: each aspect keeps its own clips and cues.")
                    .font(.subheadline).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(suggestions, id: \.english) { starter in
                        Button { add(starter) } label: {
                            StudyChip(text: starter.name(chinese: isChinese), symbol: "plus")
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("study.aspect.suggestion")
                    }
                    Button { aspectForm = StudyAspectTarget(aspectId: nil) } label: {
                        StudyChip(text: isChinese ? "其他…" : "Other…", symbol: "square.and.pencil")
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("study.aspect.new")
                }
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .filmGlass(.regular, in: .rect(cornerRadius: 22))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("study.aspect.add")
    }

    private func add(_ starter: PlayerStudy.Starter) {
        let name = starter.name(chinese: isChinese)
        let skill = starter.skill
        dataManager.setStudyPlayer(playerId) { $0 = PlayerStudy.adding(aspect: name, skill: skill, to: $0) }
    }

    private func move(_ aspectId: UUID, by step: Int) {
        dataManager.setStudyPlayer(playerId) { $0 = PlayerStudy.moving(aspect: aspectId, by: step, in: $0) }
    }

    private func delete(_ aspectId: UUID) {
        dataManager.setStudyPlayer(playerId) { $0.aspects.removeAll { $0.id == aspectId } }
    }
}

private struct StudyChip: View {
    let text: String
    let symbol: String

    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: symbol).font(.caption.weight(.bold))
            Text(text).font(.subheadline.weight(.semibold))
        }
        .foregroundStyle(.primary)
        .padding(.horizontal, 14)
        .frame(minHeight: 40)
        .background(Capsule().fill(Color(.tertiarySystemFill)))
        .contentShape(Capsule())
    }
}

// MARK: - One aspect

/// An aspect of the player's game: its name and skill, its clips, its cues.
private struct StudyAspectSection: View {
    let playerId: UUID
    let aspect: StudyAspect
    let isFirst: Bool
    let isLast: Bool
    var onEdit: () -> Void
    var onMove: (Int) -> Void
    var onDelete: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Text(aspect.name)
                    .font(.title3.weight(.bold))
                    .accessibilityAddTraits(.isHeader)
                if let skill = aspect.attribute {
                    HStack(spacing: 4) {
                        Image(systemName: skill.icon)
                        Text(skill.short)
                    }
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 9).padding(.vertical, 4)
                    .background(Capsule().fill(Color(.tertiarySystemFill)))
                    .accessibilityLabel(skill.title)
                }
                Spacer()
                CutForDestination(tag: FilmTag(kind: .study, ref: playerId.uuidString, aspect: aspect.id, label: aspect.name))
                Menu {
                    Button { onEdit() } label: {
                        Label(isChinese ? "名称与技能…" : "Name and skill…", systemImage: "pencil")
                    }
                    Button { onMove(-1) } label: {
                        Label(isChinese ? "上移" : "Move up", systemImage: "arrow.up")
                    }
                    .disabled(isFirst)
                    Button { onMove(1) } label: {
                        Label(isChinese ? "下移" : "Move down", systemImage: "arrow.down")
                    }
                    .disabled(isLast)
                    Button(role: .destructive) { onDelete() } label: {
                        Label(isChinese ? "删除这个方面" : "Delete this aspect", systemImage: "trash")
                    }
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.body.weight(.semibold))
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel(isChinese ? "更多" : "More")
                .accessibilityIdentifier("study.aspect.more")
            }
            .padding(.leading, 6)

            ClipsCard(owner: .study(player: playerId, aspect: aspect.id))
            ReelsSentCard(kind: .study, ref: playerId.uuidString, aspect: aspect.id)
            StudyCuesCard(playerId: playerId, aspect: aspect)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("study.aspect")
    }
}

/// What the coach takes from an aspect's clips: one short line a cue, each
/// edited where it stands (emptied = removed), a new one from the last line.
private struct StudyCuesCard: View {
    let playerId: UUID
    let aspect: StudyAspect
    @EnvironmentObject var dataManager: DataManager
    @State private var newCue = ""
    @FocusState private var addFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            StudyCardTitle(title: isChinese ? "要点" : "Cues", symbol: "list.bullet", count: aspect.cues.count)
            if aspect.cues.isEmpty {
                Text(isChinese ? "看完片段后，写下你总结的要点，每条一句：能带到训练里的那种。"
                               : "After watching the clips, write what you take from them, one short line each: the kind you can carry into a session.")
                    .font(.subheadline).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            ForEach(Array(aspect.cues.enumerated()), id: \.offset) { index, cue in
                StudyCueRow(text: cue) { set(index, from: cue, to: $0) }
                    .id("\(index)|\(cue)")
            }
            // (Centred: against a first-baseline row the + sat a line above
            // the field's placeholder — seen on the iPad mini.)
            HStack(alignment: .center, spacing: 10) {
                Image(systemName: "plus")
                    .font(.footnote.weight(.bold))
                    .foregroundStyle(.secondary)
                    .frame(width: 14)
                TextField(isChinese ? "添加一条要点" : "Add a cue", text: $newCue, axis: .vertical)
                    .lineLimit(1...4)
                    .focused($addFocused)
                    .onSubmit { add(refocus: true) }
                    .onChange(of: addFocused) { _, focused in if !focused { add(refocus: false) } }
                    .accessibilityIdentifier("study.cue.add")
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .filmGlass(.regular, in: .rect(cornerRadius: 22))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("study.cues")
    }

    private func add(refocus: Bool) {
        let text = newCue.trimmingCharacters(in: .whitespacesAndNewlines)
        newCue = ""
        guard !text.isEmpty else { return }
        let aspectId = aspect.id
        dataManager.setStudyPlayer(playerId) { player in
            guard let a = player.aspects.firstIndex(where: { $0.id == aspectId }) else { return }
            let cues = player.aspects[a].cues
            player.aspects[a].cues = PlayerStudy.setting(cue: cues.count, to: text, in: cues)
        }
        // Return adds the cue and keeps the line open for the next one.
        if refocus { Task { addFocused = true } }
    }

    /// The cue that read `old` now reads `text` (blank removes it). It is
    /// found in the STORED list — where it was, else by its words.
    private func set(_ index: Int, from old: String, to text: String) {
        let aspectId = aspect.id
        dataManager.setStudyPlayer(playerId) { player in
            guard let a = player.aspects.firstIndex(where: { $0.id == aspectId }) else { return }
            let cues = player.aspects[a].cues
            let here = cues.indices.contains(index) && cues[index] == old
            let found: Int? = here ? index : cues.firstIndex(of: old)
            guard let at = found else { return }
            player.aspects[a].cues = PlayerStudy.setting(cue: at, to: text, in: cues)
        }
    }
}

private struct StudyCueRow: View {
    let text: String
    var onCommit: (String) -> Void
    @State private var draft: String
    @FocusState private var focused: Bool

    init(text: String, onCommit: @escaping (String) -> Void) {
        self.text = text
        self.onCommit = onCommit
        _draft = State(initialValue: text)
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text(verbatim: "•")
                .font(.body.weight(.bold))
                .foregroundStyle(Color.accentColor)
                .frame(width: 14)
                .accessibilityHidden(true)
            TextField(isChinese ? "要点" : "Cue", text: $draft, axis: .vertical)
                .lineLimit(1...6)
                .focused($focused)
                .onSubmit { commit() }
                .onChange(of: focused) { _, isFocused in if !isFocused { commit() } }
                .accessibilityIdentifier("study.cue")
        }
    }

    private func commit() {
        let clean = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard clean != text else { return }
        onCommit(clean)
    }
}

// MARK: - Forms

/// A new studied player (`playerId` nil) or an existing one's details.
struct StudyPlayerForm: View {
    let playerId: UUID?
    @EnvironmentObject var dataManager: DataManager
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var detail = ""
    @State private var signature = ""
    @State private var portrait: Data?
    @State private var portraitImage: UIImage?
    @State private var portraitChanged = false
    @State private var photoItem: PhotosPickerItem?
    @State private var chosen: Set<String> = Set(PlayerStudy.defaultStarters.map(\.english))
    @State private var loaded = false
    @FocusState private var nameFocused: Bool

    private var trimmedName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    photoHeader
                }
                .listRowBackground(Color.clear)

                Section {
                    TextField(isChinese ? "姓名" : "Name", text: $name)
                        .focused($nameFocused)
                        .accessibilityIdentifier("study.form.name")
                    TextField(isChinese ? "球队、位置（可选）" : "Team, position (optional)", text: $detail)
                        .accessibilityIdentifier("study.form.detail")
                }

                Section {
                    TextField(isChinese ? "例如：先变速，再变向" : "For example: changes speed before changing direction",
                              text: $signature, axis: .vertical)
                        .lineLimit(2...6)
                        .accessibilityIdentifier("study.form.signature")
                } header: {
                    Text(isChinese ? "是什么让这位球员与众不同" : "What makes their game theirs")
                }

                if playerId == nil {
                    Section {
                        ForEach(PlayerStudy.starters, id: \.english) { starter in
                            Button { toggle(starter) } label: {
                                HStack {
                                    Text(starter.name(chinese: isChinese)).foregroundStyle(.primary)
                                    Spacer()
                                    if chosen.contains(starter.english) {
                                        Image(systemName: "checkmark")
                                            .font(.body.weight(.semibold))
                                            .foregroundStyle(Color.accentColor)
                                    }
                                }
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("study.form.starter")
                        }
                    } header: {
                        Text(isChinese ? "先研究哪些方面" : "Aspects to start with")
                    } footer: {
                        Text(isChinese ? "之后可以在球员页面上添加、改名和删除。"
                                       : "You can add, rename and remove aspects on the player's page.")
                    }
                }
            }
            .navigationTitle(playerId == nil ? (isChinese ? "添加球员" : "Add a Player")
                                             : (isChinese ? "编辑球员" : "Edit Player"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(isChinese ? "取消" : "Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(playerId == nil ? (isChinese ? "添加" : "Add") : (isChinese ? "保存" : "Save")) { save() }
                        .disabled(trimmedName.isEmpty)
                        .accessibilityIdentifier("study.form.save")
                }
            }
            .onChange(of: photoItem) { _, item in loadPhoto(item) }
            .onAppear { load() }
        }
    }

    private var photoHeader: some View {
        VStack(spacing: 10) {
            StudyPortraitCircle(image: portraitImage, name: name, size: 96)
            PhotosPicker(selection: $photoItem, matching: .images) {
                Text(portraitImage == nil ? (isChinese ? "添加照片" : "Add photo") : (isChinese ? "更换照片" : "Change photo"))
                    .font(.subheadline.weight(.semibold))
            }
            .buttonStyle(.borderless)
            .accessibilityIdentifier("study.form.photo")
            if portraitImage != nil {
                Button(role: .destructive) {
                    portrait = nil
                    portraitImage = nil
                    portraitChanged = true
                } label: {
                    Text(isChinese ? "移除照片" : "Remove photo").font(.caption)
                }
                .buttonStyle(.borderless)
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func load() {
        guard !loaded else { return }
        loaded = true
        guard let playerId, let player = dataManager.studyPlayer(playerId) else {
            nameFocused = true
            return
        }
        name = player.name
        detail = player.detail
        signature = player.signature
        portrait = PlayerStudyStore.shared.portraits[playerId]
        portraitImage = PlayerStudyStore.shared.image(for: playerId)
    }

    private func toggle(_ starter: PlayerStudy.Starter) {
        if chosen.contains(starter.english) {
            chosen.remove(starter.english)
        } else {
            chosen.insert(starter.english)
        }
    }

    private func loadPhoto(_ item: PhotosPickerItem?) {
        guard let item else { return }
        Task {
            guard let data = try? await item.loadTransferable(type: Data.self),
                  let prepared = PlayerStudy.preparedPortrait(from: data),
                  let image = UIImage(data: prepared) else { return }
            portrait = prepared
            portraitImage = image
            portraitChanged = true
        }
    }

    private func save() {
        let cleanName = trimmedName
        guard !cleanName.isEmpty else { return }
        let cleanDetail = detail.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanSignature = signature.trimmingCharacters(in: .whitespacesAndNewlines)
        if let playerId {
            dataManager.setStudyPlayer(playerId) { player in
                player.name = cleanName
                player.detail = cleanDetail
                player.signature = cleanSignature
            }
            if portraitChanged { dataManager.setStudyPortrait(playerId, portrait) }
        } else {
            var player = StudyPlayer(name: cleanName, detail: cleanDetail, signature: cleanSignature)
            for starter in PlayerStudy.starters where chosen.contains(starter.english) {
                player = PlayerStudy.adding(aspect: starter.name(chinese: isChinese), skill: starter.skill, to: player)
            }
            dataManager.addStudyPlayer(player, portrait: portrait)
        }
        dismiss()
    }
}

/// A new aspect (`aspectId` nil) or an existing one's name and skill.
struct StudyAspectForm: View {
    let playerId: UUID
    let aspectId: UUID?
    @EnvironmentObject var dataManager: DataManager
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    /// `DrillAttribute` raw value; "" = none.
    @State private var skill = ""
    @State private var loaded = false
    @FocusState private var nameFocused: Bool

    private var trimmedName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField(isChinese ? "名称，例如：急停跳投" : "Name, for example: Pull-up jumper", text: $name)
                        .focused($nameFocused)
                        .accessibilityIdentifier("study.aspectForm.name")
                }
                Section {
                    Picker(isChinese ? "技能" : "Skill", selection: $skill) {
                        Text(isChinese ? "无" : "None").tag("")
                        ForEach(DrillAttribute.allCases) { attribute in
                            Text(attribute.title).tag(attribute.rawValue)
                        }
                    }
                    .accessibilityIdentifier("study.aspectForm.skill")
                } footer: {
                    Text(isChinese ? "它属于学员评估八项技能中的哪一项。"
                                   : "Which of the eight skills your athletes are rated on this belongs to.")
                }
            }
            .navigationTitle(aspectId == nil ? (isChinese ? "新的方面" : "New Aspect")
                                             : (isChinese ? "编辑方面" : "Edit Aspect"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(isChinese ? "取消" : "Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(aspectId == nil ? (isChinese ? "添加" : "Add") : (isChinese ? "保存" : "Save")) { save() }
                        .disabled(trimmedName.isEmpty)
                        .accessibilityIdentifier("study.aspectForm.save")
                }
            }
            .onAppear { load() }
        }
    }

    private func load() {
        guard !loaded else { return }
        loaded = true
        if let aspectId, let aspect = dataManager.studyPlayer(playerId)?.aspect(aspectId) {
            name = aspect.name
            skill = aspect.attribute?.rawValue ?? ""
        } else {
            nameFocused = true
        }
    }

    private func save() {
        let cleanName = trimmedName
        guard !cleanName.isEmpty else { return }
        let chosenSkill: String? = skill.isEmpty ? nil : skill
        if let aspectId {
            dataManager.setStudyPlayer(playerId) { player in
                guard let i = player.aspects.firstIndex(where: { $0.id == aspectId }) else { return }
                player.aspects[i].name = cleanName
                player.aspects[i].skill = chosenSkill
            }
        } else {
            dataManager.setStudyPlayer(playerId) { $0 = PlayerStudy.adding(aspect: cleanName, skill: chosenSkill, to: $0) }
        }
        dismiss()
    }
}

// MARK: - Demo

#if DEBUG
/// HOOPWISE_STUDY_DEMO (demo store only) — see PlayerStudyScreen. "1" files
/// the demo player; its first clip carries two moments (a single frame at
/// 1.0 s, a stretch 2.0–3.0 s — the iPad mini's test video is four seconds).
/// "trim" also trims that clip to 0.5–3.5 s. "bare" files the player WITHOUT
/// asking Photos for anything (no clips) — the one to use on the Mac, where a
/// demo copy shares the real Photos library. "clear" removes the player.
enum PlayerStudyDemo {
    static let name = "Demo Guard"

    static func run(_ mode: String, dataManager: DataManager) async {
        let existing = dataManager.studyPlayers.filter { $0.name == name }
        if mode == "clear" {
            for player in existing { dataManager.deleteStudyPlayer(player.id) }
            return
        }
        guard mode == "1" || mode == "trim" || mode == "bare", existing.isEmpty else { return }
        var clips: [SessionClip] = []
        if mode != "bare", await PhotoVault.requestAccess() {
            let options = PHFetchOptions()
            options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]
            options.fetchLimit = 3
            var ids: [String] = []
            PHAsset.fetchAssets(with: .video, options: options).enumerateObjects { asset, _, _ in
                ids.append(asset.localIdentifier)
            }
            clips = SessionClips.adding(PhotoVault.entries(localIds: ids), to: [])
        }
        if !clips.isEmpty {
            clips[0].moments = [
                ClipMoment(name: "Feet set", time: 1.0, note: "Both feet down before the catch"),
                ClipMoment(name: "Release", time: 2.0, end: 3.0, note: "Elbow under the ball"),
            ]
            if mode == "trim" { clips[0].trim = ClipTrim(start: 0.5, end: 3.5) }
        }
        let player = StudyPlayer(
            name: name, detail: "Point guard · made up",
            signature: "Changes speed before changing direction.",
            aspects: [
                StudyAspect(name: "Jump shot", skill: "shooting",
                            cues: ["Feet set before the catch", "Same release point off the dribble"], clips: clips),
                StudyAspect(name: "Footwork", skill: "footwork", cues: ["Plants the outside foot to stop"]),
            ])
        dataManager.addStudyPlayer(player)
    }
}

/// HOOPWISE_STUDY_OPEN=1 with HOOPWISE_SHOT=playerStudy: the demo player's own
/// page instead of the list (HOOPWISE_CLIPS_OPEN=1 then opens its first clip).
struct PlayerStudyDemoPage: View {
    @EnvironmentObject var dataManager: DataManager

    var body: some View {
        Group {
            if let player = dataManager.studyPlayers.first(where: { $0.name == PlayerStudyDemo.name }) {
                StudyPlayerPage(playerId: player.id)
            } else {
                ContentUnavailableView("No demo player", systemImage: "person.crop.rectangle.stack",
                                       description: Text(verbatim: "HOOPWISE_STUDY_DEMO=1, on the demo store"))
            }
        }
        .task {
            guard ScreenshotStore.isActive,
                  let demo = ProcessInfo.processInfo.environment["HOOPWISE_STUDY_DEMO"] else { return }
            await PlayerStudyDemo.run(demo, dataManager: dataManager)
        }
    }
}
#endif
