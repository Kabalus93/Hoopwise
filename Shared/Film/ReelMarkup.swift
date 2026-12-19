import SwiftUI
import AVFoundation

// MARKING UP A REEL (Film Study step 3 — 10 Dec 2026, the agreed board).
// Pause, and a tool strip floats over the picture: select, pen, arrow, line,
// circle, spotlight, text, zoom, the colour, Done — hidden while the reel
// plays. A mark made while the picture is held by a FREEZE STOP joins that
// stop (its drawings appear one after another, "draws first", "then");
// made over moving film it shows for two seconds from the playhead, a bar on
// the Draw track whose place can be dragged. An arrow means Cut, Pass,
// Dribble or Screen — the play editor's lines. Voice-over: Voice records the
// coach over the reel from the playhead; recording again replaces it.

private var isChinese: Bool { LocalizationManager.shared.currentLanguage == .chinese }

enum ReelDrawTool: String, CaseIterable, Identifiable {
    case select, pen, arrow, line, circle, spotlight, follow, text, zoom
    var id: String { rawValue }

    var symbol: String {
        switch self {
        case .select: return "cursorarrow"
        case .pen: return "scribble"
        case .arrow: return "arrow.up.right"
        case .line: return "line.diagonal"
        case .circle: return "circle"
        case .spotlight: return "light.max"
        case .follow: return "figure.run.circle"
        case .text: return "textformat"
        case .zoom: return "plus.magnifyingglass"
        }
    }

    var title: String {
        switch self {
        case .select: return isChinese ? "选择" : "Select"
        case .pen: return isChinese ? "画笔" : "Pen"
        case .arrow: return isChinese ? "箭头" : "Arrow"
        case .line: return isChinese ? "直线" : "Line"
        case .circle: return isChinese ? "圆圈" : "Circle"
        case .spotlight: return isChinese ? "聚光" : "Spotlight"
        case .follow: return isChinese ? "跟随球员" : "Follow"
        case .text: return isChinese ? "文字" : "Text"
        case .zoom: return isChinese ? "放大" : "Zoom"
        }
    }

    var kind: ReelDrawing.Kind? {
        switch self {
        case .select: return nil
        case .pen: return .pen
        case .arrow: return .arrow
        case .line: return .line
        case .circle: return .circle
        case .spotlight, .follow: return .spotlight
        case .text: return .text
        case .zoom: return .zoom
        }
    }
}

// MARK: - Editing drawings wherever they are

/// Where a drawing lives.
enum ReelDrawingPlace: Equatable {
    case timed
    case freeze(UUID)
}

extension Reels {
    static func place(ofDrawing id: UUID, in reel: StudyReel) -> ReelDrawingPlace? {
        if reel.drawings.contains(where: { $0.id == id }) { return .timed }
        for clip in reel.clips {
            for freeze in clip.freezes where freeze.drawings.contains(where: { $0.id == id }) { return .freeze(freeze.id) }
        }
        return nil
    }

    static func drawing(_ id: UUID, in reel: StudyReel) -> ReelDrawing? {
        if let d = reel.drawings.first(where: { $0.id == id }) { return d }
        for clip in reel.clips {
            for freeze in clip.freezes { if let d = freeze.drawings.first(where: { $0.id == id }) { return d } }
        }
        return nil
    }

    static func changingDrawing(_ id: UUID, in reel: StudyReel, _ change: (inout ReelDrawing) -> Void) -> StudyReel {
        var out = reel
        if let i = out.drawings.firstIndex(where: { $0.id == id }) { change(&out.drawings[i]); return out }
        for c in out.clips.indices {
            for f in out.clips[c].freezes.indices {
                if let d = out.clips[c].freezes[f].drawings.firstIndex(where: { $0.id == id }) {
                    change(&out.clips[c].freezes[f].drawings[d])
                }
            }
        }
        return out
    }

    static func removingDrawing(_ id: UUID, from reel: StudyReel) -> StudyReel {
        var out = reel
        out.drawings.removeAll { $0.id == id }
        for c in out.clips.indices {
            for f in out.clips[c].freezes.indices { out.clips[c].freezes[f].drawings.removeAll { $0.id == id } }
        }
        return out
    }

