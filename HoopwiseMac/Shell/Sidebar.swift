import SwiftUI

/// The source list (SPEC.md §3): built places by section, then UP NEXT — the
/// next sessions, which open on a click — then the sync line at the foot.
struct Sidebar: View {
    @EnvironmentObject private var data: DataManager
    @Environment(\.openWindow) private var openWindow
    @Bindable var model: WindowModel

    private var selection: Binding<MacDestination?> {
        Binding(get: { model.destination }, set: { model.go($0) })
    }

    var body: some View {
        List(selection: selection) {
            if OrganizationStore.hasSeveral {
                OrganizationPicker()
            }
            ForEach(MacPlace.Section.allCases, id: \.self) { section in
                let places = MacPlace.built.filter { $0.section == section }
                if !places.isEmpty {
                    Section(section.title) {
                        ForEach(places) { place in
                            Label(place.title, systemImage: place.symbol)
                                .tag(MacDestination.place(place))
                        }
                    }
                }
            }
            Section(tr("Tools", "工具")) {
                Button { GuidePhaseGridWindow.openPreferred(data: data) } label: {
                    Label(tr("Phase Plan", "阶段计划"), systemImage: "square.grid.3x3")
                }
                .buttonStyle(.plain)
                .help(tr("Plan a Guide phase as a grid of every session", "把指南的一个阶段排成每一节课的计划表"))
                .accessibilityIdentifier("sidebar.phasePlan")
                Button { openWindow(id: CoachBoardWindow.id) } label: {
                    Label(tr("Coach Board", "战术板"), systemImage: "rectangle.on.rectangle.angled")
                }
                .buttonStyle(.plain)
                .help(tr("Coach Board (⇧⌘B)", "战术板 (⇧⌘B)"))
                .accessibilityIdentifier("sidebar.coachBoard")
            }
            UpNextSection(model: model)
        }
        .listStyle(.sidebar)
        .safeAreaInset(edge: .bottom) { SyncFooter() }
        .navigationSplitViewColumnWidth(min: 200, ideal: 230, max: 320)
    }
}

/// The next sessions that are still ahead, today's first. A click shows one;
/// a double-click or ⌥⏎ opens it in its own window.
struct UpNextSection: View {
    @EnvironmentObject private var data: DataManager
    @Environment(\.openWindow) private var openWindow
    let model: WindowModel

    private var upcoming: [SessionEvent] {
        let now = Date()
        return data.scoped.sessionEvents
            .filter { $0.endTime > now && !SessionLifecycle.didNotHappen($0) }
            .sorted { $0.startTime < $1.startTime }
            .prefix(6)
            .map { $0 }
    }

    var body: some View {
        Section(tr("Up Next", "接下来")) {
            if upcoming.isEmpty {
                Text(tr("No sessions ahead", "接下来没有课程"))
                    .foregroundStyle(.secondary)
                    .selectionDisabled()
            }
            ForEach(upcoming) { session in
                UpNextRow(session: session)
                    .tag(MacDestination.route(.session(session.id)))
                    .planDropTarget(session: session)
                    .contextMenu {
                        Button(tr("Open", "打开")) { model.go(.route(.session(session.id))) }
                        Button(tr("Open in New Window", "在新窗口中打开")) { openWindow(value: MacRoute.session(session.id)) }
                    }
            }
        }
    }
}

/// A drill or a play dragged from Drills or Plays onto a session joins its
/// plan (PlanDrop — Warm-up for a routine drill, else Skills; a play in the
/// plays). The row lights up under the drag and says what happened.
private struct PlanDropTarget: ViewModifier {
    @EnvironmentObject private var data: DataManager
    let session: SessionEvent
    @State private var over = false
    @State private var note: PlanDrop.Outcome?

