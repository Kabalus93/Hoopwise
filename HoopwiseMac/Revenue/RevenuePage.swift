import SwiftUI
import Charts

// REVENUE & CLIENTS (SPEC.md §4.8; LEDGER REV-*, HUB-011/016): months as rows
// (total, a bar against the best month, change vs the month before) | the
// month: total, change, the projection for a month under way, twelve months
// as a chart (click a bar to go to it), the breakdown (bundles · pay as you
// go), the athletes who paid most and the month's revenue events — over THE
// CLIENTS TABLE (ringed photo, kind, left, last session, next session, renew
// flag; sortable). The inspector (⌘L) is the selected client's contract page.
// Toolbar: Log Session (⇧⌘L), Reclassify Contracts. Revenue follows the
// organization shown in the sidebar; group classes earn nothing here (the
// app prices only private contracts — decisions.md D10).

struct RevenuePage: View {
    @EnvironmentObject private var data: DataManager
    @Environment(\.openWindow) private var openWindow
    let model: WindowModel
    @SceneStorage("revenue.month") private var monthStamp: Double = 0
    @SceneStorage("revenue.inspector") private var inspectorShown = true
    @State private var selectedClient: UUID?
    @State private var sortOrder = [KeyPathComparator(\ClientRow.order)]
    @State private var reclassifying = false
    @State private var logging: ContractStanding.Line?

    private var zh: Bool { LocalizationManager.shared.currentLanguage == .chinese }
    private var organization: UUID? { data.organizationSelection.organization }
    private var code: String { data.appSettings.currency.currencyCode }
    private static let cal = Calendar.current

    private var thisMonth: Date { Self.monthStart(Date()) }
    private var month: Date { monthStamp == 0 ? thisMonth : Date(timeIntervalSinceReferenceDate: monthStamp) }
    private static func monthStart(_ d: Date) -> Date { cal.date(from: cal.dateComponents([.year, .month], from: d)) ?? d }

    /// The last twelve months, then earlier months with revenue.
    private var months: [Date] {
        var set = Set((0..<12).compactMap { Self.cal.date(byAdding: .month, value: -$0, to: thisMonth) })
        for m in data.revenueMonthsWithActivity(limit: 48, organization: organization) { set.insert(Self.monthStart(m)) }
        return set.filter { $0 <= thisMonth }.sorted(by: >)
    }

