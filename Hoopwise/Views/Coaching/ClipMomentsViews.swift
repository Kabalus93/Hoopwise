import SwiftUI

// MOMENTS AND TRIM IN THE CLIP VIEWER (Player Study step 2, 9 Dec 2026, Luther
// — Models/ClipMoments.swift). Under the coaching player of a VIDEO clip, one
// bar: the scissors (the clip's in and out points — the footage in Photos is
// never touched), "Moment" (marks the frame on screen; with A and B marked,
// the stretch between them), then the clip's moments as chips. A chip sends
// the picture to its frame and stops there; a stretch repeats (the player's own
// A/B loop). The moment the picture is on shows its note under the chips, with
// a pencil to rename, re-note, move or delete it.
//
// A moment OUTSIDE the trimmed part is kept and shown dimmed; opening it shows
// the whole clip for now (nothing stored changes), with a way back.
//
// The bar itself never reads the playhead (it would redraw thirty times a
// second); the chips and the line under them do.

/// What the moment form edits.
struct ClipMomentDraft: Identifiable {
    let id = UUID()
    /// The moment being edited; nil = a new one.
    var momentId: UUID?
    var name = ""
    var note = ""
    var time: Double
    var end: Double?
}

struct ClipStudyBar: View {
    let owner: ClipOwner
    let clipId: UUID
    var canEdit = true
    let playback: ClipPlayback
    /// The whole clip is on screen for now although it is trimmed.
    @Binding var showsWhole: Bool
    @Binding var requestedMoment: ClipMoment?
    @EnvironmentObject var dataManager: DataManager
    @State private var selected: UUID?
    @State private var draft: ClipMomentDraft?

    private var isChinese: Bool { LocalizationManager.shared.currentLanguage == .chinese }
    private var id: String { owner.idPrefix }
    private var clip: SessionClip? { dataManager.clips(of: owner).first { $0.id == clipId } }

