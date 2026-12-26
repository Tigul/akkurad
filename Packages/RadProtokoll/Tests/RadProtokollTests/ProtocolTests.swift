import XCTest
@testable import RadProtokoll

final class ProtocolTests: XCTestCase {
    let start = Date(timeIntervalSince1970: 1_800_000_000)

    /// Hängt CRC und Endbyte an; das Pro sendet das niedrige CRC-Byte zuerst.
    func reply(_ body: [UInt8], pro: Bool = true) -> [UInt8] {
        let crc = BikeProtocol.crc16(body)
        let low = UInt8(crc & 0xFF), high = UInt8(crc >> 8)
        return body + (pro ? [low, high] : [high, low]) + [0x45]
    }

    func testRequestMatchesReference() {
        // Feste Bytefolge aus den Tests von tenways-bridge.
        XCTAssertEqual(BikeProtocol.readRequest([0xD2]), [0x52, 0x01, 0xD2, 0x51, 0xDC, 0x45])
        XCTAssertEqual(BikeProtocol.statusRequest.count, 16)
    }

    func testReadsValuesInBothCRCOrders() {
        let body: [UInt8] = [0x52, 15, 0x1A, 1, 63, 0x17, 4, 0, 0, 0x30, 0x39, 0x14, 2, 0, 125, 0x16, 0]
        for pro in [true, false] {
            var s = BikeSession(previous: .init(), connectedAt: start)
            XCTAssertEqual(s.receive(reply(body, pro: pro), at: start), .data)
            XCTAssertEqual(s.reading, BikeReading(battery: 63, odometerKm: 1234.5, tripKm: 12.5))
        }
    }

    func testSplitFrameAndStrayByte() {
        var s = BikeSession(previous: .init(), connectedAt: start)
        let frame = reply([0x52, 6, 0x17, 4, 0, 0, 0x30, 0x39])
        XCTAssertEqual(s.receive([0x00] + frame.prefix(4), at: start), .nothing)
        XCTAssertEqual(s.receive(Array(frame.dropFirst(4)), at: start.addingTimeInterval(0.1)), .data)
        XCTAssertEqual(s.reading.odometerKm, 1234.5)
    }

    func testAbandonedFrameDoesNotBlockNext() {
        var s = BikeSession(previous: .init(), connectedAt: start)
        _ = s.receive([0x52, 0x30, 0x11], at: start)
        XCTAssertEqual(s.receive(reply([0x52, 3, 0x1A, 1, 64]), at: start.addingTimeInterval(5)), .data)
        XCTAssertEqual(s.reading.battery, 64)
    }

    func testBadCRCIsRejected() {
        var s = BikeSession(previous: .init(battery: 50), connectedAt: start)
        var frame = reply([0x52, 3, 0x1A, 1, 10])
        frame[4] ^= 0xFF
        XCTAssertEqual(s.receive(frame, at: start), .nothing)
        XCTAssertEqual(s.badCRC, 1)
        XCTAssertNil(s.lastFrameAt)
        XCTAssertEqual(s.reading.battery, 50)
    }

    func testIgnoresZeroBatteryOnlyRightAfterConnecting() {
        var s = BikeSession(previous: .init(battery: 71), connectedAt: start)
        let zero = reply([0x52, 3, 0x1A, 1, 0])
        XCTAssertEqual(s.receive(zero, at: start.addingTimeInterval(1)), .nothing)
        XCTAssertEqual(s.reading.battery, 71)
        XCTAssertEqual(s.receive(zero, at: start.addingTimeInterval(10)), .data)
        XCTAssertEqual(s.reading.battery, 0)
    }

    func testKeepsReadingOnEmptyOrImplausibleValues() {
        var old = BikeReading(battery: 57, odometerKm: 1234, rangeKm: 40)
        var s = BikeSession(previous: old, connectedAt: start)
        _ = s.receive(reply([0x52, 11, 0x17, 0, 0x1A, 1, 101, 0x16, 2, 0xFF, 0xFF, 0x17, 0]), at: start)
        XCTAssertNotNil(s.lastFrameAt)
        old.rangeKm = nil // 0xFFFF: das Rad kennt gerade keine Reichweite
        XCTAssertEqual(s.reading, old)
        XCTAssertFalse(s.isFresh)
    }

    func testDisplayError() {
        var s = BikeSession(previous: .init(), connectedAt: start)
        XCTAssertEqual(s.receive(Array("AT+NAME=X\r\n".utf8), at: start), .displayError("AT+NAME=X"))
    }

    func testWidgetReloadsSparinglyInBackground() {
        var p = WidgetReloadPolicy()
        XCTAssertTrue(p.shouldReload(.init(battery: 80), at: start, foreground: false))
        XCTAssertFalse(p.shouldReload(.init(battery: 79), at: start.addingTimeInterval(60), foreground: false))
        XCTAssertTrue(p.shouldReload(.init(battery: 78), at: start.addingTimeInterval(700), foreground: false))
        XCTAssertFalse(p.shouldReload(.init(battery: 78), at: start.addingTimeInterval(9000), foreground: false))
        XCTAssertTrue(p.shouldReload(.init(battery: 78), at: start.addingTimeInterval(9001), foreground: false, final: true))
    }
}
