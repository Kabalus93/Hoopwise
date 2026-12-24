import SwiftUI

/// The point is a stat's timestamp. The interval is footage that can be replayed
/// or cut independently. Several points can share one saved highlight.
enum FilmLane: String, CaseIterable, Identifiable {
    case scoring, assists, rebounds, steals, blocks, misses, turnovers, fouls, reviews, clips
    var id: String { rawValue }
    var title: String {
        switch self {
        case .scoring: tr("Scoring", "得分")
        case .assists: tr("Assists", "助攻")
        case .rebounds: tr("Rebounds", "篮板")
        case .steals: tr("Steals", "抢断")
        case .blocks: tr("Blocks", "盖帽")
        case .misses: tr("Misses", "未命中")
        case .turnovers: tr("Turnovers", "失误")
        case .fouls: tr("Fouls", "犯规")
        case .reviews: tr("Review", "复盘")
        case .clips: tr("Clips", "片段")
        }
    }
    var tint: Color {
        switch self {
        case .scoring: HighlightKind.scoring.tint
        case .assists: HighlightKind.assists.tint
        case .rebounds: .cyan
        case .steals: HighlightKind.steals.tint
        case .blocks: HighlightKind.blocks.tint
        case .misses: Color(red: 0.94, green: 0.52, blue: 0.58)
        case .turnovers: .red
        case .fouls: .gray
        case .reviews: .yellow
        case .clips: .teal
        }
    }
}

struct FilmActionMark: Identifiable {
    let id: String
    let lane: FilmLane
    let players: [UUID]
    let time: Double
    let span: ClosedRange<Double>
    let group: String
    let cutID: UUID?
    var statID: UUID? = nil
    var value: Int? = nil
    var detail = ""

    static func interval(at t: Double, lead: Double, tail: Double, duration: Double,
                         joins: [Double]) -> ClosedRange<Double> {
        let start = joins.last { $0 <= t } ?? 0
        let end = joins.first { $0 > t } ?? duration
        return max(start, t - max(0, lead))...min(end, t + max(0, tail))
    }

    static func build(film: StudyFilm, games: [SessionGame], duration: Double, scoring: Bool) -> [Self] {
        guard let info = film.game, duration.isFinite, duration > 0 else { return [] }
        let events: [GameFilmEvent]
        // The scoring board works in its own record's time, including unsaved edits.
        if scoring, let game = games.first, let record = game.film {
            events = (game.events ?? []).map { action in
                GameFilmEvent(key: action.basketId.uuidString, gameId: game.id, gameNumber: game.gameNumber,
                              action: action, time: FilmScoring.time(of: action, in: record))
            }
        } else {
            events = GameHighlights.events(info, games: games)
        }
        let plans = GameHighlights.plan(filmId: film.id, info: info, duration: duration, games: games)
        var groups: [String: GameHighlights.Planned] = [:]
        for plan in plans {
            for event in plan.events { groups[event.key] = plan }
        }
        var saved: [UUID: FilmCut] = [:]
        var result: [Self] = []
        for cut in film.cuts {
            if cut.isAuto { saved[cut.id] = cut; continue }
            let start = max(0, cut.start), end = min(duration, cut.end)
            guard end > start else { continue }
            let ids = cut.review.map { [$0.player] } ?? cut.players ?? cut.credits?.map(\.player) ?? []
            result.append(Self(id: cut.id.uuidString, lane: cut.review == nil ? .clips : .reviews,
                               players: ids, time: start, span: start...end, group: cut.id.uuidString,
                               cutID: cut.id, detail: cut.review?.note ?? cut.name))
        }
        let joins = info.sequence?.joins ?? []
        for event in events where event.time.isFinite && (0...duration).contains(event.time) {
            let action = event.action
            let plan = groups[event.key]
            let planID = plan?.id ?? (event.isHighlight ? GameFilmKeys.cutId(film: film.id, event: event.key) : action.basketId)
            let cut = saved[planID]
            var span = interval(at: event.time, lead: info.settings.lead, tail: info.settings.tail,
                                duration: duration, joins: joins)
            if let cut, cut.start <= event.time, cut.end >= event.time {
                span = max(0, cut.start)...min(duration, cut.end)
            } else if let plan, plan.start <= event.time, plan.end >= event.time {
                span = plan.start...plan.end
            }
            func add(_ lane: FilmLane, _ player: UUID, _ value: Int? = nil) {
                result.append(Self(id: event.key + lane.rawValue, lane: lane, players: [player],
                                   time: event.time, span: span, group: planID.uuidString, cutID: cut?.id, statID: action.basketId, value: value))
            }
            switch action.kind {
            case .points(let n):
                add(.scoring, action.playerId, n)
                if let passer = action.assistId { add(.assists, passer) }
            case .rebound: add(.rebounds, action.playerId)
            case .steal:
                add(.steals, action.playerId)
                if let lost = action.counterpartId { add(.turnovers, lost) }
            case .block: add(.blocks, action.playerId)
            case .miss: add(.misses, action.playerId)
            case .turnover: add(.turnovers, action.playerId)
            case .foul: add(.fouls, action.playerId)
            }
        }
        return result.sorted { $0.time == $1.time ? $0.id < $1.id : $0.time < $1.time }
    }

