import SwiftUI
import PDFKit
import UniformTypeIdentifiers

// THE RECAP (LEDGER RCP-*): a finished game read back — the score and each
// team's record in the session, RECORDS & STANDOUTS (class records, doubles,
// career highs… GameRecapFacts, shared), each team's LEADERS, the TEAM
// COMPARISON, the BOX SCORE. Export Stats Sheet… opens the one-page sheet
// (the same page the iPhone exports: Shared/Documents) — PDF, picture, copy,
// print, share.

struct GameRecapPane: View {
    @EnvironmentObject private var data: DataManager
    let game: SessionGame
    @State private var history: [SessionGame] = []

    private var zh: Bool { AreaLanguage.isChinese(.gameRecap) }
    private var sessionGames: [SessionGame] { data.sessionEvents.first { $0.id == game.sessionId }?.games ?? [] }
    private var teams: [GameTeam] { game.activeTeams.isEmpty ? game.teams : game.activeTeams }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 26) {
                scoreboard
                let feats = Array(GameRecapFacts.achievements(game: game, history: history, name: name,
                                                              teamName: { GameTeam.localizedColorName($0.name) }, chinese: zh).prefix(6))
                if !feats.isEmpty { standouts(feats) }
                if !game.gameType.isIndividual {
                    HStack(alignment: .top, spacing: 20) {
                        ForEach(teams.filter { !$0.playerIds.isEmpty }) { leaders($0) }
                    }
                    if teams.count == 2, !teams[0].playerIds.isEmpty, !teams[1].playerIds.isEmpty { comparison(teams[0], teams[1]) }
                }
                boxScore
            }
            .padding(24)
            .frame(maxWidth: 1100, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .task(id: game.id) { history = data.recapHistory(of: game, sessionGames: sessionGames) }
        .accessibilityIdentifier("game.recap")
    }

    private func name(_ id: UUID) -> String {
        data.gamePerson(id)?.primaryName(chinese: zh) ?? (zh ? "队员" : "Player")
    }

    // MARK: Parts

    private var scoreboard: some View {
        HStack(spacing: 24) {
            ForEach(Array(teams.enumerated()), id: \.element.id) { i, team in
                if i > 0 { Text("–").font(.largeTitle).foregroundStyle(.secondary) }
                VStack(spacing: 4) {
                    TeamMark(team: team, size: 44)
                    Text(GameTeam.localizedColorName(team.name)).font(.title3.weight(.semibold))
                    Text("\(game.score(for: team.id))").font(.system(size: 60, weight: .heavy, design: .rounded)).monospacedDigit()
                        .foregroundStyle(game.winningTeamId == team.id ? Color.primary : Color.secondary)
                    if let r = GameRecapFacts.sessionRecord(of: team, through: game, in: sessionGames) {
                        Text("\(r.wins)–\(r.losses)").font(.caption).foregroundStyle(.secondary).monospacedDigit()
                    }
                }
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                Text(tr("GAME \(game.gameNumber) · FINAL", "第 \(game.gameNumber) 场 · 终场")).font(.caption.weight(.bold)).foregroundStyle(.secondary)
                if let w = game.winningTeamId, let team = teams.first(where: { $0.id == w }) {
                    let margin = game.score(for: w) - (teams.filter { $0.id != w }.map { game.score(for: $0.id) }.max() ?? 0)
                    Text(tr("\(GameTeam.localizedColorName(team.name)) won by \(margin)", "\(GameTeam.localizedColorName(team.name))赢 \(margin) 分"))
                        .font(.headline)
                }
            }
        }
    }

    private func standouts(_ feats: [GameRecapFacts.Achievement]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(tr("RECORDS & STANDOUTS", "纪录与亮点")).font(.caption.weight(.bold)).foregroundStyle(.secondary)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 240), spacing: 12)], spacing: 12) {
                ForEach(feats) { f in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(alignment: .firstTextBaseline, spacing: 4) {
                            Text(f.figure).font(.system(size: 28, weight: .bold, design: .rounded)).monospacedDigit()
                                .foregroundStyle(GameStatsInk.recapOrange)
                            Text(f.unit).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                        }
                        Text(f.title).font(.headline)
                        Text(f.detail).font(.callout).foregroundStyle(.secondary).lineLimit(2)
                    }
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.secondary.opacity(0.08), in: RoundedRectangle(cornerRadius: 10))
                }
            }
        }
    }

    private func leaders(_ team: GameTeam) -> some View {
        let lines = GameRecapFacts.lines(of: team, in: game)
        return VStack(alignment: .leading, spacing: 8) {
            Text(tr("\(GameTeam.localizedColorName(team.name).uppercased()) · LEADERS", "\(GameTeam.localizedColorName(team.name)) · 领先")).font(.caption.weight(.bold)).foregroundStyle(.secondary)
            ForEach(GameRecapFacts.leaders(of: lines), id: \.playerId) { leader in
                if let line = lines.first(where: { $0.playerId == leader.playerId }) {
                    HStack(spacing: 10) {
                        GamePersonAvatar(id: leader.playerId, size: 36)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(name(leader.playerId)).font(.headline)
                            Text(tr("LEADS IN ", "领先：") + leader.leads.map { $0.short(chinese: zh) }.joined(separator: " · ")
                                 + (leader.shared.isEmpty ? "" : tr(" (TIED)", "（并列）")))
                                .font(.caption.weight(.semibold)).foregroundStyle(GameStatsInk.recapGold)
                        }
                        Spacer()
                        Text(leader.leads.map { "\($0.value(line)) \($0.short(chinese: zh))" }.joined(separator: " · "))
                            .monospacedDigit()
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func comparison(_ left: GameTeam, _ right: GameTeam) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(tr("TEAM COMPARISON", "两队对比")).font(.caption.weight(.bold)).foregroundStyle(.secondary)
            ForEach(GameRecapFacts.comparison(game: game, left: left, right: right, chinese: zh)) { row in
                HStack(spacing: 10) {
                    Text(row.text.left).monospacedDigit().frame(width: 60, alignment: .trailing)
                    bar(row.left, row.right, leading: true, better: row.lowerIsBetter ? row.left < row.right : row.left > row.right)
                    Text(row.label).font(.caption.weight(.semibold)).frame(width: 110)
                    bar(row.right, row.left, leading: false, better: row.lowerIsBetter ? row.right < row.left : row.right > row.left)
                    Text(row.text.right).monospacedDigit().frame(width: 60, alignment: .leading)
                }
            }
        }
    }

    private func bar(_ mine: Double, _ theirs: Double, leading: Bool, better: Bool) -> some View {
        let share = mine + theirs > 0 ? mine / (mine + theirs) : 0
        return GeometryReader { geo in
            HStack(spacing: 0) {
                if leading { Spacer(minLength: 0) }
                Capsule().fill(better ? GameStatsInk.recapGold : Color.secondary.opacity(0.4))
                    .frame(width: geo.size.width * share)
                if !leading { Spacer(minLength: 0) }
            }
        }
        .frame(height: 8)
    }

    private var boxScore: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(tr("BOX SCORE", "技术统计")).font(.caption.weight(.bold)).foregroundStyle(.secondary)
            let groups: [(GameTeam?, [SessionPlayerStats])] = game.gameType.isIndividual
                ? [(nil, game.playerStats.sorted { $0.points > $1.points })]
                : teams.map { ($0, GameRecapFacts.lines(of: $0, in: game).sorted { $0.points > $1.points }) }
            ForEach(Array(groups.enumerated()), id: \.offset) { _, group in
                if !group.1.isEmpty {
                    if let team = group.0 { Text(GameTeam.localizedColorName(team.name)).font(.headline) }
                    Grid(alignment: .trailing, horizontalSpacing: 16, verticalSpacing: 5) {
                        GridRow {
                            Text(tr("Player", "球员")).gridColumnAlignment(.leading)
                            Text("PTS"); Text("REB"); Text("AST"); Text("STL"); Text("BLK")
                            if game.tracksShots == true { Text("FG") }
                            if game.countsTurnovers { Text("TO") }
                            if game.countsFouls { Text("PF") }
                        }
                        .font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                        ForEach(group.1, id: \.playerId) { s in
                            GridRow {
                                Text(name(s.playerId)).lineLimit(1)
                                Text("\(s.points)").fontWeight(.semibold)
                                Text("\(s.rebounds)"); Text("\(s.assists)"); Text("\(s.steals)"); Text("\(s.blocks)")
                                if game.tracksShots == true {
                                    Text(game.shooting(for: s.playerId).map { "\($0.made)/\($0.attempts)" } ?? "—")
                                }
                                if game.countsTurnovers { Text("\(s.turnovers)") }
                                if game.countsFouls { Text("\(s.fouls)") }
                            }
                            .monospacedDigit()
                        }
                    }
                }
            }
        }
    }
}