    var body: some View {
        let totals = Dictionary(uniqueKeysWithValues: months.map { ($0, data.coachRevenue(in: $0, organization: organization)) })
        GeometryReader { geo in
            // In a narrow window (or beside a contract) the months fold into a
            // menu over the page, as Athletes folds its groups.
            let wide = geo.size.width >= 640
            HStack(spacing: 0) {
                if wide {
                    monthList(totals)
                        .frame(width: 220)
                    Divider()
                }
                VStack(spacing: 0) {
                    if !wide {
                        monthMenu.padding(.horizontal, 10).padding(.vertical, 8)
                        Divider()
                    }
                    VSplitView {
                        ScrollView { monthDetail(totals).padding(20) }
                            .frame(minHeight: 260)
                        clientsTable
                            .frame(minHeight: 180)
                    }
                }
                .frame(minWidth: 0, maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        // A contract has the inspector; with no client chosen it would only be
        // an empty third of the window.
        .inspector(isPresented: Binding(get: { inspectorShown && selectedLine != nil }, set: { inspectorShown = $0 })) {
            Group {
                if let line = selectedLine {
                    ContractPane(line: line).id(line.id)
                } else {
                    ContentUnavailableView(tr("Choose a Client", "选择一位私教学员"), systemImage: "person.crop.circle",
                                           description: Text(tr("Their contract opens here.", "其合同会在这里打开。")))
                }
            }
            .inspectorColumnWidth(min: 320, ideal: 360, max: 520)
        }
        .sheet(isPresented: $reclassifying) { ReclassifySheet() }
        .sheet(item: $logging) { line in
            if let contract = line.contract, let student = data.students.first(where: { $0.id == line.studentId }) {
                LogSessionSheet(student: student, contract: contract, logging: true)
            }
        }
        .takingOpen(model) { route in
            guard case .privateClient(let id) = route else { return false }
            selectedClient = id
            inspectorShown = true
            return true
        }
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button { if let selectedLine { logging = selectedLine } } label: {
                    Label(tr("Log Session", "记录课时"), systemImage: "checkmark.circle")
                }
                .disabled(selectedLine?.contract == nil)
                .help(tr("Log a session that just happened for the selected client", "为所选学员记录刚上完的一节课"))
                .accessibilityIdentifier("revenue.log")
            }
            ToolbarItem(placement: .primaryAction) {
                Menu {
                    Button(tr("Reclassify Contracts…", "重新归类合同…")) { reclassifying = true }
                        .accessibilityIdentifier("revenue.reclassify")
                } label: {
                    Label(tr("More", "更多"), systemImage: "ellipsis.circle")
                }
            }
            ToolbarItem(placement: .primaryAction) {
                Button { inspectorShown.toggle() } label: { Label(tr("Contract", "合同"), systemImage: "sidebar.trailing") }
                    .keyboardShortcut("l")
                    .disabled(selectedLine == nil)
                    .help(tr("Show the client's contract", "显示学员的合同") + "  ⌘L")
                    .accessibilityIdentifier("revenue.inspector")
            }
        }
        .onAppear(perform: debugOpen)
    }

    // MARK: - Months

    private var monthMenu: some View {
        Picker(tr("Month", "月份"), selection: Binding(get: { month }, set: { monthStamp = $0.timeIntervalSinceReferenceDate })) {
            ForEach(months, id: \.self) { m in Text(m.shown(.dateTime.month(.wide).year())).tag(m) }
        }
        .labelsHidden()
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityIdentifier("revenue.monthMenu")
    }

    private func monthList(_ totals: [Date: Double]) -> some View {
        let best = max(totals.values.max() ?? 0, 1)
        return List(selection: Binding(get: { Optional(month) }, set: { if let m = $0 { monthStamp = m.timeIntervalSinceReferenceDate } })) {
            ForEach(months, id: \.self) { m in
                let total = totals[m] ?? 0
                let prior = Self.cal.date(byAdding: .month, value: -1, to: m).map { data.coachRevenue(in: $0, organization: organization) } ?? 0
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text(m.shown(.dateTime.month(.wide).year())).lineLimit(1)
                        Spacer()
                        Text(total, format: .currency(code: code).presentation(.narrow).precision(.fractionLength(0))).monospacedDigit()
                    }
                    HStack(spacing: 8) {
                        GeometryReader { g in
                            Capsule().fill(Color.accentColor.opacity(0.6))
                                .frame(width: total > 0 ? max(2, g.size.width * total / best) : 0, height: 4)
                                .frame(maxHeight: .infinity)
                        }
                        .frame(height: 6)
                        change(total, prior).font(.caption).frame(width: 64, alignment: .trailing)
                    }
                }
                .padding(.vertical, 3)
                .tag(m)
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("revenue.month")
            }
        }
        .listStyle(.inset)
        .accessibilityIdentifier("revenue.months")
    }

    /// Up green, down red, nothing to compare with grey.
    private func change(_ total: Double, _ prior: Double) -> some View {
        Group {
            if prior > 0 {
                let pct = (total - prior) / prior * 100
                Text((pct >= 0 ? "▲ " : "▼ ") + "\(Int(abs(pct).rounded()))%")
                    .foregroundStyle(pct >= 0 ? Color.green : Color.red)
            } else {
                Text(total > 0 ? tr("new", "新") : "—").foregroundStyle(.secondary)
            }
        }
        .monospacedDigit()
    }

    // MARK: - The month

    private func monthDetail(_ totals: [Date: Double]) -> some View {
        let events = data.revenueEvents(in: month, organization: organization)
        let total = totals[month] ?? data.coachRevenue(in: month, organization: organization)
        let priorMonth = Self.cal.date(byAdding: .month, value: -1, to: month) ?? month
        let prior = data.coachRevenue(in: priorMonth, organization: organization)
        return VStack(alignment: .leading, spacing: 22) {
            HStack(alignment: .firstTextBaseline, spacing: 16) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(month.shown(.dateTime.month(.wide).year())).font(.mac(.title)).lineLimit(1).minimumScaleFactor(0.7)
                    HStack(spacing: 10) {
                        change(total, prior)
                        Text(tr("vs ", "对比 ") + priorMonth.shown(.dateTime.month(.wide)) + " "
                             + prior.formatted(.currency(code: code).presentation(.narrow).precision(.fractionLength(0))))
                            .foregroundStyle(.secondary)
                    }
                    if let projection = projection(total) {
                        Text(tr("On pace for ", "按目前进度，月底约 ") + projection.formatted(.currency(code: code).presentation(.narrow).precision(.fractionLength(0))))
                            .foregroundStyle(.secondary)
                            .accessibilityIdentifier("revenue.projection")
                    }
                }
                Spacer()
                Text(total, format: .currency(code: code).presentation(.narrow).precision(.fractionLength(0)))
                    .font(.mac(.bigFigure)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.6)
                    .accessibilityIdentifier("revenue.total")
            }
            trendChart
            breakdown(events)
            if events.isEmpty {
                Label(tr("No revenue — no bundle bought and no paid private session this month.",
                         "没有收入——这个月没有购买套餐，也没有按次付费的私教课。"), systemImage: "chart.bar")
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier("revenue.empty")
            } else {
                HStack(alignment: .top, spacing: 24) {
                    topAthletes(events).frame(maxWidth: 320, alignment: .topLeading)
                    eventList(events).frame(maxWidth: .infinity, alignment: .topLeading)
                }
            }
        }
    }

    /// Linear month-end projection from the pace so far — only for the month under way.
    private func projection(_ total: Double) -> Double? {
        guard Self.cal.isDate(month, equalTo: thisMonth, toGranularity: .month), total > 0 else { return nil }
        let day = Self.cal.component(.day, from: Date())
        guard let days = Self.cal.range(of: .day, in: .month, for: Date())?.count, day > 0 else { return nil }
        return max(total, total * Double(days) / Double(day))
    }

    private struct MonthBar: Identifiable { let month: Date; let amount: Double; var id: Date { month } }

    private var trendChart: some View {
        let bars = (0..<12).reversed().compactMap { i -> MonthBar? in
            guard let m = Self.cal.date(byAdding: .month, value: -i, to: month) else { return nil }
            return MonthBar(month: m, amount: m > thisMonth ? 0 : data.coachRevenue(in: m, organization: organization))
        }
        let average = bars.map(\.amount).reduce(0, +) / Double(max(bars.count, 1))
        return VStack(alignment: .leading, spacing: 6) {
            Text(tr("Twelve Months", "近十二个月")).font(.headline)
            Chart {
                ForEach(bars) { bar in
                    BarMark(x: .value("Month", bar.month, unit: .month), y: .value("Amount", bar.amount))
                        .foregroundStyle(Self.cal.isDate(bar.month, equalTo: month, toGranularity: .month)
                                         ? Color.accentColor : Color.accentColor.opacity(0.35))
                        .cornerRadius(3)
                }
                RuleMark(y: .value("Average", average))
                    .foregroundStyle(.secondary)
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 3]))
                    .annotation(position: .top, alignment: .leading) {
                        Text(tr("Average ", "平均 ") + average.formatted(.currency(code: code).presentation(.narrow).precision(.fractionLength(0))))
                            .font(.caption2).foregroundStyle(.secondary)
                    }
            }
            .chartXAxis { AxisMarks(values: .stride(by: .month)) { _ in AxisValueLabel(format: .dateTime.month(.narrow).locale(MacLocale.current)) } }
            .chartOverlay { proxy in
                GeometryReader { g in
                    Rectangle().fill(.clear).contentShape(Rectangle())
                        .onTapGesture { location in
                            guard let frame = proxy.plotFrame else { return }
                            let x = location.x - g[frame].origin.x
                            if let d: Date = proxy.value(atX: x) {
                                let m = Self.monthStart(d)
                                if m <= thisMonth { monthStamp = m.timeIntervalSinceReferenceDate }
                            }
                        }
                }
            }
            .frame(height: 160)
            .accessibilityIdentifier("revenue.chart")
        }
    }

    private func breakdown(_ events: [SwiftDataManager.RevenueEvent]) -> some View {
        let bundles = events.filter { $0.kind == .bundlePurchase }
        let payg = events.filter { $0.kind == .paygAttendance }
        return HStack(spacing: 12) {
            tile(tr("Bundles bought", "购买套餐"), bundles.count, bundles.reduce(0) { $0 + $1.amount }, "shippingbox")
            tile(tr("Pay-as-you-go sessions", "按次付费课"), payg.count, payg.reduce(0) { $0 + $1.amount }, "person.fill.checkmark")
        }
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityIdentifier("revenue.breakdown")
    }

    private func tile(_ title: String, _ count: Int, _ amount: Double, _ icon: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon).font(.title2).foregroundStyle(Color.accentColor).frame(width: 30)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).foregroundStyle(.secondary)
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(amount, format: .currency(code: code).presentation(.narrow).precision(.fractionLength(0))).font(.mac(.figure)).monospacedDigit()
                    Text("× \(count)").foregroundStyle(.secondary).monospacedDigit()
                }
            }
            Spacer(minLength: 0)
        }
        .padding(12)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.secondary.opacity(0.07), in: RoundedRectangle(cornerRadius: 10))
        .accessibilityElement(children: .combine)
    }

    private func topAthletes(_ events: [SwiftDataManager.RevenueEvent]) -> some View {
        let grouped = Dictionary(grouping: events, by: \.studentId)
            .map { (id: $0.key, amount: $0.value.reduce(0) { $0 + $1.amount }) }
            .sorted { $0.amount > $1.amount }
            .prefix(5)
        return VStack(alignment: .leading, spacing: 8) {
            Text(tr("Paid Most", "付费最多")).font(.headline)
            ForEach(Array(grouped), id: \.id) { item in
                if let s = data.students.first(where: { $0.id == item.id }) {
                    Button { openWindow(value: MacRoute.athlete(s.id)) } label: {
                        HStack(spacing: 8) {
                            AthleteAvatar(student: s, size: 24)
                            Text(s.primaryDisplayName).lineLimit(1)
                            Spacer()
                            Text(item.amount, format: .currency(code: code).presentation(.narrow).precision(.fractionLength(0))).monospacedDigit()
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help(tr("Open the athlete", "打开学员"))
                }
            }
        }
        .accessibilityIdentifier("revenue.top")
    }

    private func eventList(_ events: [SwiftDataManager.RevenueEvent]) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(tr("This Month · \(events.count)", "本月 · \(events.count)")).font(.headline)
            VStack(spacing: 0) {
                ForEach(events.sorted { $0.date > $1.date }) { e in
                    eventRow(e)
                    Divider()
                }
            }
        }
        .accessibilityIdentifier("revenue.events")
    }

    private func eventRow(_ e: SwiftDataManager.RevenueEvent) -> some View {
        let student = data.students.first { $0.id == e.studentId }
        let contract = data.contracts.first { $0.id == e.contractId }
        return Button {
            selectedClient = e.contractId
            inspectorShown = true
        } label: {
            HStack(spacing: 10) {
                Image(systemName: e.kind == .bundlePurchase ? "shippingbox.fill" : "person.fill.checkmark")
                    .foregroundStyle(e.kind == .bundlePurchase ? Color.accentColor : Color.green).frame(width: 22)
                VStack(alignment: .leading, spacing: 1) {
                    Text(student?.primaryDisplayName ?? "—")
                    Text(secondary(e, contract)).font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Text(e.date.shown(.dateTime.month(.abbreviated).day())).foregroundStyle(.secondary).monospacedDigit()
                Text(e.amount, format: .currency(code: code).presentation(.narrow).precision(.fractionLength(0))).monospacedDigit().frame(width: 90, alignment: .trailing)
            }
            .padding(.vertical, 5)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("revenue.event")
    }

    private func secondary(_ e: SwiftDataManager.RevenueEvent, _ c: Contract?) -> String {
        switch e.kind {
        case .bundlePurchase:
            let size = c?.bundleSize ?? 0, used = c?.bundleSessionIds.count ?? 0
            return tr("Bundle · \(used) of \(size) used", "套餐 · 已用 \(used)/\(size)")
        case .paygAttendance:
            return tr("Pay per session · attended", "按次付费 · 已出席")
        }
    }

    // MARK: - Clients

    struct ClientRow: Identifiable {
        let line: ContractStanding.Line
        let order: Int
        let name: String
        let left: Int
        let last: Date?
        let next: Date?
        var id: UUID { line.id }
    }

    private var clientLines: [ContractStanding.Line] {
        ContractStanding.privateClients(contracts: data.scoped.contracts, sessions: data.sessionEvents, programs: data.programs)
    }

    private var selectedLine: ContractStanding.Line? {
        guard let selectedClient else { return nil }
        if let line = clientLines.first(where: { $0.id == selectedClient }) { return line }
        // An event's contract outside the client list (a bundle used up long ago).
        return data.contracts.first { $0.id == selectedClient }.map(data.contractLine(for:))
    }

    private var rows: [ClientRow] {
        let now = Date()
        var lastByStudent: [UUID: Date] = [:], nextByStudent: [UUID: Date] = [:]
        let ids = Set(clientLines.map(\.studentId))
        for s in data.sessionEvents where !SessionLifecycle.didNotHappen(s) && data.eventIsPrivate(s) {
            let who = Set(s.actualAttendeeIds).union(AttendanceMath.expectedIds(of: s, programs: data.programs)).intersection(ids)
            for id in who {
                if s.startTime < now {
                    if s.startTime > (lastByStudent[id] ?? .distantPast) { lastByStudent[id] = s.startTime }
                } else if s.startTime < (nextByStudent[id] ?? .distantFuture) {
                    nextByStudent[id] = s.startTime
                }
            }
        }
        return clientLines.enumerated().map { i, line in
            ClientRow(line: line, order: i,
                      name: data.students.first { $0.id == line.studentId }?.primaryDisplayName ?? "—",
                      left: line.left ?? (line.kind == .privatePayPerSession ? Int.max : 0),
                      last: lastByStudent[line.studentId], next: nextByStudent[line.studentId])
        }
        .sorted(using: sortOrder)
    }

    private var clientsTable: some View {
        VStack(spacing: 0) {
            HStack {
                Text(tr("Private Clients · \(clientLines.count)", "私教学员 · \(clientLines.count)")).font(.headline)
                Spacer()
                Text(tr("Running, pay as you go, then used up in the last 30 days", "进行中、按次付费，然后是近 30 天用完的"))
                    .font(.caption).foregroundStyle(.secondary)
            }
            .padding(.horizontal, 14).padding(.vertical, 8)
            Table(rows, selection: Binding(get: { selectedClient }, set: { selectedClient = $0; if $0 != nil { inspectorShown = true } }),
                  sortOrder: $sortOrder) {
                TableColumn(tr("Client", "学员"), value: \.name) { row in
                    HStack(spacing: 8) {
                        ContractRing(line: row.line, size: 26)
                        if let s = data.students.first(where: { $0.id == row.line.studentId }) { AthleteAvatar(student: s, size: 22) }
                        Text(row.name).lineLimit(1)
                    }
                    .accessibilityIdentifier("revenue.client")
                }
                .width(min: 160, ideal: 200)
                TableColumn(tr("Kind", "类型")) { row in
                    Text(row.line.title(chinese: zh)).foregroundStyle(.secondary)
                }
                .width(min: 80, ideal: 105)
                TableColumn(tr("Left", "剩余"), value: \.left) { row in
                    Text(row.line.headline(chinese: zh)).monospacedDigit()
                        .foregroundStyle(row.line.needsRenewal ? Color.orange : .primary)
                }
                .width(min: 80, ideal: 115)
                TableColumn(tr("Last Session", "上一节"), value: \.last, comparator: OptionalDateComparator()) { row in
                    Text(row.last.map { $0.shown(.dateTime.month(.abbreviated).day()) } ?? "—").monospacedDigit().foregroundStyle(.secondary)
                }
                .width(min: 64, ideal: 78)
                TableColumn(tr("Next Session", "下一节"), value: \.next, comparator: OptionalDateComparator()) { row in
                    Text(row.next.map { $0.shown(.dateTime.weekday(.abbreviated).month(.abbreviated).day()) } ?? "—").monospacedDigit()
                }
                .width(min: 80, ideal: 100)
                TableColumn(tr("Renew", "续费")) { row in
                    if row.line.isUsedUp {
                        Text(tr("Renew?", "续费？")).foregroundStyle(.orange)
                    } else if row.line.isLow {
                        Image(systemName: "exclamationmark.circle.fill").foregroundStyle(.orange)
                            .help(tr("Two or fewer sessions left", "剩余 2 节或更少"))
                    }
                }
                .width(min: 44, ideal: 56)
            }
            .contextMenu(forSelectionType: UUID.self) { ids in
                if let id = ids.first, let line = clientLines.first(where: { $0.id == id }) {
                    Button(tr("Log Session…", "记录课时…")) { logging = line }.disabled(line.contract == nil)
                    Button(tr("Open Athlete", "打开学员")) { openWindow(value: MacRoute.athlete(line.studentId)) }
                }
            } primaryAction: { ids in
                if let id = ids.first, let line = clientLines.first(where: { $0.id == id }) {
                    openWindow(value: MacRoute.athlete(line.studentId))
                }
            }
            .overlay {
                if clientLines.isEmpty {
                    ContentUnavailableView(tr("No Private Clients", "没有私教学员"), systemImage: "person.crop.circle.badge.questionmark",
                                           description: Text(tr("A private bundle or pay-per-session contract on an athlete puts them here.",
                                                                "为学员建立私教套餐或按次付费合同后会出现在这里。")))
                }
            }
            .accessibilityIdentifier("revenue.clients")
        }
    }

    private func debugOpen() {
        #if DEBUG
        // HOOPWISE_MAC_CLIENT=first selects the first private client.
        let env = ProcessInfo.processInfo.environment
        if env["HOOPWISE_MAC_CLIENT"] != nil, selectedClient == nil {
            selectedClient = clientLines.first?.id
            inspectorShown = true
        }
        if env["HOOPWISE_MAC_RECLASSIFY"] == "1" { reclassifying = true }
        #endif
    }
}

/// Sessions none come last, whatever the direction.
struct OptionalDateComparator: SortComparator {
    var order: SortOrder = .forward
    func compare(_ a: Date?, _ b: Date?) -> ComparisonResult {
        switch (a, b) {
        case (nil, nil): return .orderedSame
        case (nil, _): return .orderedDescending
        case (_, nil): return .orderedAscending
        case let (a?, b?):
            let r: ComparisonResult = a < b ? .orderedAscending : (a > b ? .orderedDescending : .orderedSame)
            return order == .forward ? r : (r == .orderedAscending ? .orderedDescending : (r == .orderedDescending ? .orderedAscending : .orderedSame))
        }
    }
}
