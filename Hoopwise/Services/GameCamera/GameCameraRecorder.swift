import Foundation
import AVFoundation
import UIKit
import Observation

// THE GAME CAMERA'S RECORDER (17 Dec 2026). The phone on the gimbal films the
// game with its back wide camera (1×), 1080p or 4K, with sound. The film is
// written to a file in the app first (Documents/GameFilm) and moved into
// Photos when it stops; a file that could not be saved stays there and is
// saved the next time the camera opens — a game's film is never lost to a
// refused permission.
//
// THE START TIME. The recording reports the timestamp of its first frame on
// the capture clock; that is turned into wall time at once, so the film's
// first frame is known to the millisecond (the highlights depend on it).
@MainActor
@Observable
final class GameCameraRecorder: NSObject {
    nonisolated let session = AVCaptureSession()
    let previewLayer: AVCaptureVideoPreviewLayer
    private let output = AVCaptureMovieFileOutput()
    private let queue = DispatchQueue(label: "hoopwise.game-camera")

    private(set) var isRunning = false
    private(set) var isRecording = false
    /// The first frame, on this device's clock.
    private(set) var startedAt: Date?
    private(set) var message: String?
    private(set) var fourK = false

    @ObservationIgnored private var device: AVCaptureDevice?
    @ObservationIgnored private var rotation: AVCaptureDevice.RotationCoordinator?
    @ObservationIgnored private var rotationObservation: NSKeyValueObservation?
    @ObservationIgnored private var finished: CheckedContinuation<Recording?, Never>?
    @ObservationIgnored private var configured = false

    /// A finished recording.
    struct Recording {
        let url: URL
        let start: Date
        let duration: Double
    }

    override init() {
        previewLayer = AVCaptureVideoPreviewLayer(session: session)
        previewLayer.videoGravity = .resizeAspect
        super.init()
    }

    private var chinese: Bool { LocalizationManager.shared.currentLanguage == .chinese }

