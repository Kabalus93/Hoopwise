import SwiftUI
import AVFoundation

// THE GAME CAMERA ON SCREEN (17 Dec 2026, Luther — the twenty-fifth sanctioned
// iPhone exception; Services/GameCamera/GameCameraController.swift says how it
// works). The pieces:
// · GameCameraScreen — this device films (the phone on the Chameleon, a
//   tripod or in a hand), with the quick setup "Where is this phone?"
//   (AngleSetupCard — multicam, 17 Dec 2026).
// · GameCameraBar — on the scorer's Games tab: the cameras' state, and a tap
//   opens GameCameraPanel (every camera: start / stop, where it stands,
//   tracking and aim for the gimbal one; add someone's phone; add a film
//   from Photos).
// · GameCameraSettingsView — Profile → Coaching → Game Camera.
// · Someone else's phone: GuestCameraViews.swift.

private var isChinese: Bool { LocalizationManager.shared.currentLanguage == .chinese }

func gimbalTitle(_ word: String) -> String {
    switch word {
    case "tracking": return isChinese ? "跟踪中" : "Tracking"
    case "connected": return isChinese ? "已连接" : "Connected"
    case "connecting": return isChinese ? "连接中…" : "Connecting…"
    case "searching": return isChinese ? "寻找云台…" : "Looking for the gimbal…"
    case "unavailable": return isChinese ? "蓝牙不可用" : "Bluetooth unavailable"
    default: return isChinese ? "未连接" : "Not connected"
    }
}

func elapsedText(_ seconds: Double) -> String {
    let s = Int(max(0, seconds))
    return s >= 3600 ? String(format: "%d:%02d:%02d", s / 3600, (s % 3600) / 60, s % 60)
                     : String(format: "%d:%02d", s / 60, s % 60)
}

// MARK: - The camera

struct GameCameraScreen: View {
    let session: SessionEvent
    @Environment(\.dismiss) private var dismiss
    @State private var controller = GameCameraController.shared
    @State private var confirmingClose = false
    @State private var openedFilm: StudyFilm?
    @State private var changingAngle = false
    @EnvironmentObject var dataManager: DataManager

