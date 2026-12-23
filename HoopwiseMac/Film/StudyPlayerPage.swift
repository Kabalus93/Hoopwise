import SwiftUI
import PhotosUI
import UniformTypeIdentifiers

// A STUDIED PLAYER (LEDGER STU-001…009): portrait, name, detail and what makes
// their game theirs; one section an aspect (Jump shot, Footwork…) with its
// skill, its clips (named in Photos; the coaching player, moments, trim) and
// its cues edited in place; reels sent to it; add an aspect from the starters
// or by name. Every change is written through setStudyPlayer and undoable.

struct StudyPlayerPage: View {
    @EnvironmentObject private var data: DataManager
    @Environment(\.undoManager) private var undoManager
    @Environment(\.openWindow) private var openWindow
    let playerId: UUID
    var onDeleted: () -> Void = {}
    @State private var editing = false
    @State private var aspectForm: AspectTarget?
    @State private var deletingAspect: StudyAspect?
    @State private var confirmingDelete = false
    @State private var signature = ""

    struct AspectTarget: Identifiable { let id = UUID(); let aspect: UUID? }

    private var zh: Bool { LocalizationManager.shared.currentLanguage == .chinese }
    private var player: StudyPlayer? { data.studyPlayers.first { $0.id == playerId } }

    var body: some View {
        Group {
            if let player {
                ScrollView {
                    VStack(alignment: .leading, spacing: 24) {
                        header(player)
                        ForEach(player.aspects) { aspect in aspectSection(player, aspect) }
                        addAspect(player)
                    }
                    .padding(22)
                    .frame(maxWidth: 980, alignment: .leading)
                }
            } else {
                ContentUnavailableView(tr("This Player Is No Longer Here", "这位球员已不在这里"), systemImage: "person.crop.circle.badge.questionmark")
            }
        }
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Menu {
                    Button(tr("Edit Player…", "编辑球员…")) { editing = true }
                    Button(tr("Add an Aspect…", "添加方面…")) { aspectForm = AspectTarget(aspect: nil) }
                    Divider()
                    Button(tr("Delete Player…", "删除球员…"), role: .destructive) { confirmingDelete = true }
                } label: { Label(tr("Player", "球员"), systemImage: "ellipsis.circle") }
                .accessibilityIdentifier("study.player.more")
            }
        }
        .sheet(isPresented: $editing) { if let player { StudyPlayerForm(player: player) { _ in } } }
        .sheet(item: $aspectForm) { t in StudyAspectForm(playerId: playerId, aspectId: t.aspect) }
        .confirmationDialog(tr("Delete this player?", "删除这位球员？"), isPresented: $confirmingDelete, titleVisibility: .visible) {
            Button(tr("Delete Player", "删除球员"), role: .destructive) {
                guard let before = player else { return }
                let portrait = PlayerStudyStore.shared.portraits[playerId]
                data.deleteStudyPlayer(playerId)
                undoManager?.registerUndo(withTarget: data) { dm in dm.addStudyPlayer(before, portrait: portrait) }
                undoManager?.setActionName(tr("Delete Player", "删除球员"))
                onDeleted()
            }
        } message: {
            Text(tr("Their aspects, cues and clips go; the footage stays in Photos.", "其方面、要点和片段一起删除；视频仍留在照片中。"))
        }
        .confirmationDialog(tr("Delete this aspect?", "删除这个方面？"),
                            isPresented: Binding(get: { deletingAspect != nil }, set: { if !$0 { deletingAspect = nil } }),
                            titleVisibility: .visible, presenting: deletingAspect) { aspect in
            Button(tr("Delete \(aspect.name)", "删除\(aspect.name)"), role: .destructive) {
                change(tr("Delete Aspect", "删除方面")) { $0.aspects.removeAll { $0.id == aspect.id } }
            }
        } message: { _ in
            Text(tr("Its cues and clips go with it; the footage stays in Photos.", "其要点和片段一起删除；视频仍留在照片中。"))
        }
        .onAppear { signature = player?.signature ?? "" }
    }

    private func change(_ action: String, _ body: (inout StudyPlayer) -> Void) {
        guard let before = player else { return }
        data.setStudyPlayer(playerId, body)
        let id = playerId
        undoManager?.registerUndo(withTarget: data) { dm in dm.setStudyPlayer(id) { $0 = before } }
        undoManager?.setActionName(action)
    }

    // MARK: - Header

    private func header(_ player: StudyPlayer) -> some View {
        HStack(alignment: .top, spacing: 18) {
            StudyPortrait(player: player, size: 92)
            VStack(alignment: .leading, spacing: 6) {
                Text(player.name).font(.mac(.largeTitle))
                if !player.detail.isEmpty { Text(player.detail).foregroundStyle(.secondary) }
                TextField("", text: $signature, prompt: Text(tr("What makes this player's game theirs", "这位球员的独到之处")), axis: .vertical)
                    .textFieldStyle(.plain)
                    .font(.title3.italic())
                    .lineLimit(1...4)
                    .onSubmit(saveSignature)
                    .onChange(of: signature) { _, _ in }
                    .accessibilityIdentifier("study.signature")
                let clips = player.aspects.reduce(0) { $0 + $1.clips.count }
                Text(tr(plural(player.aspects.count, "aspect") + " · " + plural(clips, "clip"), "\(player.aspects.count) 个方面 · \(clips) 个片段"))
                    .font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("study.header")
        .onDisappear(perform: saveSignature)
    }

    private func saveSignature() {
        let text = signature.trimmingCharacters(in: .whitespacesAndNewlines)
        guard text != (player?.signature ?? "") else { return }
        change(tr("Edit Signature", "编辑独到之处")) { $0.signature = text }
    }

    // MARK: - An aspect

    private func aspectSection(_ player: StudyPlayer, _ aspect: StudyAspect) -> some View {
        let index = player.aspects.firstIndex { $0.id == aspect.id } ?? 0
        let reels = data.studyReels.filter { $0.sentTo.contains { $0.kind == .study && $0.ref == playerId.uuidString && $0.aspect == aspect.id } }
        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(aspect.name).font(.mac(.title2))
                if let skill = aspect.skill.flatMap(DrillAttribute.init(rawValue:)) {
                    Text(skill.title(chinese: zh)).font(.caption.weight(.semibold))
                        .padding(.horizontal, 7).padding(.vertical, 2)
                        .background(Color.accentColor.opacity(0.15), in: Capsule())
                }
                Spacer()
                CutForDestination(tag: FilmTag(kind: .study, ref: playerId.uuidString, aspect: aspect.id, label: aspect.name))
                Menu {
                    Button(tr("Name and Skill…", "名称和技术…")) { aspectForm = AspectTarget(aspect: aspect.id) }
                    Button(tr("Move Up", "上移")) { change(tr("Move Aspect", "移动方面")) { $0 = PlayerStudy.moving(aspect: aspect.id, by: -1, in: $0) } }
                        .disabled(index == 0)
                    Button(tr("Move Down", "下移")) { change(tr("Move Aspect", "移动方面")) { $0 = PlayerStudy.moving(aspect: aspect.id, by: 1, in: $0) } }
                        .disabled(index == player.aspects.count - 1)
                    Divider()
                    Button(tr("Delete This Aspect…", "删除这个方面…"), role: .destructive) { deletingAspect = aspect }
                } label: { Image(systemName: "ellipsis.circle") }
                .menuStyle(.borderlessButton).fixedSize()
                .accessibilityIdentifier("study.aspect.more")
            }
            HStack(alignment: .top, spacing: 20) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(tr("Clips", "片段")).font(.headline)
                    ClipsList(owner: .study(player: playerId, aspect: aspect.id), canEdit: true)
                }
                .frame(maxWidth: .infinity, alignment: .topLeading)
                VStack(alignment: .leading, spacing: 6) {
                    Text(tr("Cues", "要点")).font(.headline)
                    CuesEditor(cues: aspect.cues) { cues in
                        change(tr("Edit Cues", "编辑要点")) { p in
                            if let i = p.aspects.firstIndex(where: { $0.id == aspect.id }) { p.aspects[i].cues = cues }
                        }
                    }
                    if !reels.isEmpty {
                        Text(tr("Reels", "剪辑")).font(.headline).padding(.top, 8)
                        ForEach(reels) { r in
                            Button { FilmDeskRouting.openReel(r.id, data: data, openWindow: openWindow) } label: {
                                Label(r.title, systemImage: "film.stack")
                            }
                            .buttonStyle(.link)
                            .accessibilityIdentifier("reels.sent.row")
                        }
                    }
                }
                .frame(width: 320, alignment: .topLeading)
            }
        }
        .padding(16)
        .background(Color.secondary.opacity(0.06), in: RoundedRectangle(cornerRadius: 14))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("study.aspect")
    }

    private func addAspect(_ player: StudyPlayer) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(tr("Add an Aspect", "添加方面")).font(.headline)
            HStack {
                ForEach(PlayerStudy.suggestions(for: player), id: \.english) { s in
                    Button(s.name(chinese: zh)) {
                        change(tr("Add Aspect", "添加方面")) { $0 = PlayerStudy.adding(aspect: s.name(chinese: zh), skill: s.skill, to: $0) }
                    }
                    .accessibilityIdentifier("study.aspect.suggestion")
                }
                Button(tr("Other…", "其他…")) { aspectForm = AspectTarget(aspect: nil) }.accessibilityIdentifier("study.aspect.new")
            }
            .controlSize(.small)
        }
        .accessibilityIdentifier("study.aspect.add")
    }
}

