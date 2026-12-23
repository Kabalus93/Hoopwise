import SwiftUI

private enum RailInk {
    static let brand = Color(red:0.19,green:0.28,blue:0.58)
    static let bright = Color(red:0.65,green:0.74,blue:1)
    static func accent(_ scheme: ColorScheme) -> Color { scheme == .dark ? bright : brand }
}

struct Sidebar: View {
    @EnvironmentObject private var data: DataManager
    @Environment(\.openWindow) private var openWindow
    @Environment(\.colorScheme) private var scheme
    @Bindable var model: WindowModel
    @FocusState private var focused: Bool

    private func upcoming(_ now: Date) -> [SessionEvent] {
        Array(data.scoped.sessionEvents.filter { $0.endTime > now && !SessionLifecycle.didNotHappen($0) }
            .sorted { $0.startTime < $1.startTime }.prefix(6))
    }

    var body: some View {
        VStack(spacing: 0) {
            brand
            if OrganizationStore.hasSeveral {
                OrganizationPicker().padding(.horizontal,14).padding(.bottom,6)
            }
            TimelineView(.everyMinute) { context in
                navigation(upcoming(context.date))
            }
            Divider().padding(.horizontal,15)
            SyncFooter()
        }
        .background(RailInk.accent(scheme).opacity(0.025))
        .navigationSplitViewColumnWidth(min:218,ideal:248,max:330)
    }

    private var brand: some View {
        HStack(spacing:8) {
            Image(nsImage:NSApplication.shared.applicationIconImage)
                .resizable().interpolation(.high).frame(width:33,height:33)
                .accessibilityHidden(true)
            Text("HoopWise").font(.system(size:16,weight:.bold,design:.rounded)).tracking(-0.4)
            Spacer()
            Button { model.paletteShown = true } label: {
                HStack(spacing:4) {
                    Image(systemName:"magnifyingglass").font(.system(size:11,weight:.semibold))
                    Text("⌘K").font(.system(size:10,weight:.medium))
                }
                .foregroundStyle(.secondary)
                .padding(.horizontal,7).frame(height:24)
                .background(.primary.opacity(0.045),in:RoundedRectangle(cornerRadius:7))
                .overlay { RoundedRectangle(cornerRadius:7).strokeBorder(.primary.opacity(0.08)) }
            }
            .buttonStyle(.plain)
            .help(tr("Search Everything","全局搜索") + "  ⌘K")
            .accessibilityLabel(tr("Search Everything","全局搜索"))
        }
        .padding(.leading,13).padding(.trailing,16).padding(.top,5).padding(.bottom,10)
    }

    private func navigation(_ sessions:[SessionEvent]) -> some View {
        let destinations = MacPlace.built.map { MacDestination.place($0) }
            + sessions.map { MacDestination.route(.session($0.id)) }
        return ScrollViewReader { reader in
            ScrollView {
                VStack(alignment:.leading,spacing:1) {
                    ForEach(MacPlace.Section.allCases,id:\.self) { section in
                        let places = MacPlace.built.filter { $0.section == section }
                        if !places.isEmpty {
                            if section != .today { RailHeading(text:section.title) }
                            ForEach(places) { place in
                                let destination = MacDestination.place(place)
                                RailPlace(title:place.title,symbol:place.symbol,selected:model.destination == destination,
                                          shortcut:place.shortcut.map { "⌘" + String($0.character) }) {
                                    focused = true
                                    model.go(destination)
                                }
                                .id(destination)
                            }
                        }
                    }
                    RailHeading(text:tr("Tools","工具"))
                    RailPlace(title:tr("Phase Plan","阶段计划"),symbol:"rectangle.split.3x3",launch:true) {
                        GuidePhaseGridWindow.openPreferred(data:data)
                    }
                    .help(tr("Open Phase Plan in a new window","在新窗口中打开阶段计划"))
                    .accessibilityIdentifier("sidebar.phasePlan")
                    RailPlace(title:tr("Coach Board","战术板"),symbol:"rectangle.on.rectangle.angled",launch:true) {
                        openWindow(id:CoachBoardWindow.id)
                    }
                    .help(tr("Coach Board (⇧⌘B)","战术板 (⇧⌘B)"))
                    .accessibilityIdentifier("sidebar.coachBoard")
                    Divider().padding(.horizontal,8).padding(.top,12)
                    RailSchedule(sessions:sessions,model:model) { focused = true }
                }
                .padding(.horizontal,10).padding(.bottom,14)
            }
            .focusable()
            .focusEffectDisabled()
            .focused($focused)
            .onKeyPress(keys:[.return],phases:.down) { press in
                guard press.modifiers.contains(.option),case .route(.session(let id)) = model.destination else { return .ignored }
                openWindow(value:MacRoute.session(id))
                return .handled
            }
            .onMoveCommand { direction in
                guard direction == .up || direction == .down,!destinations.isEmpty else { return }
                let index = model.destination.flatMap { destinations.firstIndex(of:$0) } ?? -1
                let next = min(destinations.count-1,max(0,index + (direction == .down ? 1 : -1)))
                model.go(destinations[next])
                reader.scrollTo(destinations[next])
            }
            .onChange(of:model.destination) { _,dest in
                if let dest, destinations.contains(dest) { reader.scrollTo(dest) }
            }
        }
    }
}

private struct RailHeading: View {
    let text:String
    var body: some View {
        Text(text.uppercased()).font(.system(size:10,weight:.semibold))
            .tracking(1.05).foregroundStyle(.secondary)
            .padding(.horizontal,10).padding(.top,13).padding(.bottom,5)
            .accessibilityAddTraits(.isHeader)
    }
}