    private var gimbal: ChameleonLink { controller.gimbal }
    private var recorder: GameCameraRecorder { controller.recorder }
    private var onGimbal: Bool { controller.angle.mount == .gimbal }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            GameCameraPreview(layer: recorder.previewLayer).ignoresSafeArea()
            VStack(spacing: 0) {
                topBar
                if let warning = controller.warning ?? recorder.message {
                    Text(warning)
                        .font(.footnote.weight(.semibold))
                        .padding(.horizontal, 12).padding(.vertical, 6)
                        .background(.orange.opacity(0.9), in: Capsule())
                        .foregroundStyle(.white)
                        .padding(.top, 8)
                        .accessibilityIdentifier("gameCamera.warning")
                }
                if !controller.angle.isAnswered || changingAngle {
                    AngleSetupCard(current: controller.angle, gimbalConnected: gimbal.isConnected, guest: false) { answer in
                        controller.setAngle(answer)
                        changingAngle = false
                    }
                    .padding(.top, 10)
                }
                Spacer()
                if controller.saving {
                    Label(isChinese ? "正在存进“照片”…" : "Saving the film into Photos…", systemImage: "square.and.arrow.down")
                        .font(.subheadline.weight(.semibold))
                        .padding(12).background(.ultraThinMaterial, in: Capsule())
                } else if let id = controller.lastFilmId, let film = dataManager.studyFilm(id), !recorder.isRecording {
                    Button { openedFilm = film } label: {
                        Label(isChinese ? "录像已保存 · \(film.cuts.filter(\.isAuto).count) 个精彩片段"
                                        : "Film saved · \(film.cuts.filter(\.isAuto).count) highlights",
                              systemImage: "checkmark.circle.fill")
                            .font(.subheadline.weight(.semibold))
                            .padding(12).background(.ultraThinMaterial, in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("gameCamera.saved")
                }
                bottomBar
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
        }
        .statusBarHidden()
        .persistentSystemOverlays(.hidden)
        .task { await controller.becomeCamera(session.id) }
        .alert(isChinese ? "停止录像？" : "Stop recording?", isPresented: $confirmingClose) {
            Button(isChinese ? "停止并保存" : "Stop and save", role: .destructive) { close() }
            Button(isChinese ? "继续录像" : "Keep recording", role: .cancel) {}
        } message: {
            Text(isChinese ? "录像会存进“照片”，精彩片段会自动剪好。" : "The film is saved into Photos and its highlights are cut.")
        }
        .sheet(item: $openedFilm) { film in
            NavigationStack { GameFilmScreen(filmId: film.id) }.environmentObject(dataManager)
        }
    }

    private func close() {
        Task {
            await controller.leaveCamera()
            dismiss()
        }
    }

    private var topBar: some View {
        HStack(spacing: 10) {
            Button {
                if recorder.isRecording { confirmingClose = true } else { close() }
            } label: {
                Image(systemName: "xmark").font(.headline).frame(width: 40, height: 40)
                    .background(.ultraThinMaterial, in: Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(isChinese ? "关闭" : "Close")
            .accessibilityIdentifier("gameCamera.close")
            VStack(alignment: .leading, spacing: 1) {
                Text(isChinese ? "比赛相机" : "GAME CAMERA").font(.caption2.weight(.heavy)).foregroundStyle(.secondary)
                Text(session.title).font(.subheadline.weight(.semibold)).lineLimit(1)
            }
            Spacer(minLength: 8)
            AnglePill(angle: controller.angle) { changingAngle.toggle() }
            if onGimbal {
                pill(systemImage: "scope", text: gimbalTitle(GameCameraController.gimbalWord(gimbal.state))
                     + (gimbal.battery.map { " · \($0)%" } ?? ""),
                     tint: gimbal.state == .tracking ? .green : (gimbal.isConnected ? .blue : .secondary))
                    .onTapGesture { if !gimbal.isConnected { gimbal.connect() } }
                    .accessibilityIdentifier("gameCamera.gimbal")
            }
            pill(systemImage: "ipad.and.iphone",
                 text: controller.scorerNames.first.map { isChinese ? "已连 \($0)" : "Linked · \($0)" } ?? (isChinese ? "未连记分设备" : "No scorer"),
                 tint: controller.scorerNames.isEmpty ? .secondary : .blue)
                .accessibilityIdentifier("gameCamera.scorer")
            if let free = recorder.freeMinutes {
                pill(systemImage: "internaldrive", text: isChinese ? "约 \(free) 分钟" : "\(free) min", tint: free < 30 ? .orange : .secondary)
            }
        }
        .foregroundStyle(.white)
    }

    private func pill(systemImage: String, text: String, tint: Color) -> some View {
        Label(text, systemImage: systemImage)
            .font(.caption.weight(.semibold))
            .lineLimit(1)
            .padding(.horizontal, 10).padding(.vertical, 7)
            .background(.ultraThinMaterial, in: Capsule())
            .overlay(Capsule().strokeBorder(tint.opacity(0.6), lineWidth: 1))
    }

    @ViewBuilder
    private var bottomBar: some View {
        if onGimbal {
            gimbalBottomBar
        } else {
            HStack { Spacer(); recordButton; Spacer() }.foregroundStyle(.white)
        }
    }

    private var gimbalBottomBar: some View {
        HStack(spacing: 18) {
            AimButton(direction: .cameraLeft, enabled: gimbal.isConnected) { dir in
                if let dir { gimbal.startAiming(dir) } else { gimbal.stopAiming() }
            }
            Spacer()
            recordButton
            Spacer()
            Button {
                gimbal.wantsTracking ? gimbal.stopTracking() : gimbal.startTracking()
            } label: {
                Label(gimbal.wantsTracking ? (isChinese ? "跟踪开" : "Tracking on") : (isChinese ? "跟踪关" : "Tracking off"),
                      systemImage: gimbal.wantsTracking ? "figure.basketball" : "pause.circle")
                    .font(.footnote.weight(.semibold))
                    .padding(.horizontal, 12).padding(.vertical, 10)
                    .background(.ultraThinMaterial, in: Capsule())
            }
            .buttonStyle(.plain)
            .disabled(!gimbal.isConnected)
            .accessibilityIdentifier("gameCamera.tracking")
            AimButton(direction: .cameraRight, enabled: gimbal.isConnected) { dir in
                if let dir { gimbal.startAiming(dir) } else { gimbal.stopAiming() }
            }
        }
        .foregroundStyle(.white)
    }

    private var recordButton: some View {
        Button {
            if recorder.isRecording {
                Task { await controller.stopRecording(games: nil) }
            } else {
                controller.startRecording()
            }
        } label: {
            VStack(spacing: 6) {
                ZStack {
                    Circle().strokeBorder(.white, lineWidth: 4).frame(width: 74, height: 74)
                    if recorder.isRecording {
                        RoundedRectangle(cornerRadius: 6).fill(.red).frame(width: 30, height: 30)
                    } else {
                        Circle().fill(.red).frame(width: 60, height: 60)
                    }
                }
                TimelineView(.periodic(from: .now, by: 1)) { _ in
                    Text(recorder.isRecording ? "● " + elapsedText(recorder.startedAt.map { Date().timeIntervalSince($0) } ?? 0)
                                              : (isChinese ? "录像" : "Record"))
                        .font(.caption.monospacedDigit().weight(.bold))
                        .foregroundStyle(recorder.isRecording ? .red : .white)
                }
            }
        }
        .buttonStyle(.plain)
        .disabled(controller.saving || !recorder.isRunning)
        .accessibilityLabel(recorder.isRecording ? (isChinese ? "停止录像" : "Stop recording") : (isChinese ? "开始录像" : "Start recording"))
        .accessibilityIdentifier("gameCamera.record")
    }
}

/// Hold to turn the camera; let go to stop (the gimbal's own tracking comes
/// back when it was on).
struct AimButton: View {
    let direction: ChameleonProtocol.PanDirection
    var enabled = true
    let aim: (ChameleonProtocol.PanDirection?) -> Void
    @State private var holding = false

    var body: some View {
        Image(systemName: direction == .cameraLeft ? "chevron.left" : "chevron.right")
            .font(.title2.weight(.bold))
            .frame(width: 54, height: 54)
            .background(.ultraThinMaterial, in: Circle())
            .overlay(Circle().strokeBorder(holding ? Color.accentColor : .clear, lineWidth: 2))
            .opacity(enabled ? 1 : 0.4)
            .contentShape(Circle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { _ in
                        guard enabled, !holding else { return }
                        holding = true
                        aim(direction)
                    }
                    .onEnded { _ in
                        guard holding else { return }
                        holding = false
                        aim(nil)
                    }
            )
            .accessibilityElement()
            .accessibilityLabel(direction == .cameraLeft ? (isChinese ? "向左转（按住）" : "Turn left (hold)")
                                                         : (isChinese ? "向右转（按住）" : "Turn right (hold)"))
            .accessibilityIdentifier(direction == .cameraLeft ? "gameCamera.aim.left" : "gameCamera.aim.right")
    }
}

/// The camera's picture.
struct GameCameraPreview: UIViewRepresentable {
    let layer: AVCaptureVideoPreviewLayer

    final class Surface: UIView {
        var preview: AVCaptureVideoPreviewLayer? {
            didSet {
                oldValue?.removeFromSuperlayer()
                if let preview { layer.addSublayer(preview) }
            }
        }
        override func layoutSubviews() {
            super.layoutSubviews()
            preview?.frame = bounds
        }
    }

    func makeUIView(context: Context) -> Surface {
        let view = Surface()
        view.backgroundColor = .black
        view.preview = layer
        return view
    }

    func updateUIView(_ view: Surface, context: Context) {}
}

// MARK: - Where the phone stands (multicam quick setup)

/// "Where is this phone?" — one tap, never in the way of recording.
struct AngleSetupCard: View {
    let current: GameCameraAngle
    var gimbalConnected = false
    var guest = false
    let answer: (GameCameraAngle) -> Void
    @State private var tripod = false
    @State private var otherWords = ""
    @State private var askingOther = false
    @State private var by = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(isChinese ? "这台手机在哪里？" : "Where is this phone?")
                .font(.headline)
            if tripod {
                HStack(spacing: 8) {
                    choice(isChinese ? "边线" : "Sideline", "rectangle.split.2x1", id: "sideline") { pick(.tripod, .sideline) }
                    choice(isChinese ? "角落" : "Corner", "arrow.up.left.square", id: "corner") { pick(.tripod, .corner) }
                    choice(isChinese ? "篮下底线" : "Behind the basket", "basketball", id: "baseline") { pick(.tripod, .baseline) }
                    choice(isChinese ? "其他…" : "Other…", "ellipsis", id: "other") { askingOther = true }
                }
            } else {
                HStack(spacing: 8) {
                    if !guest {
                        choice(isChinese ? "在云台上" : "On the Chameleon", "scope", id: "gimbal", hint: gimbalConnected) { pick(.gimbal, nil) }
                    }
                    choice(isChinese ? "三脚架" : "Tripod", "camera.on.rectangle", id: "tripod") { tripod = true }
                    choice(isChinese ? "手持" : "Handheld", "hand.raised", id: "handheld") { pick(.handheld, nil) }
                }
            }
            if guest {
                TextField(isChinese ? "谁在拍（可不填）" : "Filmed by (optional)", text: $by)
                    .textFieldStyle(.roundedBorder)
                    .foregroundStyle(.primary)
                    .accessibilityIdentifier("gameCamera.angle.by")
            }
            Text(isChinese ? "不会影响录像：先开始录也行，之后再选。" : "Recording never waits for this — answer any time.")
                .font(.caption).foregroundStyle(.white.opacity(0.75))
        }
        .padding(14)
        .frame(maxWidth: 560, alignment: .leading)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 18))
        .foregroundStyle(.white)
        .environment(\.colorScheme, .dark)
        .accessibilityIdentifier("gameCamera.angle")
        .onAppear { by = current.by ?? "" }
        .alert(isChinese ? "在哪里？" : "Where?", isPresented: $askingOther) {
            TextField(isChinese ? "例如：看台" : "e.g. In the stands", text: $otherWords)
            Button(isChinese ? "好" : "OK") { pick(.tripod, .other, note: otherWords) }
            Button(isChinese ? "取消" : "Cancel", role: .cancel) {}
        }
    }

    private func pick(_ mount: GameCameraAngle.Mount, _ place: GameCameraAngle.Place?, note: String? = nil) {
        let who = by.trimmingCharacters(in: .whitespacesAndNewlines)
        answer(GameCameraAngle(mount: mount, place: place, note: note, by: who.isEmpty ? nil : who, confirmed: true))
    }

    private func choice(_ title: String, _ symbol: String, id: String, hint: Bool = false,
                        action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 6) {
                Image(systemName: symbol).font(.title3)
                Text(title).font(.caption.weight(.semibold)).multilineTextAlignment(.center).lineLimit(2)
            }
            .frame(maxWidth: .infinity, minHeight: 64)
            .padding(.vertical, 6)
            .background(Color.white.opacity(hint ? 0.28 : 0.12), in: RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(hint ? Color.accentColor : .clear, lineWidth: 1.5))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("gameCamera.angle.\(id)")
    }
}