/// One cue a line, edited where it stands; emptied = removed; Return on the
/// last line adds another.
struct CuesEditor: View {
    let cues: [String]
    let save: ([String]) -> Void
    @State private var draft: [String] = []
    @State private var newCue = ""
    @FocusState private var focusedNew: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            ForEach(draft.indices, id: \.self) { i in
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text("•").foregroundStyle(.secondary)
                    TextField("", text: Binding(get: { draft.indices.contains(i) ? draft[i] : "" }, set: { if draft.indices.contains(i) { draft[i] = $0 } }))
                        .textFieldStyle(.plain)
                        .onSubmit(commit)
                        .accessibilityIdentifier("study.cue")
                }
            }
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text("+").foregroundStyle(.secondary)
                TextField("", text: $newCue, prompt: Text(tr("Add a cue", "添加要点")))
                    .textFieldStyle(.plain)
                    .focused($focusedNew)
                    .onSubmit {
                        let text = newCue.trimmingCharacters(in: .whitespacesAndNewlines)
                        guard !text.isEmpty else { return }
                        draft.append(text)
                        newCue = ""
                        commit()
                        focusedNew = true
                    }
                    .accessibilityIdentifier("study.cue.add")
            }
        }
        .onAppear { draft = cues }
        .onChange(of: cues) { _, new in draft = new }
        .onDisappear(perform: commit)
        .accessibilityIdentifier("study.cues")
    }

    private func commit() {
        let cleaned = draft.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        if cleaned != cues { save(cleaned) }
    }
}

