import SwiftUI
import SwiftData

// PLAYS & RULES (LEDGER PLN-037): the plays the session works on and the game
// rules it plays under, as one section of the plan list. Plays are named by
// SessionPlayRef (a starter key or the play's creation time), so a play since
// deleted still reads by name. Not on a private session (its plan has clips).

/// Add plays: every play in the library by group, search, select several.
struct AddPlaysSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \JournalPlay.name) private var plays: [JournalPlay]
    let existing: [SessionPlayRef]
    let onAdd: ([SessionPlayRef]) -> Void

    @State private var query = ""
    @State private var selection = Set<PersistentIdentifier>()

    private var shown: [JournalPlay] {
        plays.filter { query.isEmpty || SearchText.matches($0.name, query) || SearchText.matches($0.concept, query) }
    }

    var body: some View {
        let groups = Dictionary(grouping: shown, by: { $0.category.group })
        VStack(spacing: 0) {
            HStack {
                Text(tr("Add Plays", "添加战术")).font(.headline)
                Spacer()
                TextField(tr("Search plays", "搜索战术"), text: $query)
                    .textFieldStyle(.roundedBorder).frame(width: 220)
            }
            .padding(14)
            Divider()
            if shown.isEmpty {
                ContentUnavailableView(plays.isEmpty ? tr("No Plays Yet", "还没有战术") : tr("No Matches", "没有匹配的战术"),
                                       systemImage: "sportscourt")
                    .frame(maxHeight: .infinity)
            } else {
                List(selection: $selection) {
                    ForEach(JournalPlayGroup.allCases.filter { groups[$0] != nil }) { group in
                        Section(jp(group.title)) {
                            ForEach(groups[group] ?? []) { play in
                                playRow(play).tag(play.persistentModelID)
                            }
                        }
                    }
                }
                .contextMenu(forSelectionType: PersistentIdentifier.self) { _ in } primaryAction: { ids in
                    selection = ids; add()
                }
            }
            Divider()
            HStack {
                Spacer()
                Button(tr("Cancel", "取消"), role: .cancel) { dismiss() }.keyboardShortcut(.cancelAction)
                Button(selection.isEmpty ? tr("Add", "添加") : tr("Add \(selection.count)", "添加 \(selection.count) 个")) { add() }
                    .keyboardShortcut(.defaultAction)
                    .disabled(selection.isEmpty)
            }
            .padding(14)
        }
        .frame(minWidth: 520, minHeight: 480)
    }

    private func playRow(_ play: JournalPlay) -> some View {
        let planned: Bool = existing.contains { play.isNamed(by: $0) }
        let kind: String = jp(play.category.label)
        return HStack {
            Text(play.name)
            if planned {
                Text(tr("In plan", "已在计划中")).font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Text(kind).font(.caption).foregroundStyle(.secondary)
        }
    }

    private func add() {
        let refs = plays.filter { selection.contains($0.persistentModelID) }
            .filter { play in !existing.contains { play.isNamed(by: $0) } }
            .map(\.planRef)
        onAdd(refs)
        dismiss()
    }
}

/// Add a rule: the coach's own words, a common one, or a library rule option
/// (this class's age first; it then reads in the app's language with how it runs).
struct AddRuleSheet: View {
    @Environment(\.dismiss) private var dismiss
    let age: ActivityAge?
    let existing: [SessionRule]
    let onAdd: (SessionRule) -> Void
    @State private var text = ""

    private var zh: Bool { LocalizationManager.shared.currentLanguage == .chinese }

    private var libraryRules: [(ActivityAge, [LibraryActivity])] {
        let rules = ActivityLibrary.shared.items.filter(\.isRule)
        var ages = ActivityAge.allCases
        if let age, let i = ages.firstIndex(of: age) { ages.remove(at: i); ages.insert(age, at: 0) }
        return ages.compactMap { a in
            let list = rules.filter { $0.age == a }
            return list.isEmpty ? nil : (a, list)
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                TextField(tr("Write a rule", "写一条规则"), text: $text)
                    .textFieldStyle(.roundedBorder)
                    .onSubmit(addTyped)
                Button(tr("Add", "添加"), action: addTyped)
                    .disabled(text.trimmingCharacters(in: .whitespaces).isEmpty)
            }
            .padding(14)
            Divider()
            List {
                Section(tr("Common", "常用")) {
                    ForEach(SessionRule.common(chinese: zh), id: \.self) { rule in
                        row(rule, has: existing.contains { $0.title == rule }) { add(SessionRule(text: rule)) }
                    }
                }
                ForEach(libraryRules, id: \.0) { age, rules in
                    Section(tr("Rule options · \(age.title)", "规则选项 · \(age.title)")) {
                        ForEach(rules, id: \.key) { a in
                            row(a.displayName, detail: a.localizedHowItRuns, has: existing.contains { $0.title == a.displayName }) {
                                add(SessionRule(text: a.name, libraryKey: a.key))
                            }
                        }
                    }
                }
            }
            Divider()
            HStack {
                Spacer()
                Button(tr("Done", "完成")) { dismiss() }.keyboardShortcut(.cancelAction)
            }
            .padding(14)
        }
        .frame(minWidth: 520, minHeight: 520)
    }

    private func row(_ title: String, detail: String? = nil, has: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                    if let detail, !detail.isEmpty {
                        Text(detail).font(.caption).foregroundStyle(.secondary).lineLimit(2)
                    }
                }
                Spacer()
                if has { Image(systemName: "checkmark").foregroundStyle(.secondary) }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(has)
    }

    private func addTyped() {
        let rule = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !rule.isEmpty else { return }
        add(SessionRule(text: rule))
    }

    private func add(_ rule: SessionRule) {
        onAdd(rule)
        dismiss()
    }
}