/// The phone's angle in the top bar; a tap asks again.
struct AnglePill: View {
    let angle: GameCameraAngle
    let tap: () -> Void

    var body: some View {
        Button(action: tap) {
            Label(angle.label(chinese: isChinese), systemImage: AnglePill.symbol(angle.mount))
                .font(.caption.weight(.semibold))
                .lineLimit(1)
                .padding(.horizontal, 10).padding(.vertical, 7)
                .background(.ultraThinMaterial, in: Capsule())
                .overlay(Capsule().strokeBorder(angle.isAnswered ? Color.white.opacity(0.4) : .orange, lineWidth: 1))
        }
        .buttonStyle(.plain)
        .foregroundStyle(.white)
        .accessibilityIdentifier("gameCamera.anglePill")
    }

    static func symbol(_ mount: GameCameraAngle.Mount) -> String {
        switch mount {
        case .gimbal: return "scope"
        case .tripod: return "camera.on.rectangle"
        case .handheld: return "hand.raised"
        }
    }
}

// MARK: - The scorer

/// On the Games tab: the cameras filming this session, when there are any,
/// and guest films still to come.
struct GameCameraBar: View {
    let sessionId: UUID
    @State private var controller = GameCameraController.shared
    @State private var showingPanel = false

    var body: some View {
        let cameras = controller.cameraConnected ? controller.cameras : []
        let waiting = controller.waitingOffers.filter { $0.sessionId == sessionId }
        if !cameras.isEmpty || !waiting.isEmpty {
            Button { showingPanel = true } label: {
                HStack(spacing: 8) {
                    Image(systemName: cameras.count > 1 ? "video.badge.plus" : "video.fill")
                        .foregroundStyle(controller.remoteRecording ? .red : .secondary)
                    TimelineView(.periodic(from: .now, by: 1)) { _ in
                        Text(statusLine(cameras, waiting: waiting)).font(.subheadline.weight(.semibold)).monospacedDigit()
                            .lineLimit(1)
                    }
                    Spacer(minLength: 6)
                    Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(.tertiary)
                }
                .padding(.horizontal, 14).padding(.vertical, 10)
                .background(Color.filmCard, in: RoundedRectangle(cornerRadius: 14))
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("games.camera")
            .sheet(isPresented: $showingPanel) { GameCameraPanel(sessionId: sessionId).presentationDetents([.medium, .large]) }
        }
    }

    private func statusLine(_ cameras: [GameCameraController.RemoteCamera], waiting: [GuestFilmOffer]) -> String {
        if let arriving = cameras.first(where: { $0.receiving != nil }) {
            let pct = Int(((arriving.receiving ?? 0) * 100).rounded())
            return isChinese ? "正在接收 \(arriving.label(chinese: true)) 的录像 · \(pct)%"
                             : "Receiving the film from \(arriving.label(chinese: false)) · \(pct)%"
        }
        if cameras.isEmpty {
            return isChinese ? "还有 \(waiting.count) 段录像没收到" : "\(waiting.count) film\(waiting.count == 1 ? "" : "s") still to come"
        }
        let recording = cameras.filter(\.recording)
        if cameras.count == 1, let camera = cameras.first, let status = camera.status {
            let name = camera.label(chinese: isChinese)
            if status.saving { return isChinese ? "\(name) · 正在保存…" : "\(name) · Saving…" }
            if status.recording { return "● REC " + elapsedText(status.elapsed) + " · " + name }
            return isChinese ? "相机：\(name) · 就绪" : "Camera: \(name) · Ready"
        }
        let count = isChinese ? "\(cameras.count) 台相机" : "\(cameras.count) cameras"
        if let first = recording.first, let status = first.status {
            return count + " · ● REC " + elapsedText(status.elapsed)
        }
        return count + (isChinese ? " · 就绪" : " · Ready")
    }
}

/// Every camera, from the scorer: start / stop, where each stands, tracking
/// and aim for the gimbal one; someone else's phone; a film from Photos.
struct GameCameraPanel: View {
    let sessionId: UUID
    @State private var controller = GameCameraController.shared
    @Environment(\.dismiss) private var dismiss
    @State private var invitation: GuestJoin?
    @State private var addingFilm = false

