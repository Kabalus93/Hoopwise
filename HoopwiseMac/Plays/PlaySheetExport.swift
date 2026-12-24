import SwiftUI
import PDFKit
import UniformTypeIdentifiers

// EXPORT A PLAY SHEET (LEDGER PLY-040, PLY-084–092): the shared A4 sheet
// (Shared/Documents/PlaySheetDocument — the same pages the iPhone prints):
// the first page as it will go, PLAYERS ON THE COURT (anyone — an athlete or
// a coach — at a number; their photo on every court; remembered per play),
// For (the team / one player / sheets for everyone — one file each), Numbers
// or Players, photos, Style (Classic or Hoopsidian), Defenders (asked every
// time — nothing goes until answered), then Save PDF / Save Picture / Print /
// Share. Opened from a play's menu (⇧⌘E) or a team's play (teamId).

struct PlaySheetExport: View {
    @EnvironmentObject private var data: DataManager
    @Environment(\.dismiss) private var dismiss
    let play: JournalPlay
    var teamId: UUID?
    /// Opened following a role (the team breakdown's followed player).
    var initialFocus: Int?

    enum Kind: Hashable { case team, player(Int), everyone }
    @State private var kind: Kind = .team
    @State private var defenders: Bool?
    @State private var people = true
    @State private var photos = true
    @State private var style: PlayTheme = .classic
    @State private var assigned: [Int: UUID] = [:]
    @State private var cast: TeamPlayCast?
    @State private var preview: NSImage?
    @State private var choosing: Int?
    @State private var exporting: StatsSheetExport.ExportFile?
    @State private var shareURL: URL?
    @State private var failed = false

    private var zh: Bool { AreaLanguage.isChinese(.exports) }
    private var team: Team? { teamId.flatMap { id in data.teams.first { $0.id == id } } }
    private var organization: UUID? { team.map { data.organizationScope.of($0) } ?? data.organizationSelection.organization }
    private var hasDefense: Bool { play.sortedParts.contains { $0.sortedSteps.contains { !$0.diagram.defense.isEmpty } } }
    private var ready: Bool { !hasDefense || defenders != nil }
    private var numbers: [Int] {
        let drawn = play.sortedParts.flatMap { $0.sortedSteps.flatMap { $0.diagram.offense.map(\.number) } }
        return Set(drawn + (cast?.seats.map(\.number) ?? [])).sorted()
    }
    private func person(for n: Int) -> TeamPlayCast.Person? {
        if let id = assigned[n], let p = data.playPerson(id: id, chinese: zh) { return p }
        return cast?.person(for: n)
    }
    private var hasPeople: Bool { numbers.contains { person(for: $0) != nil } }
    private var stem: String { PlaySheetDocument.safeFileName([team?.name, play.name].compactMap { $0 }.joined(separator: " ")) }