    var body: some View {
        let moments = clip?.allMoments ?? []
        let stored = clip?.trim
        // The part on screen: the stored trim, unless the whole clip is shown for now.
        let window = ClipMoments.window(showsWhole ? nil : stored, duration: playback.duration, frame: playback.frame)
        VStack(alignment: .leading, spacing: 8) {
            if canEdit || !moments.isEmpty {
                HStack(spacing: 8) {
                    if canEdit {
                        trimMenu(stored)
                        markButton
                    }
                    ClipMomentChips(moments: moments, selected: selected, window: window, playback: playback,
                                    identifier: id, canEdit: canEdit,
                                    onOpen: { open($0) }, onEdit: { edit($0) }, onDelete: { delete($0.id) })
                }
            }
            // Read-only (a clip opened from a plan row): the trim cannot be
            // changed there, but the whole clip can still be looked at.
            if !canEdit, stored != nil, !showsWhole {
                Button { showsWhole = true } label: {
                    Label(isChinese ? "这段视频已剪辑 · 显示整段" : "This clip is trimmed · Show the whole clip",
                          systemImage: "scissors")
                        .font(.footnote.weight(.semibold))
                }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
                .accessibilityIdentifier("\(id).player.trim.whole")
            }
            if showsWhole, stored != nil {
                Button { showsWhole = false } label: {
                    Label(isChinese ? "正在显示整段视频 · 回到剪辑部分" : "Showing the whole clip · Back to the trimmed part",
                          systemImage: "scissors")
                        .font(.footnote.weight(.semibold))
                }
                .buttonStyle(.plain)
                .foregroundStyle(Color.orange)
                .accessibilityIdentifier("\(id).player.trim.back")
            }
            ClipMomentDetail(moments: moments, selected: selected, window: window, playback: playback,
                             identifier: id, canEdit: canEdit, onEdit: { edit($0) })
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("\(id).moments")
        .sheet(item: $draft) { form in
            // A sheet inside the viewer's sheet: the store is handed on explicitly.
            ClipMomentForm(draft: form, now: playback.time, loop: playback.loop, identifier: id,
                           onSave: { save($0) }, onDelete: deleter(for: form))
                .environmentObject(dataManager)
                .presentationDetents([.medium, .large])
        }
    }

    // MARK: Trim

    /// The clip's in and out points. Orange while the clip is trimmed.
    private func trimMenu(_ stored: ClipTrim?) -> some View {
        let trimmed = stored != nil
        return Menu {
            Button { setStart() } label: {
                Label(isChinese ? "从当前画面开始" : "Start the clip here", systemImage: "arrow.right.to.line")
            }
            .accessibilityIdentifier("\(id).player.trim.start")
            Button { setEnd() } label: {
                Label(isChinese ? "到当前画面结束" : "End the clip here", systemImage: "arrow.left.to.line")
            }
            .accessibilityIdentifier("\(id).player.trim.end")
            if playback.loop != nil {
                Button { trimToLoop() } label: {
                    Label(isChinese ? "剪到标记的循环（A–B）" : "Trim to the marked loop (A–B)", systemImage: "repeat")
                }
                .accessibilityIdentifier("\(id).player.trim.loop")
            }
            if trimmed {
                Divider()
                Button { showsWhole.toggle() } label: {
                    Label(showsWhole ? (isChinese ? "回到剪辑部分" : "Back to the trimmed part")
                                     : (isChinese ? "暂时显示整段视频" : "Show the whole clip for now"),
                          systemImage: "arrow.left.and.right")
                }
                .accessibilityIdentifier("\(id).player.trim.whole")
                Button(role: .destructive) { store(nil) } label: {
                    Label(isChinese ? "取消剪辑（恢复整段）" : "Remove the trim (whole clip)", systemImage: "xmark")
                }
                .accessibilityIdentifier("\(id).player.trim.clear")
            }
        } label: {
            Image(systemName: "scissors")
                .font(.subheadline.weight(.bold))
                .frame(minWidth: 40, minHeight: 36)
                .foregroundStyle(trimmed ? Color.white : Color.primary)
                .background(RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(trimmed ? Color.orange : Color(.tertiarySystemFill)))
        }
        .accessibilityLabel(trimmed ? (isChinese ? "剪辑（已剪）" : "Trim (trimmed)") : (isChinese ? "剪辑" : "Trim"))
        .accessibilityIdentifier("\(id).player.trim")
    }

    private func setStart() {
        store(ClipMoments.settingStart(playback.time, of: clip?.trim, duration: playback.duration, frame: playback.frame))
    }

    private func setEnd() {
        store(ClipMoments.settingEnd(playback.time, of: clip?.trim, duration: playback.duration, frame: playback.frame))
    }

    private func trimToLoop() {
        guard let loop = playback.loop else { return }
        store(ClipMoments.trim(start: loop.lowerBound, end: loop.upperBound, duration: playback.duration, frame: playback.frame))
        // The part repeats by itself now: the marks that made it are done.
        playback.clearLoop()
    }

    /// The two times are synced. The original stays untouched.
    private func store(_ trim: ClipTrim?) {
        let clip = clipId
        dataManager.setClips(of: owner) { $0 = SessionClips.setting(trim: trim, onClip: clip, in: $0) }
        showsWhole = false
    }

    // MARK: Moments

    private var markButton: some View {
        Button { mark() } label: {
            HStack(spacing: 4) {
                Image(systemName: "bookmark.fill").font(.caption.weight(.bold))
                Text(isChinese ? "标记" : "Moment").font(.subheadline.weight(.semibold))
            }
            .padding(.horizontal, 10)
            .frame(minHeight: 36)
            .foregroundStyle(Color.primary)
            .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Color(.tertiarySystemFill)))
        }
        .buttonStyle(.plain)
        .keyboardShortcut("k", modifiers: [])
        .accessibilityLabel(isChinese ? "标记这一刻" : "Mark this moment")
        .accessibilityIdentifier("\(id).moment.add")
    }

    /// The frame on screen becomes a moment — or, with A and B marked, the
    /// stretch between them. The clip stops so the name is typed on that frame.
    private func mark() {
        let loop = playback.loop
        playback.pause()
        if let loop {
            draft = ClipMomentDraft(time: loop.lowerBound, end: loop.upperBound)
        } else {
            draft = ClipMomentDraft(time: playback.time)
        }
    }

    private func edit(_ moment: ClipMoment) {
        playback.pause()
        draft = ClipMomentDraft(momentId: moment.id, name: moment.name, note: moment.note ?? "",
                                time: moment.time, end: moment.end)
    }

    private func deleter(for draft: ClipMomentDraft) -> (() -> Void)? {
        guard let momentId = draft.momentId else { return nil }
        return { delete(momentId) }
    }

    private func save(_ draft: ClipMomentDraft) {
        guard let moment = ClipMoments.moment(id: draft.momentId ?? UUID(), name: draft.name, note: draft.note,
                                              time: draft.time, end: draft.end,
                                              duration: playback.duration, frame: playback.frame) else { return }
        let clip = clipId
        dataManager.setClips(of: owner) { $0 = SessionClips.setting(moment, onClip: clip, in: $0) }
        selected = moment.id
    }

    private func delete(_ momentId: UUID) {
        let clip = clipId
        dataManager.setClips(of: owner) { $0 = SessionClips.removing(moment: momentId, fromClip: clip, in: $0) }
        if selected == momentId { selected = nil }
    }

    /// The picture goes to the moment: a single frame stops there, a stretch
    /// repeats. One outside the trimmed part shows the whole clip for now.
    private func open(_ moment: ClipMoment) {
        selected = moment.id
        if clip?.trim != nil, !ClipMoments.isInside(moment, window: playback.window, frame: playback.frame) {
            requestedMoment = moment
            showsWhole = true
            playback.setTrim(nil)
        }
        if let stretch = ClipMoments.loop(of: moment, frame: playback.frame, duration: playback.duration) {
            playback.repeatStretch(stretch)
        } else {
            playback.jump(to: moment.time)
        }
    }
}

