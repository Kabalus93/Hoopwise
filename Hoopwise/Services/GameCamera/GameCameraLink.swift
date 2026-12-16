import Foundation
import MultipeerConnectivity
import UIKit

// THE LOCAL LINK BETWEEN THE GAME CAMERA AND THE SCORER (17 Dec 2026).
// MultipeerConnectivity: Wi-Fi or peer-to-peer Wi-Fi/Bluetooth, no router
// needed, encrypted. The camera ADVERTISES the session it films; a scorer
// with that session open finds it and invites it, and the camera accepts an
// invitation that names its session (a device that does not know the session
// is never let in). Messages: Shared/Camera/GameCameraMessage.swift.
@MainActor
final class GameCameraLink: NSObject {
    enum Role { case camera, scorer }

    static let serviceType = "hwgamecam"

    let role: Role
    let sessionId: UUID
    private let me: MCPeerID
    private let mcSession: MCSession
    private var advertiser: MCNearbyServiceAdvertiser?
    private var browser: MCNearbyServiceBrowser?

    var onMessage: ((GameCameraMessage, MCPeerID) -> Void)?
    var onPeersChanged: (([MCPeerID]) -> Void)?

    var peers: [MCPeerID] { mcSession.connectedPeers }

    init(role: Role, sessionId: UUID) {
        self.role = role
        self.sessionId = sessionId
        me = MCPeerID(displayName: UIDevice.current.name)
        mcSession = MCSession(peer: me, securityIdentity: nil, encryptionPreference: .required)
        super.init()
        mcSession.delegate = self
    }

    func start() {
        switch role {
        case .camera:
            let advertiser = MCNearbyServiceAdvertiser(peer: me, discoveryInfo: ["session": sessionId.uuidString],
                                                       serviceType: Self.serviceType)
            advertiser.delegate = self
            advertiser.startAdvertisingPeer()
            self.advertiser = advertiser
        case .scorer:
            let browser = MCNearbyServiceBrowser(peer: me, serviceType: Self.serviceType)
            browser.delegate = self
            browser.startBrowsingForPeers()
            self.browser = browser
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

    private var sessionData: Data { Data(sessionId.uuidString.utf8) }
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
                             fromPeer peerID: MCPeerID, with progress: Progress) {}
    nonisolated func session(_ session: MCSession, didFinishReceivingResourceWithName resourceName: String,
                             fromPeer peerID: MCPeerID, at localURL: URL?, withError error: Error?) {}

    // The camera: accept a scorer that names this session.
    nonisolated func advertiser(_ advertiser: MCNearbyServiceAdvertiser, didReceiveInvitationFromPeer peerID: MCPeerID,
                                withContext context: Data?, invitationHandler: @escaping (Bool, MCSession?) -> Void) {
        // Multipeer calls back on its own queue.
        Task { @MainActor in
            let ok = context == self.sessionData
            invitationHandler(ok, ok ? self.mcSession : nil)
        }
    }

    // The scorer: invite a camera filming this session.
    nonisolated func browser(_ browser: MCNearbyServiceBrowser, foundPeer peerID: MCPeerID,
                             withDiscoveryInfo info: [String: String]?) {
        let session = info?["session"]
        Task { @MainActor in
            guard session == self.sessionId.uuidString, !self.mcSession.connectedPeers.contains(peerID) else { return }
            browser.invitePeer(peerID, to: self.mcSession, withContext: self.sessionData, timeout: 15)
        }
    }

    nonisolated func browser(_ browser: MCNearbyServiceBrowser, lostPeer peerID: MCPeerID) {}
}
