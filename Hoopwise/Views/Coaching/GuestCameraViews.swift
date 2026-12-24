import SwiftUI
import AVFoundation
import Photos
import PhotosUI
import CoreImage.CIFilterBuiltins
import VisionKit
import Vision

// SOMEONE ELSE'S PHONE AS A GAME CAMERA (17 Dec 2026, Luther — multicam; the
// twenty-fifth sanctioned iPhone exception; Services/GameCamera/
// GameCameraController.swift and Shared/Camera/GuestFilms.swift say how).
// · GuestInvitationSheet — the iPad shows a QR code for the session.
// · GuestCameraLauncher — a scanned code (`hoopwise://camera/join?…`, from the
//   iPhone's own Camera or Hoopsidian's "Film for a coach") opens
//   GuestCameraScreen ABOVE everything — onboarding included: a parent who
//   installed Hoopsidian to film a game never has to set it up.
// · GuestCameraScreen — films for the coach; the film is sent to the iPad,
//   then deleted here; never in this phone's Photos.
// · AddGameFilmSheet — the iPad files a film from its Photos (a guest's film
//   that came by AirDrop, or any video of the game).

private var isChinese: Bool { LocalizationManager.shared.currentLanguage == .chinese }

/// Opens the guest camera from a scanned code, wherever the app is.
@MainActor
@Observable
final class GuestCameraLauncher {
    static let shared = GuestCameraLauncher()
    var join: GuestJoin?

    /// A `hoopwise://camera/join` link: opens the guest camera.
    func open(_ url: URL) -> Bool {
        guard let join = GuestJoin(url: url) else { return false }
        self.join = join
        return true
    }

    /// At launch: a film this phone recorded for a coach and never sent.
    func reopenUnsent() {
        GuestFilmStore.prune()
        if join == nil, let entry = GuestFilmStore.all().first { join = entry.join }
    }
}

// MARK: - The iPad's code

struct GuestInvitationSheet: View {
    let join: GuestJoin
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            VStack(spacing: 18) {
                Text(isChinese ? "用对方手机的相机扫这个码" : "Scan this with the other phone's Camera")
                    .font(.title3.weight(.semibold)).multilineTextAlignment(.center)
                if let image = Self.qr(join.url.absoluteString) {
                    Image(uiImage: image)
                        .interpolation(.none)
                        .resizable()
                        .scaledToFit()
                        .frame(maxWidth: 280, maxHeight: 280)
                        .padding(16)
                        .background(.white, in: RoundedRectangle(cornerRadius: 18))
                        .accessibilityIdentifier("gameCamera.guest.qr")
                }
                VStack(alignment: .leading, spacing: 8) {
                    row("1", isChinese ? "对方需要装好 Hoopsidian（目前通过 TestFlight）。" : "They need Hoopsidian installed (TestFlight for now).")
                    row("2", isChinese ? "扫码后点“在 Hoopsidian 中打开”。也可以在 Hoopsidian 里选“帮教练录像”再扫。"
                                       : "Scan, then tap Open in Hoopsidian — or in Hoopsidian, Film for a coach.")
                    row("3", isChinese ? "比赛开始时它会和其他相机一起自动录像。" : "It starts and stops with your other cameras.")
                    row("4", isChinese ? "录像不会进对方的“照片”：结束后传到这台 iPad，再从对方手机上删除。"
                                       : "The film never goes into their Photos: afterwards it comes to this iPad, then it is deleted there.")
                }
                .font(.subheadline)
                .frame(maxWidth: 460, alignment: .leading)
                Text(isChinese ? "这个码 7 天内有效，只用于这节课。" : "The code works for this session, for 7 days.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            .padding(24)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .navigationTitle(isChinese ? "加一部别人的手机" : "Add someone's phone")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button(isChinese ? "完成" : "Done") { dismiss() } }
            }
        }
    }

    private func row(_ number: String, _ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text(number).font(.subheadline.weight(.bold)).foregroundStyle(.secondary)
            Text(text)
        }
    }

    static func qr(_ text: String) -> UIImage? {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(text.utf8)
        filter.correctionLevel = "M"
        guard let output = filter.outputImage?.transformed(by: CGAffineTransform(scaleX: 12, y: 12)),
              let cg = CIContext().createCGImage(output, from: output.extent) else { return nil }
        return UIImage(cgImage: cg)
    }
}

// MARK: - The guest's phone

struct GuestCameraScreen: View {
    let join: GuestJoin
    @Environment(\.dismiss) private var dismiss
    @State private var controller = GameCameraController.shared
    @State private var confirmingClose = false
    @State private var changingAngle = false
    @State private var deleting: GuestFilmStore.Entry?