    var body: some View {
        HStack(spacing: 0) {
            Form {
                Section {
                    ForEach(numbers, id: \.self) { n in assignRow(n) }
                } header: {
                    Text(tr("Players on the court", "场上球员"))
                } footer: {
                    Text(tr("Put anyone at a number: their photo shows on every court of the sheet.", "可以把任何人放到某个号码上：表上每个场地都会显示他的照片。"))
                        .font(.caption).foregroundStyle(.secondary)
                }
                if hasPeople {
                    Section(tr("Sheet", "表单")) {
                        Picker(tr("For", "给谁"), selection: $kind) {
                            Text(team == nil ? tr("The play", "整个战术") : tr("The team", "全队")).tag(Kind.team)
                            ForEach(numbers.filter { person(for: $0) != nil }, id: \.self) { n in
                                Text("\(n) · \(person(for: n)?.name ?? "")").tag(Kind.player(n))
                            }
                            Text(tr("Sheets for everyone", "每人一份")).tag(Kind.everyone)
                        }
                        .accessibilityIdentifier("playSheet.kind")
                        if kind == .everyone {
                            Text(tr("One file a player, named after the role and the player.", "每人一个文件，以号位和名字命名。"))
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        Picker(tr("On the court", "场上显示"), selection: $people) {
                            Text(tr("Numbers", "号码")).tag(false)
                            Text(tr("Players", "球员")).tag(true)
                        }
                        .pickerStyle(.segmented)
                        if people {
                            Toggle(tr("Include photos", "包含照片"), isOn: $photos).accessibilityIdentifier("playSheet.photos")
                        }
                    }
                }
                Section(tr("Look", "样式")) {
                    Picker(tr("Style", "绘图样式"), selection: $style) {
                        Text(tr("Classic", "经典")).tag(PlayTheme.classic)
                        Text("Hoopsidian").tag(PlayTheme.hoopwise)
                    }
                    .pickerStyle(.segmented)
                    .accessibilityIdentifier("playSheet.style")
                    if hasDefense {
                        Picker(tr("Defenders", "防守人"), selection: $defenders) {
                            Text(tr("Show", "显示")).tag(Bool?.some(true))
                            Text(tr("Hide", "隐藏")).tag(Bool?.some(false))
                        }
                        .pickerStyle(.segmented)
                        .accessibilityIdentifier("playSheet.defenders")
                        if defenders == nil {
                            Text(tr("Choose whether the defenders print before saving.", "先选择是否印出防守人。"))
                                .font(.caption).foregroundStyle(.orange)
                        }
                    }
                }
                Section {
                    Button(tr("Save PDF…", "存储 PDF…")) { save(image: false) }.accessibilityIdentifier("playSheet.pdf")
                    Button(tr("Save Picture…", "存储图片…")) { save(image: true) }.accessibilityIdentifier("playSheet.image")
                    Button(tr("Print…", "打印…")) { print() }.keyboardShortcut("p")
                    if let shareURL {
                        ShareLink(item: shareURL) { Label(tr("Share…", "分享…"), systemImage: "square.and.arrow.up") }
                    }
                }
                .disabled(!ready)
            }
            .formStyle(.grouped)
            .frame(width: 330)
            Divider()
            VStack(spacing: 0) {
                ScrollView {
                    if let preview {
                        Image(nsImage: preview).resizable().scaledToFit().padding(16)
                            .shadow(color: .black.opacity(0.15), radius: 6, y: 2)
                            .accessibilityIdentifier("playSheet.preview")
                    } else {
                        ProgressView().padding(40)
                    }
                }
                Divider()
                HStack { Spacer(); Button(tr("Done", "完成")) { dismiss() }.keyboardShortcut(.defaultAction) }.padding(12)
            }
        }
        .frame(width: 980, height: 740)
        .onAppear {
            assigned = PlaySheetAssignments.stored(play: play.planRef.key, team: teamId)
            if let teamId { cast = data.teamPlayCast(teamId: teamId, ref: play.planRef, chinese: zh) }
            if !hasDefense { defenders = true }
            if let initialFocus { kind = .player(initialFocus) }
        }
        .onChange(of: assigned) { _, new in PlaySheetAssignments.store(new, play: play.planRef.key, team: teamId) }
        .task(id: "\(kind)|\(defenders.map(String.init) ?? "-")|\(people)|\(photos)|\(style.rawValue)|\(assigned)") {
            let pdf = PlaySheetDocument.pdf(Array(sheets().prefix(1)))
            preview = PlaySheetDocument.preview(pdf: pdf, width: 900)
            shareURL = ready ? shareFile() : nil
        }
        .popover(item: Binding(get: { choosing.map(Chosen.init) }, set: { choosing = $0?.number }), arrowEdge: .trailing) { c in
            PlayPersonChooser(current: assigned[c.number], numberedOthers: assigned.filter { $0.key != c.number }) { id in
                assigned = PlaySheetAssignments.assigning(id, to: c.number, in: assigned)
                choosing = nil
            }
            .environmentObject(data)
        }
        .fileExporter(isPresented: Binding(get: { exporting != nil }, set: { if !$0 { exporting = nil } }),
                      document: exporting?.document, contentType: exporting?.type ?? .pdf,
                      defaultFilename: exporting?.name) { result in
            if case .failure = result { failed = true }
            exporting = nil
        }
        .alert(tr("The sheet could not be saved", "无法存储这份表单"), isPresented: $failed) { Button(tr("OK", "好")) {} }
    }

    private struct Chosen: Identifiable { let number: Int; var id: Int { number } }

    private func assignRow(_ n: Int) -> some View {
        HStack(spacing: 10) {
            Text("\(n)").font(.headline.monospacedDigit()).frame(width: 26, height: 26)
                .background(Circle().strokeBorder(Color.accentColor, lineWidth: 1.5))
            if let p = person(for: n) {
                Text(p.name).lineLimit(1)
                if p.isCoach { Text(tr("Coach", "教练")).font(.caption2).foregroundStyle(.secondary) }
            } else {
                Text(tr("Number only", "只显示号码")).foregroundStyle(.secondary)
            }
            Spacer()
            Button(tr("Choose…", "选择…")) { choosing = n }.accessibilityIdentifier("playSheet.assign.\(n)")
            if assigned[n] != nil {
                Button { assigned = PlaySheetAssignments.assigning(nil, to: n, in: assigned) } label: { Image(systemName: "xmark.circle.fill") }
                    .buttonStyle(.plain).foregroundStyle(.secondary)
                    .help(tr("Back to the number", "恢复成号码"))
                    .accessibilityIdentifier("playSheet.assign.clear.\(n)")
            }
        }
    }

    // MARK: - The sheets

    private func sheets() -> [PlaySheet] {
        var bubbles: [Int: PlayBubble] = [:]
        if people {
            for n in numbers { if let p = person(for: n) { bubbles[n] = TeamPlayCast.bubble(number: n, person: p, photo: photos) } }
        }
        let roles = numbers.map { PlaySheet.Role(number: $0, name: people ? person(for: $0)?.name : nil) }
        var base = PlaySheet(
            playName: play.name, category: play.category, court: play.court,
            situation: play.situation, idea: play.concept, parts: PlaySheet.parts(of: play),
            teamName: team?.name, teamColor: PlatformColor(Color(hex: team?.colorHex ?? "#2A78D6")),
            academy: ProgramGuideStore.academyName(for: organization), roles: roles, bubbles: bubbles,
            showsDefense: defenders ?? true, chinese: zh)
        base.theme = style
        base.organizationId = organization
        func forPlayer(_ n: Int) -> PlaySheet {
            var s = base
            s.focus = n
            let seat = cast?.seats.first { $0.number == n }
            s.focusName = person(for: n)?.name
            s.focusStandard = seat?.standard ?? ""
            s.focusDrills = seat?.drillNames ?? []
            return s
        }
        switch kind {
        case .team: return [base]
        case .player(let n): return [forPlayer(n)]
        case .everyone:
            let filled = numbers.filter { person(for: $0) != nil }
            return filled.isEmpty ? [base] : filled.map(forPlayer)
        }
    }

    private func save(image: Bool) {
        let files = PlaySheetDocument.files(sheets(), stem: stem, image: image)
        guard !files.isEmpty else { failed = true; return }
        if files.count == 1, let file = files.first {
            exporting = .init(document: DataDocument(data: file.data), name: file.name, type: image ? .jpeg : .pdf)
            return
        }
        // Sheets for everyone: one file a player, into a folder the coach picks.
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.prompt = tr("Save \(files.count) Files", "存储 \(files.count) 个文件")
        panel.message = tr("Choose a folder for the players' sheets.", "选择存放每个人表单的文件夹。")
        guard panel.runModal() == .OK, let folder = panel.url else { return }
        for file in files where (try? file.data.write(to: folder.appendingPathComponent(file.name))) == nil { failed = true }
    }

    /// The PDF, written where the share menu can hand it on.
    private func shareFile() -> URL? {
        guard ready, let first = PlaySheetDocument.files(sheets(), stem: stem, image: false).first else { return nil }
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("PlaySheets", isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appendingPathComponent(first.name)
        return (try? first.data.write(to: url)) != nil ? url : nil
    }

    private func print() {
        guard let document = PDFDocument(data: PlaySheetDocument.pdf(sheets())),
              let operation = document.printOperation(for: NSPrintInfo.shared, scalingMode: .pageScaleToFit, autoRotate: false) else {
            failed = true; return
        }
        operation.runModal(for: NSApp.keyWindow ?? NSWindow(), delegate: nil, didRun: nil, contextInfo: nil)
    }
}

/// Anyone who can stand at a number: athletes by name or by class, and the
/// organization's coaches; a search over all of them.
struct PlayPersonChooser: View {
    @EnvironmentObject private var data: DataManager
    let current: UUID?
    let numberedOthers: [Int: UUID]
    let pick: (UUID?) -> Void
    @State private var query = ""
    @AppStorage("playPerson.arrangement") private var arrangement = "name"

    private var zh: Bool { LocalizationManager.shared.currentLanguage == .chinese }

    var body: some View {
        VStack(spacing: 8) {
            TextField(tr("Search athletes and coaches", "搜索学员和教练"), text: $query)
                .textFieldStyle(.roundedBorder)
                .accessibilityIdentifier("playPerson.search")
            Picker("", selection: $arrangement) {
                Text(tr("By name", "按名字")).tag("name")
                Text(tr("By class", "按训练班")).tag("class")
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            List {
                if current != nil {
                    Button(tr("Back to the number", "恢复成号码")) { pick(nil) }.accessibilityIdentifier("playPerson.clear")
                }
                ForEach(groups, id: \.title) { group in
                    Section(group.title) {
                        ForEach(group.people, id: \.id) { p in
                            Button { pick(p.id) } label: {
                                HStack {
                                    Text(p.name)
                                    if let n = numberedOthers.first(where: { $0.value == p.id })?.key {
                                        Text(tr("on \(n)", "在 \(n) 号")).font(.caption).foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    if p.id == current { Image(systemName: "checkmark") }
                                }
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("playPerson.row")
                        }
                    }
                }
            }
            .listStyle(.inset)
        }
        .padding(12)
        .frame(width: 320, height: 440)
    }

    private struct Entry { let id: UUID; let name: String }
    private struct Group { let title: String; let people: [Entry] }

    private var groups: [Group] {
        let athletes = data.scoped.students.filter { query.isEmpty || $0.matchesSearch(query) }
            .sorted { $0.primaryName(chinese: zh).localizedStandardCompare($1.primaryName(chinese: zh)) == .orderedAscending }
        let coaches = data.scoped.staffCoaches.filter { $0.isActive && (query.isEmpty || $0.matchesSearch(query)) }
            .map { Entry(id: $0.id, name: $0.name) }
        var out: [Group] = []
        if arrangement == "class" {
            var placed = Set<UUID>()
            for program in data.scoped.programs.filter({ $0.status != .archived }).sorted(by: { $0.name < $1.name }) {
                let list = athletes.filter { program.enrolledStudentIds.contains($0.id) }
                guard !list.isEmpty else { continue }
                placed.formUnion(list.map(\.id))
                out.append(Group(title: program.name, people: list.map { Entry(id: $0.id, name: $0.primaryName(chinese: zh)) }))
            }
            let rest = athletes.filter { !placed.contains($0.id) }
            if !rest.isEmpty { out.append(Group(title: tr("Not in a class", "不在训练班"), people: rest.map { Entry(id: $0.id, name: $0.primaryName(chinese: zh)) })) }
        } else {
            out.append(Group(title: tr("Athletes", "学员"), people: athletes.map { Entry(id: $0.id, name: $0.primaryName(chinese: zh)) }))
        }
        if !coaches.isEmpty { out.append(Group(title: tr("Coaches", "教练"), people: coaches)) }
        return out.filter { !$0.people.isEmpty }
    }
}
