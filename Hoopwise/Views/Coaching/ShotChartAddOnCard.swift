import SwiftUI

// THE COURT CARD (21 Nov 2026 for the Shot Chart; since 11 Dec 2026 also
// 5-Spot Twos and 5-Spot Threes — Luther, markups on their tables: "instead
// of this, a shot chart where I can track … only with 3 pts zones" / "same
// for 2s, chart should show 2 pts zones"). The athletes as photos (and Group
// — everyone pooled — once there are two), the drill's own court for the one
// chosen, tap a zone: the number pad pops out of it, ✓ logs and the pad moves
// on — that athlete's next empty zone, then the next athlete (a drill on the
// clock: the next athlete at the same spot). Every scoring choice logs here:
// made / attempted (the Shot Chart), makes out of reps, makes in a time (the
// clock above the court, makes on the zones), target makes (the shots it
// took). Colour by absolute bands or against the athlete's own average; ↑/↓
// per zone against last time or the round before.

struct ShotChartAddOnCard: View {
    var drill: ShootingDrill = .shotChart
    @Binding var run: ShootingRun
    let students: [Student]
    let sessionDate: Date
    let allSessions: [SessionEvent]
    let canEdit: Bool
    /// In the shooting station: no fold, no card frame.
    var station = false
    /// Rounds: the round before this one (compared with instead of the
    /// last session) and its number.
    var previousRound: ShootingRun? = nil
    var previousRoundNumber = 0
    var lockSetup = false
    private func previous(_ student: UUID) -> ShootingResult? {
        if let previousRound { return previousRound.result(for: student) }
        return ShootingHistory.previous(student, setup: setup, before: sessionDate, sessions: allSessions)
    }

    @EnvironmentObject private var dataManager: DataManager
    @State private var chosen: UUID?
    /// The zone the number pad is open on; the numbers being typed.
    @State private var active: Int?
    @State private var madeEntry = NumberPadEntry(text: "")
    @State private var attEntry = NumberPadEntry(text: "")
    @State private var typingAttempts = false
    /// The zone (and athlete) to open once the current popup has gone.
    @State private var pendingZone: Int?
    @State private var pendingAthlete: UUID?
    @State private var editingSetup = false
    @State private var sharing: UIImage?
    @State private var expanded = true
    @State private var clockSpot = 0
    @AppStorage("shotChart.colour") private var colourRaw = ShotChartColour.bands.rawValue
    @AppStorage("shotChart.vsLast") private var vsLast = true
    private var isChinese: Bool { LocalizationManager.shared.currentLanguage == .chinese }

    private var layout: ShotChartLayout { drill.courtLayout ?? .full }
    private var count: Int { drill.spotCount }
    private var setup: ShootingSetup { run.setup }
    private var timed: Bool { setup.mode == .timed }
    private var colour: ShotChartColour { ShotChartColour(rawValue: colourRaw) ?? .bands }
    private var locked: Bool { lockSetup || run.hasResults }
    /// Group only means something with two or more.
    private var showsStrip: Bool { students.count > 1 }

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

