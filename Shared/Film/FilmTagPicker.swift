import SwiftUI
import SwiftData

// Lifted from Hoopwise/Views/Hub/FilmCutScreen.swift (14 Dec 2026) so the Mac
// files clips the same way. Unchanged.

private var isChinese: Bool { LocalizationManager.shared.currentLanguage == .chinese }

// MARK: - Where a clip is filed

/// Plays, athletes, drills and the players you study, to file a clip under.
/// A tap adds or removes; Done keeps the choice.
struct FilmTagPicker: View {
    @Binding var tags: [FilmTag]
    @EnvironmentObject var dataManager: DataManager
    @Environment(\.dismiss) private var dismiss
    @State private var kind: FilmTag.Kind = .play
    @State private var search = ""
    @State private var plays: [JournalPlay] = []
    @State private var draft: [FilmTag] = []

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Picker("", selection: $kind) {
                        Text(isChinese ? "战术" : "Plays").tag(FilmTag.Kind.play)
                        Text(isChinese ? "学员" : "Athletes").tag(FilmTag.Kind.athlete)
                        Text(isChinese ? "训练" : "Drills").tag(FilmTag.Kind.drill)
                        Text(isChinese ? "球员" : "Players").tag(FilmTag.Kind.study)
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets())
                    .accessibilityIdentifier("film.picker.kind")
                }
                switch kind {
                case .play: playRows
                case .athlete: athleteRows
                case .drill: drillRows
                case .study: studyRows
                }
            }
            #if canImport(UIKit)
            .searchable(text: $search, placement: .navigationBarDrawer(displayMode: .always))
            #else
            .searchable(text: $search)
            #endif
            .navigationTitle(isChinese ? "归档到" : "File under")
            .navigationBarTitleDisplayModeCompat(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(isChinese ? "取消" : "Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(isChinese ? "完成" : "Done") { tags = draft; dismiss() }
                        .accessibilityIdentifier("film.picker.done")
                }
            }
            .onAppear {
                draft = tags
                plays = ((try? dataManager.modelContext.fetch(FetchDescriptor<JournalPlay>())) ?? [])
                    .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
            }
            .macSheetSize(width: 520, height: 620)
        }
        .presentationSizing(.page)
    }

    private var query: String { search.trimmingCharacters(in: .whitespacesAndNewlines) }

    @ViewBuilder
    private var playRows: some View {
        let list = query.isEmpty ? plays : plays.filter { SearchText.matches($0.name, query) }
        if list.isEmpty { emptyRow(isChinese ? "没有战术" : "No plays") }
        ForEach(list, id: \.persistentModelID) { play in
            toggleRow(FilmTag(kind: .play, ref: play.planRef.key, label: play.name), title: play.name, detail: nil)
        }
    }

    @ViewBuilder
    private var athleteRows: some View {
        let list = dataManager.students
            .filter { query.isEmpty || $0.matchesSearch(query) }
            .sorted { $0.primaryDisplayName.localizedStandardCompare($1.primaryDisplayName) == .orderedAscending }
        if list.isEmpty { emptyRow(isChinese ? "没有学员" : "No athletes") }
        ForEach(list) { student in
            toggleRow(FilmTag(kind: .athlete, ref: student.id.uuidString, label: student.primaryDisplayName),
                      title: student.primaryDisplayName, detail: student.secondaryNameLine)
        }
    }

    @ViewBuilder
    private var drillRows: some View {
        let list = dataManager.drills
            .filter { !$0.isHiddenFromLibrary && !$0.isSeries }
            .filter { query.isEmpty || SearchText.matches($0.localizedName, query) || SearchText.matches($0.name, query) }
            .sorted { $0.localizedName.localizedStandardCompare($1.localizedName) == .orderedAscending }
        if list.isEmpty { emptyRow(isChinese ? "没有训练" : "No drills") }
        ForEach(list.prefix(query.isEmpty ? 80 : 200)) { drill in
            toggleRow(FilmTag(kind: .drill, ref: drill.id.uuidString, label: drill.localizedName),
                      title: drill.localizedName, detail: drill.isLibraryDrill ? nil : (isChinese ? "个人" : "Personal"))
        }
        if query.isEmpty, list.count > 80 {
            emptyRow(isChinese ? "输入名称查找更多训练" : "Type a name to find more drills")
        }
    }

    @ViewBuilder
    private var studyRows: some View {
        let list = dataManager.studyPlayers.filter { query.isEmpty || SearchText.matches($0.name, query) }
        if list.isEmpty {
            emptyRow(isChinese ? "还没有研究的球员——在录像研究首页的“球员”里添加。" : "No players yet — add one under Players on the Film Study home.")
        }
        ForEach(list) { player in
            Section(player.name) {
                ForEach(player.aspects) { aspect in
                    toggleRow(FilmTag(kind: .study, ref: player.id.uuidString, aspect: aspect.id,
                                      label: "\(player.name) · \(aspect.name)"),
                              title: aspect.name, detail: nil)
                }
                ForEach(PlayerStudy.suggestions(for: player).prefix(4), id: \.self) { starter in
                    Button {
                        let name = starter.name(chinese: isChinese)
                        dataManager.setStudyPlayer(player.id) { $0 = PlayerStudy.adding(aspect: name, skill: starter.skill, to: $0) }
                        if let made = dataManager.studyPlayer(player.id)?.aspects.first(where: { $0.name == name }) {
                            draft = FilmStudy.adding(FilmTag(kind: .study, ref: player.id.uuidString, aspect: made.id,
                                                             label: "\(player.name) · \(made.name)"), to: draft)
                        }
                    } label: {
                        Label(starter.name(chinese: isChinese), systemImage: "plus").font(.subheadline)
                    }
                    .accessibilityIdentifier("film.picker.newAspect")
                }
            }
        }
    }

    private func toggleRow(_ tag: FilmTag, title: String, detail: String?) -> some View {
        let on = draft.contains { $0.sameTarget(as: tag) }
        return Button {
            if on { draft.removeAll { $0.sameTarget(as: tag) } } else { draft = FilmStudy.adding(tag, to: draft) }
        } label: {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).foregroundStyle(.primary)
                    if let detail, !detail.isEmpty { Text(detail).font(.caption).foregroundStyle(.secondary) }
                }
                Spacer()
                if on { Image(systemName: "checkmark").font(.body.weight(.semibold)).foregroundStyle(Color.accentColor) }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
        .accessibilityIdentifier("film.picker.row")
    }

    private func emptyRow(_ text: String) -> some View {
        Text(text).font(.footnote).foregroundStyle(.secondary)
    }
}