    func body(content: Content) -> some View {
        content
            .overlay(alignment: .trailing) {
                if let note {
                    Text(note.text(chinese: LocalizationManager.shared.currentLanguage == .chinese))
                        .font(.caption2.weight(.semibold))
                        .padding(.horizontal, 6).padding(.vertical, 2)
                        .background(note.added ? Color.green.opacity(0.85) : Color.orange.opacity(0.85), in: Capsule())
                        .foregroundStyle(.white)
                        .transition(.opacity)
                        .accessibilityIdentifier("sidebar.dropNote")
                }
            }
            .background(RoundedRectangle(cornerRadius: 6).fill(Color.accentColor.opacity(over ? 0.25 : 0)))
            .dropDestination(for: String.self) { items, _ in
                guard let item = items.lazy.compactMap(PlanDrop.parse).first else { return false }
                let outcome = data.drop(item, onSession: session.id)
                withAnimation { note = outcome }
                Task { try? await Task.sleep(for: .seconds(2.5)); withAnimation { note = nil } }
                return outcome.added
            } isTargeted: { over = $0 }
    }
}

extension View {
    func planDropTarget(session: SessionEvent) -> some View { modifier(PlanDropTarget(session: session)) }
}

struct UpNextRow: View {
    let session: SessionEvent

    private var when: String {
        let calendar = Calendar.current
        let time = session.startTime.formatted(date: .omitted, time: .shortened)
        if calendar.isDateInToday(session.startTime) { return time }
        if calendar.isDateInTomorrow(session.startTime) { return tr("Tomorrow ", "明天 ") + time }
        return session.startTime.formatted(.dateTime.weekday(.abbreviated)) + " " + time
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(session.title)
                .lineLimit(1)
            Text(when)
                .font(.caption)
                .foregroundStyle(.secondary)
                .monospacedDigit()
        }
        .accessibilityElement(children: .combine)
        .help(session.title)
    }
}

/// Which organization the screens show, when there are two (SVC-024).
struct OrganizationPicker: View {
    @EnvironmentObject private var data: DataManager

    var body: some View {
        Picker(tr("Organization", "机构"), selection: Binding(
            get: { data.organizationSelection },
            set: { data.setOrganizationSelection($0) })) {
            Text(tr("All organizations", "全部机构")).tag(OrganizationSelection.all)
            ForEach(OrganizationStore.organizations) { org in
                Text(org.identity.displayName(chinese: LocalizationManager.shared.currentLanguage == .chinese))
                    .tag(OrganizationSelection.only(org.id))
            }
        }
        .pickerStyle(.menu)
        .labelsHidden()
        .selectionDisabled()
    }
}

/// iCloud at a glance, at the foot of the sidebar (SVC-002).
struct SyncFooter: View {
    @ObservedObject private var sync = CloudSyncMonitor.shared

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: symbol)
                .foregroundStyle(sync.lastErrorMessage == nil ? Color.secondary : Color.orange)
            Text(line)
                .lineLimit(1)
                .truncationMode(.tail)
        }
        .font(.caption)
        .foregroundStyle(.secondary)
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .help(sync.lastErrorMessage ?? line)
        .accessibilityElement(children: .combine)
    }

    private var symbol: String {
        if sync.lastErrorMessage != nil { return "exclamationmark.icloud" }
        switch sync.activity {
        case .idle: return "checkmark.icloud"
        default: return "arrow.triangle.2.circlepath.icloud"
        }
    }

    private var line: String {
        #if HOOPWISE_MACDEV
        return tr("Development copy · iCloud off", "开发副本 · iCloud 已关闭")
        #else
        if let error = sync.lastErrorMessage { return error }
        switch sync.activity {
        case .idle:
            if let last = sync.lastSyncDate {
                return tr("Synced ", "已同步 ") + last.formatted(.relative(presentation: .named))
            }
            return tr("iCloud", "iCloud")
        case .settingUp: return tr("Setting up iCloud…", "正在设置 iCloud…")
        case .importing: return tr("Downloading…", "正在下载…")
        case .exporting: return tr("Uploading…", "正在上传…")
        }
        #endif
    }
}