    /// On the clock: the makes a zone (the group: their average).
    private func counts(for student: UUID?) -> [Double?] {
        (0..<count).map { spot in
            if let student { return run.makes(student, spot: spot).map(Double.init) }
            let v = students.compactMap { run.makes($0.id, spot: spot) }
            return v.isEmpty ? nil : Double(v.reduce(0, +)) / Double(v.count)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            header
            if expanded || station {
                if students.isEmpty {
                    Text(isChinese ? "这节课还没有学员。" : "No athletes on this session yet.")
                        .font(.subheadline).foregroundStyle(.secondary)
                } else {
                    if showsStrip { athleteStrip }
                    if timed && canEdit {
                        SpotClock(spot: $clockSpot, seconds: setup.seconds, spotCount: count,
                                  spotName: { layout.name($0, chinese: isChinese) },
                                  onLog: { spot in openFirstWithout(spot) })
                    }
                    map
                    controls
                    summary
                }
            }
        }
        .padding(station ? 0 : 16)
        .background(RoundedRectangle(cornerRadius: 20, style: .continuous)
            .fill(station ? Color.clear : Color.filmCard))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous)
            .strokeBorder(station ? Color.clear : Color.orange.opacity(0.22), lineWidth: 1))
        .sheet(isPresented: $editingSetup) {
            ShootingSetupSheet(setup: run.setup) { run.setup = $0 }
        }
        .onAppear { if chosen == nil { chosen = students.first?.id } }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("shooting.addon.\(drill.rawValue)")
    }

    // MARK: Header — what it is, how it is scored, Setup and Log

    private var header: some View {
        HStack(alignment: .center, spacing: 12) {
            Image(systemName: drill.symbol)
                .font(.title3.weight(.semibold))
                .foregroundStyle(.orange)
                .frame(width: 38, height: 38)
                .background(Circle().fill(Color.orange.opacity(0.14)))
            VStack(alignment: .leading, spacing: 2) {
                Text(drill.title(chinese: isChinese)).font(.headline)
                Text(setup.summary(chinese: isChinese))
                    .font(.subheadline).foregroundStyle(.secondary)
                    .accessibilityIdentifier("shooting.summary")
            }
            Spacer(minLength: 6)
            ShootingHeaderButtons(canSetUp: canEdit && !locked, canLog: canEdit && !students.isEmpty,
                                  logTitle: isChinese ? "记录" : "Log",
                                  onSetup: { editingSetup = true }, onLog: openNext)
            if !station {
                Button {
                    withAnimation(.snappy) { expanded.toggle() }
                } label: {
                    Image(systemName: "chevron.down")
                        .font(.footnote.weight(.bold))
                        .rotationEffect(.degrees(expanded ? 0 : -90))
                        .frame(width: 30, height: 30)
                        .background(Circle().fill(Color(.tertiarySystemFill)))
                }
                .buttonStyle(.plain)
            }
        }
    }

    // MARK: Athletes

    /// Group first, then everyone — each with today's number on the photo.
    private var athleteStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 14) {
                chip(id: nil, label: isChinese ? "全组" : "Group") {
                    Image(systemName: "person.3.fill")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 48, height: 48)
                        .background(Circle().fill(Color(.tertiarySystemFill)))
                }
                ForEach(students) { s in
                    chip(id: s.id, label: firstName(s)) { StudentAvatarView(student: s, size: 48) }
                }
            }
            .padding(.vertical, 6)
            .padding(.horizontal, 4)
        }
    }

    private func chip<V: View>(id: UUID?, label: String, @ViewBuilder avatar: () -> V) -> some View {
        let on = chosen == id
        let r = id.flatMap { run.result(for: $0) }
        let done = id.map { a in (0..<count).allSatisfy { run.logged(a, spot: $0) != nil } } ?? false
        return Button { withAnimation(.snappy) { chosen = id } } label: {
            VStack(spacing: 4) {
                avatar()
                    .overlay(Circle().strokeBorder(on ? Color.orange : .clear, lineWidth: 2.5).padding(-4))
                    .overlay(alignment: .bottomTrailing) {
                        if let r {
                            Text(setup.mode.isShare ? "\(Int((r.value * 100).rounded()))" : "\(r.made)")
                                .font(.system(size: 10, weight: .heavy, design: .rounded))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 5).frame(minHeight: 18)
                                .background(Capsule().fill(done ? Color.green : Color.orange))
                                .overlay(Capsule().strokeBorder(Color(.systemBackground), lineWidth: 1.5))
                                .offset(x: 7, y: 4)
                        }
                    }
                Text(label).font(.caption.weight(on ? .semibold : .regular))
                    .foregroundStyle(on ? Color.primary : Color.secondary)
                    .lineLimit(1)
            }
            .frame(width: 64)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(id == nil ? "shotchart.group" : "shotchart.athlete")
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    // MARK: The court

    private var map: some View {
        let now = zones(for: chosen)
        let last = chosen.flatMap { previous($0)?.zoneValues }
        let tap: ((Int) -> Void)? = canEdit ? { zone in open(zone) } : nil
        return ShotChartMap(zones: now,
                            deltas: vsLast && !timed ? last.map { ShootingHistory.deltas(now, $0) } : nil,
                            colour: colour,
                            selected: active,
                            onTap: tap,
                            pad: canEdit ? .init(isPresented: presented, content: { AnyView(zonePad) }) : nil,
                            layout: layout,
                            counts: timed ? counts(for: chosen) : nil)
            .frame(maxWidth: 620)
            .frame(maxWidth: .infinity)
            .shadow(color: .black.opacity(0.12), radius: 12, y: 4)
    }

    private var controls: some View {
        HStack(spacing: 10) {
            if !timed {
                Picker("", selection: $colourRaw) {
                    ForEach(ShotChartColour.allCases, id: \.rawValue) { Text($0.title(chinese: isChinese)).tag($0.rawValue) }
                }
                .pickerStyle(.segmented)
                .frame(maxWidth: 260)
                Toggle(isOn: $vsLast) {
                    Label(previousRound != nil ? (isChinese ? "对比第 \(previousRoundNumber) 轮" : "Vs round \(previousRoundNumber)")
                                               : (isChinese ? "对比上次" : "Vs last time"),
                          systemImage: "arrow.up.arrow.down")
                        .font(.caption.weight(.semibold))
                }
                .toggleStyle(.button)
                .buttonBorderShape(.capsule)
                .controlSize(.small)
                Spacer(minLength: 0)
                if colour == .bands { ShotChartLegend() }
            } else {
                Text(isChinese ? "每区数字 = 投进个数" : "The number on each zone is the makes")
                    .font(.caption).foregroundStyle(.secondary)
                Spacer(minLength: 0)
            }
        }
        .frame(maxWidth: 620)
        .frame(maxWidth: .infinity)
    }

    private var chosenStudent: Student? { chosen.flatMap { id in students.first { $0.id == id } } }

    /// Today against the last time (or the round before).
    private var comparison: (text: String, up: Bool?)? {
        guard let id = chosen, let last = previous(id), let now = run.result(for: id) else { return nil }
        let lead = previousRound != nil ? (isChinese ? "第 \(previousRoundNumber) 轮 " : "Round \(previousRoundNumber): ")
                                        : (isChinese ? "上次 " : "Last time: ")
        let gap = now.value - last.value
        return (lead + last.text, abs(gap) < 0.005 ? nil : gap > 0)
    }

    /// The numbers under the court, large — and Share, the same as a light
    /// picture.
    @ViewBuilder
    private var summary: some View {
        let name = chosenStudent?.primaryDisplayName ?? (isChinese ? "全组" : "Group")
        if timed {
            timedSummary(name)
        } else {
            let z = zones(for: chosen)
            if z.contains(where: { ($0?.attempted ?? 0) > 0 }) {
                VStack(alignment: .leading, spacing: 16) {
                    ShotChartBreakdown(name: name, zones: z, comparison: comparison, chinese: isChinese, layout: layout)
                    Button {
                        sharing = SessionShotChartShareCard(student: chosenStudent, groupName: name, date: sessionDate,
                                                            zones: z, colour: colour, comparison: comparison,
                                                            chinese: isChinese, layout: layout,
                                                            title: drill == .shotChart ? nil : drill.title(chinese: isChinese)).image()
                    } label: {
                        Label(isChinese ? "分享这张图" : "Share This Chart", systemImage: "square.and.arrow.up")
                            .font(.subheadline.weight(.semibold))
                    }
                    .buttonStyle(.bordered)
                    .buttonBorderShape(.capsule)
                    .tint(.orange)
                    .accessibilityIdentifier("shotchart.share")
                }
                .padding(18)
                .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Color(.secondarySystemBackground).opacity(0.6)))
                .frame(maxWidth: 620)
                .frame(maxWidth: .infinity)
                .sheet(isPresented: Binding(get: { sharing != nil }, set: { if !$0 { sharing = nil } })) {
                    if let sharing { ShareSheet(items: [sharing]) }
                }
            } else {
                hint(name)
            }
        }
    }

    @ViewBuilder
    private func timedSummary(_ name: String) -> some View {
        let results = (chosen.map { [$0] } ?? students.map(\.id)).compactMap { run.result(for: $0) }
        if results.isEmpty {
            hint(name)
        } else {
            let rate = results.map(\.value).reduce(0, +) / Double(results.count)
            let made = results.map(\.made).reduce(0, +)
            HStack(alignment: .firstTextBaseline, spacing: 14) {
                Text(ShootingResult.text(rate, mode: .timed, chinese: isChinese))
                    .font(.system(size: 44, weight: .heavy, design: .rounded)).monospacedDigit()
                VStack(alignment: .leading, spacing: 3) {
                    Text(name).font(.title3.weight(.bold))
                    Text(isChinese ? "共进 \(made) 球" : "\(made) made").font(.headline).foregroundStyle(.secondary)
                    if let comparison {
                        Text(comparison.text).font(.subheadline).foregroundStyle(.secondary)
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(18)
            .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Color(.secondarySystemBackground).opacity(0.6)))
            .frame(maxWidth: 620)
            .frame(maxWidth: .infinity)
        }
    }

    private func hint(_ name: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "hand.tap").foregroundStyle(.orange)
            Text(canEdit ? (isChinese ? "点一个区域开始记录\(showsStrip && chosen == nil ? "（先选一位学员）" : "")。"
                                      : "Tap a zone to start logging\(showsStrip && chosen == nil ? " — choose an athlete first" : "").")
                         : (isChinese ? "\(name)还没有记录。" : "Nothing logged for \(name) yet."))
                .font(.subheadline).foregroundStyle(.secondary)
            Spacer(minLength: 0)
        }
        .frame(maxWidth: 620)
        .frame(maxWidth: .infinity)
    }

    private func firstName(_ s: Student) -> String {
        let name = s.primaryDisplayName
        return isChinese ? name : (name.components(separatedBy: " ").first ?? name)
    }
}