    private var recorder: GameCameraRecorder { controller.recorder }
    private var connected: Bool { !controller.scorerNames.isEmpty }
    private var unsent: [GuestFilmStore.Entry] { controller.unsent }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            GameCameraPreview(layer: recorder.previewLayer).ignoresSafeArea()
            VStack(spacing: 10) {
                topBar
                if let warning = controller.warning ?? recorder.message {
                    Text(warning)
                        .font(.footnote.weight(.semibold))
                        .padding(.horizontal, 12).padding(.vertical, 6)
                        .background(.orange.opacity(0.9), in: Capsule())
                        .foregroundStyle(.white)
                }
                if !controller.angle.isAnswered || changingAngle {
                    AngleSetupCard(current: controller.angle, guest: true) { answer in
                        controller.setAngle(answer)
                        changingAngle = false
                    }
                }
                Spacer()
                filmsPanel
                bottomBar
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
        }
        .statusBarHidden()
        .persistentSystemOverlays(.hidden)
        .task { await controller.becomeGuest(join) }
        .alert(isChinese ? "停止录像？" : "Stop recording?", isPresented: $confirmingClose) {
            Button(isChinese ? "停止" : "Stop", role: .destructive) { close() }
            Button(isChinese ? "继续录像" : "Keep recording", role: .cancel) {}
        } message: {
            Text(isChinese ? "录像会留在这台手机上，等教练的 iPad 在旁边时再发过去。" : "The film stays on this phone until the coach's iPad is close enough to receive it.")
        }
        .confirmationDialog(isChinese ? "删除这段录像？" : "Delete this film?", isPresented: Binding(
            get: { deleting != nil }, set: { if !$0 { deleting = nil } }), titleVisibility: .visible) {
            Button(isChinese ? "删除" : "Delete", role: .destructive) {
                if let entry = deleting { controller.deleteGuestFilm(entry.id) }
                deleting = nil
            }
        } message: {
            Text(isChinese ? "教练还没收到它。删除后就没有了。" : "The coach does not have it yet. Once deleted it is gone.")
        }
    }

    private func close() {
        Task {
            await controller.leaveCamera()
            GuestCameraLauncher.shared.join = nil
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
            .accessibilityIdentifier("guestCamera.close")
            VStack(alignment: .leading, spacing: 1) {
                Text(isChinese ? "帮教练录像" : "FILMING FOR A COACH").font(.caption2.weight(.heavy)).foregroundStyle(.white.opacity(0.7))
                Text(connected
                     ? (controller.coachName.map { isChinese ? "已连接：\($0) 教练" : "Linked to Coach \($0)" } ?? (isChinese ? "已连接教练的 iPad" : "Linked to the coach's iPad"))
                     : (isChinese ? "正在找教练的 iPad…" : "Looking for the coach's iPad…"))
                    .font(.subheadline.weight(.semibold)).lineLimit(1)
            }
            Spacer(minLength: 8)
            AnglePill(angle: controller.angle) { changingAngle.toggle() }
            if let free = recorder.freeMinutes {
                Label(isChinese ? "约 \(free) 分钟" : "\(free) min", systemImage: "internaldrive")
                    .font(.caption.weight(.semibold))
                    .padding(.horizontal, 10).padding(.vertical, 7)
                    .background(.ultraThinMaterial, in: Capsule())
            }
        }
        .foregroundStyle(.white)
    }

    @ViewBuilder
    private var filmsPanel: some View {
        if let sending = controller.sending {
            VStack(alignment: .leading, spacing: 6) {
                Text(isChinese ? "正在发给教练的 iPad · \(Int((sending * 100).rounded()))%" : "Sending to the coach's iPad · \(Int((sending * 100).rounded()))%")
                    .font(.subheadline.weight(.semibold))
                ProgressView(value: sending).tint(.white)
                Text(isChinese ? "两边都保持打开 Hoopsidian，并靠近一点。" : "Keep Hoopsidian open on both, and stay close.")
                    .font(.caption).foregroundStyle(.white.opacity(0.8))
            }
            .padding(14)
            .frame(maxWidth: 560, alignment: .leading)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16))
            .foregroundStyle(.white)
            .accessibilityIdentifier("guestCamera.sending")
        } else if !unsent.isEmpty, !recorder.isRecording {
            VStack(alignment: .leading, spacing: 10) {
                Text(isChinese ? "还没发给教练" : "Not with the coach yet").font(.subheadline.weight(.semibold))
                ForEach(unsent) { entry in
                    HStack(spacing: 8) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(FilmStudy.length(entry.offer.duration) + " · " + entry.offer.angle.label(chinese: isChinese))
                                .font(.subheadline)
                            Text((isChinese ? "到这天自动删除：" : "Deleted by itself on ")
                                 + GuestFilmStore.deletion(of: entry).formatted(date: .abbreviated, time: .omitted))
                                .font(.caption).foregroundStyle(.white.opacity(0.7))
                        }
                        Spacer()
                        Button(isChinese ? "再发" : "Send") { controller.sendNextFilm() }
                            .disabled(!connected)
                            .accessibilityIdentifier("guestCamera.send")
                        ShareLink(item: GuestFilmStore.url(of: entry.offer)) {
                            Image(systemName: "square.and.arrow.up")
                        }
                        .accessibilityLabel(isChinese ? "隔空投送" : "AirDrop")
                        Button { deleting = entry } label: { Image(systemName: "trash") }
                            .accessibilityLabel(isChinese ? "删除" : "Delete")
                    }
                }
                Text(isChinese ? "不在旁边也行：用隔空投送发给教练的 iPad，教练收到后再删除这里的。"
                               : "Not close? AirDrop it to the coach's iPad, then delete it here once they have it.")
                    .font(.caption).foregroundStyle(.white.opacity(0.75))
            }
            .padding(14)
            .frame(maxWidth: 560, alignment: .leading)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16))
            .foregroundStyle(.white)
            .accessibilityIdentifier("guestCamera.unsent")
        } else if controller.sentCount > 0, !recorder.isRecording {
            Label(isChinese ? "已发给教练 · 已从这台手机删除" : "Sent to the coach ✓ · deleted from this phone",
                  systemImage: "checkmark.circle.fill")
                .font(.subheadline.weight(.semibold))
                .padding(12).background(.ultraThinMaterial, in: Capsule())
                .foregroundStyle(.white)
                .accessibilityIdentifier("guestCamera.sent")
        } else if !recorder.isRecording {
            Text(isChinese ? "比赛开始时会自动录像。录像不会进你的“照片”：传给教练后就从这里删除。"
                           : "It starts by itself when the game begins. The film never goes into your Photos — it is sent to the coach, then deleted here.")
                .font(.footnote)
                .multilineTextAlignment(.center)
                .padding(12)
                .frame(maxWidth: 520)
                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 14))
                .foregroundStyle(.white)
        }
    }

    private var bottomBar: some View {
        HStack {
            Spacer()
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
            .accessibilityIdentifier("guestCamera.record")
            Spacer()
        }
        .foregroundStyle(.white)
    }
}