// MARK: - Forms

struct StudyPlayerForm: View {
    @EnvironmentObject private var data: DataManager
    @Environment(\.dismiss) private var dismiss
    @Environment(\.undoManager) private var undoManager
    let player: StudyPlayer?
    let created: (UUID) -> Void
    @State private var name = ""
    @State private var detail = ""
    @State private var signature = ""
    @State private var portrait: Data?
    @State private var portraitChanged = false
    @State private var picked: PhotosPickerItem?
    @State private var importing = false
    @State private var starters: Set<String> = Set(PlayerStudy.defaultStarters.map(\.english))

    private var zh: Bool { LocalizationManager.shared.currentLanguage == .chinese }

    var body: some View {
        VStack(spacing: 0) {
            Form {
                Section {
                    HStack(spacing: 14) {
                        ZStack {
                            Circle().fill(Color.accentColor.opacity(0.15))
                            if let portrait, let image = NSImage(data: portrait) {
                                Image(nsImage: image).resizable().scaledToFill()
                            } else {
                                Image(systemName: "person.crop.circle").font(.largeTitle).foregroundStyle(.secondary)
                            }
                        }
                        .frame(width: 72, height: 72).clipShape(Circle())
                        VStack(alignment: .leading) {
                            PhotosPicker(tr("Choose from Photos…", "从照片选择…"), selection: $picked, matching: .images)
                                .accessibilityIdentifier("study.form.photo")
                            Button(tr("Choose a File…", "选择文件…")) { importing = true }
                            if portrait != nil { Button(tr("Remove Portrait", "移除头像")) { portrait = nil; portraitChanged = true } }
                        }
                        .controlSize(.small)
                    }
                }
                Section {
                    TextField(tr("Name", "姓名"), text: $name).accessibilityIdentifier("study.form.name")
                    TextField(tr("Team, position", "球队、位置"), text: $detail).accessibilityIdentifier("study.form.detail")
                    TextField(tr("What makes their game theirs", "其独到之处"), text: $signature, axis: .vertical).lineLimit(1...3)
                        .accessibilityIdentifier("study.form.signature")
                }
                if player == nil {
                    Section(tr("Start With", "先从这些开始")) {
                        ForEach(PlayerStudy.starters, id: \.english) { s in
                            Toggle(s.name(chinese: zh), isOn: Binding(get: { starters.contains(s.english) }, set: { on in
                                if on { starters.insert(s.english) } else { starters.remove(s.english) }
                            }))
                            .toggleStyle(.checkbox)
                            .accessibilityIdentifier("study.form.starter")
                        }
                    }
                }
            }
            .formStyle(.grouped)
            Divider()
            HStack {
                Spacer()
                Button(tr("Cancel", "取消"), role: .cancel) { dismiss() }.keyboardShortcut(.cancelAction)
                Button(player == nil ? tr("Add", "添加") : tr("Save", "保存"), action: save)
                    .keyboardShortcut(.defaultAction)
                    .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                    .accessibilityIdentifier("study.form.save")
            }
            .padding(14)
        }
        .frame(width: 480, height: player == nil ? 620 : 420)
        .onAppear {
            name = player?.name ?? ""
            detail = player?.detail ?? ""
            signature = player?.signature ?? ""
            portrait = player.flatMap { PlayerStudyStore.shared.portraits[$0.id] }
        }
        .onChange(of: picked) { _, item in
            guard let item else { return }
            Task {
                if let raw = try? await item.loadTransferable(type: Data.self) {
                    portrait = PlayerStudy.preparedPortrait(from: raw)
                    portraitChanged = true
                }
            }
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.image]) { result in
            guard case .success(let url) = result else { return }
            let on = url.startAccessingSecurityScopedResource()
            defer { if on { url.stopAccessingSecurityScopedResource() } }
            if let raw = try? Data(contentsOf: url) { portrait = PlayerStudy.preparedPortrait(from: raw); portraitChanged = true }
        }
    }

    private func save() {
        let clean = name.trimmingCharacters(in: .whitespaces)
        if let player {
            let before = player
            let beforePortrait = PlayerStudyStore.shared.portraits[player.id]
            data.setStudyPlayer(player.id) {
                $0.name = clean
                $0.detail = detail.trimmingCharacters(in: .whitespaces)
                $0.signature = signature.trimmingCharacters(in: .whitespacesAndNewlines)
            }
            if portraitChanged { data.setStudyPortrait(player.id, portrait) }
            let id = player.id
            undoManager?.registerUndo(withTarget: data) { dm in
                dm.setStudyPlayer(id) { $0 = before }
                dm.setStudyPortrait(id, beforePortrait)
            }
            undoManager?.setActionName(tr("Edit Player", "编辑球员"))
            created(player.id)
        } else {
            var made = StudyPlayer(name: clean, detail: detail.trimmingCharacters(in: .whitespaces),
                                   signature: signature.trimmingCharacters(in: .whitespacesAndNewlines))
            for s in PlayerStudy.starters where starters.contains(s.english) {
                made = PlayerStudy.adding(aspect: s.name(chinese: zh), skill: s.skill, to: made)
            }
            data.addStudyPlayer(made, portrait: portrait)
            let id = made.id
            undoManager?.registerUndo(withTarget: data) { dm in dm.deleteStudyPlayer(id) }
            undoManager?.setActionName(tr("Add Player", "添加球员"))
            created(made.id)
        }
        dismiss()
    }
}

