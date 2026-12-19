import SwiftUI

// THE FILM DESK'S MARKING UP (Direction B step 6 — sheets B7, B8, L2, L3).
// Paused, a TOOL RAIL on the right: Arrow A · Circle C · Pen P · Text T ·
// Spotlight S, then the ink; Esc puts the tool down, play takes it away. There
// is no Select tool: without one a click on a mark selects it, a drag moves it,
// a click elsewhere plays. PAUSE AND DRAW MAKES THE STOP: a mark drawn on a
// moving frame first makes a 2 s stop there (FilmDeskReelRules.placing); F
// makes an empty one. Line and Zoom In Here are in the picture's right-click
// menu. The CARDS: a mark (what an arrow means 1–4, colour, Shows: On the
// freeze | Over the play, text typed in place, from / to), a stop (hold 0.5–10
// s, its marks in order, draw-on, name a moment, delete), a moment (a flag
// over the strip; M names one: name, note, Go to). Same data as the old
// editor's, so a reel marked up in either opens and exports the same.

extension FilmDeskReel {
    var selectedDrawingId: UUID? {
        if case .drawing(let id) = selection { return id }
        return nil
    }

    /// A stop, a mark or a moment selected — outlined on the strip.
    var selectedOtherId: UUID? {
        switch selection {
        case .freeze(let id), .drawing(let id), .moment(let id): return id
        default: return nil
        }
    }

    // MARK: - Drawing

    func drawingInput(_ reel: StudyReel, _ timeline: ReelTimeline, items: [(drawing: ReelDrawing, progress: Double)]) -> some View {
        ReelDrawingInput(tool: tool ?? .select, color: inkColor, arrow: arrowKind,
                         onDraw: { d in place(d, reel: reel, timeline: timeline) },
                         onSelect: { p in
                             if let hit = Reels.hit(p, in: items) {
                                 commitName()
                                 selection = .drawing(hit.id)
                                 inkColor = hit.color
                                 if let a = hit.arrow { arrowKind = a }
                             } else if tool == nil {
                                 // A click on empty picture plays (the iPad: shows or hides the controls).
                                 if FilmDeskPlatform.touch { chrome.toggle() } else { playback.toggle(); chrome.poke() }
                             }
                             focused = true
                         },
                         onMove: { p, dx, dy, done in moveDrawing(from: p, dx: dx, dy: dy, done: done, items: items) })
    }

    func place(_ drawing: ReelDrawing, reel: StudyReel, timeline: ReelTimeline) {
        if tool == .follow, drawing.kind == .spotlight {
            follow(drawing, reel: reel, timeline: timeline)
            return
        }
        let result = FilmDeskReelRules.placing(drawing, at: playback.time, in: reel, timeline: timeline)
        guard result.reel != reel else { return }
        edit { $0 = result.reel }
        // A new stop: hold the picture on it, its marks shown whole.
        if result.made, let id = result.freeze, let range = ReelTimeline(result.reel).range(ofFreeze: id) {
            playback.seek(to: range.lowerBound + 0.01)
        }
        commitName()
        selection = .drawing(drawing.id)
        if drawing.kind == .text {
            markText = drawing.text ?? ""
            DispatchQueue.main.async { wordsFocused = true }
        }
    }

    /// FOLLOW: the box drawn round an athlete becomes a spotlight that moves
    /// with them (ReelTracker) from the playhead to the end of the clip.
    func follow(_ drawing: ReelDrawing, reel: StudyReel, timeline: ReelTimeline) {
        guard following == nil, drawing.box.width > 0.01, drawing.box.height > 0.01 else { return }
        let start = playback.time
        let index = timeline.clipRanges.firstIndex { start >= $0.lowerBound && start < $0.upperBound }
        let until = index.map { timeline.clipRanges[$0].upperBound } ?? timeline.duration
        following = 0
        followNote = nil
        Task { @MainActor in
            let path = await ReelTracker.follow(reel, box: drawing.box, from: start, until: until) { following = $0 }
            following = nil
            guard path.count > 1, let last = path.last else {
                followNote = tr("Couldn't follow — draw a tighter box round the athlete", "无法跟随——把框画得更贴近球员再试")
                Task { try? await Task.sleep(for: .seconds(3)); followNote = nil }
                return
            }
            var mark = drawing
            mark.track = path
            mark.start = start
            mark.end = last.t
            edit { $0.drawings.append(mark) }
            commitName()
            selection = .drawing(mark.id)
            tool = nil
            playback.seek(to: start)
        }
    }

