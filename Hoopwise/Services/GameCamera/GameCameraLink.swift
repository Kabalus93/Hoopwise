import Foundation
import MultipeerConnectivity
import UIKit

// THE LOCAL LINK BETWEEN THE GAME CAMERAS AND THE SCORER (17 Dec 2026;
// multicam the same day). MultipeerConnectivity: Wi-Fi or peer-to-peer
// Wi-Fi/Bluetooth, no router needed, encrypted, up to 8 devices.
// · A CAMERA (the coach's own phone, opened from the session page)
//   ADVERTISES the session it films; a scorer with that session open finds it
//   and invites it; the camera accepts an invitation that names its session.
// · A GUEST (someone else's phone, joined from the iPad's QR code) advertises
//   the session AND its one-time key; the scorer invites only guests whose
//   key it issued, with "session|key"; the guest accepts only that.
// · A device that does not know the session is never let in.
// · A PHONE WITH THE SESSION PAGE OPEN (a scorer, 19 Dec 2026) also
//   advertises "standby": the iPad sees it, and its "Score with This Device"
//   CALLS it — an invitation whose context is "session|camera", which the
//   phone declines and answers by opening its camera screen (then it
//   advertises as a camera and is invited the ordinary way). A standby phone
//   accepts nothing else.
// · Files: a guest sends its film with `sendResource`; the scorer MOVES the
//   received file before the delegate returns (Multipeer deletes it after).
// Messages: Shared/Camera/GameCameraMessage.swift.
@MainActor
final class GameCameraLink: NSObject {
    enum Role: Equatable {
        case camera
        case guest(key: String)
        case scorer
    }

    static let serviceType = "hwgamecam"

    let role: Role
    let sessionId: UUID
    private let me: MCPeerID
    private let mcSession: MCSession
    private var advertiser: MCNearbyServiceAdvertiser?
    private var browser: MCNearbyServiceBrowser?

    var onMessage: ((GameCameraMessage, MCPeerID) -> Void)?
    var onPeersChanged: (([MCPeerID]) -> Void)?
    /// Scorer: a file started arriving (name, from, its progress).
    var onReceiveStarted: ((String, MCPeerID, Progress) -> Void)?
    /// Scorer: a file arrived (name, from, where it now is — nil on failure).
    var onReceived: ((String, MCPeerID, URL?) -> Void)?
    /// Scorer: the guest keys it may invite (the guest's key → true).
    var guestKeys: () -> Set<String> = { [] }
    /// Scorer: a phone with this session open came and went (standby).
    var onStandby: ((MCPeerID, Bool) -> Void)?
    /// A standby phone: a scorer called it to film.
    var onCalled: (() -> Void)?
    /// A scorer that is a phone also advertises itself as standby.
    let standby: Bool

    var peers: [MCPeerID] { mcSession.connectedPeers }

    init(role: Role, sessionId: UUID) {
        self.role = role
        self.sessionId = sessionId
        standby = role == .scorer && UIDevice.current.userInterfaceIdiom == .phone
        me = MCPeerID(displayName: UIDevice.current.name)
        mcSession = MCSession(peer: me, securityIdentity: nil, encryptionPreference: .required)
        super.init()
        mcSession.delegate = self
    }

    func start() {
        switch role {
        case .camera, .guest:
            var info = ["session": sessionId.uuidString]
            if case .guest(let key) = role { info["key"] = key }
            let advertiser = MCNearbyServiceAdvertiser(peer: me, discoveryInfo: info, serviceType: Self.serviceType)
            advertiser.delegate = self
            advertiser.startAdvertisingPeer()
            self.advertiser = advertiser
        case .scorer:
            let browser = MCNearbyServiceBrowser(peer: me, serviceType: Self.serviceType)
            browser.delegate = self
            browser.startBrowsingForPeers()
            self.browser = browser
            if standby {
                let advertiser = MCNearbyServiceAdvertiser(peer: me, discoveryInfo: ["session": sessionId.uuidString, "standby": "1"],
                                                           serviceType: Self.serviceType)
                advertiser.delegate = self
                advertiser.startAdvertisingPeer()
                self.advertiser = advertiser
            }
        }
    }

    func stop() {
        advertiser?.stopAdvertisingPeer()
        browser?.stopBrowsingForPeers()
        advertiser = nil
        browser = nil
        mcSession.disconnect()
    }

    func send(_ message: GameCameraMessage, to peers: [MCPeerID]? = nil) {
        let targets = peers ?? mcSession.connectedPeers
        guard !targets.isEmpty, let data = message.encoded() else { return }
        try? mcSession.send(data, toPeers: targets, with: .reliable)
    }