struct StudyAspectForm: View {
    @EnvironmentObject private var data: DataManager
    @Environment(\.dismiss) private var dismiss
    @Environment(\.undoManager) private var undoManager
    let playerId: UUID
    let aspectId: UUID?
    @State private var name = ""
    @State private var skill: String?

    private var zh: Bool { LocalizationManager.shared.currentLanguage == .chinese }

    var body: some View {
        VStack(spacing: 0) {
            Form {
                TextField(tr("Name", "名称"), text: $name).accessibilityIdentifier("study.aspectForm.name")
                Picker(tr("Skill", "技术"), selection: $skill) {
                    Text(tr("None", "无")).tag(String?.none)
                    ForEach(DrillAttribute.allCases, id: \.self) { a in Text(a.title(chinese: zh)).tag(String?.some(a.rawValue)) }
                }
                .accessibilityIdentifier("study.aspectForm.skill")
            }
            .formStyle(.grouped)
            Divider()
            HStack {
                Spacer()
                Button(tr("Cancel", "取消"), role: .cancel) { dismiss() }.keyboardShortcut(.cancelAction)
                Button(aspectId == nil ? tr("Add", "添加") : tr("Save", "保存"), action: save)
                    .keyboardShortcut(.defaultAction)
                    .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                    .accessibilityIdentifier("study.aspectForm.save")
            }
            .padding(14)
        }
        .frame(width: 400, height: 230)
        .onAppear {
            if let aspectId, let a = data.studyPlayers.first(where: { $0.id == playerId })?.aspect(aspectId) {
                name = a.name; skill = a.skill
            }
        }
    }

    private func save() {
        guard let before = data.studyPlayers.first(where: { $0.id == playerId }) else { return }
        let clean = name.trimmingCharacters(in: .whitespaces)
        data.setStudyPlayer(playerId) { p in
            if let aspectId, let i = p.aspects.firstIndex(where: { $0.id == aspectId }) {
                p.aspects[i].name = clean
                p.aspects[i].skill = skill
            } else {
                p = PlayerStudy.adding(aspect: clean, skill: skill, to: p)
            }
        }
        let id = playerId
        undoManager?.registerUndo(withTarget: data) { dm in dm.setStudyPlayer(id) { $0 = before } }
        undoManager?.setActionName(aspectId == nil ? tr("Add Aspect", "添加方面") : tr("Edit Aspect", "编辑方面"))
        dismiss()
    }
}
