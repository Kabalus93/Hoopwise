import Foundation

// THE XBOTGO CHAMELEON (16–17 Dec 2026, Luther: "is there any way it can be
// integrated and made to work with Hoopsidian?"). An AI tracking gimbal for a
// phone. XbotGo publishes no SDK; this is its Bluetooth LE protocol as read
// from a capture of its own app (the iPhone's Bluetooth logging profile) and
// then replayed from the Mac:
//
// · It advertises as "XbotGo-xxxxxx" and connects with NO pairing, handshake
//   or encryption. Service AE30: AE01 takes commands (write without response),
//   AE02 sends everything back (notify).
// · Every message is a FRAME: aa 55 · length (2 bytes, little-endian) ·
//   payload · CRC-16/XMODEM (poly 0x1021, init 0) over the WHOLE frame from
//   `aa`, stored little-endian. The payload's first byte is the command.
// · In BASKETBALL MODE THE GIMBAL TRACKS BY ITSELF (its own camera and chip):
//   the phone only switches it on and off. While it tracks it sends a text log
//   (command 0x78) — "SDKStart", then about 16 lines a second saying where it
//   sees the play ("FIN:x1146 y811 … YawErr-133 … Ctrl:X-50 Y273 zoomSz0") in
//   a 2560 × 1440 picture — and "SDKStop" when switched off.
// · "Track me" is the other way round: the PHONE steers, streaming pan
//   commands about 9 times a second. That stream is how Hoopsidian aims it by
//   hand (the XbotGo app has no manual control).
//
// ONLY COMMANDS SEEN IN THE CAPTURE ARE EVER SENT. Unknown bytes written to a
// motorised gimbal are not an experiment worth making.
//
// Pure: framing, commands, parsing. The Bluetooth link itself is
// Hoopwise/Services/GameCamera/ChameleonLink.swift (iOS).