    /// A freeze's drawing moved one place in its order.
    static func movingDrawing(_ id: UUID, by step: Int, in reel: StudyReel) -> StudyReel {
        var out = reel
        for c in out.clips.indices {
            for f in out.clips[c].freezes.indices {
                var list = out.clips[c].freezes[f].drawings
                guard let i = list.firstIndex(where: { $0.id == id }) else { continue }
                let j = i + step
                guard list.indices.contains(j) else { return reel }
                list.swapAt(i, j)
                out.clips[c].freezes[f].drawings = list
            }
        }
        return out
    }

    /// The topmost visible drawing under a point (0…1), if any.
    static func hit(_ point: ReelPoint, in items: [(drawing: ReelDrawing, progress: Double)]) -> ReelDrawing? {
        for (d, _) in items.reversed() {
            let xs = d.points.map(\.x), ys = d.points.map(\.y)
            guard let minX = xs.min(), let maxX = xs.max(), let minY = ys.min(), let maxY = ys.max() else { continue }
            let pad = d.kind == .text ? 0.12 : 0.03
            let box = CGRect(x: minX - 0.03, y: minY - 0.03, width: maxX - minX + pad, height: maxY - minY + 0.06)
            if box.contains(CGPoint(x: point.x, y: point.y)) { return d }
        }
        return nil
    }

    /// Every point of a drawing moved by (dx, dy), kept on the picture.
    static func moved(_ d: ReelDrawing, dx: Double, dy: Double) -> ReelDrawing {
        var out = d
        out.points = d.points.map { ReelPoint(min(1, max(0, $0.x + dx)), min(1, max(0, $0.y + dy))) }
        return out
    }

    /// What a stroke becomes: fewer points for a pen, two corners for a box,
    /// start / middle / end for an arrow.
    static func simplified(_ points: [ReelPoint], for kind: ReelDrawing.Kind) -> [ReelPoint] {
        guard let first = points.first, let last = points.last else { return points }
        switch kind {
        case .pen:
            guard points.count > 40 else { return points }
            let step = Double(points.count) / 40
            return stride(from: 0.0, to: Double(points.count), by: step).map { points[Int($0)] } + [last]
        case .line, .circle, .spotlight, .zoom: return [first, last]
        case .arrow: return points.count > 2 ? [first, points[points.count / 2], last] : [first, last]
        case .text: return [first]
        }
    }
}

// MARK: - The floating tools

struct ReelToolStrip: View {
    @Binding var tool: ReelDrawTool?
    @Binding var color: String
    let onDone: () -> Void