    /// Keep a full hit target inside the track at both edges. Only the avatar
    /// moves inward. The exact stat tick is always drawn at the source time.
    func center(in window: ClosedRange<Double>, width: CGFloat, spacing: CGFloat) -> CGFloat {
        let inset = min(width, spacing) / 2
        let fraction = (time - window.lowerBound) / max(0.001, window.upperBound - window.lowerBound)
        return min(width - inset, max(inset, width * CGFloat(fraction)))
    }

    /// Group only marks whose targets would collide. Never lose an action
    /// inside a cluster, even when two were entered on the same paused frame.
    static func clusters(_ marks: [Self], window: ClosedRange<Double>, width: CGFloat,
                         spacing: CGFloat) -> [[Self]] {
        var lastCenter = -CGFloat.infinity
        var out: [[Self]] = []
        for mark in marks where window.contains(mark.time) {
            let x = mark.center(in: window, width: width, spacing: spacing)
            if x - lastCenter < spacing {
                out[out.count - 1].append(mark)
            } else {
                lastCenter = x
                out.append([mark])
            }
        }
        return out
    }
}

enum FilmTrackAction { case edit, review, add(UUID?), remove }

/// Same navigation layer over both players. The original cutting strip takes
/// over for range edits, so a filter can never change a trim or a game stat.
struct FilmTracks<Compact: View>: View {
    let film: StudyFilm
    let games: [SessionGame]
    let playback: ClipPlayback
    var scoring = false
    var suspended = false
    var availableHeight: CGFloat
    let seek: (Double, Double?) -> Void
    var correct: ((FilmActionMark) -> Void)? = nil
    let perform: (FilmTrackAction, FilmActionMark) -> Void
    @ViewBuilder let compact: () -> Compact

    @EnvironmentObject private var data: DataManager
    @State private var marks: [FilmActionMark] = []
    @State private var people: [FilmDeskPerson] = []
    @State private var players: Set<UUID> = []
    @State private var hidden: Set<FilmLane> = []
    @State private var solo: FilmLane?
    @State private var chosen: String?
    @State private var hovered: String?
    @State private var expanded: Bool?
    @State private var height: CGFloat?
    @State private var baseHeight: CGFloat?
    @State private var zoom = 1.0
    @State private var zoomAnchor = 0.0
    @State private var baseZoom: Double?
    @State private var frozenWindow: ClosedRange<Double>?
    @State private var width: CGFloat = 0

    private struct Input: Equatable {
        let film: StudyFilm
        let games: [SessionGame]
        let duration: Double
    }