// MARK: - Scanning the code inside Hoopsidian

/// "Film for a coach": scans the iPad's code with the camera.
struct GuestCodeScanner: View {
    @Environment(\.dismiss) private var dismiss
    @State private var problem: String?

    var body: some View {
        NavigationStack {
            Group {
                if DataScannerViewController.isSupported && DataScannerViewController.isAvailable {
                    QRScannerView { text in
                        guard let url = URL(string: text), GuestJoin(url: url) != nil else {
                            problem = isChinese ? "这不是 Hoopsidian 比赛相机的码" : "That is not a Hoopsidian game camera code"
                            return
                        }
                        dismiss()
                        Task { @MainActor in
                            try? await Task.sleep(for: .milliseconds(400))
                            _ = GuestCameraLauncher.shared.open(url)
                        }
                    }
                    .ignoresSafeArea(edges: .bottom)
                } else {
                    Text(isChinese ? "这台设备不能扫码：请用相机 App 扫。" : "This device cannot scan here — use the Camera app instead.")
                        .foregroundStyle(.secondary).padding()
                }
            }
            .overlay(alignment: .bottom) {
                if let problem {
                    Text(problem).font(.footnote.weight(.semibold)).padding(10)
                        .background(.orange, in: Capsule()).foregroundStyle(.white).padding(.bottom, 30)
                }
            }
            .navigationTitle(isChinese ? "扫教练 iPad 上的码" : "Scan the code on the coach's iPad")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(isChinese ? "取消" : "Cancel") { dismiss() } }
            }
        }
    }
}

private struct QRScannerView: UIViewControllerRepresentable {
    let found: (String) -> Void

    func makeUIViewController(context: Context) -> DataScannerViewController {
        let scanner = DataScannerViewController(recognizedDataTypes: [.barcode(symbologies: [.qr])],
                                                qualityLevel: .balanced, isHighlightingEnabled: true)
        scanner.delegate = context.coordinator
        try? scanner.startScanning()
        return scanner
    }

    func updateUIViewController(_ controller: DataScannerViewController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(found: found) }

    final class Coordinator: NSObject, DataScannerViewControllerDelegate {
        let found: (String) -> Void
        init(found: @escaping (String) -> Void) { self.found = found }

