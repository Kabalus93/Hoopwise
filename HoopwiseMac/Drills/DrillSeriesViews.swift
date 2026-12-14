import SwiftUI

// SERIES (LEDGER DRL-090…095): ladders of drills, easiest first — a series is
// a personal drill record tagged kind:series (its levels in tags; the drills
// themselves are never touched). The list (library series read-only), a
// series' page (name, summary, which block it plans into, numbered levels —
// move, remove, add from the library), Delete Series (the drills stay).
// And NEW MEDIA DRILL (DRL-096): a name and what to look for; its clips are
// added on its page from Photos or Files.

struct DrillSeriesList: View {
    @EnvironmentObject private var data: DataManager
    @Environment(\.dismiss) private var dismiss
    var open: (UUID) -> Void = { _ in }
    @State private var selected: UUID?
    @State private var naming = false
    @State private var newName = ""

    var body: some View {
        let all = DrillSeries.all(in: data.drills)
        HStack(spacing: 0) {
            List(selection: $selected) {
                Section(tr("Yours", "你的")) {
                    ForEach(all.filter { !$0.isLibrary }) { s in row(s).tag(s.id) }
                }
                Section(tr("From the library", "来自训练库")) {
                    ForEach(all.filter(\.isLibrary)) { s in row(s).tag(s.id) }
                }
            }
            .listStyle(.inset)
            .frame(width: 260)
            Divider()
            Group {
                if let id = selected, let s = all.first(where: { $0.id == id }) {
                    DrillSeriesPage(seriesId: s.id, open: { open($0); dismiss() }, deleted: { selected = nil }).id(id)
                } else {
                    ContentUnavailableView(tr("Choose a Series", "选择一个系列"), systemImage: "stairs",
                                           description: Text(tr("A ladder of drills, easiest first. A phase can spread a whole series over its sessions.",
                                                                "一组由易到难的训练。阶段可以把整个系列分到各节课里。")))
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(width: 860, height: 600)
        .toolbar {
            ToolbarItem { Button(tr("New Series…", "新系列…")) { newName = ""; naming = true }.accessibilityIdentifier("series.new") }
            ToolbarItem(placement: .confirmationAction) { Button(tr("Done", "完成")) { dismiss() } }
        }
        .alert(tr("New Series", "新系列"), isPresented: $naming) {
            TextField(tr("Name", "名称"), text: $newName)
            Button(tr("Create", "创建")) {
                let name = newName.trimmingCharacters(in: .whitespaces)
                guard !name.isEmpty else { return }
                let series = DrillSeries(name: name)
                data.addDrill(series.applied(to: DrillItem(id: series.id, name: name, category: .skills)))
                selected = series.id
            }
            Button(tr("Cancel", "取消"), role: .cancel) {}
        }
    }

    private func row(_ s: DrillSeries) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(s.displayName)
            Text(tr("\(s.levels.count) levels", "\(s.levels.count) 级")).font(.caption).foregroundStyle(.secondary)
        }
        .accessibilityIdentifier("series.row")
    }
}

struct DrillSeriesPage: View {
    @EnvironmentObject private var data: DataManager
    let seriesId: UUID
    var open: (UUID) -> Void = { _ in }
    var deleted: () -> Void = {}
    @State private var adding = false
    @State private var confirmingDelete = false
    @State private var query = ""

    private var record: DrillItem? { data.drills.first { $0.id == seriesId } }
    private var series: DrillSeries? { record.flatMap(DrillSeries.init(drill:)) }