    var body: some View {
        HStack(spacing: 2) {
            ForEach(ReelDrawTool.allCases.filter { $0 != .follow }) { t in
                Button { tool = (tool == t ? nil : t) } label: {
                    Image(systemName: t.symbol)
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(tool == t ? Color.white : Color.white.opacity(0.9))
                        .frame(width: 38, height: 36)
                        .background(Capsule().fill(tool == t ? Color.accentColor : .clear))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(t.title)
                .accessibilityAddTraits(tool == t ? .isSelected : [])
                .accessibilityIdentifier("reel.tool.\(t.rawValue)")
            }
            Rectangle().fill(.white.opacity(0.2)).frame(width: 1, height: 22).padding(.horizontal, 4)
            Menu {
                ForEach(ReelColors.all, id: \.self) { hex in
                    Button { color = hex } label: { Label(ReelColorNames.name(hex), systemImage: color == hex ? "checkmark.circle.fill" : "circle.fill") }
                }
            } label: {
                Circle().fill(Color(hex: color)).frame(width: 20, height: 20)
                    .overlay(Circle().stroke(.white, lineWidth: 2).padding(-3))
                    .frame(width: 36, height: 36)
            }
            .accessibilityLabel(isChinese ? "颜色" : "Colour")
            .accessibilityIdentifier("reel.tool.color")
            Button(action: onDone) {
                Text(isChinese ? "完成" : "Done").font(.footnote.weight(.semibold)).foregroundStyle(.white)
                    .padding(.horizontal, 12).frame(height: 32)
                    .background(Capsule().fill(.white.opacity(0.14)))
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("reel.tool.done")
        }
        .padding(.horizontal, 6).frame(height: 46)
        .background(Capsule().fill(Color.black.opacity(0.86)))
        .overlay(Capsule().stroke(.white.opacity(0.14), lineWidth: 1))
        .environment(\.colorScheme, .dark)
    }
}

enum ReelColorNames {
    static func name(_ hex: String) -> String {
        switch hex {
        case ReelColors.yellow: return isChinese ? "黄色" : "Yellow"
        case ReelColors.red: return isChinese ? "红色" : "Red"
        case ReelColors.white: return isChinese ? "白色" : "White"
        case ReelColors.blue: return isChinese ? "蓝色" : "Blue"
        default: return isChinese ? "绿色" : "Green"
        }
    }
}

/// Catches strokes on the picture for the chosen tool.
struct ReelDrawingInput: View {
    let tool: ReelDrawTool
    let color: String
    let arrow: ReelArrowKind
    /// A finished mark (text marks come with their point and no text yet).
    let onDraw: (ReelDrawing) -> Void
    /// The select tool: a tap at a point, a drag by (dx, dy) from a point.
    let onSelect: (ReelPoint) -> Void
    let onMove: (ReelPoint, Double, Double, Bool) -> Void
    @State private var stroke: [ReelPoint] = []

    var body: some View {
        GeometryReader { geo in
            ZStack {
                Color.white.opacity(0.001)
                if !stroke.isEmpty, let kind = tool.kind, kind != .text {
                    let preview = ReelDrawing(kind: kind, points: Reels.simplified(stroke, for: kind), color: color,
                                              arrow: kind == .arrow ? arrow : nil)
                    Canvas { context, size in
                        if kind == .zoom {
                            context.stroke(ReelDrawingRenderer.path(preview, in: size), with: .color(Color(hex: color)),
                                           style: StrokeStyle(lineWidth: 2, dash: [6, 5]))
                        } else {
                            ReelDrawingRenderer.draw([(preview, 1)], in: &context, size: size)
                        }
                    }
                    .allowsHitTesting(false)
                }
            }
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        let p = ReelPoint(clamp(value.location, geo.size), in: geo.size)
                        if tool == .select {
                            let start = ReelPoint(clamp(value.startLocation, geo.size), in: geo.size)
                            let dx = Double(value.translation.width / max(1, geo.size.width))
                            let dy = Double(value.translation.height / max(1, geo.size.height))
                            if abs(value.translation.width) + abs(value.translation.height) > 3 { onMove(start, dx, dy, false) }
                            return
                        }
                        stroke.append(p)
                    }
                    .onEnded { value in
                        if tool == .select {
                            let start = ReelPoint(clamp(value.startLocation, geo.size), in: geo.size)
                            let moved = abs(value.translation.width) + abs(value.translation.height) > 3
                            if moved {
                                onMove(start, Double(value.translation.width / max(1, geo.size.width)),
                                       Double(value.translation.height / max(1, geo.size.height)), true)
                            } else {
                                onSelect(start)
                            }
                            return
                        }
                        defer { stroke = [] }
                        guard let kind = tool.kind else { return }
                        let end = ReelPoint(clamp(value.location, geo.size), in: geo.size)
                        var points = stroke.isEmpty ? [end] : stroke
                        if kind == .text { points = [end] }
                        let simple = Reels.simplified(points, for: kind)
                        // A tap is not a box or a line (except text).
                        // (A tap with a tool in hand selects what is under it.)
                        if kind != .text, let a = simple.first, let b = simple.last, abs(a.x - b.x) + abs(a.y - b.y) < 0.015 {
                            onSelect(end)
                            return
                        }
                        onDraw(ReelDrawing(kind: kind, points: simple, color: color, arrow: kind == .arrow ? arrow : nil))
                    }
            )
        }
        .accessibilityElement()
        .accessibilityLabel(isChinese ? "在画面上画" : "Draw on the picture")
        .accessibilityIdentifier("reel.canvas")
    }

    private func clamp(_ p: CGPoint, _ size: CGSize) -> CGPoint {
        CGPoint(x: min(max(0, p.x), size.width), y: min(max(0, p.y), size.height))
    }
}

// MARK: - A freeze stop's panel