/// Which moment the bar speaks of: the one the picture is on, else the one
/// last opened.
private func shownMoment(_ moments: [ClipMoment], selected: UUID?, playback: ClipPlayback) -> ClipMoment? {
    ClipMoments.current(at: playback.time, in: moments, frame: playback.frame)
        ?? moments.first { $0.id == selected }
}

/// The clip's moments as chips, in the clip's order.
private struct ClipMomentChips: View {
    let moments: [ClipMoment]
    let selected: UUID?
    let window: ClosedRange<Double>
    let playback: ClipPlayback
    let identifier: String
    let canEdit: Bool
    var onOpen: (ClipMoment) -> Void
    var onEdit: (ClipMoment) -> Void
    var onDelete: (ClipMoment) -> Void

    private var isChinese: Bool { LocalizationManager.shared.currentLanguage == .chinese }

    var body: some View {
        let shown = shownMoment(moments, selected: selected, playback: playback)
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(moments) { moment in
                    chip(moment, on: shown?.id == moment.id)
                }
            }
        }
    }

    private func chip(_ moment: ClipMoment, on: Bool) -> some View {
        let outside = !ClipMoments.isInside(moment, window: window, frame: playback.frame)
        let name = moment.name.isEmpty ? ClipMoments.label(moment) : moment.name
        return Button { onOpen(moment) } label: {
            HStack(spacing: 5) {
                if moment.end != nil {
                    Image(systemName: "repeat").font(.caption2.weight(.bold))
                }
                Text(ClipTime.label(moment.time))
                    .font(.caption.monospacedDigit())
                    .opacity(0.75)
                Text(name)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
            }
            .padding(.horizontal, 10)
            .frame(minHeight: 36)
            .foregroundStyle(on ? Color.white : Color.primary)
            .background(RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(on ? Color.accentColor : Color(.tertiarySystemFill)))
            .opacity(outside ? 0.5 : 1)
        }
        .buttonStyle(.plain)
        .contextMenu {
            if canEdit {
                Button { onEdit(moment) } label: {
                    Label(isChinese ? "编辑…" : "Edit…", systemImage: "pencil")
                }
                Button(role: .destructive) { onDelete(moment) } label: {
                    Label(isChinese ? "删除这个标记" : "Delete this moment", systemImage: "trash")
                }
            }
        }
        .accessibilityLabel(ClipMoments.label(moment) + ", " + name)
        .accessibilityValue(outside ? (isChinese ? "在剪辑部分之外" : "Outside the trimmed part") : "")
        .accessibilityAddTraits(on ? .isSelected : [])
        .accessibilityIdentifier("\(identifier).moment")
    }
}