    private var duration: Double { playback.duration > 0 ? playback.duration : film.duration }
    private var automatic: Bool {
        if scoring { return width >= 600 && availableHeight >= (FilmDeskPlatform.touch ? 1100 : 830) }
        return width >= 740 && availableHeight >= 650
    }
    private var rowHeight: CGFloat { FilmDeskPlatform.touch ? 40 : 32 }
    private var labelWidth: CGFloat { width < 600 ? 94 : 112 }
    private var maxHeight: CGFloat {
        let budget = scoring && FilmDeskPlatform.touch ? availableHeight * 0.48 - 295 : availableHeight * 0.34
        return max(2 * rowHeight, min(budget, rowHeight * 10))
    }
    private var window: ClosedRange<Double> {
        if let frozenWindow { return frozenWindow }
        let span = duration / zoom
        // Keep the ruler still while the playhead traverses a zoomed page.
        let page = floor((playback.time - zoomAnchor) / max(0.001, span))
        let start = min(max(0, duration - span), max(0, zoomAnchor + page * span))
        return start...min(duration, start + span)
    }
    private var selected: FilmActionMark? { marks.first { $0.id == chosen } }
    private var related: String? {
        guard let id = hovered ?? chosen else { return nil }
        return marks.first { $0.id == id }?.group
    }

    var body: some View {
        VStack(spacing: 0) {
            if suspended || marks.isEmpty || duration <= 0 {
                compact()
            } else if expanded ?? automatic {
                panel
            } else {
                HStack(spacing: 8) {
                    compact()
                    Button { expanded = true } label: {
                        Label(tr("Stat tracks", "数据轨道"), systemImage: "list.bullet.rectangle")
                            .font(.caption.bold()).padding(.horizontal, 10).frame(height: 32)
                            .foregroundStyle(.white).background(.black.opacity(0.8), in: Capsule())
                    }.buttonStyle(.plain)
                }.frame(maxWidth: .infinity, alignment: scoring ? .leading : .center)
            }
        }
        .frame(maxWidth: .infinity)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .onChange(of: Input(film: film, games: games, duration: duration), initial: true) { _, input in
            let next = FilmActionMark.build(film: input.film, games: input.games, duration: input.duration, scoring: scoring)
            marks = next
            let ids = Set(next.flatMap(\.players))
            players.formIntersection(ids)
            people = ids.map { id in
                let bytes = data.students.first { $0.id == id }?.thumbnailData(for: .appPhotos)
                    ?? data.staffCoaches.first { $0.id == id }?.profileImageData
                return FilmDeskPerson(id: id, name: data.shortName(id), photo: FilmDeskFaces.image(bytes, key: id))
            }.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
            if !next.contains(where: { $0.id == chosen }) { chosen = nil }
            hovered = nil
            if !next.contains(where: { $0.lane == solo }) { solo = nil }
        }
    }

    private var defaultHeight: CGFloat {
        scoring && !FilmDeskPlatform.touch
            ? min(maxHeight, max(rowHeight * 3, floor(availableHeight * 0.25 / rowHeight) * rowHeight))
            : rowHeight * (scoring ? 3 : 5)
    }