nonisolated enum ChameleonProtocol {
    /// The advertised name starts with this.
    static let namePrefix = "XbotGo"
    static let serviceUUID = "AE30"
    static let commandUUID = "AE01"
    static let replyUUID = "AE02"
    /// The gimbal's picture, in the readout's units.
    static let pictureWidth = 2560
    static let pictureHeight = 1440
    /// How often the phone sends a pan command while aiming (the app's pace).
    static let panInterval = 0.115
    /// The pan speed the replay used (the app sent 70–330).
    static let defaultPanSpeed: UInt16 = 150

    // MARK: Framing

    static func crc16(_ bytes: some Sequence<UInt8>) -> UInt16 {
        var crc: UInt16 = 0
        for byte in bytes {
            crc ^= UInt16(byte) << 8
            for _ in 0..<8 { crc = (crc & 0x8000) != 0 ? (crc << 1) ^ 0x1021 : crc << 1 }
        }
        return crc
    }

    /// The frame that carries `payload`.
    static func frame(_ payload: [UInt8]) -> Data {
        var bytes: [UInt8] = [0xAA, 0x55, UInt8(payload.count & 0xFF), UInt8((payload.count >> 8) & 0xFF)] + payload
        let crc = crc16(bytes)
        bytes += [UInt8(crc & 0xFF), UInt8(crc >> 8)]
        return Data(bytes)
    }

    // MARK: Commands (as the XbotGo app sent them)

    enum PanDirection: UInt8, Sendable {
        /// The camera turns to ITS left (the right of someone facing it).
        case cameraLeft = 0x62
        /// The camera turns to its right.
        case cameraRight = 0x66
    }

    enum Command: Equatable, Sendable {
        /// Sent once after connecting.
        case hello
        /// Basketball, its settings, tracking on.
        case basketballTracking
        /// Tracking off.
        case trackingOff
        /// The phone steers ("track me" mode on).
        case phoneControlOn
        /// The phone stops steering.
        case phoneControlOff
        /// One pan step — repeated every `panInterval` while aiming.
        case pan(PanDirection, speed: UInt16)
        /// Stop turning.
        case panStop

        /// The payloads, in the order sent.
        var payloads: [[UInt8]] {
            switch self {
            case .hello:
                return [[0x62, 0x01], [0x58, 0x01], [0x76, 0x01]]
            case .basketballTracking:
                return [[0x70, 0x24],                                         // sport 36 = basketball
                        [0x72, 0xE8, 0x03, 0x00, 0x00, 0x69, 0x00, 0x00, 0x00], // "yawLim105"
                        [0x6F, 0x01],                                         // tracking on
                        [0x45, 0x01]]
            case .trackingOff:
                return [[0x6F, 0x00]]
            case .phoneControlOn:
                return [[0x7A, 0x01], [0x6C, 0, 0, 0, 0, 0, 0, 0, 0]]
            case .phoneControlOff:
                return [[0x7A, 0x00], [0x6B, 0x04]]
            case .pan(let direction, let speed):
                return [[0x41, 0x00, direction.rawValue, UInt8(speed & 0xFF), UInt8(speed >> 8), 0xFA, 0x00]]
            case .panStop:
                return [[0x41, 0x00, 0x73, 0x00, 0x00, 0x00, 0x00]]
            }
        }

        var frames: [Data] { payloads.map(ChameleonProtocol.frame) }
    }

    // MARK: Reading what comes back

    /// Takes the bytes notifications deliver (a frame may arrive in several)
    /// and gives back each whole frame's payload whose checksum is right.
    struct Deframer: Sendable {
        private var buffer: [UInt8] = []
        /// A frame claiming to be longer than this is noise; the scan moves on.
        static let longest = 4096

        init() {}

        mutating func append(_ data: Data) -> [[UInt8]] {
            buffer += data
            var out: [[UInt8]] = []
            while true {
                guard let start = firstHeader() else {
                    // Keep a trailing 0xAA: the 0x55 may be in the next piece.
                    buffer = buffer.last == 0xAA ? [0xAA] : []
                    return out
                }
                if start > 0 { buffer.removeFirst(start) }
                guard buffer.count >= 4 else { return out }
                let length = Int(buffer[2]) | Int(buffer[3]) << 8
                guard length <= Self.longest else {
                    buffer.removeFirst(2)
                    continue
                }
                let total = 4 + length + 2
                guard buffer.count >= total else { return out }
                let frame = Array(buffer[0..<total])
                let crc = UInt16(frame[total - 2]) | UInt16(frame[total - 1]) << 8
                if crc == ChameleonProtocol.crc16(frame[0..<(total - 2)]) {
                    out.append(Array(frame[4..<(4 + length)]))
                    buffer.removeFirst(total)
                } else {
                    buffer.removeFirst(2)
                }
            }
        }

        private func firstHeader() -> Int? {
            guard buffer.count >= 2 else { return nil }
            for i in 0..<(buffer.count - 1) where buffer[i] == 0xAA && buffer[i + 1] == 0x55 { return i }
            return nil
        }
    }

    /// What one payload says.
    enum Message: Equatable, Sendable {
        /// The tracking log (command 0x78).
        case text(String)
        /// The battery, in percent (command 0x67 — 88, 81, 76 over an evening).
        case battery(Int)
        /// A reading sent every second (command 0x52 — 23…46, climbing over an
        /// evening: probably a temperature; not shown).
        case heartbeat(Int)
        /// Anything else, kept as it came.
        case other(command: UInt8, bytes: [UInt8])
    }

    static func message(_ payload: [UInt8]) -> Message? {
        guard let command = payload.first else { return nil }
        let rest = Array(payload.dropFirst())
        switch command {
        case 0x78:
            return .text(String(decoding: rest, as: UTF8.self))
        case 0x67 where rest.count == 1:
            return .battery(Int(rest[0]))
        case 0x52 where rest.count == 1:
            return .heartbeat(Int(rest[0]))
        default:
            return .other(command: command, bytes: rest)
        }
    }

    /// One line of the tracking log saying where it sees the play.
    struct Reading: Equatable, Codable, Sendable {
        var frame: Int
        /// Where the play is, in the 2560 × 1440 picture (x1280 y720 = the
        /// middle — what it reports when it sees nothing).
        var x: Int
        var y: Int
        /// How far the play is from the middle, across.
        var yawError: Int
        /// The turn it applies (left negative), and its tilt.
        var controlX: Int
        var controlY: Int
        /// The zoom it suggests: 0, 1 or 2.
        var zoom: Int

        /// It reported somewhere other than the dead centre.
        var seesPlay: Bool { yawError != 0 || x != ChameleonProtocol.pictureWidth / 2 }
    }

    /// Something the log announces.
    enum LogEvent: Equatable, Sendable {
        case started(version: String?)
        case stopped
    }

    /// The readings and the announcements in a piece of the log.
    static func parse(log text: String) -> (readings: [Reading], events: [LogEvent]) {
        var readings: [Reading] = []
        var events: [LogEvent] = []
        var version: String?
        for raw in text.split(whereSeparator: \.isNewline) {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.hasPrefix("SDKV") {
                version = line.split(separator: "-").first.map { String($0.dropFirst(3)) }
            } else if line.hasPrefix("SDKStart") {
                if !events.contains(where: { if case .started = $0 { return true } else { return false } }) {
                    events.append(.started(version: version))
                }
            } else if line.hasPrefix("SDKStop") {
                events.append(.stopped)
            } else if line.contains("FIN:x"), let reading = reading(line) {
                readings.append(reading)
            }
        }
        return (readings, events)
    }

    /// "Frame10 FIN:x1146 y811 V0 YawErr-133 out-126 Ctrl:X-50 Y273 zoomSz0 In:0 Lock:0/0"
    static func reading(_ line: String) -> Reading? {
        var frame: Int?, x: Int?, y: Int?, yawError: Int?, controlX: Int?, controlY: Int?, zoom: Int?
        var afterControl = false
        for token in line.split(separator: " ").map(String.init) {
            if let n = number(token, after: "Frame") { frame = n }
            else if let n = number(token, after: "FIN:x") { x = n }
            else if let n = number(token, after: "YawErr") { yawError = n }
            else if let n = number(token, after: "Ctrl:X") { controlX = n; afterControl = true }
            else if let n = number(token, after: "zoomSz") { zoom = n }
            else if afterControl, controlY == nil, let n = number(token, after: "Y") { controlY = n }
            else if x != nil, y == nil, let n = number(token, after: "y") { y = n }
        }
        guard let x, let y, let yawError, let controlX else { return nil }
        return Reading(frame: frame ?? 0, x: x, y: y, yawError: yawError, controlX: controlX,
                       controlY: controlY ?? 0, zoom: zoom ?? 0)
    }

    private static func number(_ token: String, after prefix: String) -> Int? {
        guard token.hasPrefix(prefix) else { return nil }
        return Int(token.dropFirst(prefix.count))
    }
}
