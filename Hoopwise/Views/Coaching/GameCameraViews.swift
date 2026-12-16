import SwiftUI
import AVFoundation

// THE GAME CAMERA ON SCREEN (17 Dec 2026, Luther — the twenty-fifth sanctioned
// iPhone exception; Services/GameCamera/GameCameraController.swift says how it
// works). Three pieces:
// · GameCameraScreen — this device films (the phone on the Chameleon).
// · GameCameraBar — on the scorer's Games tab: the camera's state, and a tap
//   opens GameCameraPanel (start / stop, tracking, aim).
// · GameCameraSettingsView — Profile → Coaching → Game Camera.

private var isChinese: Bool { LocalizationManager.shared.currentLanguage == .chinese }

private func gimbalTitle(_ word: String) -> String {
    switch word {
    case "tracking": return isChinese ? "跟踪中" : "Tracking"
    case "connected": return isChinese ? "已连接" : "Connected"
    case "connecting": return isChinese ? "连接中…" : "Connecting…"
    case "searching": return isChinese ? "寻找云台…" : "Looking for the gimbal…"
    case "unavailable": return isChinese ? "蓝牙不可用" : "Bluetooth unavailable"
    default: return isChinese ? "未连接" : "Not connected"
    }
}

private func elapsedText(_ seconds: Double) -> String {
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
    @EnvironmentObject var dataManager: DataManager

    private var gimbal: ChameleonLink { controller.gimbal }
    private var recorder: GameCameraRecorder { controller.recorder }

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
            pill(systemImage: "scope", text: gimbalTitle(GameCameraController.gimbalWord(gimbal.state))
                 + (gimbal.battery.map { " · \($0)%" } ?? ""),
                 tint: gimbal.state == .tracking ? .green : (gimbal.isConnected ? .blue : .secondary))
                .onTapGesture { if !gimbal.isConnected { gimbal.connect() } }
                .accessibilityIdentifier("gameCamera.gimbal")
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

    private var bottomBar: some View {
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

// MARK: - The scorer

/// On the Games tab: the camera filming this session, when there is one.
struct GameCameraBar: View {
    let sessionId: UUID
    @State private var controller = GameCameraController.shared
    @State private var showingPanel = false

    var body: some View {
        if controller.cameraConnected, let status = controller.remote {
            Button { showingPanel = true } label: {
                HStack(spacing: 8) {
                    Image(systemName: "video.fill").foregroundStyle(status.recording ? .red : .secondary)
                    TimelineView(.periodic(from: .now, by: 1)) { _ in
                        Text(statusLine(status)).font(.subheadline.weight(.semibold)).monospacedDigit()
                    }
                    Spacer(minLength: 6)
                    Text(gimbalTitle(status.gimbal)).font(.caption).foregroundStyle(.secondary)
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

    private func statusLine(_ status: GameCameraStatus) -> String {
        let name = controller.cameraName ?? status.deviceName
        if status.saving { return isChinese ? "\(name) · 正在保存…" : "\(name) · Saving…" }
        if status.recording { return "● REC " + elapsedText(status.elapsed) + " · " + name }
        return isChinese ? "相机：\(name) · 就绪" : "Camera: \(name) · Ready"
    }
}

/// The camera, from the scorer: start / stop, tracking, aim.
struct GameCameraPanel: View {
    let sessionId: UUID
    @State private var controller = GameCameraController.shared
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                if let status = controller.remote {
                    Section {
                        LabeledContent(isChinese ? "相机" : "Camera", value: controller.cameraName ?? status.deviceName)
                        LabeledContent(isChinese ? "云台" : "Gimbal",
                                       value: gimbalTitle(status.gimbal) + (status.gimbalBattery.map { " · \($0)%" } ?? ""))
                        if let battery = status.battery { LabeledContent(isChinese ? "相机电量" : "Camera battery", value: "\(battery)%") }
                        if let free = status.freeMinutes {
                            LabeledContent(isChinese ? "可录时长" : "Room for", value: isChinese ? "约 \(free) 分钟" : "about \(free) min")
                        }
                        if let offset = controller.offset {
                            LabeledContent(isChinese ? "时钟差" : "Clock difference", value: String(format: "%.2f s", offset))
                        }
                        if let warning = status.warning { Text(warning).foregroundStyle(.orange) }
                    }
                    Section {
                        if status.recording {
                            Button(role: .destructive) { controller.requestStop() } label: {
                                Label(isChinese ? "停止录像" : "Stop recording", systemImage: "stop.circle.fill")
                            }
                            .accessibilityIdentifier("gameCamera.panel.stop")
                        } else {
                            Button { controller.requestStart() } label: {
                                Label(isChinese ? "开始录像" : "Start recording", systemImage: "record.circle")
                            }
                            .disabled(status.saving)
                            .accessibilityIdentifier("gameCamera.panel.start")
                        }
                        Button { controller.setTracking(status.gimbal != "tracking") } label: {
                            Label(status.gimbal == "tracking" ? (isChinese ? "关闭云台跟踪" : "Turn tracking off")
                                                               : (isChinese ? "打开云台跟踪" : "Turn tracking on"),
                                  systemImage: "figure.basketball")
                        }
                        .disabled(status.gimbal == "off" || status.gimbal == "unavailable" || status.gimbal == "searching")
                    } footer: {
                        Text(GameCameraSettings.load().scope == .games
                             ? (isChinese ? "比赛页面打开时自动开始，最后一场比赛结束后自动停止。" : "It starts by itself when a game opens and stops after the last game ends.")
                             : (isChinese ? "整节课录像：课程进行中自动开始，课程结束时停止。" : "Whole session: it starts while the session is under way and stops when it is completed."))
                    }
                    Section(isChinese ? "手动转向（按住）" : "Aim by hand (hold)") {
                        HStack {
                            AimButton(direction: .cameraLeft, enabled: status.gimbal == "connected" || status.gimbal == "tracking") { controller.aim($0) }
                            Spacer()
                            Text(isChinese ? "松开后云台恢复自动跟踪" : "Let go and the gimbal follows the play again")
                                .font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center)
                            Spacer()
                            AimButton(direction: .cameraRight, enabled: status.gimbal == "connected" || status.gimbal == "tracking") { controller.aim($0) }
                        }
                    }
                } else {
                    Text(isChinese ? "相机已断开" : "The camera is not connected").foregroundStyle(.secondary)
                }
                Section {
                    NavigationLink { GameCameraSettingsView() } label: {
                        Label(isChinese ? "比赛相机设置" : "Game Camera settings", systemImage: "gearshape")
                    }
                }
            }
            .navigationTitle(isChinese ? "比赛相机" : "Game Camera")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button(isChinese ? "完成" : "Done") { dismiss() } }
            }
        }
    }
}

// MARK: - Settings

struct GameCameraSettingsView: View {
    @State private var settings = GameCameraSettings.load()

    var body: some View {
        Form {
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
    }
}