    var body: some View {
        NavigationStack {
            Form {
                let cameras = controller.cameraConnected ? controller.cameras : []
                if cameras.isEmpty {
                    Section {
                        Text(isChinese ? "没有连接的相机。在手机上打开这节课 → ⋯ → 比赛相机。"
                                       : "No camera connected. On a phone, open this session → ⋯ → Game Camera.")
                            .foregroundStyle(.secondary)
                    }
                } else {
                    Section {
                        if controller.remoteRecording {
                            Button(role: .destructive) { controller.requestStop() } label: {
                                Label(isChinese ? "全部停止录像" : (cameras.count > 1 ? "Stop every camera" : "Stop recording"),
                                      systemImage: "stop.circle.fill")
                            }
                            .accessibilityIdentifier("gameCamera.panel.stop")
                        } else {
                            Button { controller.requestStart() } label: {
                                Label(isChinese ? "全部开始录像" : (cameras.count > 1 ? "Start every camera" : "Start recording"),
                                      systemImage: "record.circle")
                            }
                            .accessibilityIdentifier("gameCamera.panel.start")
                        }
                    } footer: {
                        Text(GameCameraSettings.load().scope == .games
                             ? (isChinese ? "比赛页面打开时自动开始，最后一场比赛结束后自动停止。" : "They start by themselves when a game opens and stop after the last game ends.")
                             : (isChinese ? "整节课录像：课程进行中自动开始，课程结束时停止。" : "Whole session: they start while the session is under way and stop when it is completed."))
                    }
                    ForEach(cameras) { camera in cameraSection(camera) }
                }
                waitingSection
                Section {
                    Button { invitation = controller.guestInvitation(sessionId) } label: {
                        Label(isChinese ? "加一部别人的手机" : "Add someone's phone", systemImage: "qrcode")
                    }
                    .accessibilityIdentifier("gameCamera.panel.guest")
                    Button { addingFilm = true } label: {
                        Label(isChinese ? "从“照片”加一段录像…" : "Add a film from Photos…", systemImage: "photo.on.rectangle")
                    }
                    .accessibilityIdentifier("gameCamera.panel.addFilm")
                    NavigationLink { GameCameraSettingsView() } label: {
                        Label(isChinese ? "比赛相机设置" : "Game Camera settings", systemImage: "gearshape")
                    }
                } footer: {
                    Text(isChinese ? "别人的手机：扫码后用 Hoopsidian 拍摄，录像不进对方的“照片”，传到这台 iPad 后在对方手机上删除。"
                                   : "Someone else's phone scans the code and films with Hoopsidian. Its film never goes into their Photos: it comes to this iPad, then it is deleted there.")
                }
            }
            .navigationTitle(isChinese ? "比赛相机" : "Game Camera")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button(isChinese ? "完成" : "Done") { dismiss() } }
            }
            .sheet(item: $invitation) { join in GuestInvitationSheet(join: join) }
            .sheet(isPresented: $addingFilm) { AddGameFilmSheet(sessionId: sessionId, offer: nil) }
        }
    }

    @ViewBuilder
    private func cameraSection(_ camera: GameCameraController.RemoteCamera) -> some View {
        Section {
            if let status = camera.status {
                LabeledContent(isChinese ? "状态" : "State") {
                    TimelineView(.periodic(from: .now, by: 1)) { _ in
                        Text(status.saving ? (isChinese ? "正在保存…" : "Saving…")
                             : status.recording ? "● REC " + elapsedText(status.elapsed)
                             : (isChinese ? "就绪" : "Ready"))
                            .monospacedDigit()
                            .foregroundStyle(status.recording ? .red : .secondary)
                    }
                }
                Menu {
                    angleChoices(camera)
                } label: {
                    LabeledContent(isChinese ? "位置" : "Where", value: camera.angle.label(chinese: isChinese)
                                   + (camera.angle.isAnswered ? "" : (isChinese ? "（猜的）" : " (a guess)")))
                }
                .accessibilityIdentifier("gameCamera.panel.angle")
                if let battery = status.battery { LabeledContent(isChinese ? "电量" : "Battery", value: "\(battery)%") }
                if let free = status.freeMinutes {
                    LabeledContent(isChinese ? "可录时长" : "Room for", value: isChinese ? "约 \(free) 分钟" : "about \(free) min")
                }
                if let offset = camera.offset {
                    LabeledContent(isChinese ? "时钟差" : "Clock difference", value: String(format: "%.2f s", offset))
                }
                if let receiving = camera.receiving {
                    ProgressView(value: receiving) {
                        Text(isChinese ? "正在接收录像" : "Receiving the film")
                    }
                } else if let sending = status.sending {
                    ProgressView(value: sending) { Text(isChinese ? "对方正在发送录像" : "Their film is on its way") }
                }
                if camera.isGuest, let unsent = status.unsent, unsent > 0, camera.receiving == nil {
                    Text(isChinese ? "对方手机上还有 \(unsent) 段录像没发来：请靠近，并保持两边都打开 Hoopsidian。"
                                   : "\(unsent) film\(unsent == 1 ? "" : "s") still on their phone — stay close with Hoopsidian open on both.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                if let warning = status.warning { Text(warning).foregroundStyle(.orange) }
                if camera.hasGimbal {
                    Button { controller.setTracking(status.gimbal != "tracking") } label: {
                        Label(status.gimbal == "tracking" ? (isChinese ? "关闭云台跟踪" : "Turn tracking off")
                                                           : (isChinese ? "打开云台跟踪" : "Turn tracking on"),
                              systemImage: "figure.basketball")
                    }
                    HStack {
                        AimButton(direction: .cameraLeft) { controller.aim($0) }
                        Spacer()
                        Text(isChinese ? "按住转向，松开后恢复自动跟踪" : "Hold to turn; let go and it follows the play again")
                            .font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center)
                        Spacer()
                        AimButton(direction: .cameraRight) { controller.aim($0) }
                    }
                }
            } else {
                Text(isChinese ? "正在连接…" : "Connecting…").foregroundStyle(.secondary)
            }
        } header: {
            Text(camera.label(chinese: isChinese) + (camera.isGuest ? (isChinese ? " · 别人的手机" : " · someone else's phone") : ""))
        }
    }

    @ViewBuilder
    private func angleChoices(_ camera: GameCameraController.RemoteCamera) -> some View {
        let by = camera.angle.by
        if !camera.isGuest {
            Button(isChinese ? "在云台上" : "On the Chameleon") { controller.setAngle(GameCameraAngle(mount: .gimbal, by: by), of: camera) }
        }
        Button(isChinese ? "三脚架 · 边线" : "Tripod · Sideline") { controller.setAngle(GameCameraAngle(mount: .tripod, place: .sideline, by: by), of: camera) }
        Button(isChinese ? "三脚架 · 角落" : "Tripod · Corner") { controller.setAngle(GameCameraAngle(mount: .tripod, place: .corner, by: by), of: camera) }
        Button(isChinese ? "三脚架 · 篮下底线" : "Tripod · Behind the basket") { controller.setAngle(GameCameraAngle(mount: .tripod, place: .baseline, by: by), of: camera) }
        Button(isChinese ? "手持" : "Handheld") { controller.setAngle(GameCameraAngle(mount: .handheld, by: by), of: camera) }
    }

    @ViewBuilder
    private var waitingSection: some View {
        let waiting = controller.waitingOffers.filter { offer in
            offer.sessionId == sessionId && !controller.cameras.contains { $0.receiving != nil }
        }
        if !waiting.isEmpty {
            Section {
                ForEach(waiting) { offer in
                    WaitingFilmRow(sessionId: sessionId, offer: offer)
                }
            } header: {
                Text(isChinese ? "还没收到的录像" : "Films still to come")
            } footer: {
                Text(isChinese ? "对方可以用隔空投送发过来（会存进这台 iPad 的“照片”），再在这里找到它。"
                               : "They can AirDrop it instead (it lands in this iPad's Photos) — then find it here.")
            }
        }
    }
}