    /// "Following… 40 %" while the tracker runs, or why it could not.
    @ViewBuilder
    var followBadge: some View {
        if let following {
            HStack(spacing: 8) {
                ProgressView().controlSize(.small).tint(.white)
                Text(tr("Following the athlete… \(Int(following * 100))%", "正在跟随球员… \(Int(following * 100))%"))
            }
            .font(.system(size: 13, weight: .semibold)).foregroundStyle(.white)
            .padding(.horizontal, 14).padding(.vertical, 8)
            .filmDeskGlass(Capsule())
            .padding(.top, 70)
            .accessibilityIdentifier("filmDesk.follow.progress")
        } else if let followNote {
            Text(followNote)
                .font(.system(size: 13, weight: .semibold)).foregroundStyle(.white)
                .padding(.horizontal, 14).padding(.vertical, 8)
                .filmDeskGlass(Capsule())
                .padding(.top, 70)
        } else if tool == .follow {
            Text(tr("Draw a box round the athlete to follow", "框住要跟随的球员"))
                .font(.system(size: 13, weight: .semibold)).foregroundStyle(.white)
                .padding(.horizontal, 14).padding(.vertical, 8)
                .filmDeskGlass(Capsule())
                .padding(.top, 70)
        }
    }

    func moveDrawing(from p: ReelPoint, dx: Double, dy: Double, done: Bool, items: [(drawing: ReelDrawing, progress: Double)]) {
        if moveOrigin == nil {
            // Off every mark, with no drawing tool in hand, the drag scrubs
            // the reel (19 Dec 2026, DragScrub); a mark under the finger
            // still moves.
            if scrubFrom != nil || ((tool == nil || tool == .select) && Reels.hit(p, in: items) == nil) {
                scrubDrag(dx: dx, done: done)
                return
            }
            guard let hit = Reels.hit(p, in: items) else { return }
            moveOrigin = hit
            selection = .drawing(hit.id)
        }
        guard let origin = moveOrigin else { return }
        if done {
            let moved = Reels.moved(origin, dx: dx, dy: dy)
            edit { $0 = Reels.changingDrawing(origin.id, in: $0) { $0.points = moved.points } }
            moveOrigin = nil
        }
    }

    /// A drag across the paused picture: `dx` is the share of its width moved.
    func scrubDrag(dx: Double, done: Bool) {
        if scrubFrom == nil {
            scrubFrom = playback.time
            playback.pause()
            chrome.poke()
        }
        playback.seek(to: ClipPlayback.dragged(from: scrubFrom ?? 0, translation: CGFloat(dx), width: 1,
                                               duration: playback.duration))
        if done { scrubFrom = nil }
    }

    /// F: an empty stop at the playhead (it shows the F it always promised).
    func freezeHere(_ reel: StudyReel, _ timeline: ReelTimeline) {
        playback.pause()
        guard let index = timeline.clipIndex(at: playback.time),
              let at = timeline.filmTime(at: playback.time, in: reel) else { return }
        let id = reel.clips[index].id
        var made: UUID?
        edit { r in
            let result = Reels.addingFreeze(at: at, toClip: id, in: r)
            r = result.0
            made = result.1
        }
        if let made {
            commitName()
            selection = .freeze(made)
            if let range = ReelTimeline(data.studyReel(reelId) ?? reel).range(ofFreeze: made) {
                playback.seek(to: range.lowerBound + 0.01)
            }
        }
    }