struct ReelFreezePanel: View {
    let freeze: ReelFreeze
    let selectedDrawing: UUID?
    let edit: ((inout StudyReel) -> Void) -> Void
    let onSelectDrawing: (UUID) -> Void
    let onDelete: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 3) {
                    Text((isChinese ? "定格于 " : "FREEZE AT ") + FilmStudy.label(freeze.at))
                        .font(.caption.weight(.bold)).tracking(0.6).foregroundStyle(Color.yellow)
                    Text(isChinese ? "这个定格上有 \(freeze.drawings.count) 个标注"
                                   : (freeze.drawings.count == 1 ? "1 drawing on this stop" : "\(freeze.drawings.count) drawings on this stop"))
                        .font(.headline)
                }
                Spacer()
                Button(role: .destructive) {
                    let id = freeze.id
                    edit { $0 = Reels.removingFreeze(id, from: $0) }
                    onDelete()
                } label: {
                    Image(systemName: "trash").frame(width: 36, height: 36)
                        .background(RoundedRectangle(cornerRadius: 10).fill(Color.red.opacity(0.14)))
                }
                .buttonStyle(.plain).foregroundStyle(.red)
                .accessibilityLabel(isChinese ? "删除这个定格" : "Delete this stop")
                .accessibilityIdentifier("reel.freeze.delete")
            }
            if freeze.drawings.isEmpty {
                Text(isChinese ? "暂停时用画面上的工具来画，标注会加到这个定格上。" : "Draw with the tools on the picture while it is held — the marks join this stop.")
                    .font(.footnote).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            } else {
                VStack(spacing: 8) {
                    ForEach(Array(freeze.drawings.enumerated()), id: \.element.id) { index, d in
                        let on = d.id == selectedDrawing
                        HStack(spacing: 10) {
                            Circle().fill(Color(hex: d.color)).frame(width: 12, height: 12)
                            Text(d.title(chinese: isChinese)).font(.subheadline.weight(.semibold)).lineLimit(1)
                            Spacer()
                            Text(index == 0 ? (isChinese ? "最先出现" : "draws first") : (isChinese ? "然后" : "then"))
                                .font(.caption).foregroundStyle(.secondary)
                            Button { let id = d.id; edit { $0 = Reels.movingDrawing(id, by: -1, in: $0) } } label: { Image(systemName: "chevron.up") }
                                .disabled(index == 0).buttonStyle(.plain)
                                .accessibilityLabel(isChinese ? "提前" : "Earlier")
                            Button { let id = d.id; edit { $0 = Reels.movingDrawing(id, by: 1, in: $0) } } label: { Image(systemName: "chevron.down") }
                                .disabled(index == freeze.drawings.count - 1).buttonStyle(.plain)
                                .accessibilityLabel(isChinese ? "推后" : "Later")
                        }
                        .padding(.horizontal, 12).frame(minHeight: 44)
                        .background(RoundedRectangle(cornerRadius: 12).fill(on ? Color.yellow.opacity(0.1) : Color(.tertiarySystemFill)))
                        .overlay(RoundedRectangle(cornerRadius: 12).stroke(on ? Color.yellow : .clear, lineWidth: 2))
                        .contentShape(Rectangle())
                        .onTapGesture { onSelectDrawing(d.id) }
                        .accessibilityIdentifier("reel.freeze.drawing")
                    }
                }
            }
            if let id = selectedDrawing, let d = freeze.drawings.first(where: { $0.id == id }) {
                ReelDrawingStyle(drawing: d, edit: edit)
            }
            HStack {
                Text(isChinese ? "画面停留" : "Hold the picture for").font(.subheadline)
                Spacer()
                stepper(isChinese ? "缩短" : "Shorter", "minus") { change(by: -0.5) }
                Text(String(format: isChinese ? "%.1f 秒" : "%.1f s", freeze.hold)).font(.subheadline.weight(.bold).monospacedDigit())
                    .frame(width: 54)
                    .accessibilityIdentifier("reel.freeze.hold")
                stepper(isChinese ? "加长" : "Longer", "plus") { change(by: 0.5) }
            }
            Toggle(isChinese ? "箭头逐渐画出" : "Arrow draws itself on", isOn: Binding(get: { freeze.drawsOn }, set: { value in
                let id = freeze.id
                edit { $0 = Reels.changingFreeze(id, in: $0) { $0.drawsOn = value } }
            }))
            .font(.subheadline)
        }
    }

    private func change(by step: Double) {
        let id = freeze.id
        edit { $0 = Reels.changingFreeze(id, in: $0) { $0.hold = min(10, max(0.5, $0.hold + step)) } }
    }

    private func stepper(_ label: String, _ symbol: String, _ run: @escaping () -> Void) -> some View {
        Button(action: run) {
            Image(systemName: symbol).font(.subheadline.weight(.bold)).frame(width: 36, height: 36)
                .background(RoundedRectangle(cornerRadius: 10).fill(Color(.tertiarySystemFill)))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}

/// Colour, what an arrow means and a text's words — for the selected mark.
struct ReelDrawingStyle: View {
    let drawing: ReelDrawing
    let edit: ((inout StudyReel) -> Void) -> Void
    @State private var text = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if drawing.kind == .arrow {
                Text(isChinese ? "箭头表示" : "Arrow means").font(.footnote).foregroundStyle(.secondary)
                Picker("", selection: Binding(get: { drawing.arrow ?? .cut }, set: { value in set { $0.arrow = value } })) {
                    ForEach(ReelArrowKind.allCases, id: \.self) { Text($0.title(chinese: isChinese)).tag($0) }
                }
                .pickerStyle(.segmented).labelsHidden()
                .accessibilityIdentifier("reel.drawing.arrow")
            }
            if drawing.kind == .text {
                TextField(isChinese ? "文字" : "Text", text: $text)
                    .textFieldStyle(.roundedBorder)
                    .onSubmit { let t = text; set { $0.text = t } }
                    .onAppear { text = drawing.text ?? "" }
                    .onChange(of: drawing.id) { _, _ in text = drawing.text ?? "" }
                    .accessibilityIdentifier("reel.drawing.text")
            }
            HStack {
                Text(isChinese ? "颜色" : "Colour").font(.subheadline)
                Spacer()
                ForEach(ReelColors.all, id: \.self) { hex in
                    Button { set { $0.color = hex } } label: {
                        Circle().fill(Color(hex: hex)).frame(width: 26, height: 26)
                            .overlay(Circle().stroke(Color.primary, lineWidth: drawing.color == hex ? 2 : 0).padding(-3))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(ReelColorNames.name(hex))
                }
            }
        }
    }

    private func set(_ change: @escaping (inout ReelDrawing) -> Void) {
        let id = drawing.id
        edit { $0 = Reels.changingDrawing(id, in: $0, change) }
    }
}

