import Foundation

/// The state shown by the app and the widget.
public struct BikeSnapshot: Codable, Equatable, Sendable {
    public var reading: BikeReading
    public var updatedAt: Date
    /// Estimated from consumption if the bike itself reports nothing.
    public var estimatedRangeKm: Double?

    public init(reading: BikeReading, updatedAt: Date, estimatedRangeKm: Double? = nil) {
        self.reading = reading
        self.updatedAt = updatedAt
        self.estimatedRangeKm = estimatedRangeKm
    }

    public var rangeKm: Double? { reading.rangeKm ?? estimatedRangeKm }
    public var rangeIsEstimate: Bool { reading.rangeKm == nil && estimatedRangeKm != nil }
}

/// A Bluetooth connection without Bluetooth code: bytes in, values out.
public struct BikeSession {
    public enum Event: Equatable {
        case nothing
        /// Valid reply; the new values are in `reading`.
        case data
        /// The display reports an error in plain text.
        case displayError(String)
    }

    public private(set) var reading: BikeReading
    public private(set) var lastFrameAt: Date?
    /// Battery and odometer both come from this connection.
    public var isFresh: Bool { freshFields.isSuperset(of: [0x1A, 0x17]) }
    public var badCRC: Int { parser.badCRC }

    private let connectedAt: Date
    private var lastChunkAt: Date?
    private var parser = FrameParser()
    private var freshFields: Set<UInt8> = []

    /// `previous` stays until the bike delivers new values.
    public init(previous: BikeReading, connectedAt: Date) {
        reading = previous
        self.connectedAt = connectedAt
    }

    public mutating func receive(_ data: [UInt8], at now: Date) -> Event {
        if data.starts(with: Array("AT+".utf8)) {
            let text = String(decoding: data, as: UTF8.self)
            return .displayError(text.trimmingCharacters(in: .whitespacesAndNewlines))
        }
        // After a pause, the rest of a partial frame will not arrive any more.
        if let last = lastChunkAt, now.timeIntervalSince(last) > 0.5 { parser.dropPartial() }
        lastChunkAt = now

        var gotValue = false
        for frame in parser.feed(data) {
            lastFrameAt = now
            for (field, value) in frame {
                // Right after connecting, the Pro briefly reports 0% battery.
                if field == 0x1A, value.first == 0, now.timeIntervalSince(connectedAt) < 6 { continue }
                if reading.apply(field: field, value: value) {
                    gotValue = true
                    freshFields.insert(field)
                }
            }
        }
        return gotValue ? .data : .nothing
    }
}

/// iOS only allows a few dozen widget reloads per day in the background.
public struct WidgetReloadPolicy {
    private var shown: BikeReading?
    private var lastReload: Date?

    public init() {}

    /// `final`: the connection has ended, the last state must reach the widget.
    public mutating func shouldReload(_ reading: BikeReading, at now: Date,
                                      foreground: Bool, final: Bool = false) -> Bool {
        let changed = shown?.battery != reading.battery || shown?.odometerKm != reading.odometerKm
        let pause: TimeInterval = foreground ? 30 : 600
        let due = lastReload.map { now.timeIntervalSince($0) >= pause } ?? true
        guard final || (changed && due) else { return false }
        shown = reading
        lastReload = now
        return true
    }
}