// MARK: - The number pad on a zone

extension ShotChartAddOnCard {
    private var chart: Bool { setup.mode == .chart }
    private var target: Bool { setup.mode == .target }
    /// The most one zone takes, made or attempted. A long shooting workout
    /// (make 60 a spot) runs well past a hundred shots a zone.
    static let mostShots = 999
    private var who: UUID? { chosen ?? students.first?.id }

    func open(_ zone: Int) {
        if chosen == nil { chosen = students.first?.id }
        guard let who else { return }
        if timed { clockSpot = zone }
        let made = run.makes(who, spot: zone)
        let madeMax = chart ? Self.mostShots : (timed ? 200 : max(1, setup.shots))
        madeEntry = .cell(made.map(Double.init), maximum: Double(madeMax))
        attEntry = .cell((chart || target ? run.attempts(who, spot: zone) : nil).map(Double.init), maximum: Double(Self.mostShots))
        typingAttempts = target
        active = zone
    }

    func presented(_ zone: Int) -> Binding<Bool> {
        Binding(get: { active == zone }, set: { on in
            guard !on, active == zone else { return }
            _ = commit(zone)
            active = nil
        })
    }

    private func typed(_ e: NumberPadEntry, else stored: Int?) -> Int? {
        e.typed ? (e.text.isEmpty ? nil : Int(e.value)) : stored
    }

