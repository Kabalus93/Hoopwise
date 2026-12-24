import Foundation
import UIKit
import Observation
import MultipeerConnectivity

// THE GAME CAMERA (17 Dec 2026, Luther: "iPhone records, iPad scores: both
// are mine … the iPhone sits on the gimbal, so it would hold the Bluetooth
// link, and the iPad would send it start and stop"). MULTICAM the same day
// ("two iphones running hoopwise contribute two different angles … the case
// where the second iphone is mine and the case where it's someone else's").
//
// One controller, three roles:
// · CAMERA — the coach's own phone with the Game Camera screen open for a
//   session (on the Chameleon, a tripod or in a hand). It holds the gimbal
//   when it has one (ChameleonLink), records (GameCameraRecorder), says where
//   it stands (GameCameraAngle — the quick setup), advertises itself, obeys
//   start / stop / tracking / aim, and after Stop saves the film into Photos
//   and files it (`fileGameFilm`).
// · GUEST — someone else's phone, joined from the iPad's QR code. It records
//   like a camera but keeps the film in Hoopsidian's own folder — never in the
//   guest's Photos, never in its store — and sends it to the scorer over the
//   link after Stop. The scorer files it, then says so, and only then is the
//   guest's copy deleted (Shared/Camera/GuestFilms.swift).
// · SCORER — any device with that session's page open. It finds every camera
//   (own ones by the session, guests by a key it issued), measures EACH
//   camera's clock, and starts and stops them all with the games:
//   GAMES ONLY (the default): Start when a live game screen opens, keep
//   rolling through Next Game, Stop 20 s after the live screen closes with no
//   game under way. WHOLE SESSION: Start while the session is under way, Stop
//   when it is completed. Either side can start and stop by hand. A lost
//   link never stops a recording.
@MainActor
@Observable
final class GameCameraController {
    static let shared = GameCameraController()

    enum Mode: Equatable {
        case idle
        case camera(UUID)
        case guest(GuestJoin)
        case scorer(UUID)
    }

    private(set) var mode: Mode = .idle

    // MARK: Camera / guest side

    let recorder = GameCameraRecorder()
    var gimbal: ChameleonLink { ChameleonLink.shared }
    private(set) var scorerNames: [String] = []
    private(set) var saving = false
    private(set) var lastFilmId: UUID?
    private(set) var warning: String?
    /// Where this phone stands (the quick setup).
    private(set) var angle = GameCameraAngle()
    /// Guest: who it films for, once the scorer said.
    private(set) var coachName: String?
    /// Guest: the film being sent, 0…1.
    private(set) var sending: Double?
    /// Guest: films sent and confirmed this time.
    private(set) var sentCount = 0
    /// Guest: films recorded and not yet with the coach.
    private(set) var unsent: [GuestFilmStore.Entry] = []
    /// The settings and clock offset of the recording under way.
    @ObservationIgnored private var recordingSettings = GameCameraSettings()
    @ObservationIgnored private var recordingOffset: Double = 0
    @ObservationIgnored private var readout: [GameFilmReadout.Sample] = []
    @ObservationIgnored private var sendProgress: Progress?

    // MARK: Scorer side

    /// One camera the scorer is connected to.
    struct RemoteCamera: Identifiable {
        let peer: MCPeerID
        /// 1, 2, 3 … in the order they joined.
        let number: Int
        var status: GameCameraStatus?
        /// The camera's clock minus this device's.
        var offset: Double?
        /// Its film arriving, 0…1.
        var receiving: Double?

        var id: MCPeerID { peer }
        var angle: GameCameraAngle { status?.angle ?? GameCameraAngle() }
        var isGuest: Bool { status?.guest == true }
        var recording: Bool { status?.recording == true }
        var hasGimbal: Bool {
            guard let word = status?.gimbal else { return false }
            return word == "connected" || word == "tracking"
        }

        func label(chinese: Bool) -> String {
            guard let status else { return (chinese ? "相机 " : "Camera ") + "\(number)" }
            return (status.angle?.label(chinese: chinese)) ?? ((chinese ? "相机 " : "Camera ") + "\(number)")
        }
    }