    /// Guest: sends a film to the scorer. The progress, or nil when it could
    /// not start (no scorer connected).
    func sendFile(_ url: URL, name: String, completion: @escaping @MainActor (Bool) -> Void) -> Progress? {
        guard let peer = mcSession.connectedPeers.first else { return nil }
        return mcSession.sendResource(at: url, withName: name, toPeer: peer) { error in
            Task { @MainActor in completion(error == nil) }
        }
    }

    /// Where received films wait until they are filed.
    nonisolated static var incomingFolder: URL {
        let folder = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("GameFilmIncoming", isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }

    /// Scorer: asks a standby phone to open its camera.
    func call(_ peer: MCPeerID) {
        browser?.invitePeer(peer, to: mcSession, withContext: callData, timeout: 10)
    }

    private var sessionData: Data { Data(sessionId.uuidString.utf8) }
    private var callData: Data { Data((sessionId.uuidString + "|camera").utf8) }
}

extension GameCameraLink: MCSessionDelegate, MCNearbyServiceAdvertiserDelegate, MCNearbyServiceBrowserDelegate {
    nonisolated func session(_ session: MCSession, peer peerID: MCPeerID, didChange state: MCSessionState) {
        let peers = session.connectedPeers
        Task { @MainActor in self.onPeersChanged?(peers) }
    }

    nonisolated func session(_ session: MCSession, didReceive data: Data, fromPeer peerID: MCPeerID) {
        guard let message = GameCameraMessage.decode(data) else { return }
        Task { @MainActor in self.onMessage?(message, peerID) }
    }

    nonisolated func session(_ session: MCSession, didReceive stream: InputStream, withName streamName: String,
                             fromPeer peerID: MCPeerID) {}

    nonisolated func session(_ session: MCSession, didStartReceivingResourceWithName resourceName: String,
                             fromPeer peerID: MCPeerID, with progress: Progress) {
        Task { @MainActor in self.onReceiveStarted?(resourceName, peerID, progress) }
    }

    nonisolated func session(_ session: MCSession, didFinishReceivingResourceWithName resourceName: String,
                             fromPeer peerID: MCPeerID, at localURL: URL?, withError error: Error?) {
        // Multipeer deletes the file when this returns: move it first.
        var kept: URL?
        if error == nil, let localURL {
            let safe = resourceName.replacingOccurrences(of: "/", with: "_")
            let target = Self.incomingFolder.appendingPathComponent(safe)
            try? FileManager.default.removeItem(at: target)
            if (try? FileManager.default.moveItem(at: localURL, to: target)) != nil { kept = target }
        }
        let result = kept
        Task { @MainActor in self.onReceived?(resourceName, peerID, result) }
    }

    // A camera accepts a scorer that names its session; a guest only one that
    // also names its key.
    nonisolated func advertiser(_ advertiser: MCNearbyServiceAdvertiser, didReceiveInvitationFromPeer peerID: MCPeerID,
                                withContext context: Data?, invitationHandler: @escaping (Bool, MCSession?) -> Void) {
        // Multipeer calls back on its own queue.
        Task { @MainActor in
            if self.role == .scorer {
                // A standby phone: the call is the message; it joins nothing.
                invitationHandler(false, nil)
                if context == self.callData { self.onCalled?() }
                return
            }
            let expected: Data
            switch self.role {
            case .guest(let key): expected = GuestJoin(sessionId: self.sessionId, key: key).invitation
            default: expected = self.sessionData
            }
            let ok = context == expected
            invitationHandler(ok, ok ? self.mcSession : nil)
        }
    }

    // The scorer: invite a camera filming this session (a guest only with a
    // key this scorer issued).
    nonisolated func browser(_ browser: MCNearbyServiceBrowser, foundPeer peerID: MCPeerID,
                             withDiscoveryInfo info: [String: String]?) {
        let session = info?["session"]
        let key = info?["key"]
        let standby = info?["standby"] == "1"
        Task { @MainActor in
            guard session == self.sessionId.uuidString, !self.mcSession.connectedPeers.contains(peerID) else { return }
            if standby { self.onStandby?(peerID, true); return }
            if let key {
                guard self.guestKeys().contains(key) else { return }
                browser.invitePeer(peerID, to: self.mcSession,
                                   withContext: GuestJoin(sessionId: self.sessionId, key: key).invitation, timeout: 15)
            } else {
                browser.invitePeer(peerID, to: self.mcSession, withContext: self.sessionData, timeout: 15)
            }
        }
    }

    nonisolated func browser(_ browser: MCNearbyServiceBrowser, lostPeer peerID: MCPeerID) {
        Task { @MainActor in self.onStandby?(peerID, false) }
    }
}