    /// Made and (chart) attempted from what was typed, else what is in.
    private func values(_ zone: Int) -> (made: Int?, att: Int?) {
        guard let who else { return (nil, nil) }
        let made = typed(madeEntry, else: run.makes(who, spot: zone))
        let att = chart || target ? typed(attEntry, else: run.attempts(who, spot: zone)) : nil
        return (made, att)
    }

    private var invalid: Bool {
        guard chart, let zone = active else { return false }
        let v = values(zone)
        guard let m = v.made, let a = v.att else { return false }
        return m > a || a == 0
    }

    /// Writes the zone; false when made > attempted (nothing written).
    private func commit(_ zone: Int) -> Bool {
        guard let who, madeEntry.typed || attEntry.typed else { return true }
        let v = values(zone)
        if chart {
            if let m = v.made, let a = v.att, m > a || a == 0 { return false }
            run.set(v.made, for: who, spot: zone)
            run.setAttempts(v.made == nil ? nil : v.att, for: who, spot: zone)
        } else if target {
            run.setLogged(v.att, for: who, spot: zone)
        } else {
            run.set(v.made, for: who, spot: zone)
        }
        return true
    }

    /// Where the pad goes after ✓: this athlete's next empty zone, then the
    /// next athlete's; on the clock, the next athlete at the same zone.
    private func next(after zone: Int, of athlete: UUID) -> (UUID, Int)? {
        let ids = students.map(\.id)
        guard let i = ids.firstIndex(of: athlete) else { return nil }
        let others = Array(ids[(i + 1)...] + ids[..<i])
        if timed {
            return others.first { run.logged($0, spot: zone) == nil }.map { ($0, zone) }
        }
        if let z = (Array((zone + 1)..<count) + Array(0..<zone)).first(where: { run.logged(athlete, spot: $0) == nil }) {
            return (athlete, z)
        }
        for id in others {
            if let z = (0..<count).first(where: { run.logged(id, spot: $0) == nil }) { return (id, z) }
        }
        return nil
    }