    /// M: a moment at the playhead, its name typed on its card.
    func addMoment() {
        playback.pause()
        let moment = ReelMoment(name: tr("Moment", "标记"), time: playback.time)
        edit { $0.moments.append(moment) }
        commitName()
        selection = .moment(moment.id)
        DispatchQueue.main.async { wordsFocused = true }
    }

    func setArrow(_ kind: ReelArrowKind, on id: UUID) {
        arrowKind = kind
        edit { $0 = Reels.changingDrawing(id, in: $0) { $0.arrow = kind } }
    }

    /// ⌫: what is selected goes (the clip's gap closes; a stop takes its
    /// marks with it). ⌘Z brings it back.
    func deleteSelection() {
        switch selection {
        case .clip: deleteSelected()
        case .freeze(let id): edit { $0 = Reels.removingFreeze(id, from: $0) }
        case .drawing(let id): edit { $0 = Reels.removingDrawing(id, from: $0) }
        case .moment(let id): edit { $0.moments.removeAll { $0.id == id } }
        case .voice: data.setReelVoice(reelId, audio: nil, start: 0, length: 0)
        default: return
        }
        selection = .none
        focused = true
    }

    /// Leaving a text mark with no words takes it away; a moment's and a
    /// mark's typed words are kept.
    func selectionChanged(from old: ReelSelection, to new: ReelSelection) {
        if case .drawing(let id) = old {
            commitWords(id)
            if let reel, let d = Reels.drawing(id, in: reel), d.kind == .text, (d.text ?? "").trimmingCharacters(in: .whitespaces).isEmpty {
                data.setReel(reelId) { $0 = Reels.removingDrawing(id, from: $0) }
            }
        }
        if case .moment(let id) = old { commitMoment(id) }
        switch new {
        case .drawing(let id): markText = reel.flatMap { Reels.drawing(id, in: $0)?.text } ?? ""
        case .moment(let id):
            let m = reel?.moments.first { $0.id == id }
            momentName = m?.name ?? ""
            momentNote = m?.note ?? ""
        default: break
        }
    }

    func commitWords(_ id: UUID) {
        guard let reel, let d = Reels.drawing(id, in: reel), d.kind == .text else { return }
        let words = markText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard words != (d.text ?? "") else { return }
        edit { $0 = Reels.changingDrawing(id, in: $0) { $0.text = words } }
    }

    func commitMoment(_ id: UUID) {
        guard let reel, let m = reel.moments.first(where: { $0.id == id }) else { return }
        let name = momentName.trimmingCharacters(in: .whitespacesAndNewlines)
        let note = momentNote.trimmingCharacters(in: .whitespacesAndNewlines)
        guard name != m.name || note != (m.note ?? "") else { return }
        edit { r in
            if let i = r.moments.firstIndex(where: { $0.id == id }) {
                r.moments[i].name = name.isEmpty ? m.name : name
                r.moments[i].note = note.isEmpty ? nil : note
            }
        }
    }

    // MARK: - The rail and the menu

