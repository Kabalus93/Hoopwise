import SwiftUI
import ImageIO

/// Preview, then picture / PDF / print. `games` = the session's games; the
/// coach picks which of them the sheet adds up.
struct GameStatsShareSheet: View {
    let games: [SessionGame]
    /// Everyone who can be named: the class's athletes and any coach who played.
    let people: [Student]
    @Environment(\.dismiss) private var dismiss
    @State private var chosen: Set<UUID>
    @State private var faces: [UUID: UIImage] = [:]
    /// The page as last worked out — the preview reads it, never the
    /// games directly (it was rebuilt on every redraw).
    @State private var built: GameStatsSheetFacts?
    /// The export being made: one at a time, the button showing it.
    @State private var working: ExportKind?
    @State private var shareItem: ShareItem?
    @State private var failure: String?

    private enum ExportKind { case image, pdf, print }
    private struct ShareItem: Identifiable { let id = UUID(); let url: URL }
    /// What the page depends on: a change works it out again.
    private struct Inputs: Hashable {
        var chosen: Set<UUID>; var dark: Bool; var photos: Bool; var advanced: Bool; var byQuarter: Bool; var faces: Int
    }
    @AppStorage("gameStats.sheet.dark") private var dark = false
    @AppStorage("gameStats.sheet.photos") private var showsPhotos = true
    @AppStorage("gameStats.sheet.advanced") private var advanced = true
    @AppStorage("gameStats.sheet.quarters") private var byQuarter = true

    private var isChinese: Bool { LocalizationManager.shared.currentLanguage == .chinese }
    private var played: [SessionGame] {
        games.filter(GameStatsReport.played).sorted { $0.gameNumber < $1.gameNumber }
    }

    /// `selected` empty = every game with something recorded.
    init(games: [SessionGame], selected: Set<UUID> = [], people: [Student]) {
        self.games = games
        self.people = people
        let played = games.filter(GameStatsReport.played)
        var start = selected.intersection(Set(played.map(\.id)))
        if start.isEmpty {
            let scored = played.filter { g in g.playerStats.contains(where: \.hasStats) || g.teamScores.values.contains { $0 > 0 } }
            start = Set((scored.isEmpty ? played : scored).map(\.id))
        }
        _chosen = State(initialValue: start)
    }

    private var session: SessionEvent? {
        guard let id = games.first?.sessionId else { return nil }
        return SwiftDataManager.shared.sessionEvents.first { $0.id == id }
    }

    private func name(_ id: UUID, chinese: Bool) -> String? {
        if let s = people.first(where: { $0.id == id }) { return s.primaryName(chinese: chinese) }
        let dm = SwiftDataManager.shared
        if let s = dm.students.first(where: { $0.id == id }) { return s.primaryName(chinese: chinese) }
        if let c = dm.staffCoaches.first(where: { $0.id == id }) {
            return c.asGuestPlayer(dataManager: dm).primaryName(chinese: chinese)
        }
        return nil
    }

    private var facts: GameStatsSheetFacts {
        let zh = AreaLanguage.isChinese(.gameRecap)
        return GameStatsSheetFacts.make(games: played.filter { chosen.contains($0.id) }, session: session,
                                        name: { name($0, chinese: zh) }, faces: showsPhotos ? faces : [:],
                                        advanced: advanced, byQuarter: byQuarter, chinese: zh, dark: dark,
                                        organization: session.map { SwiftDataManager.shared.organizationScope.of($0) })
    }