/// A guest film the scorer was told about and has not got yet.
struct WaitingFilmRow: View {
    let sessionId: UUID
    let offer: GuestFilmOffer
    @State private var finding = false

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(offer.angle.label(chinese: isChinese)).font(.subheadline.weight(.semibold))
                Text(FilmStudy.length(offer.duration) + " · " + ByteCountFormatter.string(fromByteCount: offer.bytes, countStyle: .file))
                    .font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Button(isChinese ? "在“照片”里找" : "Find it in Photos") { finding = true }
                .accessibilityIdentifier("gameCamera.panel.find")
        }
        .sheet(isPresented: $finding) { AddGameFilmSheet(sessionId: sessionId, offer: offer) }
    }
}

// MARK: - Settings

struct GameCameraSettingsView: View {
    @State private var settings = GameCameraSettings.load()
    @State private var scanning = false

    var body: some View {
        Form {
            Section {
                Button { scanning = true } label: {
                    Label(isChinese ? "帮教练录像" : "Film for a coach", systemImage: "qrcode.viewfinder")
                }
                .accessibilityIdentifier("gameCamera.settings.scan")
            } footer: {
                Text(isChinese ? "扫对方 iPad 上的码，这台手机就成了对方的一台比赛相机。录像发给对方，不留在这里。"
                               : "Scan the code on their iPad and this phone becomes one of their game cameras. The film goes to them and is not kept here.")
            }
            Section {
                Picker(isChinese ? "录什么" : "Record", selection: $settings.scope) {
                    Text(isChinese ? "只录比赛" : "Games only").tag(GameCameraScope.games)
                    Text(isChinese ? "整节课" : "Whole session").tag(GameCameraScope.session)
                }
                .accessibilityIdentifier("gameCamera.settings.scope")
            } footer: {
                Text(settings.scope == .games
                     ? (isChinese ? "第一场比赛打开时开始，“下一场”继续录，最后一场结束后停止。" : "Starts when the first game opens, keeps rolling through Next Game, stops after the last game ends.")
                     : (isChinese ? "课程进行中一直录，课程结束时停止。存储和电量大约是三倍。" : "Records while the session is under way and stops when it is completed — about three times the storage and battery."))
            }
            Section {
                Picker(isChinese ? "精彩片段" : "Highlights", selection: $settings.highlights) {
                    Text(isChinese ? "链接片段" : "Linked clips").tag(GameHighlightsMode.linked)
                    Text(isChinese ? "存进“照片”" : "Copies in Photos").tag(GameHighlightsMode.copies)
                }
                .accessibilityIdentifier("gameCamera.settings.highlights")
            } footer: {
                Text(settings.highlights == .linked
                     ? (isChinese ? "整场录像只存一份，片段指向它；分享时才生成视频文件。" : "One film in Photos; each clip points into it. A video file is made only when you share.")
                     : (isChinese ? "每个片段也存成一段视频，放进学员的相簿和媒体库。文件多，占用更多 iCloud 空间。" : "Every clip is also saved as a video in the athlete's album and media. Many files, more iCloud storage."))
            }
            Section {
                Picker(isChinese ? "片段开始（记录前）" : "Clip starts before the tap", selection: $settings.lead) {
                    ForEach(GameCameraSettings.leads, id: \.self) { Text(isChinese ? "\(Int($0)) 秒" : "\(Int($0)) s").tag($0) }
                }
                Picker(isChinese ? "片段结束（记录后）" : "Clip ends after the tap", selection: $settings.tail) {
                    ForEach(GameCameraSettings.tails, id: \.self) { Text(isChinese ? "\(Int($0)) 秒" : "\(Int($0)) s").tag($0) }
                }
            } header: {
                Text(isChinese ? "片段长度" : "Clip window")
            } footer: {
                Text(isChinese ? "记录总会晚几秒：低头、找人、确认。片段从记录前开始，涵盖整个回合。"
                               : "A tap always comes a few seconds late — look down, find the player, make sure. Clips start well before it to cover the possession.")
            }
            Section {
                Toggle(isChinese ? "4K 画质" : "Film in 4K", isOn: $settings.fourK)
                Toggle(isChinese ? "自动连接 XbotGo Chameleon" : "Connect the XbotGo Chameleon", isOn: $settings.autoGimbal)
            } footer: {
                Text(isChinese ? "4K 每小时约 15 GB，1080p 约 5 GB。使用云台前请关闭 XbotGo App：云台一次只连一台设备。"
                               : "4K takes about 15 GB an hour, 1080p about 5 GB. Close the XbotGo app first: the gimbal takes one connection at a time.")
            }
        }
        .navigationTitle(isChinese ? "比赛相机" : "Game Camera")
        .onChange(of: settings) { _, new in new.save() }
        .sheet(isPresented: $scanning) { GuestCodeScanner() }
    }
}