    private func key(_ k: Character) {
        guard let zone = active else { return }
        switch k {
        case "→": typingAttempts = true; attEntry.fresh = true
        case "✓":
            guard commit(zone), let who else { return }
            if let (athlete, z) = next(after: zone, of: who) {
                pendingAthlete = athlete == who ? nil : athlete
                pendingZone = z
            }
            active = nil
        case "⌫": if typingAttempts { attEntry.delete() } else { madeEntry.delete() }
        default: if typingAttempts { attEntry.press(k) } else { madeEntry.press(k) }
        }
    }

    /// Log: the chosen athlete's next empty zone, else the first athlete with one.
    func openNext() {
        if timed { openFirstWithout(clockSpot); return }
        let order = (chosen.map { [$0] } ?? []) + students.map(\.id)
        for id in order {
            if let z = (0..<count).first(where: { run.logged(id, spot: $0) == nil }) {
                chosen = id; open(z); return
            }
        }
        if chosen == nil { chosen = students.first?.id }
        open(0)
    }

    /// On the clock: the first athlete without a number at this spot.
    private func openFirstWithout(_ spot: Int) {
        let id = students.first { run.logged($0.id, spot: spot) == nil }?.id ?? chosen ?? students.first?.id
        chosen = id
        open(spot)
    }

    /// The keys, and the number being typed — a caption under it says what
    /// it is (made of 10 · shots to make 10 · makes).
    @ViewBuilder
    var zonePad: some View {
        VStack(spacing: 10) {
            if chart {
                HStack(spacing: 8) {
                    numberBox(madeEntry, on: !typingAttempts, caption: isChinese ? "命中" : "made", id: "shotchart.made") { typingAttempts = false; madeEntry.fresh = true }
                    Text("/").font(.title2.weight(.semibold)).foregroundStyle(.secondary)
                    numberBox(attEntry, on: typingAttempts, caption: isChinese ? "出手" : "attempted", id: "shotchart.att") { typingAttempts = true; attEntry.fresh = true }
                }
                .overlay(alignment: .bottom) {
                    if invalid {
                        Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.red).offset(y: 14)
                    }
                }
            } else if target {
                numberBox(attEntry, on: true, caption: isChinese ? "投进 \(setup.shots) 球用了几次" : "shots to make \(setup.shots)", id: "shotchart.att") {}
            } else {
                numberBox(madeEntry, on: true, caption: timed ? (isChinese ? "投进" : "makes")
                                                              : (isChinese ? "\(setup.shots) 投中" : "made of \(setup.shots)"),
                          id: "shotchart.made") {}
            }
            FloatingNumberPad(onKey: key, nextKey: chart && !typingAttempts, confirmKey: !chart || typingAttempts,
                              keyHeight: 56, identifier: "shotchart.keys", chrome: false)
        }
        .padding(12)
        .frame(width: 280)
        .presentationCompactAdaptation(.popover)
        .onDisappear {
            // The next zone opens once this popup has gone.
            guard let next = pendingZone else { return }
            pendingZone = nil
            let athlete = pendingAthlete
            pendingAthlete = nil
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
                if let athlete { withAnimation(.snappy) { chosen = athlete } }
                open(next)
            }
        }
    }

    private func numberBox(_ e: NumberPadEntry, on: Bool, caption: String, id: String, tap: @escaping () -> Void) -> some View {
        Button(action: tap) {
            VStack(spacing: 0) {
                Text(e.text.isEmpty ? "–" : e.text)
                    .font(.system(size: 26, weight: .bold, design: .rounded)).monospacedDigit()
                Text(caption).font(.caption2.weight(.medium)).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.7)
            }
            .frame(maxWidth: .infinity, minHeight: 54)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color(.tertiarySystemFill)))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(on ? Color.orange : .clear, lineWidth: 2.5))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("\(id).value")
        .accessibilityValue(e.text)
    }
}
