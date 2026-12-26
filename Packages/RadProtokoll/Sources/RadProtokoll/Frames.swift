import Foundation

// Bluetooth-Protokoll des Tenways CGO600 (Nordic UART).
// Portiert aus tenways-bridge, MIT, (c) 2026 Stein Milder:
// https://github.com/stein155/tenways-bridge

public enum BikeProtocol {
    public static let serviceUUID = "6E400001-B5A3-F393-E0A9-E50E24DCCA9E"
    public static let writeUUID = "6E400002-B5A3-F393-E0A9-E50E24DCCA9E"
    public static let notifyUUID = "6E400003-B5A3-F393-E0A9-E50E24DCCA9E"

    /// Dieselbe Statusabfrage, die tenways-bridge an das CGO600 Pro schickt.
    static let statusFields: [UInt8] = [
        0x07, 0x11, 0x12, 0x13, 0x14, 0x15, 0x16, 0x17, 0x21, 0x1A, 0x2D,
    ]

    public static let statusRequest = readRequest(statusFields)

    /// CRC-16/MODBUS
    static func crc16(_ bytes: some Sequence<UInt8>) -> UInt16 {
        var crc: UInt16 = 0xFFFF
        for byte in bytes {
            crc ^= UInt16(byte)
            for _ in 0..<8 {
                crc = crc & 1 == 1 ? (crc >> 1) ^ 0xA001 : crc >> 1
            }
        }
        return crc
    }

    static func readRequest(_ fields: [UInt8]) -> [UInt8] {
        let body = [0x52, UInt8(fields.count)] + fields
        let crc = crc16(body)
        return body + [UInt8(crc & 0xFF), UInt8(crc >> 8), 0x45]
    }
}

/// Was das Rad gemeldet hat. `nil` heißt: noch nie gelesen.
public struct BikeReading: Codable, Equatable, Sendable {
    public var battery: Int?
    public var odometerKm: Double?
    public var tripKm: Double?
    public var rangeKm: Double?
    public var speedKmh: Double?

    public init(battery: Int? = nil, odometerKm: Double? = nil, tripKm: Double? = nil,
                rangeKm: Double? = nil, speedKmh: Double? = nil) {
        self.battery = battery
        self.odometerKm = odometerKm
        self.tripKm = tripKm
        self.rangeKm = rangeKm
        self.speedKmh = speedKmh
    }

    /// Übernimmt ein Feld. `false`, wenn es unbekannt oder unplausibel ist.
    @discardableResult
    mutating func apply(field: UInt8, value: [UInt8]) -> Bool {
        switch field {
        case 0x1A:
            guard let n = Self.number(Array(value.prefix(1)), max: 100) else { return false }
            battery = Int(n)
        case 0x17:
            guard let n = Self.number(value, max: 10_000_000) else { return false }
            odometerKm = n / 10
        case 0x14:
            guard let n = Self.number(value, max: 100_000) else { return false }
            tripKm = n / 10
        case 0x11:
            guard let n = Self.number(value, max: 1_500) else { return false }
            speedKmh = n / 10
        case 0x16:
            // Der Wert kann mit 0x0000 aufgefüllt sein.
            let padded = value.count >= 4 && value[2] == 0 && value[3] == 0
            guard value.count >= 2,
                  let n = Self.number(padded ? Array(value.prefix(2)) : value, max: 20_000), n > 0
            else {
                // „Unbekannt“: ein alter Wert würde nicht mehr zum Akku passen.
                rangeKm = nil
                return false
            }
            rangeKm = n / 10
        default:
            return false
        }
        return true
    }

    private static func number(_ bytes: [UInt8], max: Double) -> Double? {
        guard !bytes.isEmpty, bytes.count <= 4 else { return nil }
        if bytes.count > 1, bytes.allSatisfy({ $0 == 0xFF }) { return nil }
        let n = Double(bytes.reduce(UInt32(0)) { $0 << 8 | UInt32($1) })
        return n <= max ? n : nil
    }
}

/// Setzt Bluetooth-Häppchen zu Frames zusammen: 0x52 [Länge] [Felder] [CRC] 0x45
struct FrameParser {
    private var buffer: [UInt8] = []
    private(set) var badCRC = 0

    mutating func dropPartial() { buffer.removeAll() }

    /// Liefert die Felder aller vollständigen, gültigen Frames.
    mutating func feed(_ data: [UInt8]) -> [[(field: UInt8, value: [UInt8])]] {
        buffer += data
        if buffer.count > 512 { buffer.removeFirst(buffer.count - 512) }
        var frames: [[(field: UInt8, value: [UInt8])]] = []

        while let start = buffer.firstIndex(of: 0x52) {
            buffer.removeFirst(start)
            guard buffer.count >= 2 else { return frames }
            let end = 2 + Int(buffer[1])
            guard buffer.count >= end + 3 else { return frames }
            guard buffer[end + 2] == 0x45 else {
                buffer.removeFirst()
                continue
            }
            // Das CGO600 sendet die CRC mit dem hohen Byte zuerst, das Pro mit dem niedrigen.
            let crc = BikeProtocol.crc16(buffer[..<end])
            let a = UInt16(buffer[end]), b = UInt16(buffer[end + 1])
            if crc == a << 8 | b || crc == b << 8 | a {
                frames.append(Self.fields(Array(buffer[2..<end])))
            } else {
                badCRC += 1
            }
            buffer.removeFirst(end + 3)
        }
        buffer.removeAll()
        return frames
    }

    private static func fields(_ payload: [UInt8]) -> [(field: UInt8, value: [UInt8])] {
        var result: [(field: UInt8, value: [UInt8])] = []
        var pos = 0
        while pos + 2 <= payload.count {
            let next = pos + 2 + Int(payload[pos + 1])
            guard next <= payload.count else { break }
            result.append((payload[pos], Array(payload[(pos + 2)..<next])))
            pos = next
        }
        return result
    }
}