    var toolRail: some View {
        VStack(spacing: 6) {
            ForEach([ReelDrawTool.arrow, .circle, .pen, .text, .spotlight, .follow], id: \.self) { t in
                let on = tool == t
                Button { tool = on ? nil : t; focused = true } label: {
                    Image(systemName: t.symbol)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(on ? Color.white : .white.opacity(0.85))
                        .frame(width: 38, height: 38)
                        .background(on ? FilmDeskInk.act : .clear, in: RoundedRectangle(cornerRadius: 10))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(railHelp(t))
                .accessibilityLabel(railHelp(t))
                .accessibilityAddTraits(on ? .isSelected : [])
                .accessibilityIdentifier("filmDesk.tool.\(t.rawValue)")
            }
            Rectangle().fill(Color.white.opacity(0.16)).frame(width: 24, height: 1).padding(.vertical, 2)
            ForEach(ReelColors.all, id: \.self) { hex in
                let on = inkColor == hex
                Button {
                    inkColor = hex
                    if let id = selectedDrawingId { edit { $0 = Reels.changingDrawing(id, in: $0) { $0.color = hex } } }
                } label: {
                    Circle().fill(Color(hex: hex))
                        .frame(width: 18, height: 18)
                        .overlay(Circle().strokeBorder(Color.white, lineWidth: on ? 2 : 0).padding(-3))
                        .frame(width: 38, height: 26)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(ReelColorNames.name(hex))
                .accessibilityIdentifier("filmDesk.ink")
            }
        }
        .padding(7)
        .frame(width: 52)
        .filmDeskGlass(RoundedRectangle(cornerRadius: 16))
        .environment(\.colorScheme, .dark)
        .accessibilityIdentifier("filmDesk.toolRail")
    }

    private func railHelp(_ t: ReelDrawTool) -> String {
        switch t {
        case .arrow: tr("Arrow  A", "箭头  A")
        case .circle: tr("Circle  C", "圆圈  C")
        case .pen: tr("Pen  P", "画笔  P")
        case .text: tr("Text  T", "文字  T")
        case .spotlight: tr("Spotlight  S", "聚光  S")
        case .follow: tr("Follow an athlete — box them, they're tracked to the end of the clip", "跟随球员——框住他，一直跟到片段结束")
        default: ""
        }
    }

    @ViewBuilder
    func pictureMenu(_ reel: StudyReel, _ timeline: ReelTimeline) -> some View {
        if !reel.clips.isEmpty {
            Button(tr("Arrow  A", "箭头  A")) { playback.pause(); tool = .arrow }
            Button(tr("Circle  C", "圆圈  C")) { playback.pause(); tool = .circle }
            Button(tr("Pen  P", "画笔  P")) { playback.pause(); tool = .pen }
            Button(tr("Text  T", "文字  T")) { playback.pause(); tool = .text }
            Button(tr("Spotlight  S", "聚光  S")) { playback.pause(); tool = .spotlight }
            Button(tr("Follow an Athlete", "跟随球员")) { playback.pause(); tool = .follow }
            Button(tr("Line", "直线")) { playback.pause(); tool = .line }
            Button(tr("Zoom In Here", "在这里放大")) { playback.pause(); tool = .zoom }
            Divider()
            Button(tr("Freeze Here  F", "在这里定格  F")) { freezeHere(reel, timeline) }
            Button(tr("Name This Moment…  M", "标记这一刻…  M")) { addMoment() }
            Button(tr("Split Here  ⌘B", "在这里分割  ⌘B")) { split(reel, timeline) }
            if let under = FilmDeskReelRules.filmUnder(playback.time, in: reel, timeline: timeline), let show = showFilm {
                Divider()
                Button(tr("Cut a New Clip from This Film…", "从这段录像剪新片段…")) { commitName(); playback.pause(); show(under.film, under.at, nil) }
            }
        }
    }

    // MARK: - Cards

    @ViewBuilder
    func markupCard(_ reel: StudyReel, _ timeline: ReelTimeline) -> some View {
        switch selection {
        case .drawing(let id):
            if let d = Reels.drawing(id, in: reel) { markCard(d, reel: reel, timeline: timeline) }
        case .freeze(let id):
            if let f = Reels.freeze(id, in: reel) { freezeCard(f, reel: reel, timeline: timeline) }
        case .moment(let id):
            if let m = reel.moments.first(where: { $0.id == id }) { momentCard(m) }
        case .voice:
            if let v = reel.voice { voiceCard(v, reel: reel) }
        default:
            EmptyView()
        }
    }

    private func markCard(_ d: ReelDrawing, reel: StudyReel, timeline: ReelTimeline) -> some View {
        let place = Reels.place(ofDrawing: d.id, in: reel)
        let timed = place == .timed
        return FilmDeskCard(kicker: FilmDeskReelRules.title(of: d, chinese: zh)) {
            if d.kind == .text {
                TextField(tr("What it says", "写什么"), text: $markText)
                    .textFieldStyle(.plain)
                    .font(.system(size: 17, weight: .semibold))
                    .focused($wordsFocused)
                    .onSubmit { commitWords(d.id); wordsFocused = false; focused = true }
                    .onKeyPress(.escape) { commitWords(d.id); wordsFocused = false; focused = true; return .handled }
                    .padding(.horizontal, 10).frame(height: 34)
                    .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 8))
                    .accessibilityIdentifier("filmDesk.mark.words")
            }
            if d.kind == .arrow {
                segments(ReelArrowKind.allCases.enumerated().map { i, k in (k.title(chinese: zh), "\(i + 1)", d.arrow == k) },
                         id: "filmDesk.mark.meaning") { i in setArrow(ReelArrowKind.allCases[i], on: d.id) }
            }
            VStack(alignment: .leading, spacing: 6) {
                Text(tr("Colour", "颜色")).font(.system(size: 12)).foregroundStyle(.white.opacity(0.55))
                HStack(spacing: 8) {
                    ForEach(ReelColors.all, id: \.self) { hex in
                        Button { inkColor = hex; edit { $0 = Reels.changingDrawing(d.id, in: $0) { $0.color = hex } } } label: {
                            Circle().fill(Color(hex: hex)).frame(width: 20, height: 20)
                                .overlay(Circle().strokeBorder(Color.white, lineWidth: d.color == hex ? 2 : 0).padding(-3))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(ReelColorNames.name(hex))
                        .accessibilityIdentifier("filmDesk.mark.colour")
                    }
                }
            }
            if d.kind != .zoom {
                VStack(alignment: .leading, spacing: 6) {
                    Text(tr("Shows", "显示")).font(.system(size: 12)).foregroundStyle(.white.opacity(0.55))
                    segments([(tr("On the freeze", "定格上"), "", !timed), (tr("Over the play", "播放时"), "", timed)],
                             id: "filmDesk.mark.shows") { i in
                        if let next = FilmDeskReelRules.showing(d.id, overThePlay: i == 1, at: playback.time, in: reel) {
                            edit { $0 = next }
                        }
                    }
                }
            }
            if timed, let s = d.start, let e = d.end {
                HStack(spacing: 6) {
                    Text(tr("From \(FilmStudy.label(s)) to \(FilmStudy.label(e))", "从 \(FilmStudy.label(s)) 到 \(FilmStudy.label(e))"))
                        .font(.system(size: 12).monospacedDigit()).foregroundStyle(.white.opacity(0.7))
                    Spacer()
                    cardButton(tr("Start here", "从这里开始"), id: "filmDesk.mark.startHere") {
                        let t = min(playback.time, e - 0.1)
                        edit { $0 = Reels.changingDrawing(d.id, in: $0) { $0.start = max(0, t) } }
                    }
                    cardButton(tr("End here", "到这里结束"), id: "filmDesk.mark.endHere") {
                        let t = max(playback.time, s + 0.1)
                        edit { $0 = Reels.changingDrawing(d.id, in: $0) { $0.end = min(timeline.duration, t) } }
                    }
                }
            }
            HStack {
                Text(FilmDeskPlatform.touch ? tr("Drag to move", "拖动移动") : tr("Drag to move · ⌫ deletes", "拖动移动 · ⌫ 删除")).font(.system(size: 11)).foregroundStyle(.white.opacity(0.45))
                Spacer()
                binButton(tr("Delete this mark", "删除这个标注")) { deleteSelection() }
            }
        }
        .accessibilityIdentifier("filmDesk.card.mark")
    }

    private func freezeCard(_ f: ReelFreeze, reel: StudyReel, timeline: ReelTimeline) -> some View {
        FilmDeskCard(kicker: tr("Freeze at \(FilmStudy.label(f.at))", "定格于 \(FilmStudy.label(f.at))")) {
            HStack {
                Text(tr("Hold the picture for", "画面停留")).font(.system(size: 13))
                Spacer()
                stepButton("minus", id: "filmDesk.freeze.shorter") { setHold(f.id, f.hold - 0.5) }
                Text(String(format: zh ? "%.1f 秒" : "%.1f s", f.hold))
                    .font(.system(size: 15, weight: .semibold).monospacedDigit())
                    .frame(minWidth: 52)
                    .accessibilityIdentifier("filmDesk.freeze.hold")
                stepButton("plus", id: "filmDesk.freeze.longer") { setHold(f.id, f.hold + 0.5) }
            }
            if !f.drawings.isEmpty {
                VStack(spacing: 2) {
                    ForEach(Array(f.drawings.enumerated()), id: \.element.id) { i, d in
                        HStack(spacing: 8) {
                            Circle().fill(Color(hex: d.color)).frame(width: 8, height: 8)
                            Button { selection = .drawing(d.id) } label: {
                                Text(FilmDeskReelRules.title(of: d, chinese: zh)).font(.system(size: 13, weight: .semibold))
                            }
                            .buttonStyle(.plain)
                            Text(i == 0 ? tr("draws first", "先出现") : tr("then", "然后")).font(.system(size: 11)).foregroundStyle(.white.opacity(0.5))
                            Spacer()
                            stepButton("chevron.up", id: "filmDesk.freeze.earlier") { edit { $0 = Reels.movingDrawing(d.id, by: -1, in: $0) } }
                                .disabled(i == 0).opacity(i == 0 ? 0.35 : 1)
                            stepButton("chevron.down", id: "filmDesk.freeze.later") { edit { $0 = Reels.movingDrawing(d.id, by: 1, in: $0) } }
                                .disabled(i == f.drawings.count - 1).opacity(i == f.drawings.count - 1 ? 0.35 : 1)
                        }
                        .frame(height: FilmDeskMetrics.control)
                        .accessibilityIdentifier("filmDesk.freeze.mark")
                    }
                }
            } else {
                Text(tr("Pick a tool on the right and draw on the picture.", "在右侧选一个工具，在画面上画。"))
                    .font(.system(size: 12)).foregroundStyle(.white.opacity(0.55))
            }
            Button { edit { $0 = Reels.changingFreeze(f.id, in: $0) { $0.drawsOn.toggle() } } } label: {
                HStack {
                    Image(systemName: f.drawsOn ? "checkmark.circle.fill" : "circle")
                        .foregroundStyle(f.drawsOn ? FilmDeskInk.here : .white.opacity(0.5))
                    Text(tr("Arrows draw themselves on", "箭头逐渐画出")).font(.system(size: 13))
                    Spacer()
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("filmDesk.freeze.drawsOn")
            HStack {
                cardButton(tr("Name this moment  M", "标记这一刻  M"), id: "filmDesk.freeze.moment") { addMoment() }
                Spacer()
                binButton(tr("Delete this stop", "删除这个定格")) { deleteSelection() }
            }
        }
        .accessibilityIdentifier("filmDesk.card.freeze")
    }

    private func momentCard(_ m: ReelMoment) -> some View {
        FilmDeskCard(kicker: tr("Moment at \(FilmStudy.label(m.time))", "标记于 \(FilmStudy.label(m.time))")) {
            TextField(tr("Name", "名称"), text: $momentName)
                .textFieldStyle(.plain)
                .font(.system(size: 17, weight: .semibold))
                .focused($wordsFocused)
                .onSubmit { commitMoment(m.id); wordsFocused = false; focused = true }
                .onKeyPress(.escape) { commitMoment(m.id); wordsFocused = false; focused = true; return .handled }
                .padding(.horizontal, 10).frame(height: 34)
                .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 8))
                .accessibilityIdentifier("filmDesk.moment.name")
            TextField(tr("What to look for", "看什么"), text: $momentNote, axis: .vertical)
                .textFieldStyle(.plain)
                .font(.system(size: 13))
                .lineLimit(1...4)
                .onSubmit { commitMoment(m.id) }
                .padding(8)
                .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 8))
                .accessibilityIdentifier("filmDesk.moment.note")
            HStack {
                cardButton(tr("Go to  ↩", "跳到这里  ↩"), id: "filmDesk.moment.go") {
                    commitMoment(m.id); playback.pause(); playback.seek(to: m.time); focused = true
                }
                Spacer()
                binButton(tr("Delete this moment", "删除这个标记")) { deleteSelection() }
            }
        }
        .accessibilityIdentifier("filmDesk.card.moment")
    }

    private func setHold(_ id: UUID, _ value: Double) {
        let hold = FilmDeskReelRules.hold(value)
        edit { $0 = Reels.changingFreeze(id, in: $0) { $0.hold = hold } }
    }

    // MARK: - Small parts

    private func segments(_ items: [(String, String, Bool)], id: String, pick: @escaping (Int) -> Void) -> some View {
        HStack(spacing: 4) {
            ForEach(Array(items.enumerated()), id: \.offset) { i, item in
                Button { pick(i) } label: {
                    HStack(spacing: 4) {
                        Text(item.0)
                        if !item.1.isEmpty, !FilmDeskPlatform.touch { Text(item.1).foregroundStyle(item.2 ? Color.black.opacity(0.45) : .white.opacity(0.4)) }
                    }
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(item.2 ? Color.black : .white)
                    .frame(maxWidth: .infinity).frame(height: FilmDeskMetrics.control)
                    .background(item.2 ? FilmDeskInk.here : Color.white.opacity(0.08), in: Capsule())
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(item.2 ? .isSelected : [])
                .accessibilityIdentifier(id)
            }
        }
    }

    private func cardButton(_ title: String, id: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).font(.system(size: 12, weight: .semibold)).foregroundStyle(.white)
                .padding(.horizontal, 12).frame(height: FilmDeskMetrics.control)
                .background(Color.white.opacity(0.1), in: Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(id)
    }

    private func stepButton(_ symbol: String, id: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 11, weight: .bold)).foregroundStyle(.white)
                .frame(width: 26, height: 26)
                .background(Color.white.opacity(0.1), in: Circle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(id)
    }

    private func binButton(_ label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: "trash").font(.system(size: 12, weight: .semibold)).foregroundStyle(FilmDeskInk.stop)
                .frame(width: 28, height: 28)
                .background(Color.white.opacity(0.08), in: Circle())
        }
        .buttonStyle(.plain)
        .help(label)
        .accessibilityLabel(label)
        .accessibilityIdentifier("filmDesk.card.delete")
    }
}