    /// The cameras connected now, in the order they joined.
    private(set) var cameras: [RemoteCamera] = []
    /// Phones with this session open, not filming yet (standby): "Score with
    /// This Device" calls them.
    private(set) var phones: [MCPeerID] = []
    /// "Score with This Device" was tapped: a phone is called as soon as one
    /// is found, until a camera links.
    private(set) var callingCamera = false
    /// A phone: a scorer called it to film this session (the session page
    /// opens the camera screen, then `answerCall`).
    private(set) var cameraCall: UUID?
    /// Guest films told about and not yet filed (this session).
    private(set) var waitingOffers: [GuestFilmOffer] = []
    @ObservationIgnored private var liveOpen = false
    @ObservationIgnored private var stopTask: Task<Void, Never>?
    @ObservationIgnored private var pings: [UUID: (peer: MCPeerID, sent: Date)] = [:]
    @ObservationIgnored private var samples: [MCPeerID: [ClockSync.Sample]] = [:]
    @ObservationIgnored private var receiveProgress: [MCPeerID: Progress] = [:]
    @ObservationIgnored private var nextNumber = 1

    @ObservationIgnored private var link: GameCameraLink?
    @ObservationIgnored private var statusTimer: Timer?

    private var chinese: Bool { LocalizationManager.shared.currentLanguage == .chinese }
    private var dataManager: SwiftDataManager { SwiftDataManager.shared }

    var isCamera: Bool { if case .camera = mode { return true }; return false }
    var isGuest: Bool { if case .guest = mode { return true }; return false }
    /// A phone that films (own or guest).
    var isFilming: Bool { isCamera || isGuest }
    var cameraConnected: Bool { if case .scorer = mode { return !cameras.isEmpty }; return false }
    var remoteRecording: Bool { cameraConnected && cameras.contains { $0.recording } }
    /// A film is still arriving from a guest.
    var receiving: Bool { cameras.contains { $0.receiving != nil } }

    // MARK: - Camera

    /// This device films the session.
    func becomeCamera(_ sessionId: UUID) async {
        if case .scorer = mode { leave() }
        if case .guest = mode { leave() }
        mode = .camera(sessionId)
        warning = nil
        let settings = GameCameraSettings.load()
        _ = await recorder.start(fourK: settings.fourK)
        startAngle()
        // Only the phone on the gimbal holds it (two phones of the coach's
        // must not fight over its one connection): the last answer here was
        // the gimbal, or nothing was answered yet.
        if settings.autoGimbal, angle.mount == .gimbal || GameCameraAngle.remembered() == nil { gimbal.connect() }
        startLink(.camera, sessionId)
        gimbal.onReading = { [weak self] reading, at in self?.record(reading, at: at) }
        startStatusTimer()
        await saveWaitingFiles(sessionId)
    }

    /// This device films for someone else's iPad (the QR code).
    func becomeGuest(_ join: GuestJoin) async {
        if !isGuest { leave() }
        mode = .guest(join)
        warning = nil
        coachName = nil
        sentCount = 0
        GuestFilmStore.prune()
        unsent = GuestFilmStore.all()
        _ = await recorder.start(fourK: false)
        startAngle()
        startLink(.guest(key: join.key), join.sessionId)
        startStatusTimer()
    }

    /// The camera screen closes (the caller asks first while recording).
    func leaveCamera() async {
        guard isFilming else { return }
        if recorder.isRecording { await stopRecording(games: nil, offset: recordingOffset) }
        if isCamera {
            gimbal.stopTracking()
            gimbal.onReading = nil
        }
        recorder.stop()
        UIApplication.shared.isIdleTimerDisabled = false
        leave()
    }

    private func startStatusTimer() {
        statusTimer?.invalidate()
        statusTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        UIDevice.current.isBatteryMonitoringEnabled = true
        UIApplication.shared.isIdleTimerDisabled = true
    }

    private func tick() {
        if let progress = sendProgress { sending = progress.fractionCompleted }
        // The gimbal connected before anyone said where the phone is: it is
        // on the gimbal.
        if isCamera, !angle.isAnswered, gimbal.isConnected, angle.mount != .gimbal {
            angle = GameCameraAngle(mount: .gimbal)
            link?.send(.angle(angle))
        }
        broadcastStatus()
    }

    // MARK: The quick setup

