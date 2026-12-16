import Foundation
import UIKit
import Observation
import MultipeerConnectivity

// THE GAME CAMERA (17 Dec 2026, Luther: "iPhone records, iPad scores: both
// are mine … the iPhone sits on the gimbal, so it would hold the Bluetooth
// link, and the iPad would send it start and stop").
//
// One controller, two roles:
// · CAMERA — the device on the Chameleon, with the Game Camera screen open
//   for a session. It holds the gimbal (ChameleonLink), records
//   (GameCameraRecorder), advertises itself to scorers, obeys start / stop /
//   tracking / aim, and after Stop saves the film into Photos, makes it a
//   game film (Film Study) and cuts its highlights.
// · SCORER — any device with that session's page open. It finds the camera,
//   measures the clock difference, and starts and stops it with the games:
//   GAMES ONLY (the default): Start when a live game screen opens, keep
//   rolling through Next Game, Stop 20 s after the live screen closes with no
//   game under way. WHOLE SESSION: Start while the session is under way, Stop
//   when it is completed. Either device can start and stop by hand. A lost
//   link never stops a recording.
@MainActor
@Observable
final class GameCameraController {
    static let shared = GameCameraController()

    enum Mode: Equatable {
        case idle
        case camera(UUID)
        case scorer(UUID)
    }

    private(set) var mode: Mode = .idle

    // MARK: Camera side

    let recorder = GameCameraRecorder()
    var gimbal: ChameleonLink { ChameleonLink.shared }
    private(set) var scorerNames: [String] = []
    private(set) var saving = false
    private(set) var lastFilmId: UUID?
    private(set) var warning: String?
    /// The settings and clock offset of the recording under way.
    @ObservationIgnored private var recordingSettings = GameCameraSettings()
    @ObservationIgnored private var recordingOffset: Double = 0
    @ObservationIgnored private var readout: [GameFilmReadout.Sample] = []

    // MARK: Scorer side

    /// What the camera last said.
    private(set) var remote: GameCameraStatus?
    private(set) var cameraName: String?
    /// The camera's clock minus this device's.
    private(set) var offset: Double?
    @ObservationIgnored private var liveOpen = false
    @ObservationIgnored private var stopTask: Task<Void, Never>?
    @ObservationIgnored private var pings: [UUID: Date] = [:]
    @ObservationIgnored private var samples: [ClockSync.Sample] = []

    @ObservationIgnored private var link: GameCameraLink?
    @ObservationIgnored private var statusTimer: Timer?

    private var chinese: Bool { LocalizationManager.shared.currentLanguage == .chinese }
    private var dataManager: SwiftDataManager { SwiftDataManager.shared }

    var isCamera: Bool { if case .camera = mode { return true }; return false }
    var cameraConnected: Bool { if case .scorer = mode { return remote != nil && !(link?.peers.isEmpty ?? true) }; return false }
    var remoteRecording: Bool { cameraConnected && remote?.recording == true }

    // MARK: - Camera