// MARK: - The voice-over (step 7; sheets B9, B11)

/// The picture's right-click menu (the Mac); none by touch.
struct PictureMenu<Items: View>: ViewModifier {
    let on: Bool
    @ViewBuilder var items: () -> Items
    func body(content: Content) -> some View {
        if on { content.contextMenu { items() } } else { content }
    }
}

/// While recording everything but Stop dims and stands still.
struct RecordingDim: ViewModifier {
    let on: Bool
    func body(content: Content) -> some View {
        content.opacity(on ? 0.45 : 1).allowsHitTesting(!on)
    }
}

extension FilmDeskReel {
    /// The mic (R): records from the playhead while the reel plays muted. A
    /// reel has one voice-over; recording again replaces it and asks first.
    func record(_ reel: StudyReel) {
        if reel.voice != nil { confirmRerecord = true } else { startRecording(reel) }
    }

    func startRecording(_ reel: StudyReel) {
        tool = nil
        Task {
            guard await recorder.permitted() else { micRefused = true; return }
            micRefused = false
            playback.pause()
            if playback.time >= playback.duration - 0.2 { playback.seek(to: 0) }
            // The film's own sound off while recording, so it is not recorded twice.
            playback.setMuted(true)
            if recorder.start(at: playback.time) { playback.play() } else { playback.setMuted(false) }
        }
    }