// MARK: - A timed drawing's panel

struct ReelTimedDrawingPanel: View {
    let drawing: ReelDrawing
    let playhead: Double
    let edit: ((inout StudyReel) -> Void) -> Void
    let onDelete: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(drawing.title(chinese: isChinese).uppercased()).font(.caption.weight(.bold)).tracking(0.6)
                .foregroundStyle(Color(hex: drawing.color))
            Text(isChinese ? "在录像播放时显示" : "Shows over the moving film").font(.headline)
            HStack(spacing: 8) {
                timeBox(isChinese ? "从" : "From", drawing.start ?? 0)
                timeBox(isChinese ? "到" : "To", drawing.end ?? 0)
            }
            HStack(spacing: 8) {
                Button(isChinese ? "从这里开始" : "Start here") {
                    let id = drawing.id, t = playhead
                    edit { $0 = Reels.changingDrawing(id, in: $0) { d in
                        let length = (d.end ?? t + 2) - (d.start ?? t)
                        d.start = t; d.end = t + max(0.2, length)
                    } }
                }
                .buttonStyle(.bordered)
                Button(isChinese ? "到这里结束" : "End here") {
                    let id = drawing.id, t = playhead
                    edit { $0 = Reels.changingDrawing(id, in: $0) { d in d.end = max((d.start ?? 0) + 0.2, t) } }
                }
                .buttonStyle(.bordered)
            }
            .font(.footnote.weight(.semibold))
            ReelDrawingStyle(drawing: drawing, edit: edit)
            Button(role: .destructive) {
                let id = drawing.id
                edit { $0 = Reels.removingDrawing(id, from: $0) }
                onDelete()
            } label: { Text(isChinese ? "删除标注" : "Delete drawing").frame(maxWidth: .infinity, minHeight: 38) }
            .buttonStyle(.bordered)
            .accessibilityIdentifier("reel.drawing.delete")
        }
    }

    private func timeBox(_ title: String, _ value: Double) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            Text(FilmStudy.label(value)).font(.body.weight(.bold).monospacedDigit())
        }
        .padding(.horizontal, 10).padding(.vertical, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 10).fill(Color(.tertiarySystemFill)))
    }
}