    /// The phone's guess (its last answer, else gimbal / tripod), unanswered.
    private func startAngle() {
        var start = GameCameraAngle.remembered() ?? GameCameraAngle.guess(gimbalConnected: gimbal.isConnected)
        if isGuest, start.mount == .gimbal { start.mount = .handheld }
        start.confirmed = nil
        angle = start
    }

    /// The coach answered "Where is this phone?" (on the phone or the iPad).
    func setAngle(_ new: GameCameraAngle) {
        var answered = new
        answered.confirmed = true
        angle = answered
        answered.remember()
        followAngleWithGimbal()
        link?.send(.angle(answered))
        broadcastStatus()
    }

    /// On the gimbal = hold its connection; anywhere else = let it go (the
    /// coach's other phone may be the one on it).
    private func followAngleWithGimbal() {
        guard isCamera else { return }
        if angle.mount == .gimbal {
            if !gimbal.isConnected, GameCameraSettings.load().autoGimbal { gimbal.connect() }
        } else if gimbal.state != .off {
            gimbal.stopTracking()
            gimbal.disconnect()
        }
    }

    /// Records (and the gimbal tracks the play).
    func startRecording(settings: GameCameraSettings = GameCameraSettings.load(), offset: Double = 0) {
        guard isFilming, !recorder.isRecording, !saving else { return }
        recordingSettings = settings
        recordingOffset = offset
        readout = []
        if let free = recorder.freeMinutes, free < 30 {
            warning = chinese ? "存储空间只够约 \(free) 分钟" : "Storage left for about \(free) min"
        }
        recorder.startRecording()
        if isCamera, angle.mount == .gimbal { gimbal.startTracking() }
        broadcastStatus()
    }

