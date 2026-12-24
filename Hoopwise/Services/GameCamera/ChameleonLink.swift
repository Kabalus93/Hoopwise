import Foundation
import CoreBluetooth
import Observation

// THE BLUETOOTH LINK TO THE XBOTGO CHAMELEON (17 Dec 2026 — the protocol and
// how it was found: Shared/Camera/ChameleonProtocol.swift).
//
// One gimbal at a time, and the gimbal takes one connection at a time: the
// XbotGo app must be closed while Hoopsidian holds it. Hoopsidian asks for
// Bluetooth only when the Game Camera screen opens (`connect`).
//
// What it does: connect (and reconnect when the link drops), switch the
// gimbal's own basketball tracking on and off, aim it by hand (hold-to-aim:
// the phone steers for as long as the finger is down, then the gimbal's own
// tracking takes over again), and read back the battery and where the gimbal
// sees the play.
@MainActor
@Observable
final class ChameleonLink: NSObject {
    static let shared = ChameleonLink()

    enum State: Equatable {
        /// Not asked to connect.
        case off
        /// Bluetooth is off, or Hoopsidian may not use it.
        case unavailable(String)
        case searching
        case connecting
        /// Connected, not tracking.
        case connected
        /// Its own basketball tracking is on (it said "SDKStart").
        case tracking
    }

    private(set) var state: State = .off
    private(set) var deviceName: String?
    /// Percent, as the gimbal reports it.
    private(set) var battery: Int?
    private(set) var lastReading: ChameleonProtocol.Reading?
    private(set) var isAiming = false
    /// Tracking was asked for: it is switched on whenever the link is up.
    private(set) var wantsTracking = false

    /// Every reading as it arrives, with the moment it arrived — the camera
    /// keeps them beside the film.
    @ObservationIgnored var onReading: ((ChameleonProtocol.Reading, Date) -> Void)?

    @ObservationIgnored private var central: CBCentralManager?
    @ObservationIgnored private var peripheral: CBPeripheral?
    @ObservationIgnored private var commandCharacteristic: CBCharacteristic?
    @ObservationIgnored private var deframer = ChameleonProtocol.Deframer()
    @ObservationIgnored private var wantsConnection = false
    @ObservationIgnored private var aimTimer: Timer?
    @ObservationIgnored private var aimDirection: ChameleonProtocol.PanDirection = .cameraLeft

    var isConnected: Bool { state == .connected || state == .tracking }

    // MARK: What the screens call

    /// Looks for the gimbal and connects (asks for Bluetooth the first time).
    func connect() {
        wantsConnection = true
        if central == nil {
            central = CBCentralManager(delegate: self, queue: nil)
        } else {
            startSearching()
        }
    }

    /// Lets go of the gimbal (tracking is switched off first).
    func disconnect() {
        wantsConnection = false
        stopAiming()
        if isConnected { send(.trackingOff) }
        wantsTracking = false
        central?.stopScan()
        if let peripheral { central?.cancelPeripheralConnection(peripheral) }
        peripheral = nil
        commandCharacteristic = nil
        state = .off
    }

    /// The gimbal's own basketball tracking on (now, or as soon as it connects).
    func startTracking() {
        wantsTracking = true
        guard isConnected, !isAiming else { return }
        send(.basketballTracking)
    }

    func stopTracking() {
        wantsTracking = false
        guard isConnected else { return }
        send(.trackingOff)
        if state == .tracking { state = .connected }
    }