    /// This device films the session.
    func becomeCamera(_ sessionId: UUID) async {
        if case .scorer = mode { leave() }
        mode = .camera(sessionId)
        warning = nil
        let settings = GameCameraSettings.load()
        _ = await recorder.start(fourK: settings.fourK)
        if settings.autoGimbal { gimbal.connect() }
        startLink(.camera, sessionId)
        gimbal.onReading = { [weak self] reading, at in self?.record(reading, at: at) }
        statusTimer?.invalidate()
        statusTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.broadcastStatus() }
        }
        UIDevice.current.isBatteryMonitoringEnabled = true
        UIApplication.shared.isIdleTimerDisabled = true
        await saveWaitingFiles(sessionId)
    }

    /// The camera screen closes (the caller asks first while recording).
    func leaveCamera() async {
        guard isCamera else { return }
        if recorder.isRecording { await stopRecording(games: nil, offset: recordingOffset) }
        gimbal.stopTracking()
        gimbal.onReading = nil
        recorder.stop()
        UIApplication.shared.isIdleTimerDisabled = false
        leave()
    }

    /// Records (and the gimbal tracks the play).
    func startRecording(settings: GameCameraSettings = GameCameraSettings.load(), offset: Double = 0) {
        guard isCamera, !recorder.isRecording, !saving else { return }
        recordingSettings = settings
        recordingOffset = offset
        readout = []
        if let free = recorder.freeMinutes, free < 30 {
            warning = chinese ? "存储空间只够约 \(free) 分钟" : "Storage left for about \(free) min"
        }
        recorder.startRecording()
        gimbal.startTracking()
        broadcastStatus()
    }

    /// Stops, saves the film into Photos, makes it a game film and cuts its
    /// highlights (with the scorer's games when it sent them).
    func stopRecording(games: [SessionGame]?, offset: Double? = nil) async {
        guard case .camera(let sessionId) = mode, recorder.isRecording else { return }
        if let offset { recordingOffset = offset }
        gimbal.stopTracking()
        saving = true
        broadcastStatus()
        let tracked = !readout.isEmpty
        let samples = readout
        if let recording = await recorder.stopRecording() {
            await saveFilm(recording, sessionId: sessionId, games: games, tracked: tracked, readout: samples)
        }
        saving = false
        UIApplication.shared.isIdleTimerDisabled = isCamera
        broadcastStatus()
    }

    private func record(_ reading: ChameleonProtocol.Reading, at time: Date) {
        guard recorder.isRecording, let start = recorder.startedAt else { return }
        readout.append(GameFilmReadout.Sample(t: time.timeIntervalSince(start), x: reading.x, y: reading.y, zoom: reading.zoom))
    }

    private func saveFilm(_ recording: GameCameraRecorder.Recording, sessionId: UUID, games: [SessionGame]?,
                          tracked: Bool, readout: [GameFilmReadout.Sample]) async {
        let ids = await VaultFileImport.importIntoPhotos([recording.url])
        guard let local = ids.first, let media = PhotoVault.entries(localIds: [local], sessionId: sessionId).first else {
            warning = chinese ? "录像还在这台设备上，重新打开比赛相机会再存进“照片”"
                              : "The film is kept on this device — it is saved into Photos when Game Camera opens again"
            GameFilmWaiting.remember(recording, sessionId: sessionId, offset: recordingOffset, settings: recordingSettings)
            return
        }
        PhotoVault.file(localIds: [local], inAlbumNamed: chinese ? "比赛录像" : "Game film")
        let session = dataManager.sessionEvents.first { $0.id == sessionId }
        let day = (session?.startTime ?? recording.start).formatted(.dateTime.day().month(.abbreviated)
            .locale(Locale(identifier: chinese ? "zh_CN" : "en_GB")))
        let title = (session?.title ?? (chinese ? "比赛录像" : "Game film")) + " · " + day
        let info = GameFilmInfo(sessionId: sessionId,
                                start: ClockSync.scorerTime(recording.start, offset: recordingOffset),
                                cameraName: UIDevice.current.name, clockOffset: recordingOffset,
                                settings: recordingSettings.film, tracked: tracked)
        let film = StudyFilm(media: media, title: title, kind: .game, duration: recording.duration, game: info)
        dataManager.addFilm(film)
        dataManager.reconcileHighlights(film: film.id, games: games)
        GameFilmReadout.save(readout, film: film.id)
        try? FileManager.default.removeItem(at: recording.url)
        GameFilmWaiting.forget(recording.url)
        lastFilmId = film.id
        if recordingSettings.highlights == .copies {
            Task { await dataManager.makeGameCopies(film: film.id) }
        }
    }

    /// Films a refused save left in the app: saved now.
    private func saveWaitingFiles(_ sessionId: UUID) async {
        for waiting in GameFilmWaiting.all() {
            guard FileManager.default.fileExists(atPath: waiting.url.path) else { GameFilmWaiting.forget(waiting.url); continue }
            recordingOffset = waiting.offset
            recordingSettings = waiting.settings
            let recording = GameCameraRecorder.Recording(url: waiting.url, start: waiting.start, duration: waiting.duration)
            await saveFilm(recording, sessionId: waiting.sessionId, games: nil, tracked: false, readout: [])
        }
    }

    private func status(_ sessionId: UUID) -> GameCameraStatus {
        let device = UIDevice.current
        var status = GameCameraStatus(sessionId: sessionId, deviceName: device.name)
        status.recording = recorder.isRecording
        status.elapsed = recorder.startedAt.map { Date().timeIntervalSince($0) } ?? 0
        status.saving = saving
        status.battery = device.batteryLevel >= 0 ? Int((device.batteryLevel * 100).rounded()) : nil
        status.freeMinutes = recorder.freeMinutes
        status.gimbal = Self.gimbalWord(gimbal.state)
        status.gimbalBattery = gimbal.battery
        status.lastFilmId = lastFilmId
        status.warning = warning ?? recorder.message ?? heatWarning
        return status
    }

    private var heatWarning: String? {
        switch ProcessInfo.processInfo.thermalState {
        case .serious, .critical: return chinese ? "手机很热" : "The phone is hot"
        default: return nil
        }
    }

    static func gimbalWord(_ state: ChameleonLink.State) -> String {
        switch state {
        case .off: return "off"
        case .unavailable: return "unavailable"
        case .searching: return "searching"
        case .connecting: return "connecting"
        case .connected: return "connected"
        case .tracking: return "tracking"
        }
    }

    private func broadcastStatus() {
        guard case .camera(let id) = mode else { return }
        link?.send(.status(status(id)))
    }

    // MARK: - Scorer

    /// A session page is open: find its camera.
    func watch(_ sessionId: UUID) {
        if case .camera = mode { return }
        if case .scorer(let current) = mode, current == sessionId { return }
        leave()
        mode = .scorer(sessionId)
        startLink(.scorer, sessionId)
    }

    /// The session page closed. The link stays while the camera records, so
    /// the scorer can still stop it.
    func unwatch(_ sessionId: UUID) {
        guard case .scorer(let current) = mode, current == sessionId, !remoteRecording else { return }
        leave()
    }

    /// A live game screen opened.
    func liveGameOpened(_ sessionId: UUID) {
        guard case .scorer(let current) = mode, current == sessionId else { return }
        liveOpen = true
        stopTask?.cancel()
        stopTask = nil
        if GameCameraSettings.load().scope == .games { requestStart() }
    }

    /// A live game screen closed; `underWay` = a game of the session is still
    /// in progress or paused.
    func liveGameClosed(_ sessionId: UUID, underWay: Bool) {
        guard case .scorer(let current) = mode, current == sessionId else { return }
        liveOpen = false
        guard GameCameraSettings.load().scope == .games, !underWay else { return }
        stopTask?.cancel()
        stopTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(20))
            guard !Task.isCancelled, !liveOpen else { return }
            requestStop()
        }
    }

    /// The session's status changed (whole-session recording follows it).
    func sessionChanged(_ session: SessionEvent) {
        guard case .scorer(let current) = mode, current == session.id,
              GameCameraSettings.load().scope == .session else { return }
        switch session.status {
        case .inProgress: requestStart()
        case .completed, .cancelled, .skipped: requestStop()
        case .scheduled: break
        }
    }

    func requestStart() {
        guard cameraConnected, remote?.recording != true else { return }
        link?.send(.start(settings: GameCameraSettings.load(), offset: offset ?? 0))
    }

    func requestStop() {
        guard case .scorer(let sessionId) = mode, cameraConnected else { return }
        stopTask?.cancel()
        stopTask = nil
        let games = dataManager.sessionEvents.first { $0.id == sessionId }?.games ?? []
        let json = try? JSONEncoder().encode(games)
        link?.send(.stop(games: json, offset: offset ?? 0))
    }

    func setTracking(_ on: Bool) { link?.send(.tracking(on)) }

    func aim(_ direction: ChameleonProtocol.PanDirection?) {
        let word: String? = direction.map { $0 == .cameraLeft ? "left" : "right" }
        link?.send(.aim(word))
    }

    // MARK: - The link

    private func startLink(_ role: GameCameraLink.Role, _ sessionId: UUID) {
        link?.stop()
        let link = GameCameraLink(role: role, sessionId: sessionId)
        link.onMessage = { [weak self] message, peer in self?.handle(message, from: peer) }
        link.onPeersChanged = { [weak self] peers in self?.peersChanged(peers) }
        link.start()
        self.link = link
    }

    private func leave() {
        statusTimer?.invalidate()
        statusTimer = nil
        stopTask?.cancel()
        stopTask = nil
        link?.stop()
        link = nil
        remote = nil
        cameraName = nil
        offset = nil
        scorerNames = []
        mode = .idle
    }

    private func peersChanged(_ peers: [MCPeerID]) {
        switch mode {
        case .camera:
            scorerNames = peers.map(\.displayName)
            broadcastStatus()
        case .scorer:
            cameraName = peers.first?.displayName
            if peers.isEmpty {
                remote = nil
            } else {
                measureClock()
            }
        case .idle:
            break
        }
    }

    private func measureClock() {
        samples = []
        pings = [:]
        for i in 0..<ClockSync.pings {
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(120 * i))
                let id = UUID()
                let now = Date()
                pings[id] = now
                link?.send(.ping(id: id, sent: now))
            }
        }
    }

    private func handle(_ message: GameCameraMessage, from peer: MCPeerID) {
        switch message {
        case .ping(let id, let sent):
            link?.send(.pong(id: id, sent: sent, received: Date()), to: [peer])
        case .pong(let id, let sent, let received):
            guard pings.removeValue(forKey: id) != nil else { return }
            samples.append(ClockSync.Sample(sent: sent, received: received, back: Date()))
            if let best = ClockSync.offset(samples) { offset = best.offset }
        case .start(let settings, let offset):
            startRecording(settings: settings, offset: offset)
        case .stop(let json, let offset):
            let games = json.flatMap { try? JSONDecoder().decode([SessionGame].self, from: $0) }
            Task { await stopRecording(games: games, offset: offset) }
        case .tracking(let on):
            on ? gimbal.startTracking() : gimbal.stopTracking()
        case .aim(let word):
            switch word {
            case "left": gimbal.startAiming(.cameraLeft)
            case "right": gimbal.startAiming(.cameraRight)
            default: gimbal.stopAiming()
            }
        case .status(let status):
            let wasConnected = remote != nil
            remote = status
            cameraName = status.deviceName
            // A camera that appears while a game is on screen starts at once.
            if !wasConnected {
                if liveOpen, GameCameraSettings.load().scope == .games { requestStart() }
                if let session = dataManager.sessionEvents.first(where: { $0.id == status.sessionId }) { sessionChanged(session) }
            }
        }
    }
}