    private var panel: some View {
        let filtered = marks.filter { players.isEmpty || !players.isDisjoint(with: $0.players) }
        let grouped = Dictionary(grouping: filtered, by: \.lane)
        let lanes = FilmLane.allCases.filter { lane in grouped[lane] != nil && (solo.map { $0 == lane } ?? !hidden.contains(lane)) }
        let limit = min(maxHeight, height ?? defaultHeight)
        let visible = min(limit, rowHeight * CGFloat(max(1, lanes.count)))
        let view = window
        return VStack(spacing: 0) {
            header
            if zoom > 1 {
                GeometryReader { geo in
                    let w = max(1, geo.size.width)
                    ZStack(alignment: .leading) {
                        Capsule().fill(.white.opacity(0.16)).frame(height: 4)
                        Capsule().fill(.yellow.opacity(0.8)).frame(width: max(3, w / zoom), height: 6)
                            .offset(x: min(w - 3, w * view.lowerBound / duration))
                    }.frame(height: 18).contentShape(Rectangle())
                        .onTapGesture { point in seek(seconds(point.x, w, 0...duration), nil) }
                        .gesture(DragGesture(minimumDistance: 2).onChanged { g in
                            seek(seconds(g.location.x, w, 0...duration), nil)
                        })
                }.frame(height: 18).padding(.leading, labelWidth).padding(.trailing, 4)
            }
            ruler(view)
            if lanes.isEmpty {
                Button(tr("Show all tracks", "显示全部轨道")) { reset() }.frame(height: rowHeight)
            } else {
                ScrollView(.vertical) {
                    VStack(spacing: 0) {
                        ForEach(lanes) { lane in
                            laneRow(lane, events: grouped[lane] ?? [], view: view)
                        }
                    }
                }.frame(height: visible).scrollBounceBehavior(.basedOnSize)
            }
            if let item = selected {
                HStack(spacing: 10) {
                    Button { visit(item, play: true) } label: {
                        Label(title(item), systemImage: "play.circle.fill").lineLimit(1)
                    }.help(title(item))
                    Spacer(minLength: 0)
                    Button(tr("Exact time", "定位时刻")) { seek(item.time, nil) }
                    Menu { options(item) } label: { Image(systemName: "ellipsis.circle") }
                        .fixedSize().accessibilityLabel(tr("Action options", "操作选项"))
                    Button { chosen = nil } label: { Image(systemName: "xmark") }
                        .accessibilityLabel(tr("Close", "关闭"))
                }.font(.caption.weight(.medium)).frame(height: 32).padding(.horizontal, 10)
            }
        }
        .buttonStyle(.plain).foregroundStyle(.white)
        .background(Color(white: 0.085).opacity(0.97), in: RoundedRectangle(cornerRadius: 13))
        .overlay(RoundedRectangle(cornerRadius: 13).strokeBorder(.white.opacity(0.16)))
        .environment(\.colorScheme, .dark)
        .accessibilityIdentifier("film.analysis")
    }

    private func reset() { players = []; hidden = []; solo = nil; chosen = nil; hovered = nil }