private struct RailPlace: View {
    let title:String
    let symbol:String
    var selected = false
    var shortcut:String? = nil
    var launch = false
    let action:()->Void
    @State private var hovering = false
    @Environment(\.colorScheme) private var scheme
    private var accent:Color { RailInk.accent(scheme) }

    var body: some View {
        Button(action:action) {
            HStack(spacing:10) {
                Image(systemName:symbol).font(.system(size:14,weight:.medium))
                    .symbolVariant(selected ? .fill : .none)
                    .foregroundStyle(selected ? .white : (launch ? accent : Color.primary.opacity(0.68)))
                    .frame(width:19)
                Text(title).font(.system(size:13,weight:selected ? .semibold : .medium))
                    .lineLimit(1).minimumScaleFactor(0.9)
                Spacer(minLength:0)
                if launch {
                    Image(systemName:"arrow.up.right").font(.system(size:10,weight:.medium))
                        .foregroundStyle(.secondary).accessibilityHidden(true)
                } else if let shortcut, hovering || selected {
                    Text(shortcut).font(.system(size:10,weight:.medium))
                        .opacity(selected ? 0.8 : 0.55).accessibilityHidden(true)
                }
            }
            .padding(.horizontal,10).frame(height:30)
            .foregroundStyle(selected ? Color.white : Color.primary)
            .background {
                if selected {
                    RoundedRectangle(cornerRadius:8).fill(LinearGradient(
                        colors:[RailInk.brand,Color(red:0.26,green:0.37,blue:0.70)],
                        startPoint:.leading,endPoint:.trailing))
                        .overlay { RoundedRectangle(cornerRadius:8).strokeBorder(.white.opacity(0.14)) }
                } else if hovering {
                    RoundedRectangle(cornerRadius:8).fill(.primary.opacity(0.06))
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .accessibilityLabel(title)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

private struct RailSchedule: View {
    let sessions:[SessionEvent]
    let model:WindowModel
    let focus:()->Void
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        VStack(alignment:.leading,spacing:1) {
            RailHeading(text:tr("Up Next","接下来"))
            if sessions.isEmpty {
                Text(tr("No sessions ahead","接下来没有课程")).font(.callout)
                    .foregroundStyle(.secondary).padding(.horizontal,10)
            }
            ForEach(sessions) { session in
                if beginsDay(session) {
                    HStack(spacing:6) {
                        Text(day(session.startTime)).font(.system(size:11,weight:.semibold))
                        Spacer()
                        Text(session.startTime.formatted(.dateTime.month(.abbreviated).day()))
                            .font(.system(size:10,weight:.regular))
                    }
                    .foregroundStyle(.secondary).padding(.horizontal,10).padding(.top,7).padding(.bottom,2)
                }
                let dest = MacDestination.route(.session(session.id))
                UpNextRow(session:session,selected:model.destination == dest) {
                    focus()
                    model.go(dest)
                }
                .id(dest)
                .planDropTarget(session:session)
                .contextMenu {
                    Button(tr("Open","打开")) { model.go(dest) }
                    Button(tr("Open in New Window","在新窗口中打开")) { openWindow(value:MacRoute.session(session.id)) }
                }
            }
        }
    }

    private func beginsDay(_ session:SessionEvent) -> Bool {
        guard let i = sessions.firstIndex(where:{ $0.id == session.id }),i > 0 else { return true }
        return !Calendar.current.isDate(sessions[i-1].startTime,inSameDayAs:session.startTime)
    }
    private func day(_ date:Date) -> String {
        if Calendar.current.isDateInToday(date) { return tr("Today","今天") }
        if Calendar.current.isDateInTomorrow(date) { return tr("Tomorrow","明天") }
        return date.formatted(.dateTime.weekday(.wide))
    }
}

struct UpNextRow: View {
    let session:SessionEvent
    let selected:Bool
    let action:()->Void
    @Environment(\.colorScheme) private var scheme
    @Environment(\.openWindow) private var openWindow
    @State private var hovering = false

    var body: some View {
        let live = session.startTime <= Date() && session.endTime > Date()
        let tint = RailInk.accent(scheme)
        return HStack(spacing:8) {
            Text(session.startTime.formatted(.verbatim("\(hour: .twoDigits(clock: .twentyFourHour, hourCycle: .zeroBased)):\(minute: .twoDigits)",locale:.current,timeZone:.current,calendar:.current)))
                .font(.system(size:11,weight:.semibold)).monospacedDigit()
                .frame(width:39,alignment:.leading).foregroundStyle(tint)
            Capsule().fill(live ? Color.green : tint.opacity(0.38)).frame(width:2,height:13)
            Text(session.title).font(.system(size:12,weight:.medium)).lineLimit(1)
            Spacer(minLength:0)
        }
        .padding(.horizontal,9).frame(height:27)
        .background((selected ? tint.opacity(0.16) : Color.primary.opacity(hovering ? 0.06 : 0)),in:RoundedRectangle(cornerRadius:7))
        .contentShape(Rectangle())
        .onTapGesture(count:2) { openWindow(value:MacRoute.session(session.id)) }
        .onTapGesture(perform:action)
        .onHover { hovering = $0 }
        .accessibilityElement(children:.combine)
        .accessibilityAddTraits(selected ? [.isButton,.isSelected] : .isButton)
        .accessibilityAction { action() }
        .help(session.title + " · " + session.startTime.formatted(date:.abbreviated,time:.shortened))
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
        .frame(maxWidth:.infinity)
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
        #if HOOPWISE_MACDEV
        return "icloud.slash"
        #else
        if sync.lastErrorMessage != nil { return "exclamationmark.icloud" }
        switch sync.activity {
        case .idle: return "checkmark.icloud"
        default: return "arrow.triangle.2.circlepath.icloud"
        }
        #endif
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