// MARK: - Voice-over

struct ReelVoicePanel: View {
    let voice: ReelVoice
    let recording: Bool
    let onRecordAgain: () -> Void
    let onDelete: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(isChinese ? "旁白" : "VOICE-OVER").font(.caption.weight(.bold)).tracking(0.6).foregroundStyle(Color.green)
            Text(isChinese ? "从 \(FilmStudy.label(voice.start)) 开始 · \(FilmStudy.label(voice.length))"
                           : "From \(FilmStudy.label(voice.start)) · \(FilmStudy.label(voice.length)) long")
                .font(.headline)
            Text(isChinese ? "重新录会替换这一段。录音时剪辑会从开始处播放。"
                           : "Recording again replaces it. The reel plays from its start while you talk.")
                .font(.footnote).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            Button(action: onRecordAgain) {
                Label(isChinese ? "重新录" : "Record again", systemImage: "mic.fill").frame(maxWidth: .infinity, minHeight: 38)
            }
            .buttonStyle(.bordered).disabled(recording)
            .accessibilityIdentifier("reel.voice.again")
            Button(role: .destructive, action: onDelete) {
                Text(isChinese ? "删除旁白" : "Delete voice-over").frame(maxWidth: .infinity, minHeight: 38)
            }
            .buttonStyle(.bordered)
            .accessibilityIdentifier("reel.voice.delete")
        }
    }
}

/// Records the coach's voice (AAC, mono, small enough to sync).
@MainActor
@Observable
final class ReelVoiceRecorder {
    private(set) var isRecording = false
    private(set) var started: Double = 0
    private(set) var level: Float = 0
    @ObservationIgnored private var recorder: AVAudioRecorder?
    @ObservationIgnored private var meter: Timer?
    private var url: URL { FileManager.default.temporaryDirectory.appendingPathComponent("reel-voice.m4a") }

    /// Asks for the microphone; false when refused.
    func permitted() async -> Bool {
        await AVAudioApplication.requestRecordPermission()
    }

    /// Starts recording; the reel's place it starts at is kept.
    func start(at reelTime: Double) -> Bool {
        do {
            #if canImport(UIKit)
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playAndRecord, mode: .spokenAudio, options: [.defaultToSpeaker, .allowBluetoothHFP])
            try session.setActive(true)
            #endif
            try? FileManager.default.removeItem(at: url)
            let settings: [String: Any] = [
                AVFormatIDKey: kAudioFormatMPEG4AAC,
                AVSampleRateKey: 22_050,
                AVNumberOfChannelsKey: 1,
                AVEncoderBitRateKey: 32_000,
            ]
            let made = try AVAudioRecorder(url: url, settings: settings)
            made.isMeteringEnabled = true
            guard made.record(forDuration: Reels.longestVoice) else { return false }
            recorder = made
            started = reelTime
            isRecording = true
            meter = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in
                MainActor.assumeIsolated {
                    guard let self, let r = self.recorder else { return }
                    r.updateMeters()
                    self.level = max(0, min(1, (r.averagePower(forChannel: 0) + 50) / 50))
                }
            }
            return true
        } catch {
            debugLog("🎙️ voice-over: \(error)")
            return false
        }
    }

    /// Stops; the recording and how long it runs.
    func stop() -> (data: Data, length: Double)? {
        guard let recorder else { return nil }
        let length = recorder.currentTime
        recorder.stop()
        meter?.invalidate(); meter = nil
        self.recorder = nil
        isRecording = false
        #if canImport(UIKit)
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .moviePlayback)
        #endif
        guard length > 0.3, let data = try? Data(contentsOf: url) else { return nil }
        return (data, min(length, Reels.longestVoice))
    }
}