    var body: some View {
        if let series, let record {
            Form {
                Section {
                    if series.isLibrary {
                        Text(series.displayName).font(.title3.weight(.semibold))
                        if !series.displaySummary.isEmpty { Text(series.displaySummary).foregroundStyle(.secondary) }
                    } else {
                        TextField(tr("Name", "名称"), text: Binding(get: { series.name }, set: { v in change { $0.name = v } }))
                        TextField(tr("What it builds", "练什么"), text: Binding(get: { series.summary }, set: { v in change { $0.summary = v } }), axis: .vertical)
                        Picker(tr("Plans into", "排进"), selection: Binding(get: { series.block }, set: { v in change { $0.block = v } })) {
                            Text(tr("Warm-up", "热身")).tag(PhaseDrillEditing.Block.warmup)
                            Text(tr("Skills", "技术")).tag(PhaseDrillEditing.Block.skills)
                        }
                        .pickerStyle(.segmented)
                    }
                }
                Section(tr("Levels, easiest first", "各级，由易到难")) {
                    ForEach(Array(series.levels.enumerated()), id: \.element) { i, id in
                        HStack {
                            Text("\(i + 1)").monospacedDigit().frame(width: 22).foregroundStyle(.secondary)
                            Button(data.drills.first { $0.id == id }?.localizedName ?? tr("A drill since deleted", "已删除的训练")) { open(id) }
                                .buttonStyle(.link)
                            Spacer()
                            if !series.isLibrary {
                                Button { change { $0.levels.swapAt(i, i - 1) } } label: { Image(systemName: "arrow.up") }.disabled(i == 0)
                                Button { change { $0.levels.swapAt(i, i + 1) } } label: { Image(systemName: "arrow.down") }.disabled(i == series.levels.count - 1)
                                Button { change { $0.levels.remove(at: i) } } label: { Image(systemName: "minus.circle") }
                            }
                        }
                        .buttonStyle(.borderless)
                    }
                    if !series.isLibrary {
                        Button(tr("Add a Level…", "添加一级…")) { adding = true }.accessibilityIdentifier("series.addLevel")
                    }
                }
                if !series.isLibrary {
                    Section {
                        Button(tr("Delete Series…", "删除系列…"), role: .destructive) { confirmingDelete = true }
                    } footer: {
                        Text(tr("The drills stay in the library.", "训练仍留在训练库里。")).font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
            .formStyle(.grouped)
            .sheet(isPresented: $adding) { levelPicker(series) }
            .confirmationDialog(tr("Delete this series?", "删除这个系列？"), isPresented: $confirmingDelete, titleVisibility: .visible) {
                Button(tr("Delete Series", "删除系列"), role: .destructive) { data.deleteDrill(record); deleted() }
            }
        }
    }

    private func change(_ body: (inout DrillSeries) -> Void) {
        guard let record, var s = DrillSeries(drill: record) else { return }
        body(&s)
        data.updateDrill(s.applied(to: record))
    }

    private func levelPicker(_ series: DrillSeries) -> some View {
        VStack(spacing: 0) {
            TextField(tr("Search drills", "搜索训练"), text: $query).textFieldStyle(.roundedBorder).padding(12)
            List(data.drills.filter { !$0.isHiddenFromLibrary && !series.levels.contains($0.id)
                && (query.isEmpty || DrillFinder.typedMatch(query, in: [$0.localizedName, $0.name])) }.prefix(200)) { d in
                Button { change { $0.levels.append(d.id) }; adding = false } label: { DrillRow(drill: d) }
                    .buttonStyle(.plain)
            }
            Divider()
            HStack { Spacer(); Button(tr("Cancel", "取消")) { adding = false }.keyboardShortcut(.cancelAction) }.padding(12)
        }
        .frame(width: 460, height: 520)
    }
}

/// A media drill: a name and what to look for; its clips go on its page.
struct NewMediaDrillSheet: View {
    @EnvironmentObject private var data: DataManager
    @Environment(\.dismiss) private var dismiss
    var created: (UUID) -> Void = { _ in }
    @State private var name = ""
    @State private var summary = ""

    var body: some View {
        VStack(spacing: 0) {
            Form {
                Section {
                    TextField(tr("Name", "名称"), text: $name).accessibilityIdentifier("mediaDrill.name")
                    TextField(tr("What to look for", "看什么"), text: $summary, axis: .vertical).lineLimit(2...5)
                } header: {
                    Text(tr("New Media Drill", "新视频训练"))
                } footer: {
                    Text(tr("Its clips are added on its page, from Photos or Files; the footage stays in Photos.", "视频片段在它的页面上从照片或文件添加；视频仍留在照片里。"))
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            .formStyle(.grouped)
            Divider()
            HStack {
                Spacer()
                Button(tr("Cancel", "取消"), role: .cancel) { dismiss() }.keyboardShortcut(.cancelAction)
                Button(tr("Create", "创建")) {
                    let id = UUID()
                    data.addDrill(DrillItem.mediaDrill(id: id, name: name.trimmingCharacters(in: .whitespaces), description: summary, clips: [], media: []))
                    dismiss()
                    created(id)
                }
                .keyboardShortcut(.defaultAction)
                .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
            }
            .padding(14)
        }
        .frame(width: 440, height: 300)
    }
}