    private var header: some View {
        HStack(spacing: 8) {
            Menu {
                Button(tr("Show all", "显示全部")) { reset() }
                Button(tr("Expand tracks", "展开轨道")) { height = maxHeight }
                Button(tr("Default height", "默认高度")) { height = nil }
                Divider()
                ForEach(FilmLane.allCases.filter { lane in marks.contains { $0.lane == lane } }) { lane in
                    Button {
                        hidden.formSymmetricDifference([lane])
                        solo = nil
                        chosen = nil
                    } label: {
                        Label(lane.title, systemImage: hidden.contains(lane) ? "circle" : "checkmark.circle.fill")
                    }
                }
            } label: { Label(tr("Tracks", "轨道"), systemImage: "slider.horizontal.3") }.fixedSize()
            Button(tr("All", "全部")) { reset() }
                .foregroundStyle(players.isEmpty && solo == nil && hidden.isEmpty ? .yellow : .white)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(people) { person in
                        Button {
                            players.formSymmetricDifference([person.id])
                            solo = nil
                            chosen = nil
                        } label: {
                            face(person, diameter: 26, tint: players.contains(person.id) ? .yellow : .white.opacity(0.35))
                                .opacity(players.isEmpty || players.contains(person.id) ? 1 : 0.55)
                        }.help(person.name).accessibilityLabel(person.name)
                        .accessibilityAddTraits(players.contains(person.id) ? .isSelected : [])
                    }
                }
            }
            Button { changeZoom(zoom / 2) } label: { Image(systemName: "minus.magnifyingglass") }.disabled(zoom <= 1)
            Button(zoom == 1 ? tr("Full", "全片") : String(format: "%.2g×", zoom)) { changeZoom(1) }
                .monospacedDigit().frame(minWidth: 32)
            Button { changeZoom(zoom * 2) } label: { Image(systemName: "plus.magnifyingglass") }
            Button { expanded = false; hovered = nil } label: { Image(systemName: "chevron.down") }
                .help(tr("Compact timeline", "精简时间轴")).accessibilityLabel(tr("Compact timeline", "精简时间轴"))
        }
        .font(.caption.bold()).padding(.horizontal, 10).frame(height: 44)
    }

    private func face(_ person: FilmDeskPerson, diameter: CGFloat, tint: Color) -> some View {
        ZStack {
            Circle().fill(Color(white: 0.21))
            if let image = person.photo {
                Image(platformImage: image).resizable().scaledToFill()
            } else {
                Text(person.initial).font(.system(size: diameter * 0.42, weight: .bold)).foregroundStyle(.white)
            }
        }.frame(width: diameter, height: diameter).clipShape(Circle())
            .overlay(Circle().strokeBorder(tint, lineWidth: 1.5))
    }

    private func changeZoom(_ value: Double) {
        zoom = min(max(1, duration / 8), max(1, value))
        let span = duration / zoom
        zoomAnchor = max(0, min(duration - span, playback.time - span / 2))
    }

    private func ruler(_ view: ClosedRange<Double>) -> some View {
        HStack(spacing: 0) {
            Image(systemName: "line.3.horizontal").font(.caption.bold())
                .frame(width: labelWidth, height: 24).contentShape(Rectangle())
                .help(tr("Drag to resize", "拖动调整高度"))
                .gesture(DragGesture(coordinateSpace: .global).onChanged { g in
                    let initial = baseHeight ?? min(maxHeight, height ?? defaultHeight)
                    baseHeight = initial
                    height = min(maxHeight, max(rowHeight * 2, initial + g.translation.height * (scoring ? 1 : -1)))
                }.onEnded { _ in baseHeight = nil })
            GeometryReader { geo in
                let w = max(1, geo.size.width)
                let steps = max(1, Int(w / 105))
                ZStack(alignment: .leading) {
                    ForEach(0...steps, id: \.self) { i in
                        let fraction = Double(i) / Double(steps)
                        let t = view.lowerBound + (view.upperBound - view.lowerBound) * fraction
                        Text(FilmStudy.label(t)).font(.caption2.monospacedDigit())
                            .foregroundStyle(.secondary).fixedSize()
                            .position(x: min(w - 26, max(26, w * fraction)), y: 12)
                    }
                    playhead(view, width: w)
                }.contentShape(Rectangle())
                .onTapGesture { point in seek(seconds(point.x, w, view), nil) }
                .simultaneousGesture(scrub(view, w))
            }
        }.frame(height: 24).background(.white.opacity(0.055))
    }

    private func position(_ t: Double, _ w: CGFloat, _ view: ClosedRange<Double>) -> CGFloat {
        w * CGFloat((t - view.lowerBound) / max(0.001, view.upperBound - view.lowerBound))
    }

    private func seconds(_ x: CGFloat, _ w: CGFloat, _ view: ClosedRange<Double>) -> Double {
        view.lowerBound + Double(min(1, max(0, x / w))) * (view.upperBound - view.lowerBound)
    }

    private func playhead(_ view: ClosedRange<Double>, width: CGFloat) -> some View {
        Rectangle().fill(.yellow).frame(width: 2)
            .offset(x: min(width - 2, max(0, position(playback.time, width, view) - 1)))
            .allowsHitTesting(false)
    }

    private func scrub(_ view: ClosedRange<Double>, _ w: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 4).onChanged { gesture in
            guard abs(gesture.translation.width) > abs(gesture.translation.height) || frozenWindow != nil else { return }
            if frozenWindow == nil { frozenWindow = view }
            seek(seconds(gesture.location.x, w, frozenWindow ?? view), nil)
        }.onEnded { _ in frozenWindow = nil }
    }

    private func laneRow(_ lane: FilmLane, events: [FilmActionMark], view: ClosedRange<Double>) -> some View {
        let highlighted = related
        return HStack(spacing: 0) {
            Button {
                solo = solo == lane ? nil : lane
                chosen = nil
            } label: {
                HStack(spacing: 5) {
                    Capsule().fill(lane.tint).frame(width: 3, height: 14)
                    Text(lane.title).lineLimit(1).minimumScaleFactor(0.75)
                    Spacer(minLength: 0)
                    Text("\(events.count)").monospacedDigit().foregroundStyle(.secondary)
                }.font(.caption.weight(.medium)).padding(.horizontal, 7)
                    .frame(width: labelWidth, height: rowHeight)
                    .background(solo == lane ? lane.tint.opacity(0.22) : .white.opacity(0.035))
                    .contentShape(Rectangle())
            }.help(tr("Isolate or restore tracks", "单独显示或恢复轨道"))
            GeometryReader { geo in
                let w = max(1, geo.size.width)
                let spacing: CGFloat = FilmDeskPlatform.touch ? 38 : 28
                let clusters = FilmActionMark.clusters(events, window: view, width: w, spacing: spacing)
                ZStack(alignment: .leading) {
                    Color.clear.contentShape(Rectangle())
                        .onTapGesture { point in
                            let at = seconds(point.x, w, view)
                            let hits = events.filter { $0.span.contains(at) }
                            if let nearest = hits.min(by: { abs($0.time - at) < abs($1.time - at) }) {
                                visit(nearest)
                            } else { chosen = nil; seek(at, nil) }
                        }
                    Canvas { context, size in
                        for join in film.game?.sequence?.joins ?? [] where view.contains(join) {
                            let rect = CGRect(x: position(join, w, view), y: 0, width: 1, height: size.height)
                            context.fill(Path(rect), with: .color(.white.opacity(0.3)))
                        }
                        for mark in events where mark.span.overlaps(view) || view.contains(mark.time) {
                            let x = max(0, position(mark.span.lowerBound, w, view))
                            let end = min(w, position(mark.span.upperBound, w, view))
                            let lit = highlighted == mark.group
                            let rect = CGRect(x: x, y: 4, width: max(2, end - x), height: size.height - 8)
                            context.fill(Path(roundedRect: rect, cornerRadius: 5), with: .color(lane.tint.opacity(lit ? 0.65 : 0.24)))
                            let tick = CGRect(x: position(mark.time, w, view) - 1, y: 2, width: 2, height: size.height - 4)
                            context.fill(Path(tick), with: .color(lit ? .white : lane.tint))
                        }
                    }.allowsHitTesting(false)
                    ForEach(clusters.indices, id: \.self) { i in
                        let group = clusters[i]
                        let mark = group[0]
                        let x = mark.center(in: view, width: w, spacing: spacing)
                        let next = i + 1 < clusters.count
                            ? clusters[i+1][0].center(in: view, width: w, spacing: spacing) : w
                        marker(group, first: mark, room: next - x, highlighted: highlighted)
                            .position(x: x, y: rowHeight / 2)
                    }
                    playhead(view, width: w)
                }
                .clipped()
                .simultaneousGesture(scrub(view, w))
                .simultaneousGesture(MagnifyGesture().onChanged { g in
                    if baseZoom == nil { baseZoom = zoom }
                    changeZoom((baseZoom ?? 1) * Double(g.magnification))
                }.onEnded { _ in baseZoom = nil })
            }
        }.frame(height: rowHeight).overlay(alignment: .top) { Divider() }
    }

    private func title(_ mark: FilmActionMark) -> String {
        let who = mark.players.map(data.shortName).joined(separator: ", ")
        let act = mark.lane.title + (mark.value.map { " +\($0)" } ?? "")
        return [FilmStudy.label(mark.time), who, act, mark.detail].filter { !$0.isEmpty }.joined(separator: " · ")
    }

    @ViewBuilder
    private func marker(_ group: [FilmActionMark], first mark: FilmActionMark, room: CGFloat, highlighted: String?) -> some View {
        let tint = mark.lane.tint
        let hit: CGFloat = FilmDeskPlatform.touch ? 36 : 26
        let lit = group.contains { $0.group == highlighted }
        if group.count > 1 {
            Menu {
                ForEach(group) { item in Button(title(item)) { visit(item) } }
            } label: {
                Text("\(group.count)").font(.caption.bold()).foregroundStyle(.black)
                    .frame(width: 22, height: 22).background(tint, in: Circle())
                    .overlay(Circle().strokeBorder(.white, lineWidth: lit ? 2 : 0))
            }.menuStyle(.borderlessButton).menuIndicator(.hidden)
                .frame(width: hit, height: hit).help(group.map(title).joined(separator: "\n"))
        } else {
            let person = people.first { $0.id == mark.players.first }
            Group {
                if let person {
                    face(person, diameter: hit - 4, tint: tint)
                } else {
                    Image(systemName: "scissors").font(.caption).foregroundStyle(tint)
                }
            }
            .frame(width: hit, height: hit)
            .overlay(Circle().strokeBorder(.white, lineWidth: lit ? 2 : 0))
            .overlay(alignment: .trailing) {
                if room > hit + 18 {
                    let points = mark.value.map { "+\($0)" } ?? ""
                    let text = room > 108 ? [person?.name ?? mark.detail, points].joined(separator: " ") : points
                    Text(text).font(.caption2.bold()).lineLimit(1)
                        .frame(width: max(0, room - hit - 6), alignment: .leading)
                        .offset(x: room - hit - 3).allowsHitTesting(false)
                }
            }
            .contentShape(Rectangle())
            .onHover { inside in
                if inside { hovered = mark.id } else if hovered == mark.id { hovered = nil }
            }
            .onTapGesture(count: 2) { visit(mark, play: true) }
            .onTapGesture { visit(mark) }
            .contextMenu { options(mark) }
            .help(title(mark)).accessibilityLabel(title(mark))
            .accessibilityAddTraits(.isButton).accessibilityAction { visit(mark) }
        }
    }

    private func visit(_ item: FilmActionMark, play: Bool = false) {
        chosen = item.id
        seek(item.span.lowerBound, play ? item.span.upperBound : nil)
    }

    @ViewBuilder
    private func options(_ item: FilmActionMark) -> some View {
        Button(tr("Play action", "播放回合")) { visit(item, play: true) }
        Button(tr("Jump to exact time", "定位时刻")) { chosen = item.id; seek(item.time, nil) }
        Divider()
        if let correct, let statID = item.statID, let game = games.first, game.status != .completed,
           let stat = game.events?.first(where: { $0.basketId == statID }),
           !(stat.kind == .turnover && stat.counterpartId != nil) {
            Button(tr("Correct stat…", "更正数据…")) {
                seek(item.time, nil)
                correct(item)
            }
        }
        Button(item.cutID == nil ? tr("Cut clip…", "剪片段…") : tr("Edit clip…", "编辑片段…")) { perform(.edit, item) }
        if item.lane != .reviews {
            Button(tr("Coaching review…", "教练复盘…")) { perform(.review, item) }
        }
        if !scoring, item.cutID != nil {
            if item.lane != .reviews {
                Menu(tr("Add to reel", "加入集锦")) {
                    Button(tr("New reel", "新建集锦")) { perform(.add(nil), item) }
                    ForEach(data.studyReels.sorted { $0.createdAt > $1.createdAt }.prefix(8)) { reel in
                        Button(reel.title) { perform(.add(reel.id), item) }
                    }
                }
            }
            Button(tr("Remove clip…", "移除片段…"), role: .destructive) { perform(.remove, item) }
        }
    }
}

struct ScoringTracks: View {
    let film: StudyFilm
    let game: SessionGame
    let playback: ClipPlayback
    @Binding var draft: ScoreClipDraft
    let height: CGFloat
    let correct: (FilmActionMark) -> Void
    let open: (FilmWindowTarget) -> Void

    var body: some View {
        FilmTracks(film: film, games: [game], playback: playback, scoring: true,
                   suspended: !draft.range.isEmpty, availableHeight: height, seek: { start, end in
            playback.jump(to: start)
            draft.previewEnd = end
            if end != nil { playback.play() }
        }, correct: correct, perform: { action, mark in
            playback.jump(to: mark.span.lowerBound)
            draft.previewEnd = nil
            if case .edit = action, let id = mark.cutID {
                open(FilmWindowTarget(film: film.id, cut: id))
                return
            }
            draft = ScoreClipDraft()
            draft.range.sweep(from: mark.span.lowerBound, to: mark.span.upperBound)
            draft.player = mark.players.first
            if case .review = action { draft.kind = .observation }
        }) { EmptyView() }
    }
}