    func stopRecording() {
        playback.pause()
        playback.setMuted(false)
        if let made = recorder.stop() {
            data.setReelVoice(reelId, audio: made.data, start: recorder.started, length: made.length)
            selection = .voice
        }
        focused = true
    }

    var recordingLine: some View {
        HStack(spacing: 8) {
            Circle().fill(FilmDeskInk.stop).frame(width: 8, height: 8)
                .opacity(0.6 + Double(recorder.level) * 0.4)
            Text(tr("Recording from \(FilmStudy.label(recorder.started)) · the reel plays muted",
                    "从 \(FilmStudy.label(recorder.started)) 开始录音 · 剪辑静音播放"))
            Text(FilmStudy.label(max(0, playback.time - recorder.started)) + " / " + FilmStudy.label(Reels.longestVoice))
                .monospacedDigit().foregroundStyle(.white.opacity(0.6))
        }
        .font(.system(size: 12, weight: .semibold))
        .foregroundStyle(.white)
        .padding(.horizontal, 14).frame(height: 30)
        .filmDeskGlass(Capsule())
        .accessibilityIdentifier("filmDesk.reel.recordingLine")
    }

    /// The Mac refused the microphone: said in the dock until fixed or dismissed.
    var micMessage: some View {
        HStack(spacing: 10) {
            Image(systemName: "mic.slash.fill").foregroundStyle(FilmDeskInk.stop)
            Text(tr("Microphone needed", "需要麦克风")).font(.system(size: 13, weight: .semibold))
            Button(tr("Open Settings", "打开设置")) {
                FilmDeskPlatform.openMicrophoneSettings()
            }
            .buttonStyle(.plain)
            .font(.system(size: 12, weight: .semibold))
            .padding(.horizontal, 10).frame(height: 24)
            .background(Color.white.opacity(0.12), in: Capsule())
            Button { micRefused = false } label: { Image(systemName: "xmark").font(.system(size: 10, weight: .bold)) }
                .buttonStyle(.plain)
                .accessibilityLabel(tr("Dismiss", "关闭"))
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 14).frame(height: 34)
        .filmDeskGlass(Capsule())
        .accessibilityIdentifier("filmDesk.reel.micRefused")
    }