    private var inputs: Inputs {
        Inputs(chosen: chosen, dark: dark, photos: showsPhotos, advanced: advanced, byQuarter: byQuarter, faces: faces.count)
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                if played.count > 1 { gamePicker }
                preview
            }
            .filmRoomPage()
            .safeAreaInset(edge: .bottom) {
                HStack(spacing: 10) {
                    action(isChinese ? "图片" : "Image", "photo", kind: .image, id: "gameStats.image")
                    action("PDF", "doc.richtext", kind: .pdf, id: "gameStats.pdf")
                    action(isChinese ? "打印" : "Print", "printer", kind: .print, id: "gameStats.print")
                }
                .disabled(built?.sheet.isEmpty ?? true)
                .padding(.horizontal, 16).padding(.vertical, 10)
                .background(.filmBar)
            }
            .navigationTitle(isChinese ? "技术统计单" : "Game stats sheet")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { options }
                ToolbarItem(placement: .confirmationAction) {
                    Button(isChinese ? "完成" : "Done") { dismiss() }
                }
            }
            .sheet(item: $shareItem) { item in
                ShareSheet(items: [item.url])
            }
            .alert(isChinese ? "无法导出" : "Couldn't export the sheet",
                   isPresented: Binding(get: { failure != nil }, set: { if !$0 { failure = nil } })) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(failure ?? "")
            }
            .task { loadFaces() }
            .task(id: inputs) { built = facts }
        }
    }

    @ViewBuilder
    private var preview: some View {
        if let built {
            GeometryReader { geo in
                let scale = max(0.1, min((geo.size.width - 32) / GameStatsSheetPage.size.width,
                                         (geo.size.height - 24) / GameStatsSheetPage.size.height))
                ScrollView(.vertical) {
                    VStack(spacing: 18) {
                        ForEach(Array(GameStatsSheetDocument.pages(built).enumerated()), id: \.offset) { _, page in
                            page
                                .compositingGroup()
                                .scaleEffect(scale)
                                .frame(width: GameStatsSheetPage.size.width * scale,
                                       height: GameStatsSheetPage.size.height * scale)
                                .shadow(color: .black.opacity(0.22), radius: 10, y: 4)
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                }
                .scrollBounceBehavior(.basedOnSize)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(isChinese ? "技术统计单预览" : "Game stats sheet preview")
                .accessibilityIdentifier("gameStats.preview")
            }
        } else {
            ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    /// Makes the file (on the main actor — ImageRenderer needs it), after
    /// the button has had a frame to show it is working; one at a time.
    private func export(_ kind: ExportKind) {
        guard working == nil, let facts = built, !facts.sheet.isEmpty else { return }
        working = kind
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(80))
            defer { working = nil }
            switch kind {
            case .image:
                guard let data = GameStatsSheetDocument.image(facts)?.jpegData(compressionQuality: 0.92), !data.isEmpty else {
                    failure = isChinese ? "图片没有生成。" : "The picture could not be drawn."
                    return
                }
                share(data, name: facts.fileStem + ".jpg")
            case .pdf:
                let data = GameStatsSheetDocument.pdf(facts)
                guard !data.isEmpty else {
                    failure = isChinese ? "PDF 没有生成。" : "The PDF could not be drawn."
                    return
                }
                share(data, name: facts.fileStem + ".pdf")
            case .print:
                let controller = UIPrintInteractionController.shared
                let info = UIPrintInfo(dictionary: nil)
                info.outputType = .general
                info.jobName = facts.fileStem
                controller.printInfo = info
                controller.printingItem = GameStatsSheetDocument.pdf(facts)
                controller.present(animated: true)
            }
        }
    }

    /// A fresh folder for every export: a file still being read by the
    /// last share is never written over.
    private func share(_ data: Data, name: String) {
        do {
            let dir = FileManager.default.temporaryDirectory
                .appendingPathComponent("GameStats", isDirectory: true)
                .appendingPathComponent(UUID().uuidString, isDirectory: true)
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            let url = dir.appendingPathComponent(name)
            try data.write(to: url, options: .atomic)
            shareItem = ShareItem(url: url)
        } catch {
            failure = error.localizedDescription
        }
    }

    /// Which games the sheet adds up: tap to take one out or put it back.
    private var gamePicker: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(played) { game in
                    let on = chosen.contains(game.id)
                    Button {
                        if on { if chosen.count > 1 { chosen.remove(game.id) } } else { chosen.insert(game.id) }
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: on ? "checkmark.circle.fill" : "circle")
                            Text(label(game)).lineLimit(1)
                        }
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(on ? Color.accentColor : Color.secondary)
                        .padding(.horizontal, 11).padding(.vertical, 7)
                        .background(on ? Color.accentColor.opacity(0.14) : Color(.tertiarySystemFill), in: .capsule)
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("gameStats.game.\(game.gameNumber)")
                    .accessibilityAddTraits(on ? .isSelected : [])
                }
            }
            .padding(.horizontal, 16).padding(.vertical, 10)
        }
    }

    private func label(_ game: SessionGame) -> String {
        let teams = game.activeTeams.isEmpty ? game.teams : game.activeTeams
        let head = isChinese ? "第\(game.gameNumber)场" : "Game \(game.gameNumber)"
        guard !game.gameType.isIndividual, teams.count == 2 else { return head }
        return "\(head) · \(game.score(for: teams[0].id))–\(game.score(for: teams[1].id))"
    }

    private var options: some View {
        Menu {
            Toggle(isOn: $advanced) { Label(isChinese ? "进阶数据" : "Advanced stats", systemImage: "function") }
            if chosen.count == 1, played.contains(where: { chosen.contains($0.id) && GameQuarters.isSplit($0) }) {
                Toggle(isOn: $byQuarter) { Label(isChinese ? "分节数据" : "Stats by quarter", systemImage: "square.split.2x2") }
            }
            Toggle(isOn: $showsPhotos) { Label(isChinese ? "照片" : "Photos", systemImage: "person.crop.circle") }
            Toggle(isOn: $dark) { Label(isChinese ? "深色" : "Dark page", systemImage: "moon") }
        } label: {
            Label(isChinese ? "选项" : "Options", systemImage: "slider.horizontal.3")
        }
        .accessibilityIdentifier("gameStats.options")
    }

    private func loadFaces() {
        var out: [UUID: UIImage] = [:]
        let ids = Set(played.flatMap { $0.participants.keys })
        let dm = SwiftDataManager.shared
        for id in ids {
            let person = people.first { $0.id == id } ?? dm.students.first { $0.id == id }
                ?? dm.staffCoaches.first { $0.id == id }?.asGuestPlayer(dataManager: dm)
            guard let data = person?.thumbnailData(for: .report),
                  let image = GameStatsSheetDocument.face(from: data) else { continue }
            out[id] = image
        }
        faces = out
    }

    private func action(_ title: String, _ symbol: String, kind: ExportKind, id: String) -> some View {
        Button { export(kind) } label: {
            HStack(spacing: 8) {
                if working == kind {
                    ProgressView().tint(.white)
                } else {
                    Image(systemName: symbol)
                }
                Text(working == kind ? (isChinese ? "正在生成…" : "Preparing…") : title)
            }
            .font(.body.weight(.semibold))
            .frame(maxWidth: .infinity, minHeight: 30)
        }
        .buttonStyle(.borderedProminent)
        .disabled(working != nil && working != kind)
        .accessibilityIdentifier(id)
    }
}