    /// Stops. The coach's own camera saves the film into Photos and files it
    /// (with the scorer's games when it sent them); a guest keeps it and sends
    /// it to the scorer.
    func stopRecording(games: [SessionGame]?, offset: Double? = nil) async {
        guard recorder.isRecording else { return }
        if let offset { recordingOffset = offset }
        switch mode {
        case .camera(let sessionId):
            gimbal.stopTracking()
            saving = true
            broadcastStatus()
            let tracked = !readout.isEmpty
            let samples = readout
            if let recording = await recorder.stopRecording() {
                await saveFilm(recording, sessionId: sessionId, games: games, tracked: tracked, readout: samples)
            }
            saving = false
        case .guest(let join):
            saving = true
            broadcastStatus()
            if let recording = await recorder.stopRecording() { keepGuestFilm(recording, join: join) }
            saving = false
            sendNextFilm()
        default:
            return
        }
        UIApplication.shared.isIdleTimerDisabled = isFilming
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
            GameFilmWaiting.remember(recording, sessionId: sessionId, offset: recordingOffset, settings: recordingSettings,
                                     angle: angle)
            return
        }
        PhotoVault.file(localIds: [local], inAlbumNamed: chinese ? "比赛录像" : "Game film")
        let id = dataManager.fileGameFilm(media: media, sessionId: sessionId,
                                          start: ClockSync.scorerTime(recording.start, offset: recordingOffset),
                                          duration: recording.duration, angle: angle, offset: recordingOffset,
                                          settings: recordingSettings.film, tracked: tracked, games: games)
        GameFilmReadout.save(readout, film: id)
        try? FileManager.default.removeItem(at: recording.url)
        GameFilmWaiting.forget(recording.url)
        lastFilmId = id
    }

    /// Films a refused save left in the app: saved now.
    private func saveWaitingFiles(_ sessionId: UUID) async {
        for waiting in GameFilmWaiting.all() {
            guard FileManager.default.fileExists(atPath: waiting.url.path) else { GameFilmWaiting.forget(waiting.url); continue }
            recordingOffset = waiting.offset
            recordingSettings = waiting.settings
            let current = angle
            if let kept = waiting.angle { angle = kept }
            let recording = GameCameraRecorder.Recording(url: waiting.url, start: waiting.start, duration: waiting.duration)
            await saveFilm(recording, sessionId: waiting.sessionId, games: nil, tracked: false, readout: [])
            angle = current
        }
    }

    // MARK: Guest films

    /// A guest's recording: moved into its own folder, remembered, told about.
    private func keepGuestFilm(_ recording: GameCameraRecorder.Recording, join: GuestJoin) {
        let bytes = (try? recording.url.resourceValues(forKeys: [.fileSizeKey]).fileSize).map { Int64($0) } ?? 0
        let offer = GuestFilmOffer(id: UUID(), sessionId: join.sessionId, start: recording.start,
                                   duration: recording.duration, bytes: bytes, angle: angle, offset: recordingOffset)
        let target = GuestFilmStore.url(of: offer)
        try? FileManager.default.removeItem(at: target)
        guard (try? FileManager.default.moveItem(at: recording.url, to: target)) != nil else {
            warning = chinese ? "录像没有保存下来" : "The recording could not be kept"
            return
        }
        GuestFilmStore.remember(GuestFilmStore.Entry(offer: offer, join: join, recordedAt: Date()))
        unsent = GuestFilmStore.all()
    }

    /// Sends the next film this guest still has for this session (the offer
    /// first, then the file). One at a time.
    func sendNextFilm() {
        guard case .guest(let join) = mode, sendProgress == nil, !recorder.isRecording,
              let link, !link.peers.isEmpty else { return }
        unsent = GuestFilmStore.all()
        guard let entry = unsent.first(where: { $0.join.sessionId == join.sessionId }) else { return }
        link.send(.filmOffer(entry.offer))
        let progress = link.sendFile(GuestFilmStore.url(of: entry.offer), name: entry.offer.fileName) { [weak self] ok in
            guard let self else { return }
            self.sendProgress = nil
            self.sending = nil
            if !ok {
                self.warning = self.chinese ? "录像没有发送成功：靠近教练的 iPad 再试一次" : "The film did not go through — stay close to the coach's iPad and try again"
            }
            self.broadcastStatus()
        }
        sendProgress = progress
        sending = progress == nil ? nil : 0
        if progress != nil { warning = nil }
    }

    /// The guest deletes a film it could not send.
    func deleteGuestFilm(_ id: UUID) {
        GuestFilmStore.remove(id)
        unsent = GuestFilmStore.all()
        broadcastStatus()
    }

    // MARK: Status

    private func status(_ sessionId: UUID) -> GameCameraStatus {
        let device = UIDevice.current
        var status = GameCameraStatus(sessionId: sessionId, deviceName: device.name)
        status.recording = recorder.isRecording
        status.elapsed = recorder.startedAt.map { Date().timeIntervalSince($0) } ?? 0
        status.saving = saving
        status.battery = device.batteryLevel >= 0 ? Int((device.batteryLevel * 100).rounded()) : nil
        status.freeMinutes = recorder.freeMinutes
        status.gimbal = isCamera ? Self.gimbalWord(gimbal.state) : "off"
        status.gimbalBattery = isCamera ? gimbal.battery : nil
        status.lastFilmId = lastFilmId
        status.warning = warning ?? recorder.message ?? heatWarning
        status.angle = angle
        if isGuest {
            status.guest = true
            status.sending = sending
            status.unsent = unsent.filter { $0.join.sessionId == sessionId }.count
        }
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
        switch mode {
        case .camera(let id): link?.send(.status(status(id)))
        case .guest(let join): link?.send(.status(status(join.sessionId)))
        default: break
        }
    }

    // MARK: - Scorer

    /// A session page is open: find its cameras.
    func watch(_ sessionId: UUID) {
        if isFilming { return }
        if case .scorer(let current) = mode, current == sessionId { return }
        leave()
        mode = .scorer(sessionId)
        waitingOffers = GuestOffers.of(session: sessionId)
        startLink(.scorer, sessionId)
        fileArrivedFilms()
    }

    /// The session page closed. The link stays while a camera records or a
    /// guest's film is arriving, so the scorer can still stop it and file it.
    func unwatch(_ sessionId: UUID) {
        guard case .scorer(let current) = mode, current == sessionId, !remoteRecording, !receiving else { return }
        leave()
    }

    /// "Score with This Device" (19 Dec 2026, Luther: "this first links the
    /// available phone and open the camera in hoopwise"): every phone with
    /// this session open is asked to open its camera — now, or as soon as one
    /// appears — until a camera links.
    func callCamera(_ sessionId: UUID) {
        guard case .scorer(let current) = mode, current == sessionId else { return }
        guard !cameraConnected else { callingCamera = false; return }
        callingCamera = true
        for phone in phones { link?.call(phone) }
    }

    /// The phone opened its camera screen for the call.
    func answerCall() { cameraCall = nil }

    /// A QR code for someone else's phone to join as a camera.
    func guestInvitation(_ sessionId: UUID) -> GuestJoin { GuestKeys.issue(session: sessionId) }

    /// A live game screen opened.
    func liveGameOpened(_ sessionId: UUID) {
        guard case .scorer(let current) = mode, current == sessionId else { return }
        liveOpen = true
        stopTask?.cancel()
        stopTask = nil
        if GameCameraSettings.load().scope == .games { requestStart() }
    }

    /// Start on a game's setup page (19 Dec 2026, Luther: "starting a game
    /// start recording on the linked device"): every linked camera of this
    /// session rolls, whatever the recording scope. A camera already rolling
    /// ignores a second Start.
    func gameStarted(_ sessionId: UUID) {
        guard case .scorer(let current) = mode, current == sessionId else { return }
        requestStart()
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

    /// Every camera not recording starts (each with its own clock offset).
    func requestStart() {
        guard cameraConnected else { return }
        for camera in cameras where !camera.recording && camera.status?.saving != true { start(camera) }
    }

    private func start(_ camera: RemoteCamera) {
        link?.send(.start(settings: GameCameraSettings.load(), offset: camera.offset ?? 0), to: [camera.peer])
    }

    /// Every camera stops; the coach's own get the games (to cut the
    /// highlights at once), guests nothing.
    func requestStop() {
        guard case .scorer(let sessionId) = mode, cameraConnected else { return }
        stopTask?.cancel()
        stopTask = nil
        let games = dataManager.sessionEvents.first { $0.id == sessionId }?.games ?? []
        let json = try? JSONEncoder().encode(games)
        for camera in cameras {
            link?.send(.stop(games: camera.isGuest ? nil : json, offset: camera.offset ?? 0), to: [camera.peer])
        }
    }

    /// The gimbal camera's own tracking on or off.
    func setTracking(_ on: Bool) { link?.send(.tracking(on), to: cameras.filter(\.hasGimbal).map(\.peer)) }

    func aim(_ direction: ChameleonProtocol.PanDirection?) {
        let word: String? = direction.map { $0 == .cameraLeft ? "left" : "right" }
        link?.send(.aim(word), to: cameras.filter(\.hasGimbal).map(\.peer))
    }

    /// The coach says where a camera stands, from the iPad.
    func setAngle(_ angle: GameCameraAngle, of camera: RemoteCamera) {
        var answered = angle
        answered.confirmed = true
        link?.send(.angle(answered), to: [camera.peer])
        if let i = cameras.firstIndex(where: { $0.peer == camera.peer }) { cameras[i].status?.angle = answered }
    }

    // MARK: Guest films arriving

    /// A guest's film arrived (or was found in Photos): filed into the game.
    private func fileGuestFilm(_ url: URL, offer: GuestFilmOffer) async {
        if dataManager.studyFilm(offer.id) != nil {
            try? FileManager.default.removeItem(at: url)
            finishOffer(offer)
            return
        }
        let ids = await VaultFileImport.importIntoPhotos([url])
        guard let local = ids.first,
              let media = PhotoVault.entries(localIds: [local], sessionId: offer.sessionId).first else {
            debugLog("🎥 guest film: could not save into Photos (kept in GameFilmIncoming)")
            return
        }
        PhotoVault.file(localIds: [local], inAlbumNamed: chinese ? "比赛录像" : "Game film")
        fileOffer(offer, media: media)
        try? FileManager.default.removeItem(at: url)
    }

    /// A guest's film already in Photos (sent with AirDrop): filed with the
    /// timing its offer gave.
    func fileFromPhotos(_ media: VaultPhoto, offer: GuestFilmOffer) {
        fileOffer(offer, media: media)
    }

    private func fileOffer(_ offer: GuestFilmOffer, media: VaultPhoto) {
        dataManager.fileGameFilm(id: offer.id, media: media, sessionId: offer.sessionId, start: offer.scorerStart,
                                 duration: offer.duration, angle: offer.angle, offset: offer.offset,
                                 settings: GameCameraSettings.load().film)
        finishOffer(offer)
    }

    /// The film is filed: forget the offer and tell the guest it may delete.
    private func finishOffer(_ offer: GuestFilmOffer) {
        GuestOffers.forget(offer.id)
        waitingOffers.removeAll { $0.id == offer.id }
        link?.send(.received(offer.id))
    }

    /// Films that arrived while their offer was not known yet (or before a
    /// restart): filed now when the offer is here.
    private func fileArrivedFilms() {
        let offers = GuestOffers.all()
        for offer in offers {
            let url = GameCameraLink.incomingFolder.appendingPathComponent(offer.fileName)
            guard FileManager.default.fileExists(atPath: url.path) else { continue }
            Task { await fileGuestFilm(url, offer: offer) }
        }
    }

    // MARK: - The link

    private func startLink(_ role: GameCameraLink.Role, _ sessionId: UUID) {
        link?.stop()
        let link = GameCameraLink(role: role, sessionId: sessionId)
        link.onMessage = { [weak self] message, peer in self?.handle(message, from: peer) }
        link.onPeersChanged = { [weak self] peers in self?.peersChanged(peers) }
        link.onReceiveStarted = { [weak self] _, peer, progress in self?.receiveStarted(peer, progress) }
        link.onReceived = { [weak self] name, peer, url in self?.received(name, from: peer, at: url) }
        link.guestKeys = { GuestKeys.valid(session: sessionId) }
        link.onStandby = { [weak self] peer, here in self?.standbyChanged(peer, here: here) }
        link.onCalled = { [weak self] in self?.called(sessionId) }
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
        cameras = []
        phones = []
        callingCamera = false
        samples = [:]
        pings = [:]
        receiveProgress = [:]
        nextNumber = 1
        scorerNames = []
        coachName = nil
        sendProgress = nil
        sending = nil
        waitingOffers = []
        mode = .idle
    }

    private func peersChanged(_ peers: [MCPeerID]) {
        switch mode {
        case .camera, .guest:
            scorerNames = peers.map(\.displayName)
            broadcastStatus()
            if isGuest, !peers.isEmpty { sendNextFilm() }
        case .scorer:
            let ids = Set(peers)
            cameras.removeAll { !ids.contains($0.peer) }
            if !peers.isEmpty { callingCamera = false }
            for peer in peers where !cameras.contains(where: { $0.peer == peer }) {
                cameras.append(RemoteCamera(peer: peer, number: nextNumber))
                nextNumber += 1
                measureClock(peer)
                let name = dataManager.cachedCoach.name.trimmingCharacters(in: .whitespaces)
                if !name.isEmpty { link?.send(.hello(coach: name), to: [peer]) }
            }
        case .idle:
            break
        }
    }

    private func standbyChanged(_ peer: MCPeerID, here: Bool) {
        guard case .scorer = mode else { return }
        if here {
            guard !phones.contains(peer) else { return }
            phones.append(peer)
            if callingCamera, !cameraConnected { link?.call(peer) }
        } else {
            phones.removeAll { $0 == peer }
        }
    }

    private func called(_ sessionId: UUID) {
        guard case .scorer(let current) = mode, current == sessionId else { return }
        cameraCall = sessionId
    }

    private func measureClock(_ peer: MCPeerID) {
        samples[peer] = []
        for i in 0..<ClockSync.pings {
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(120 * i))
                let id = UUID()
                let now = Date()
                pings[id] = (peer, now)
                link?.send(.ping(id: id, sent: now), to: [peer])
            }
        }
    }

    private func receiveStarted(_ peer: MCPeerID, _ progress: Progress) {
        let key = peer
        receiveProgress[key] = progress
        if let i = cameras.firstIndex(where: { $0.peer == peer }) { cameras[i].receiving = 0 }
        Task { @MainActor in
            while let p = receiveProgress[key], !p.isFinished, !p.isCancelled {
                if let i = cameras.firstIndex(where: { $0.peer == peer }) { cameras[i].receiving = p.fractionCompleted }
                try? await Task.sleep(for: .milliseconds(400))
            }
        }
    }

    private func received(_ name: String, from peer: MCPeerID, at url: URL?) {
        receiveProgress[peer] = nil
        if let i = cameras.firstIndex(where: { $0.peer == peer }) { cameras[i].receiving = nil }
        guard let url else { return }
        guard let offer = GuestOffers.all().first(where: { $0.fileName == name }) else { return }
        Task { await fileGuestFilm(url, offer: offer) }
    }

    private func handle(_ message: GameCameraMessage, from peer: MCPeerID) {
        switch message {
        case .ping(let id, let sent):
            link?.send(.pong(id: id, sent: sent, received: Date()), to: [peer])
        case .pong(let id, let sent, let received):
            guard let ping = pings.removeValue(forKey: id) else { return }
            let key = ping.peer
            samples[key, default: []].append(ClockSync.Sample(sent: sent, received: received, back: Date()))
            if let best = ClockSync.offset(samples[key] ?? []),
               let i = cameras.firstIndex(where: { $0.peer == ping.peer }) {
                cameras[i].offset = best.offset
            }
        case .start(let settings, let offset):
            startRecording(settings: settings, offset: offset)
        case .stop(let json, let offset):
            let games = json.flatMap { try? JSONDecoder().decode([SessionGame].self, from: $0) }
            Task { await stopRecording(games: games, offset: offset) }
        case .tracking(let on):
            guard isCamera else { return }
            on ? gimbal.startTracking() : gimbal.stopTracking()
        case .aim(let word):
            guard isCamera else { return }
            switch word {
            case "left": gimbal.startAiming(.cameraLeft)
            case "right": gimbal.startAiming(.cameraRight)
            default: gimbal.stopAiming()
            }
        case .angle(let new):
            if isFilming {
                // The coach set it from the iPad.
                angle = new
                new.remember()
                followAngleWithGimbal()
                broadcastStatus()
            } else if let i = cameras.firstIndex(where: { $0.peer == peer }) {
                cameras[i].status?.angle = new
            }
        case .hello(let coach):
            coachName = coach
        case .filmOffer(let offer):
            GuestOffers.remember(offer)
            if !waitingOffers.contains(where: { $0.id == offer.id }) { waitingOffers.append(offer) }
            // Sent before and filed already: say so at once.
            if dataManager.studyFilm(offer.id) != nil { finishOffer(offer) }
            fileArrivedFilms()
        case .received(let id):
            guard isGuest else { return }
            GuestFilmStore.remove(id)
            unsent = GuestFilmStore.all()
            sentCount += 1
            broadcastStatus()
            sendNextFilm()
        case .status(let status):
            guard let i = cameras.firstIndex(where: { $0.peer == peer }) else { return }
            let wasKnown = cameras[i].status != nil
            cameras[i].status = status
            // A camera that appears while a game is on screen starts at once.
            if !wasKnown {
                if liveOpen, GameCameraSettings.load().scope == .games, !status.recording { start(cameras[i]) }
                if let session = dataManager.sessionEvents.first(where: { $0.id == status.sessionId }),
                   GameCameraSettings.load().scope == .session, session.status == .inProgress, !status.recording {
                    start(cameras[i])
                }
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
        var angle: GameCameraAngle?
    }

    private static let key = "gameCamera.waiting"

    static func all() -> [Entry] {
        guard let data = UserDefaults.standard.data(forKey: key) else { return [] }
        return (try? JSONDecoder().decode([Entry].self, from: data)) ?? []
    }

    static func remember(_ recording: GameCameraRecorder.Recording, sessionId: UUID, offset: Double,
                         settings: GameCameraSettings, angle: GameCameraAngle?) {
        var list = all().filter { $0.url != recording.url }
        list.append(Entry(url: recording.url, sessionId: sessionId, start: recording.start, duration: recording.duration,
                          offset: offset, settings: settings, angle: angle))
        if let data = try? JSONEncoder().encode(list) { UserDefaults.standard.set(data, forKey: key) }
    }

    static func forget(_ url: URL) {
        let list = all().filter { $0.url != url }
        if let data = try? JSONEncoder().encode(list) { UserDefaults.standard.set(data, forKey: key) }
    }
}