/// Where the gimbal saw the play, through the film — kept beside it on the
/// camera device (not synced; for reels that follow the play later).
enum GameFilmReadout {
    struct Sample: Codable, Hashable {
        /// Seconds into the film.
        var t: Double
        var x: Int
        var y: Int
        var zoom: Int
    }

    static func url(film: UUID) -> URL {
        let folder = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("GameFilm", isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder.appendingPathComponent("\(film.uuidString).readout.json")
    }

    static func save(_ samples: [Sample], film: UUID) {
        guard !samples.isEmpty, let data = try? JSONEncoder().encode(samples) else { return }
        try? data.write(to: url(film: film), options: .atomic)
    }

    static func load(film: UUID) -> [Sample] {
        guard let data = try? Data(contentsOf: url(film: film)) else { return [] }
        return (try? JSONDecoder().decode([Sample].self, from: data)) ?? []
    }
}

/// A film that could not be saved into Photos yet, remembered with what it
/// needs to become a game film later.
enum GameFilmWaiting {
    struct Entry: Codable {
        var url: URL
        var sessionId: UUID
        var start: Date
        var duration: Double
        var offset: Double
        var settings: GameCameraSettings
    }

    private static let key = "gameCamera.waiting"

    static func all() -> [Entry] {
        guard let data = UserDefaults.standard.data(forKey: key) else { return [] }
        return (try? JSONDecoder().decode([Entry].self, from: data)) ?? []
    }

    static func remember(_ recording: GameCameraRecorder.Recording, sessionId: UUID, offset: Double,
                         settings: GameCameraSettings) {
        var list = all().filter { $0.url != recording.url }
        list.append(Entry(url: recording.url, sessionId: sessionId, start: recording.start, duration: recording.duration,
                          offset: offset, settings: settings))
        if let data = try? JSONEncoder().encode(list) { UserDefaults.standard.set(data, forKey: key) }
    }

    static func forget(_ url: URL) {
        let list = all().filter { $0.url != url }
        if let data = try? JSONEncoder().encode(list) { UserDefaults.standard.set(data, forKey: key) }
    }
}