// MARK: - The stats sheet

struct StatsSheetExport: View {
    @EnvironmentObject private var data: DataManager
    @Environment(\.dismiss) private var dismiss
    let session: SessionEvent
    /// The games the sheet starts on (a recap's one game, else all played).
    let start: Set<UUID>

    @State private var chosen: Set<UUID> = []
    @AppStorage("gameStats.sheet.advanced") private var advanced = true
    @AppStorage("gameStats.sheet.photos") private var photos = true
    @AppStorage("gameStats.sheet.dark") private var dark = false
    @AppStorage("gameStats.sheet.quarters") private var byQuarter = true
    @State private var faces: [UUID: PlatformImage] = [:]
    @State private var preview: NSImage?
    @State private var exporting: ExportFile?
    @State private var failed = false

    struct ExportFile: Identifiable {
        let id = UUID()
        let document: DataDocument
        let name: String
        let type: UTType
    }

    private var played: [SessionGame] { session.games.filter(GameStatsReport.played).sorted { $0.gameNumber < $1.gameNumber } }
    private var zh: Bool { AreaLanguage.isChinese(.gameRecap) }

    private var facts: GameStatsSheetFacts {
        GameStatsSheetFacts.make(games: played.filter { chosen.contains($0.id) }, session: session,
                                 name: { data.gamePerson($0)?.primaryName(chinese: zh) },
                                 faces: photos ? faces : [:], advanced: advanced, byQuarter: byQuarter,
                                 chinese: zh, dark: dark, organization: data.organizationScope.of(session))
    }