        func dataScanner(_ dataScanner: DataScannerViewController, didAdd addedItems: [RecognizedItem],
                         allItems: [RecognizedItem]) {
            for item in addedItems {
                if case .barcode(let code) = item, let text = code.payloadStringValue {
                    found(text)
                    return
                }
            }
        }
    }
}

// MARK: - A film from Photos

/// Files a video from this device's Photos into the session's game: a
/// guest's film that came by AirDrop (`offer` — its timing is known), or any
/// video of the game (placed by its own date, then lined up by sound).
struct AddGameFilmSheet: View {
    let sessionId: UUID
    let offer: GuestFilmOffer?
    @EnvironmentObject var dataManager: DataManager
    @Environment(\.dismiss) private var dismiss
    @State private var item: PhotosPickerItem?
    @State private var picked: (media: VaultPhoto, duration: Double, date: Date?)?
    @State private var angle = GameCameraAngle(mount: .tripod, place: .corner)
    @State private var problem: String?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    PhotosPicker(selection: $item, matching: .videos, photoLibrary: .shared()) {
                        Label(picked == nil ? (isChinese ? "选一段视频" : "Choose a video")
                                            : (isChinese ? "换一段视频" : "Choose another video"),
                              systemImage: "film")
                    }
                    .accessibilityIdentifier("addGameFilm.pick")
                    if let picked {
                        LabeledContent(isChinese ? "时长" : "Length", value: FilmStudy.length(picked.duration))
                        if let date = picked.date {
                            LabeledContent(isChinese ? "拍摄时间" : "Filmed", value: date.formatted(date: .abbreviated, time: .standard))
                        }
                    }
                    if let problem { Text(problem).foregroundStyle(.orange) }
                } footer: {
                    Text(offer != nil
                         ? (isChinese ? "选对方隔空投送过来的那段视频：时间已经知道，会直接对齐。" : "Choose the video they AirDropped: its timing is already known, so it lines up by itself.")
                         : (isChinese ? "任何拍到这场比赛的视频都可以：先按视频自己的时间放，再用声音和其他角度对齐。"
                                      : "Any video of this game works: it is placed by its own date, then lined up with the other angles by sound."))
                }
                if offer == nil {
                    Section(isChinese ? "在哪里拍的" : "Where it was filmed") {
                        Picker(isChinese ? "位置" : "Where", selection: $angle) {
                            Text(isChinese ? "三脚架 · 边线" : "Tripod · Sideline").tag(GameCameraAngle(mount: .tripod, place: .sideline))
                            Text(isChinese ? "三脚架 · 角落" : "Tripod · Corner").tag(GameCameraAngle(mount: .tripod, place: .corner))
                            Text(isChinese ? "三脚架 · 篮下底线" : "Tripod · Behind the basket").tag(GameCameraAngle(mount: .tripod, place: .baseline))
                            Text(isChinese ? "手持" : "Handheld").tag(GameCameraAngle(mount: .handheld))
                            Text(isChinese ? "云台" : "Gimbal").tag(GameCameraAngle(mount: .gimbal))
                        }
                    }
                }
            }
            .navigationTitle(isChinese ? "加一段录像" : "Add a film")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(isChinese ? "取消" : "Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(isChinese ? "加入" : "Add") { add() }
                        .disabled(picked == nil)
                        .accessibilityIdentifier("addGameFilm.add")
                }
            }
            .onChange(of: item) { _, new in Task { await load(new) } }
        }
    }

    private func load(_ item: PhotosPickerItem?) async {
        problem = nil
        guard let id = item?.itemIdentifier, await PhotoVault.requestAccess(),
              let media = PhotoVault.entries(localIds: [id], sessionId: sessionId).first,
              let asset = PHAsset.fetchAssets(withLocalIdentifiers: [id], options: nil).firstObject else {
            problem = isChinese ? "读不到这段视频" : "That video could not be read"
            picked = nil
            return
        }
        picked = (media, asset.duration, asset.creationDate)
    }

    private func add() {
        guard let picked else { return }
        if let offer {
            GameCameraController.shared.fileFromPhotos(picked.media, offer: offer)
        } else {
            let session = dataManager.sessionEvents.first { $0.id == sessionId }
            var answered = angle
            answered.confirmed = true
            dataManager.fileGameFilm(media: picked.media, sessionId: sessionId,
                                     start: picked.date ?? session?.startTime ?? Date(), duration: picked.duration,
                                     angle: answered, offset: 0, settings: GameCameraSettings.load().film,
                                     alignedBy: "date")
        }
        dismiss()
    }
}