    /// Starts turning the camera by hand; keeps turning until `stopAiming`.
    func startAiming(_ direction: ChameleonProtocol.PanDirection) {
        guard isConnected else { return }
        aimDirection = direction
        if !isAiming {
            isAiming = true
            send(.phoneControlOn)
        }
        aimTimer?.invalidate()
        sendPan()
        aimTimer = Timer.scheduledTimer(withTimeInterval: ChameleonProtocol.panInterval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.sendPan() }
        }
    }

    /// Stops turning; the gimbal's own tracking comes back when it was on.
    func stopAiming() {
        aimTimer?.invalidate()
        aimTimer = nil
        guard isAiming else { return }
        isAiming = false
        guard isConnected else { return }
        send(.panStop)
        send(.phoneControlOff)
        if wantsTracking { send(.basketballTracking) }
    }

    // MARK: Inside

    private func sendPan() {
        send(.pan(aimDirection, speed: ChameleonProtocol.defaultPanSpeed))
    }

    private func send(_ command: ChameleonProtocol.Command) {
        guard let peripheral, let commandCharacteristic else { return }
        for frame in command.frames {
            peripheral.writeValue(frame, for: commandCharacteristic, type: .withoutResponse)
        }
    }

    private func startSearching() {
        guard wantsConnection, let central else { return }
        switch central.state {
        case .poweredOn:
            if let peripheral, peripheral.state == .connected { return }
            state = .searching
            central.scanForPeripherals(withServices: nil, options: nil)
        case .unauthorized:
            state = .unavailable(Self.chinese ? "Hoopsidian 未获蓝牙权限（设置 › Hoopsidian）" : "Bluetooth is off for Hoopsidian (Settings › Hoopsidian)")
        case .poweredOff:
            state = .unavailable(Self.chinese ? "蓝牙已关闭" : "Bluetooth is off")
        case .unsupported:
            state = .unavailable(Self.chinese ? "此设备不支持蓝牙" : "This device has no Bluetooth LE")
        default:
            break
        }
    }

    private func handle(_ payload: [UInt8]) {
        guard let message = ChameleonProtocol.message(payload) else { return }
        switch message {
        case .battery(let percent):
            battery = percent
        case .text(let text):
            let parsed = ChameleonProtocol.parse(log: text)
            for event in parsed.events {
                switch event {
                case .started: if !isAiming { state = .tracking }
                case .stopped: if state == .tracking { state = .connected }
                }
            }
            if let last = parsed.readings.last { lastReading = last }
            if let onReading {
                let now = Date()
                for reading in parsed.readings { onReading(reading, now) }
            }
        case .heartbeat, .other:
            break
        }
    }

    private static var chinese: Bool { LocalizationManager.shared.currentLanguage == .chinese }
}

// The central runs on the main queue (queue: nil), so every callback is
// already on the main actor.
extension ChameleonLink: CBCentralManagerDelegate, CBPeripheralDelegate {
    nonisolated func centralManagerDidUpdateState(_ central: CBCentralManager) {
        MainActor.assumeIsolated { startSearching() }
    }

    nonisolated func centralManager(_ central: CBCentralManager, didDiscover peripheral: CBPeripheral,
                                    advertisementData: [String: Any], rssi RSSI: NSNumber) {
        let name = peripheral.name ?? (advertisementData[CBAdvertisementDataLocalNameKey] as? String) ?? ""
        guard name.hasPrefix(ChameleonProtocol.namePrefix) else { return }
        MainActor.assumeIsolated {
            guard self.peripheral == nil || self.state == .searching else { return }
            central.stopScan()
            self.peripheral = peripheral
            self.deviceName = name
            peripheral.delegate = self
            state = .connecting
            central.connect(peripheral)
        }
    }

    nonisolated func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        peripheral.discoverServices([CBUUID(string: ChameleonProtocol.serviceUUID)])
    }

    nonisolated func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: Error?) {
        MainActor.assumeIsolated {
            self.peripheral = nil
            startSearching()
        }
    }

    nonisolated func centralManager(_ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral,
                                    error: Error?) {
        MainActor.assumeIsolated {
            aimTimer?.invalidate()
            aimTimer = nil
            isAiming = false
            commandCharacteristic = nil
            deframer = ChameleonProtocol.Deframer()
            // The gimbal keeps tracking on its own; reconnect when asked to.
            if wantsConnection {
                state = .connecting
                central.connect(peripheral)
            } else {
                self.peripheral = nil
                state = .off
            }
        }
    }

    nonisolated func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        for service in peripheral.services ?? [] {
            peripheral.discoverCharacteristics([CBUUID(string: ChameleonProtocol.commandUUID),
                                                CBUUID(string: ChameleonProtocol.replyUUID)], for: service)
        }
    }

    nonisolated func peripheral(_ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService,
                                error: Error?) {
        MainActor.assumeIsolated {
            for characteristic in service.characteristics ?? [] {
                if characteristic.uuid == CBUUID(string: ChameleonProtocol.commandUUID) { commandCharacteristic = characteristic }
                if characteristic.uuid == CBUUID(string: ChameleonProtocol.replyUUID) {
                    peripheral.setNotifyValue(true, for: characteristic)
                }
            }
            guard commandCharacteristic != nil else { return }
            state = .connected
            send(.hello)
            if wantsTracking { send(.basketballTracking) }
        }
    }

    nonisolated func peripheral(_ peripheral: CBPeripheral, didUpdateValueFor characteristic: CBCharacteristic,
                                error: Error?) {
        guard let value = characteristic.value else { return }
        MainActor.assumeIsolated {
            for payload in deframer.append(value) { handle(payload) }
        }
    }
}