    /// Where films wait before they reach Photos.
    static var folder: URL {
        let url = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("GameFilm", isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    /// Films still waiting to be saved into Photos.
    static var waitingFiles: [URL] {
        ((try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? [])
            .filter { $0.pathExtension.lowercased() == "mov" }
    }

    // MARK: Camera

    /// Asks for the camera and microphone, sets up and starts the picture.
    func start(fourK: Bool) async -> Bool {
        guard await Self.allowed(.video) else {
            message = chinese ? "需要相机权限（设置 › Hoopsidian）" : "Camera access is off (Settings › Hoopsidian)"
            return false
        }
        let sound = await Self.allowed(.audio)
        if !configured || self.fourK != fourK {
            guard configure(fourK: fourK, sound: sound) else { return false }
        }
        let session = self.session
        await withCheckedContinuation { (done: CheckedContinuation<Void, Never>) in
            queue.async {
                if !session.isRunning { session.startRunning() }
                done.resume()
            }
        }
        isRunning = true
        return true
    }

    /// Stops the picture (never while recording).
    func stop() {
        guard !isRecording else { return }
        let session = self.session
        queue.async { if session.isRunning { session.stopRunning() } }
        isRunning = false
    }

    private static func allowed(_ type: AVMediaType) async -> Bool {
        switch AVCaptureDevice.authorizationStatus(for: type) {
        case .authorized: return true
        case .notDetermined: return await AVCaptureDevice.requestAccess(for: type)
        default: return false
        }
    }

    private func configure(fourK: Bool, sound: Bool) -> Bool {
        session.beginConfiguration()
        defer { session.commitConfiguration() }
        for input in session.inputs { session.removeInput(input) }
        guard let camera = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back),
              let input = try? AVCaptureDeviceInput(device: camera), session.canAddInput(input) else {
            message = chinese ? "找不到后置相机" : "No back camera"
            return false
        }
        session.addInput(input)
        if sound, let mic = AVCaptureDevice.default(for: .audio),
           let audio = try? AVCaptureDeviceInput(device: mic), session.canAddInput(audio) {
            session.addInput(audio)
        }
        let preset: AVCaptureSession.Preset = fourK ? .hd4K3840x2160 : .hd1920x1080
        session.sessionPreset = session.canSetSessionPreset(preset) ? preset : .high
        if !session.outputs.contains(output), session.canAddOutput(output) { session.addOutput(output) }
        device = camera
        self.fourK = fourK && session.sessionPreset == .hd4K3840x2160
        // Level with the horizon whichever way the phone sits on the gimbal.
        let coordinator = AVCaptureDevice.RotationCoordinator(device: camera, previewLayer: previewLayer)
        rotation = coordinator
        rotationObservation = coordinator.observe(\.videoRotationAngleForHorizonLevelPreview, options: [.initial, .new]) { [weak self] c, _ in
            let angle = c.videoRotationAngleForHorizonLevelPreview
            Task { @MainActor in
                guard let connection = self?.previewLayer.connection, connection.isVideoRotationAngleSupported(angle) else { return }
                connection.videoRotationAngle = angle
            }
        }
        configured = true
        return true
    }

    // MARK: Recording

    /// Minutes of film the free storage holds at this quality.
    var freeMinutes: Int? {
        let home = URL(fileURLWithPath: NSHomeDirectory())
        guard let free = try? home.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
            .volumeAvailableCapacityForImportantUsage else { return nil }
        let perMinute: Int64 = fourK ? 260_000_000 : 85_000_000
        return Int(free / perMinute)
    }

    func startRecording() {
        guard isRunning, !isRecording else { return }
        if let angle = rotation?.videoRotationAngleForHorizonLevelCapture,
           let connection = output.connection(with: .video), connection.isVideoRotationAngleSupported(angle) {
            connection.videoRotationAngle = angle
        }
        let url = Self.folder.appendingPathComponent("game-\(Int(Date().timeIntervalSince1970)).mov")
        startedAt = nil
        isRecording = true
        message = nil
        output.startRecording(to: url, recordingDelegate: self)
        UIApplication.shared.isIdleTimerDisabled = true
    }

    /// Stops and gives back the film (nil when nothing was recorded).
    func stopRecording() async -> Recording? {
        guard isRecording else { return nil }
        return await withCheckedContinuation { continuation in
            finished = continuation
            output.stopRecording()
        }
    }

    fileprivate func didStart(at date: Date) {
        if startedAt == nil { startedAt = date }
    }

    fileprivate func didFinish(_ url: URL, error: Error?) {
        isRecording = false
        let start = startedAt ?? Date()
        let continuation = finished
        finished = nil
        Task { @MainActor in
            let asset = AVURLAsset(url: url)
            let seconds = (try? await asset.load(.duration))?.seconds ?? 0
            let ok = FileManager.default.fileExists(atPath: url.path) && seconds > 0
            if !ok {
                self.message = self.chinese ? "录像没有保存下来" : "The recording could not be saved"
                if let error { debugLog("🎥 game camera: \(error)") }
            }
            continuation?.resume(returning: ok ? Recording(url: url, start: start, duration: seconds) : nil)
        }
    }
}

extension GameCameraRecorder: AVCaptureFileOutputRecordingDelegate {
    nonisolated func fileOutput(_ output: AVCaptureFileOutput, didStartRecordingTo fileURL: URL,
                                startPTS: CMTime, from connections: [AVCaptureConnection]) {
        // The first frame's capture-clock time, turned into wall time now.
        let clock = session.synchronizationClock ?? CMClockGetHostTimeClock()
        let lag = CMTimeSubtract(CMClockGetTime(clock), startPTS).seconds
        let start = Date().addingTimeInterval(-(lag.isFinite ? max(0, lag) : 0))
        Task { @MainActor in self.didStart(at: start) }
    }

    nonisolated func fileOutput(_ output: AVCaptureFileOutput, didStartRecordingTo fileURL: URL,
                                from connections: [AVCaptureConnection]) {
        let now = Date()
        Task { @MainActor in self.didStart(at: now) }
    }

    nonisolated func fileOutput(_ output: AVCaptureFileOutput, didFinishRecordingTo outputFileURL: URL,
                                from connections: [AVCaptureConnection], error: Error?) {
        Task { @MainActor in self.didFinish(outputFileURL, error: error) }
    }
}