    private var fileStem: String {
        let day = session.startTime.formatted(.iso8601.year().month().day())
        return "Stats_\(session.title.replacingOccurrences(of: "/", with: "-"))_\(day)"
    }

    var body: some View {
        HStack(spacing: 0) {
            Form {
                Section(tr("Games", "比赛")) {
                    ForEach(played) { g in
                        Toggle(tr("Game \(g.gameNumber)", "第 \(g.gameNumber) 场") + "  " + g.teamsForScoring.map { "\(g.score(for: $0.id))" }.joined(separator: "–"),
                               isOn: Binding(get: { chosen.contains(g.id) },
                                             set: { on in if on { chosen.insert(g.id) } else if chosen.count > 1 { chosen.remove(g.id) } }))
                            .accessibilityIdentifier("gameStats.game.\(g.gameNumber)")
                    }
                }
                Section(tr("Options", "选项")) {
                    Toggle(tr("Advanced stats", "进阶数据"), isOn: $advanced)
                    Toggle(tr("Photos", "照片"), isOn: $photos)
                    Toggle(tr("Dark page", "深色页面"), isOn: $dark)
                    Toggle(tr("Stats by quarter", "分节数据"), isOn: $byQuarter)
                }
                Section {
                    Button(tr("Save PDF…", "存储 PDF…")) { export(pdf: true) }.accessibilityIdentifier("gameStats.pdf")
                    Button(tr("Save Picture…", "存储图片…")) { export(pdf: false) }.accessibilityIdentifier("gameStats.image")
                    Button(tr("Copy Picture", "拷贝图片")) {
                        if let image = GameStatsSheetDocument.image(facts) {
                            NSPasteboard.general.clearContents()
                            NSPasteboard.general.writeObjects([image])
                        }
                    }
                    Button(tr("Print…", "打印…")) { print() }.keyboardShortcut("p")
                    if let image = preview {
                        ShareLink(item: Image(nsImage: image), preview: SharePreview(fileStem, image: Image(nsImage: image))) {
                            Label(tr("Share…", "分享…"), systemImage: "square.and.arrow.up")
                        }
                    }
                }
            }
            .formStyle(.grouped)
            .frame(width: 300)
            Divider()
            VStack(spacing: 0) {
                ScrollView {
                    if let preview {
                        Image(nsImage: preview).resizable().scaledToFit().padding(16)
                            .accessibilityIdentifier("gameStats.preview")
                    } else {
                        ProgressView().padding(40)
                    }
                }
                Divider()
                HStack { Spacer(); Button(tr("Done", "完成")) { dismiss() }.keyboardShortcut(.defaultAction) }.padding(12)
            }
        }
        .frame(width: 960, height: 720)
        .onAppear {
            chosen = start.isEmpty ? Set(played.map(\.id)) : start
            loadFaces()
        }
        .task(id: "\(chosen)|\(advanced)|\(photos)|\(dark)|\(byQuarter)|\(faces.count)") { preview = GameStatsSheetDocument.image(facts, scale: 1.5) }
        .fileExporter(isPresented: Binding(get: { exporting != nil }, set: { if !$0 { exporting = nil } }),
                      document: exporting?.document, contentType: exporting?.type ?? .pdf,
                      defaultFilename: exporting?.name) { result in
            if case .failure = result { failed = true }
            exporting = nil
        }
        .alert(tr("The sheet could not be saved", "无法存储这份表格"), isPresented: $failed) { Button(tr("OK", "好")) {} }
    }

