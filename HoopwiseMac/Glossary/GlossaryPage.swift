import SwiftUI

// GLOSSARY (SPEC.md §4.14; LEDGER LEX-001…007): Dictionary — the sections
// (search across every term above them) | the section's terms, grouped, with
// its notes and the comparison table where it has one | the entry: term, other
// names, definition, the rulebooks' values, "means more than one thing", the
// terms it mentions as links, its sources (open in the browser). The content
// is the bundled researched glossary (English); read-only.

struct GlossaryPage: View {
    let model: WindowModel
    @SceneStorage("glossary.section") private var sectionTitle = ""
    @SceneStorage("glossary.entry") private var entryId = ""
    @State private var query = ""
    @State private var showingSources = false
    @State private var history: [String] = []
    @State private var comparing: Lexicon.Group?

    private let lexicon = Lexicon.shared
    private var section: Lexicon.Section? { lexicon.sections.first { $0.title == sectionTitle } }
    private var located: Lexicon.Located? { lexicon.all.first { $0.id == entryId } }

    var body: some View {
        GeometryReader { geo in
        // The two lists give way in a narrow window so the term keeps room.
        let wide = geo.size.width >= 900
        HStack(spacing: 0) {
            sectionsColumn.frame(width: wide ? 240 : 180)
            Divider()
            termsColumn.frame(width: wide ? 320 : 230)
            Divider()
            Group {
                if let located {
                    GlossaryEntry(item: located, open: open)
                        .id(located.id)
                } else {
                    ContentUnavailableView(tr("Choose a Term", "选择一个术语"), systemImage: "book",
                                           description: Text(tr("\(lexicon.entryCount) terms in \(lexicon.sections.count) sections",
                                                                "\(lexicon.sections.count) 个部分，共 \(lexicon.entryCount) 个术语")))
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        }
        .takingOpen(model) { route in
            guard case .lexicon(let stable) = route else { return false }
            if let item = lexicon.located(stableId: stable) { query = ""; open(item) }
            return true
        }
        .navigationTitle(tr("Glossary", "术语词典"))
        .searchable(text: $query, placement: .toolbar, prompt: Text(tr("Search all terms", "搜索全部术语")))
        .toolbar {
            ToolbarItem(placement: .navigation) {
                if !history.isEmpty {
                    Button { goBack() } label: { Label(tr("Previous Term", "上一个术语"), systemImage: "arrow.uturn.backward").labelStyle(.titleAndIcon) }
                        .help(tr("The term before", "上一个术语"))
                }
            }
            ToolbarItem(placement: .primaryAction) {
                Button { showingSources = true } label: { Label(tr("Sources", "来源"), systemImage: "books.vertical") }
                    .help(tr("Sources (\(lexicon.sources.count))", "来源（\(lexicon.sources.count)）"))
                    .accessibilityIdentifier("lexicon.sources")
            }
        }
        .sheet(isPresented: $showingSources) { GlossarySources() }
        .sheet(item: $comparing) { group in
            VStack(spacing: 0) {
                Text(group.title).font(.headline).padding(12)
                GlossaryCompare(group: group)
                Divider()
                HStack { Spacer(); Button(tr("Done", "完成")) { comparing = nil }.keyboardShortcut(.defaultAction) }.padding(12)
            }
            .frame(width: 900, height: 640)
        }
        .onAppear {
            if section == nil { sectionTitle = lexicon.sections.first?.title ?? "" }
            #if DEBUG
            if let term = ProcessInfo.processInfo.environment["HOOPWISE_LEXICON_TERM"],
               let found = lexicon.search(term).first { open(found) }
            #endif
        }
    }

    // MARK: - Columns

    private var sectionsColumn: some View {
        List(selection: Binding(get: { section?.title }, set: { if let t = $0 { sectionTitle = t; query = "" } })) {
            ForEach(lexicon.sections) { s in
                VStack(alignment: .leading, spacing: 2) {
                    Text(s.title).lineLimit(2)
                    Text(tr(plural(s.entryCount, "term"), "\(s.entryCount) 个术语")).font(.caption).foregroundStyle(.secondary)
                }
                .tag(s.title)
                .accessibilityIdentifier("lexicon.section")
            }
        }
        .listStyle(.sidebar)
    }

    @ViewBuilder
    private var termsColumn: some View {
        let q = query.trimmingCharacters(in: .whitespaces)
        if !q.isEmpty {
            let results = lexicon.search(q)
            List(selection: Binding(get: { located?.id }, set: { id in if let id, let r = results.first(where: { $0.id == id }) { open(r) } })) {
                Section(tr(plural(results.count, "result"), "\(results.count) 个结果")) {
                    ForEach(results.prefix(300)) { r in
                        termRow(r.entry, detail: r.section.title).tag(r.id).accessibilityIdentifier("lexicon.result")
                    }
                }
            }
            .listStyle(.inset)
            .overlay { if results.isEmpty { ContentUnavailableView.search(text: q) } }
        } else if let section {
            List(selection: Binding(get: { located?.id }, set: { id in
                if let id, let r = lexicon.all.first(where: { $0.id == id }) { open(r) }
            })) {
                if !section.note.isEmpty {
                    Text(section.note).font(.callout).foregroundStyle(.secondary).listRowSeparator(.hidden)
                }
                ForEach(section.groups) { group in
                    Section {
                        if group.kind == .compare {
                            Button(tr("See the Comparison Table…", "查看对照表…")) { comparing = group }.buttonStyle(.link)
                        }
                        ForEach(group.entries) { e in
                            termRow(e, detail: nil).tag(section.title + "/" + e.id).accessibilityIdentifier("lexicon.entry")
                        }
                    } header: {
                        Text(group.title)
                    } footer: {
                        if !group.note.isEmpty { Text(group.note).font(.caption) }
                    }
                }
            }
            .listStyle(.inset)
        }
    }

    private func termRow(_ e: Lexicon.Entry, detail: String?) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(e.term).font(.headline).lineLimit(1)
            Text(detail ?? e.definition).font(.caption).foregroundStyle(.secondary).lineLimit(2)
        }
        .padding(.vertical, 2)
    }

    private func open(_ item: Lexicon.Located) {
        if !entryId.isEmpty, entryId != item.id { history.append(entryId) }
        sectionTitle = item.section.title
        entryId = item.id
    }

    private func goBack() {
        guard let last = history.popLast(), let item = lexicon.all.first(where: { $0.id == last }) else { return }
        sectionTitle = item.section.title
        entryId = item.id
    }
}

/// One term.
struct GlossaryEntry: View {
    let item: Lexicon.Located
    let open: (Lexicon.Located) -> Void
    private let lexicon = Lexicon.shared

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(item.section.title + " · " + item.group.title).font(.caption).foregroundStyle(.secondary)
                    Text(item.entry.term).font(.mac(.largeTitle)).textSelection(.enabled)
                    if !item.entry.aka.isEmpty {
                        Text(tr("Also called ", "又称 ") + item.entry.aka).foregroundStyle(.secondary)
                    }
                }
                Text(item.entry.definition).font(.title3).textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("lexicon.definition")
                if let values = item.entry.values, let columns = item.group.columns, !values.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(tr("By Rulebook", "各规则")).font(.headline)
                        Grid(alignment: .leading, horizontalSpacing: 18, verticalSpacing: 6) {
                            ForEach(Array(zip(columns.dropFirst(), values)), id: \.0) { pair in
                                GridRow {
                                    Text(pair.0).font(.callout.weight(.semibold)).foregroundStyle(.secondary)
                                    Text(pair.1).textSelection(.enabled)
                                }
                            }
                        }
                    }
                }
                if let dispute = lexicon.dispute(for: item) {
                    Button { open(dispute) } label: {
                        Label(tr("This term means more than one thing", "这个术语有不同含义"), systemImage: "exclamationmark.bubble")
                    }
                    .buttonStyle(.link)
                }
                let related = lexicon.related(to: item)
                if !related.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(tr("Terms It Mentions", "提到的术语")).font(.headline)
                        FlowLayout(spacing: 8) {
                            ForEach(related) { r in
                                Button(r.entry.term) { open(r) }
                                    .buttonStyle(.bordered).controlSize(.small)
                                    .accessibilityIdentifier("lexicon.related")
                            }
                        }
                    }
                }
                if !item.entry.sources.isEmpty {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(tr("Sources", "来源")).font(.headline)
                        ForEach(item.entry.sources, id: \.self) { n in
                            if let s = lexicon.source(n) { GlossarySourceRow(source: s) }
                        }
                    }
                }
            }
            .padding(24)
            .frame(maxWidth: 760, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

struct GlossarySourceRow: View {
    let source: Lexicon.Source

    var body: some View {
        if let url = URL(string: source.url), url.scheme?.hasPrefix("http") == true {
            Link(destination: url) {
                Text("\(source.n). ").monospacedDigit() + Text(source.title)
            }
            .help(source.url)
        } else {
            Text("\(source.n). ").monospacedDigit() + Text(source.title)
        }
    }
}

struct GlossarySources: View {
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        VStack(spacing: 0) {
            List(Lexicon.shared.sources) { GlossarySourceRow(source: $0) }.listStyle(.inset)
            Divider()
            HStack { Spacer(); Button(tr("Done", "完成")) { dismiss() }.keyboardShortcut(.defaultAction) }.padding(12)
        }
        .frame(width: 620, height: 600)
    }
}

/// FIBA · NBA · NCAA side by side for a compare group.
struct GlossaryCompare: View {
    let group: Lexicon.Group

    var body: some View {
        let columns = group.columns ?? []
        ScrollView([.horizontal, .vertical]) {
            Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 10) {
                GridRow {
                    ForEach(columns, id: \.self) { Text($0).font(.headline) }
                }
                Divider().gridCellUnsizedAxes(.horizontal)
                ForEach(group.entries) { e in
                    GridRow {
                        Text(e.term).font(.callout.weight(.semibold))
                        ForEach(Array((e.values ?? []).enumerated()), id: \.offset) { _, v in
                            Text(v).font(.callout).frame(maxWidth: 260, alignment: .leading)
                        }
                    }
                    Divider().gridCellUnsizedAxes(.horizontal)
                }
            }
            .padding(20)
        }
        .navigationTitle(group.title)
    }
}