    func voiceCard(_ voice: ReelVoice, reel: StudyReel) -> some View {
        FilmDeskCard(kicker: tr("Voice-over", "旁白"), trailing: String(format: zh ? "%.1f 秒" : "%.1f s", voice.length)) {
            Text(tr("\(FilmStudy.label(voice.start)) to \(FilmStudy.label(voice.start + voice.length))",
                    "\(FilmStudy.label(voice.start)) 到 \(FilmStudy.label(voice.start + voice.length))"))
                .font(.system(size: 13).monospacedDigit()).foregroundStyle(.white.opacity(0.75))
            HStack {
                Button { playback.seek(to: voice.start); record(reel) } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "mic.fill").foregroundStyle(FilmDeskInk.stop)
                        Text(tr("Record again", "重新录制"))
                        if !FilmDeskPlatform.touch { Text("R").foregroundStyle(.white.opacity(0.45)) }
                    }
                    .font(.system(size: 12, weight: .semibold)).foregroundStyle(.white)
                    .padding(.horizontal, 12).frame(height: FilmDeskMetrics.control)
                    .background(Color.white.opacity(0.1), in: Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("filmDesk.voice.again")
                Spacer()
                Button {
                    data.setReelVoice(reelId, audio: nil, start: 0, length: 0)
                    selection = .none
                } label: {
                    Image(systemName: "trash").font(.system(size: 12, weight: .semibold)).foregroundStyle(FilmDeskInk.stop)
                        .frame(width: 28, height: 28)
                        .background(Color.white.opacity(0.08), in: Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(tr("Delete the voice-over", "删除旁白"))
                .accessibilityIdentifier("filmDesk.voice.delete")
            }
        }
        .accessibilityIdentifier("filmDesk.card.voice")
    }
}