    private func loadFaces() {
        var out: [UUID: PlatformImage] = [:]
        for id in Set(played.flatMap { $0.participants.keys }) {
            guard let bytes = data.gamePerson(id)?.thumbnailData(for: .report),
                  let image = GameStatsSheetDocument.face(from: bytes) else { continue }
            out[id] = image
        }
        faces = out
    }

    private func export(pdf: Bool) {
        if pdf {
            exporting = ExportFile(document: DataDocument(data: GameStatsSheetDocument.pdf(facts)), name: fileStem + ".pdf", type: .pdf)
        } else if let image = GameStatsSheetDocument.image(facts),
                  let tiff = image.tiffRepresentation,
                  let jpeg = NSBitmapImageRep(data: tiff)?.representation(using: .jpeg, properties: [.compressionFactor: 0.9]) {
            exporting = ExportFile(document: DataDocument(data: jpeg), name: fileStem + ".jpg", type: .jpeg)
        } else {
            failed = true
        }
    }

    private func print() {
        guard let document = PDFDocument(data: GameStatsSheetDocument.pdf(facts)),
              let operation = document.printOperation(for: NSPrintInfo.shared, scalingMode: .pageScaleToFit, autoRotate: true) else {
            failed = true; return
        }
        operation.runModal(for: NSApp.keyWindow ?? NSWindow(), delegate: nil, didRun: nil, contextInfo: nil)
    }
}

/// Bytes handed to the save panel as they are.
struct DataDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.pdf, .jpeg, .png, .data] }
    var data: Data
    init(data: Data) { self.data = data }
    init(configuration: ReadConfiguration) throws { data = configuration.file.regularFileContents ?? Data() }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper { FileWrapper(regularFileWithContents: data) }
}
