import SwiftUI
import UniformTypeIdentifiers

// THE COURT BESIDE THE STATION (LEDGER SHT-011…013, CMP-093/094): for a drill
// shot on a court (the Shot Chart, 5-Spot Twos / Threes), the station's table
// has the court beside it — the group or one athlete, coloured By % or Vs own
// average, with Vs last time (or the round before) as arrows; under it the
// iPhone's breakdown (the total large, made of shots, the ranges, best / to
// work on, every zone), and Share This Chart (the same light 600 pt picture).
// A click on a zone moves the station's typing to that zone of the athlete shown.

struct ShotChartPanel: View {
    @EnvironmentObject private var data: DataManager
    let drill: ShootingDrill
    let run: ShootingRun
    var previousRound: ShootingRun?
    var previousRoundNumber = 0
    let students: [Student]
    let sessionDate: Date
    let focusZone: (UUID, Int) -> Void

    @State private var chosen: UUID?
    @State private var exporting: Data?
    @State private var shareURL: URL?
    @AppStorage("shotChart.colour") private var colourRaw = ShotChartColour.bands.rawValue
    @AppStorage("shotChart.vsLast") private var vsLast = true

    private var zh: Bool { LocalizationManager.shared.currentLanguage == .chinese }
    private var layout: ShotChartLayout { drill.courtLayout ?? .full }
    private var count: Int { drill.spotCount }
    private var colour: ShotChartColour { ShotChartColour(rawValue: colourRaw) ?? .bands }
    private var timed: Bool { run.setup.mode == .timed }
    private var chosenStudent: Student? { chosen.flatMap { id in students.first { $0.id == id } } }
    private var name: String { chosenStudent?.primaryDisplayName ?? tr("Group", "全组") }

    private func zones(for student: UUID?) -> [ShotZoneValue?] {
        if let student { return run.result(for: student)?.zoneValues ?? Array(repeating: nil, count: count) }
        var out = [ShotZoneValue?](repeating: nil, count: count)
        for s in students {
            guard let z = run.result(for: s.id)?.zoneValues else { continue }
            for i in 0..<min(count, z.count) {
                guard let v = z[i] else { continue }
                var cur = out[i] ?? ShotZoneValue(made: 0, attempted: 0)
                cur.made += v.made; cur.attempted += v.attempted
                out[i] = cur
            }
        }
        return out
    }

    private func counts(for student: UUID?) -> [Double?] {
        (0..<count).map { spot in
            if let student { return run.makes(student, spot: spot).map(Double.init) }
            let v = students.compactMap { run.makes($0.id, spot: spot) }
            return v.isEmpty ? nil : Double(v.reduce(0, +)) / Double(v.count)
        }
    }

    private func previous(_ student: UUID) -> ShootingResult? {
        if let previousRound { return previousRound.result(for: student) }
        return ShootingHistory.previous(student, setup: run.setup, before: sessionDate, sessions: data.sessionEvents)
    }

    private var comparison: (text: String, up: Bool?)? {
        guard let id = chosen, let last = previous(id), let now = run.result(for: id) else { return nil }
        let lead = previousRound != nil ? tr("Round \(previousRoundNumber): ", "第 \(previousRoundNumber) 轮 ") : tr("Last time: ", "上次 ")
        let gap = now.value - last.value
        return (lead + last.text, abs(gap) < 0.005 ? nil : gap > 0)
    }

    var body: some View {
        let now = zones(for: chosen)
        let last = chosen.flatMap { previous($0)?.zoneValues }
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Picker(tr("Showing", "显示"), selection: $chosen) {
                    if students.count > 1 { Text(tr("Group", "全组")).tag(UUID?.none) }
                    ForEach(students) { Text($0.primaryDisplayName).tag(Optional($0.id)) }
                }
                .accessibilityIdentifier("shotchart.athlete")
                ShotChartMap(zones: now,
                             deltas: vsLast && !timed ? last.map { ShootingHistory.deltas(now, $0) } : nil,
                             colour: colour,
                             onTap: { zone in if let id = chosen ?? students.first?.id { focusZone(id, zone) } },
                             layout: layout,
                             counts: timed ? counts(for: chosen) : nil)
                    .frame(maxWidth: .infinity)
                    .help(tr("Click a zone to type its numbers", "点按区域输入它的数字"))
                if timed {
                    Text(tr("The number on each zone is the makes", "每区数字 = 投进个数")).font(.caption).foregroundStyle(.secondary)
                } else {
                    HStack {
                        Picker("", selection: $colourRaw) {
                            ForEach(ShotChartColour.allCases, id: \.rawValue) { Text($0.title(chinese: zh)).tag($0.rawValue) }
                        }
                        .pickerStyle(.segmented).labelsHidden().fixedSize()
                        .accessibilityIdentifier("shotchart.colour")
                        Toggle(previousRound != nil ? tr("Vs round \(previousRoundNumber)", "对比第 \(previousRoundNumber) 轮") : tr("Vs last time", "对比上次"),
                               isOn: $vsLast)
                            .toggleStyle(.checkbox)
                            .accessibilityIdentifier("shotchart.vsLast")
                    }
                    if colour == .bands { ShotChartLegend() }
                    if now.contains(where: { ($0?.attempted ?? 0) > 0 }) {
                        Divider()
                        ShotChartBreakdown(name: name, zones: now, comparison: comparison, chinese: zh, layout: layout)
                        HStack {
                            Button(tr("Save Chart Image…", "存储热区图…")) { exporting = picture() }
                                .accessibilityIdentifier("shotchart.save")
                            if let shareURL {
                                ShareLink(item: shareURL) { Label(tr("Share This Chart…", "分享这张图…"), systemImage: "square.and.arrow.up") }
                                    .accessibilityIdentifier("shotchart.share")
                            }
                        }
                    } else {
                        Text(tr("Type the numbers in the table — the court fills as you go.", "在表格里输入数字，热区图会随之填好。"))
                            .font(.callout).foregroundStyle(.secondary)
                    }
                }
            }
            .padding(16)
        }
        .frame(width: 400)
        .onAppear { if chosen == nil && students.count == 1 { chosen = students.first?.id } }
        .task(id: "\(chosen?.uuidString ?? "group")|\(colourRaw)|\(now.map { "\($0?.made ?? -1)/\($0?.attempted ?? -1)" }.joined())") {
            shareURL = picture().flatMap { ExportFiles.write($0, name: fileName) }
        }
        .fileExporter(isPresented: Binding(get: { exporting != nil }, set: { if !$0 { exporting = nil } }),
                      document: DataDocument(data: exporting ?? Data()), contentType: .png, defaultFilename: fileName) { _ in }
        .accessibilityIdentifier("shotchart.panel")
    }

    private var fileName: String {
        "ShotChart_\(name.replacingOccurrences(of: " ", with: "_"))_\(sessionDate.formatted(.iso8601.year().month().day())).png"
    }

    private func picture() -> Data? {
        let z = zones(for: chosen)
        guard z.contains(where: { ($0?.attempted ?? 0) > 0 }) else { return nil }
        let card = SessionShotChartShareCard(student: chosenStudent, groupName: name, date: sessionDate, zones: z, colour: colour,
                                             comparison: comparison, chinese: zh, layout: layout,
                                             title: drill == .shotChart ? nil : drill.title(chinese: zh))
        return card.image()?.pngData()
    }
}