/// The moment the picture is on (else the one last opened): where it is, its
/// name, its note, and the pencil.
private struct ClipMomentDetail: View {
    let moments: [ClipMoment]
    let selected: UUID?
    let window: ClosedRange<Double>
    let playback: ClipPlayback
    let identifier: String
    let canEdit: Bool
    var onEdit: (ClipMoment) -> Void

    private var isChinese: Bool { LocalizationManager.shared.currentLanguage == .chinese }

    var body: some View {
        // A clip with moments always keeps this line's room: the line comes
        // and goes as the clip plays through a moment, and without the room
        // the picture and every control above it jumped each time (seen on
        // the iPad mini: a tap aimed at a chip landed on the frame-step button).
        if !moments.isEmpty {
            Group {
                if let moment = shownMoment(moments, selected: selected, playback: playback) {
                    detail(moment)
                } else {
                    Text(isChinese ? "点一个标记，画面就会跳到那里。" : "Tap a moment to go to it.")
                        .font(.footnote)
                        .foregroundStyle(.tertiary)
                }
            }
            .frame(maxWidth: .infinity, minHeight: 40, alignment: .topLeading)
        }
    }

    private func detail(_ moment: ClipMoment) -> some View {
        let outside = !ClipMoments.isInside(moment, window: window, frame: playback.frame)
        return HStack(alignment: .top, spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text(ClipMoments.label(moment) + (moment.name.isEmpty ? "" : " · " + moment.name))
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.secondary)
                if let note = moment.trimmedNote {
                    Text(note)
                        .font(.subheadline)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("\(identifier).moment.note")
                }
                if outside {
                    Text(isChinese ? "在剪辑部分之外" : "Outside the trimmed part")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 4)
            if canEdit {
                Button { onEdit(moment) } label: {
                    Image(systemName: "pencil")
                        .font(.subheadline.weight(.semibold))
                        .frame(width: 44, height: 36)
                        .foregroundStyle(Color.primary)
                        .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Color(.tertiarySystemFill)))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(isChinese ? "编辑这个标记" : "Edit this moment")
                .accessibilityIdentifier("\(identifier).moment.edit")
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("\(identifier).moment.detail")
    }
}

/// A new moment, or an existing one's name, note and place.
struct ClipMomentForm: View {
    @State var draft: ClipMomentDraft
    /// The frame on screen, and the marked loop when there is one — where
    /// "move it" puts the moment.
    let now: Double
    let loop: ClosedRange<Double>?
    let identifier: String
    var onSave: (ClipMomentDraft) -> Void
    var onDelete: (() -> Void)?
    @Environment(\.dismiss) private var dismiss
    @State private var confirmingDelete = false
    @FocusState private var nameFocused: Bool

