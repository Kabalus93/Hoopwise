import SwiftUI

// MANAGE VISUALS (LEDGER DRL-042; the iPhone's DrillMediaEditorSheet): every
// drawing, photo and video kept on a drill, in their order. Drag to reorder,
// rename a drawing (its name is the toggle's word on the drill page), delete
// (asks — the file goes with it). Reorder and rename are one undo step each.

struct DrillVisualsSheet: View {
    @EnvironmentObject private var data: DataManager
    @Environment(\.dismiss) private var dismiss
    @Environment(\.undoManager) private var undoManager
    let drillId: UUID

    @State private var deleting: DrillMedia?
    @State private var names: [UUID: String] = [:]

    private var media: [DrillMedia] {
        (data.drills.first { $0.id == drillId }?.media ?? []).sorted { $0.sortOrder < $1.sortOrder }
    }

    var body: some View {
        let media = media
        VStack(alignment: .leading, spacing: 0) {
            Text(tr("Manage Visuals", "管理图片与视频")).font(.mac(.title2)).padding(16)
            List {
                ForEach(media) { m in
                    HStack(spacing: 10) {
                        Image(systemName: icon(m)).frame(width: 22).foregroundStyle(.secondary)
                        TextField(tr("Name", "名称"), text: Binding(get: { names[m.id] ?? m.caption ?? "" }, set: { names[m.id] = $0 }),
                                  prompt: Text(kind(m)))
                            .textFieldStyle(.plain)
                            .onSubmit { rename(m) }
                        Spacer()
                        Text(kind(m)).font(.caption).foregroundStyle(.secondary)
                        Button { deleting = m } label: { Image(systemName: "trash") }
                            .buttonStyle(.borderless)
                            .help(tr("Delete", "删除"))
                    }
                    .accessibilityIdentifier("drill.visuals.row")
                }
                .onMove { from, to in move(from: from, to: to) }
            }
            .listStyle(.inset(alternatesRowBackgrounds: true))
            Divider()
            HStack {
                Text(tr("Drag to reorder. Return saves a name.", "拖动排序。回车保存名称。")).font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button(tr("Done", "完成")) { for m in media { rename(m) }; dismiss() }.keyboardShortcut(.defaultAction)
            }
            .padding(12)
        }
        .frame(width: 520, height: 460)
        .confirmationDialog(tr("Delete this visual?", "删除这个图片或视频？"), isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
                            titleVisibility: .visible) {
            Button(tr("Delete", "删除"), role: .destructive) { if let deleting { data.deleteDrillMedia(deleting) } }
        } message: {
            Text(tr("It is removed from the drill and from this Mac. This can't be undone.", "它会从训练和这台 Mac 上删除，无法恢复。"))
        }
        .accessibilityIdentifier("drill.visuals")
    }

    private func icon(_ m: DrillMedia) -> String {
        if DrillDrawingMedia.drawing(for: m) != nil { return "pencil.and.scribble" }
        switch m.kind { case .videoClip: return "video"; case .image: return "photo"; default: return "link" }
    }

    private func kind(_ m: DrillMedia) -> String {
        if DrillDrawingMedia.drawing(for: m) != nil { return tr("Drawing", "图") }
        switch m.kind { case .videoClip: return tr("Video", "视频"); case .image: return tr("Photo", "照片"); default: return tr("Link", "链接") }
    }

    private func rename(_ m: DrillMedia) {
        guard let typed = names[m.id] else { return }
        let new = typed.trimmingCharacters(in: .whitespacesAndNewlines)
        let old = m.caption ?? ""
        guard new != old else { return }
        setCaption(m.id, new.isEmpty ? nil : new, undoTo: old.isEmpty ? nil : old)
    }

    private func setCaption(_ id: UUID, _ caption: String?, undoTo previous: String?) {
        guard var m = media.first(where: { $0.id == id }) else { return }
        m.caption = caption
        data.updateDrillMedia(m)
        names[id] = nil
        undoManager?.registerUndo(withTarget: data) { _ in setCaption(id, previous, undoTo: caption) }
        undoManager?.setActionName(tr("Rename", "重命名"))
    }

    private func move(from: IndexSet, to: Int) {
        let before = media.map(\.id)
        var ids = before
        ids.move(fromOffsets: from, toOffset: to)
        reorder(ids, undoTo: before)
    }

    private func reorder(_ ids: [UUID], undoTo previous: [UUID]) {
        data.reorderDrillMedia(forDrillId: drillId, orderedIds: ids)
        undoManager?.registerUndo(withTarget: data) { _ in reorder(previous, undoTo: ids) }
        undoManager?.setActionName(tr("Reorder", "排序"))
    }
}
