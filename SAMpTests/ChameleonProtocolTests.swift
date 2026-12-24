import XCTest
@testable import Hoopwise

/// The XbotGo Chameleon's Bluetooth protocol (17 Dec 2026). Every frame here
/// is one captured from the XbotGo app or from the gimbal itself — the
/// commands Hoopsidian sends must match them byte for byte.
final class ChameleonProtocolTests: XCTestCase {
    private func bytes(_ hex: String) -> [UInt8] {
        hex.split(separator: " ").map { UInt8($0, radix: 16)! }
    }

    func testTheChecksumMatchesEveryCapturedFrame() {
        for hex in ["aa 55 02 00 52 17 2c b6", "aa 55 02 00 52 18 c3 47", "aa 55 02 00 52 19 e2 57",
                    "aa 55 02 00 52 1a 81 67", "aa 55 02 00 67 58 67 f5", "aa 55 02 00 66 00 ab 1d",
                    "aa 55 07 00 41 00 66 80 00 fa 00 5c 24"] {
            let frame = bytes(hex)
            XCTAssertEqual(Array(ChameleonProtocol.frame(Array(frame[4..<(frame.count - 2)]))), frame, hex)
        }
    }

    func testTheCommandsAreTheOnesTheAppSent() {
        func hex(_ command: ChameleonProtocol.Command) -> [String] {
            command.frames.map { $0.map { String(format: "%02x", $0) }.joined(separator: " ") }
        }
        XCTAssertEqual(hex(.hello), ["aa 55 02 00 62 01 4e c1", "aa 55 02 00 58 01 10 2b", "aa 55 02 00 76 01 f9 0e"])
        XCTAssertEqual(hex(.basketballTracking), ["aa 55 02 00 70 24 98 d0",
                                                  "aa 55 09 00 72 e8 03 00 00 69 00 00 00 5a f6",
                                                  "aa 55 02 00 6f 01 12 b7",
                                                  "aa 55 02 00 45 01 3f 5e"])
        XCTAssertEqual(hex(.trackingOff), ["aa 55 02 00 6f 00 33 a7"])
        XCTAssertEqual(hex(.phoneControlOn), ["aa 55 02 00 7a 01 94 4b", "aa 55 09 00 6c 00 00 00 00 00 00 00 00 17 ca"])
        XCTAssertEqual(hex(.phoneControlOff), ["aa 55 02 00 7a 00 b5 5b", "aa 55 02 00 6b 04 73 2b"])
        XCTAssertEqual(hex(.panStop), ["aa 55 07 00 41 00 73 00 00 00 00 63 22"])
        XCTAssertEqual(hex(.pan(.cameraLeft, speed: 0x4a)), ["aa 55 07 00 41 00 62 4a 00 fa 00 55 76"])
        XCTAssertEqual(hex(.pan(.cameraRight, speed: 0x80)), ["aa 55 07 00 41 00 66 80 00 fa 00 5c 24"])
    }

    func testFramesSplitAcrossNotificationsAreRebuilt() {
        var deframer = ChameleonProtocol.Deframer()
        let a = ChameleonProtocol.frame([0x67, 0x58])
        let b = ChameleonProtocol.frame([0x52, 0x18])
        var stream = Data([0x01, 0x02]) + a + b   // noise first
        let first = stream.prefix(5)
        stream.removeFirst(5)
        XCTAssertTrue(deframer.append(first).isEmpty)
        XCTAssertEqual(deframer.append(stream), [[0x67, 0x58], [0x52, 0x18]])
        // A frame with a wrong checksum is dropped; the next good one still comes through.
        var bad = Array(ChameleonProtocol.frame([0x66, 0x00]))
        bad[bad.count - 1] ^= 0xFF
        XCTAssertEqual(deframer.append(Data(bad) + ChameleonProtocol.frame([0x66, 0x00])), [[0x66, 0x00]])
    }

    func testMessagesAreRead() {
        XCTAssertEqual(ChameleonProtocol.message([0x67, 0x58]), .battery(88))
        XCTAssertEqual(ChameleonProtocol.message([0x52, 0x2e]), .heartbeat(46))
        XCTAssertEqual(ChameleonProtocol.message([0x78] + Array("SDKStart\n".utf8)), .text("SDKStart\n"))
        XCTAssertEqual(ChameleonProtocol.message([0x66, 0x00]), .other(command: 0x66, bytes: [0x00]))
        XCTAssertNil(ChameleonProtocol.message([]))
    }

    func testTheTrackingLogIsRead() {
        let log = """
        SDKV3.3.3-1111-type36
        Basketballbase yawLim105 speedTH85 areaTH2000 pitchInit6 Zoom1.4
        SDKStart
        Frame1 fps0 SZ0 Yaw-2.0 Pit0.0
        Frame1 FIN:x1280 y870 V0 YawErr0 out0 Ctrl:X0 Y450 zoomSz0 In:0 Lock:0/0
        Frame10 FIN:x1146 y811 V0 YawErr-133 out-126 Ctrl:X-50 Y273 zoomSz0 In:0 Lock:0/0
        Frame97 FIN:x1402 y720 V0 YawErr122 out116 Ctrl:X116 Y0 zoomSz2 In:0 Lock:0/0
        SDKStop
        """
        let parsed = ChameleonProtocol.parse(log: log)
        XCTAssertEqual(parsed.events, [.started(version: "V3.3.3"), .stopped])
        XCTAssertEqual(parsed.readings.count, 3)
        XCTAssertEqual(parsed.readings[1], ChameleonProtocol.Reading(frame: 10, x: 1146, y: 811, yawError: -133,
                                                                     controlX: -50, controlY: 273, zoom: 0))
        XCTAssertEqual(parsed.readings[2].zoom, 2)
        XCTAssertFalse(parsed.readings[0].seesPlay, "the dead centre is what it reports when it sees nothing")
        XCTAssertTrue(parsed.readings[1].seesPlay)
    }
}
