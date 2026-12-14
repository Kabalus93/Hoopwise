import SwiftUI

/// Restore Earlier Version (LEDGER SPG-020, SPG-034…036): the session now and
/// its last ten saved versions (kept before every attendance mark, game change
/// or overwrite). Restore puts games, attendance and the photo back to the
/// version chosen — the current one is kept first, so it can be undone here
/// too. Shooting results can come back on their own.
struct SessionVersionsSheet: View {
    @EnvironmentObject private var data: DataManager
    @Environment(\.dismiss) private var dismiss
    let sessionId: UUID

    @State private var versions: [(id: UUID, createdAt: Date, actor: String?, event: SessionEvent)] = []
    @State private var selection: UUID?
    @State private var confirming = false
    @State private var message: String?

    private var zh: Bool { LocalizationManager.shared.currentLanguage == .chinese }
    private var current: SessionEvent? { data.sessionEvents.first { $0.id == sessionId } }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 4) {
                Text(tr("Restore Earlier Version", "恢复早前版本")).font(.headline)
                Text(tr("A copy is kept before every attendance mark, game change or overwrite (the last 10). Restoring keeps the current version first.",
                        "每次点名、比赛记录或覆盖前都会自动保存一份（最近 10 份）。恢复前会先保存当前版本。"))
                    .font(.callout).foregroundStyle(.secondary)
            }
            .padding(16)
            Divider()
            List(selection: $selection) {
                if let current {
                    Section(tr("Now", "现在")) { VersionSummary(event: current, date: nil, actor: nil) }
                }
                Section(tr("Earlier versions", "早前版本")) {
                    if versions.isEmpty {
                        Text(tr("No saved versions of this session yet.", "这节课还没有保存的版本。")).foregroundStyle(.secondary)
                    }
                    ForEach(versions, id: \.id) { v in
                        VersionSummary(event: v.event, date: v.createdAt, actor: v.actor)
                            .tag(v.id)
                            .contextMenu {
                                Button(tr("Restore This Version…", "恢复这个版本…")) { selection = v.id; confirming = true }
                                if hasShooting(v.event), v.event.curriculum.shooting != current?.curriculum.shooting {
                                    Button(tr("Bring Back the Shooting Results Only", "只恢复投篮记录")) { restoreShooting(v.event) }
                                }
                            }
                    }
                }
            }
            .contextMenu(forSelectionType: UUID.self) { _ in } primaryAction: { ids in
                if let id = ids.first { selection = id; confirming = true }
            }
            Divider()
            HStack {
                if let message { Label(message, systemImage: "checkmark.circle.fill").foregroundStyle(.green) }
                Spacer()
                if let id = selection, let v = versions.first(where: { $0.id == id }), hasShooting(v.event),
                   v.event.curriculum.shooting != current?.curriculum.shooting {
                    Button(tr("Shooting Results Only", "只恢复投篮记录")) { restoreShooting(v.event) }
                }
                Button(tr("Restore…", "恢复…")) { confirming = true }
                    .disabled(selection == nil || !versions.contains { $0.id == selection })
                Button(tr("Done", "完成")) { dismiss() }.keyboardShortcut(.defaultAction)
            }
            .padding(14)
        }
        .frame(minWidth: 560, minHeight: 520)
        .onAppear(perform: load)
        .confirmationDialog(tr("Restore this version?", "恢复这个版本？"), isPresented: $confirming) {
            Button(tr("Restore", "恢复")) {
                if let id = selection, data.restoreSession(toRevisionId: id) {
                    message = tr("Restored", "已恢复")
                }
                load()
            }
        } message: {
            Text(tr("Games, attendance and the photo go back to what this version holds.", "比赛、点名和照片会恢复成这个版本的内容。"))
        }
    }

    private func load() { versions = data.sessionRevisions(for: sessionId) }

    private func hasShooting(_ e: SessionEvent) -> Bool {
        e.curriculum.shooting.contains { $0.hasResults }
    }

    private func restoreShooting(_ e: SessionEvent) {
        data.setSessionShooting(sessionId: sessionId, runs: e.curriculum.shooting)
        message = tr("Shooting results restored", "已恢复投篮记录")
        load()
    }
}

private struct VersionSummary: View {
    let event: SessionEvent
    let date: Date?
    let actor: String?
    private var zh: Bool { LocalizationManager.shared.currentLanguage == .chinese }

    var body: some View {
        let lines = event.games.reduce(0) { $0 + $1.playerStats.count }
        let points = event.games.flatMap(\.playerStats).reduce(0) { $0 + $1.points }
        VStack(alignment: .leading, spacing: 3) {
            if let date {
                HStack(spacing: 6) {
                    Text(date.formatted(.dateTime.month(.abbreviated).day().hour().minute().second())).fontWeight(.medium)
                    if actor == "Before overwrite" {
                        Text(tr("before overwrite", "覆盖前")).font(.caption).foregroundStyle(.orange)
                    }
                }
            }
            Text(tr("\(event.games.count) games · \(lines) stat lines · \(points) pts", "\(event.games.count) 场比赛 · \(lines) 条数据 · \(points) 分"))
                .font(.callout).foregroundStyle(.secondary)
            Text(tr("\(event.actualAttendeeIds.count) present · \(event.excusedAbsences.count) excused · \(event.unexcusedAbsences.count) absent",
                    "到场 \(event.actualAttendeeIds.count) · 请假 \(event.excusedAbsences.count) · 缺席 \(event.unexcusedAbsences.count)")
                 + (event.attendancePhotoPath != nil ? tr(" · photo", " · 照片") : ""))
                .font(.callout).foregroundStyle(.secondary)
            let shooting = event.curriculum.shooting.filter { $0.hasResults }
            if !shooting.isEmpty {
                Text(tr("Shooting: ", "投篮：") + shooting.map { $0.setup.drill.short(chinese: zh) }.joined(separator: ", "))
                    .font(.callout).foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 2)
    }
}