    private var isChinese: Bool { LocalizationManager.shared.currentLanguage == .chinese }
    private var trimmedName: String { draft.name.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var isNew: Bool { draft.momentId == nil }
    private var place: String {
        if let end = draft.end, end > draft.time { return ClipTime.label(draft.time) + "–" + ClipTime.label(end) }
        return ClipTime.label(draft.time)
    }
    private var onTheLoop: Bool {
        guard let loop, let end = draft.end else { return false }
        return abs(loop.lowerBound - draft.time) < 0.0005 && abs(loop.upperBound - end) < 0.0005
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField(isChinese ? "名称，例如：外侧脚蹬地" : "Name, for example: Plants the outside foot", text: $draft.name)
                        .focused($nameFocused)
                        .submitLabel(.done)
                        .onSubmit { save() }
                        .accessibilityIdentifier("\(identifier).momentForm.name")
                    TextField(isChinese ? "这里要看什么（可选）" : "What to see here (optional)", text: $draft.note, axis: .vertical)
                        .lineLimit(2...6)
                        .accessibilityIdentifier("\(identifier).momentForm.note")
                }

                Section {
                    LabeledContent(isChinese ? "位置" : "Where") {
                        Text(place).monospacedDigit()
                    }
                    .accessibilityIdentifier("\(identifier).momentForm.place")
                    if !isNew, draft.end != nil || abs(now - draft.time) >= 0.0005 {
                        Button {
                            draft.time = now
                            draft.end = nil
                        } label: {
                            Text(isChinese ? "移到当前画面（\(ClipTime.label(now))）" : "Move to the frame on screen (\(ClipTime.label(now)))")
                        }
                        .accessibilityIdentifier("\(identifier).momentForm.moveHere")
                    }
                    if let loop, !onTheLoop {
                        Button {
                            draft.time = loop.lowerBound
                            draft.end = loop.upperBound
                        } label: {
                            Text(isChinese ? "用标记的循环（\(ClipTime.label(loop.lowerBound))–\(ClipTime.label(loop.upperBound))）"
                                           : "Use the marked loop (\(ClipTime.label(loop.lowerBound))–\(ClipTime.label(loop.upperBound)))")
                        }
                        .accessibilityIdentifier("\(identifier).momentForm.useLoop")
                    }
                    if draft.end != nil {
                        Button { draft.end = nil } label: {
                            Text(isChinese ? "只保留起始这一帧" : "Keep only its first frame")
                        }
                        .accessibilityIdentifier("\(identifier).momentForm.singleFrame")
                    }
                } footer: {
                    Text(draft.end == nil
                         ? (isChinese ? "单独一帧：打开时画面停在这里。想保存一段会重复播放的画面，先用 A 和 B 标出这一段，再点“标记”。"
                                      : "A single frame: opening the moment stops the clip there. For a stretch that repeats, mark A and B around it first, then tap Moment.")
                         : (isChinese ? "一段画面：打开时只重复播放这一段。"
                                      : "A stretch: opening the moment repeats just this part."))
                }

                if onDelete != nil {
                    Section {
                        Button(role: .destructive) { confirmingDelete = true } label: {
                            Text(isChinese ? "删除这个标记" : "Delete this moment")
                        }
                        .accessibilityIdentifier("\(identifier).momentForm.delete")
                    }
                }
            }
            .navigationTitle(isNew ? (isChinese ? "新的标记" : "New Moment") : (isChinese ? "编辑标记" : "Edit Moment"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(isChinese ? "取消" : "Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(isNew ? (isChinese ? "添加" : "Add") : (isChinese ? "保存" : "Save")) { save() }
                        .disabled(trimmedName.isEmpty)
                        .accessibilityIdentifier("\(identifier).momentForm.save")
                }
            }
            .confirmationDialog(isChinese ? "删除这个标记？" : "Delete this moment?",
                                isPresented: $confirmingDelete, titleVisibility: .visible) {
                Button(isChinese ? "删除" : "Delete", role: .destructive) {
                    onDelete?()
                    dismiss()
                }
            } message: {
                Text(isChinese ? "只删除这个标记和它的备注，视频不受影响。" : "Only the mark and its note are removed. The clip is untouched.")
            }
            .onAppear { if isNew { nameFocused = true } }
        }
    }

    private func save() {
        guard !trimmedName.isEmpty else { return }
        onSave(draft)
        dismiss()
    }
}
