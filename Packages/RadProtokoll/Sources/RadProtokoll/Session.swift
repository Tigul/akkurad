import Foundation

/// Der Stand, den App und Widget anzeigen.
public struct BikeSnapshot: Codable, Equatable, Sendable {
    public var reading: BikeReading
    public var updatedAt: Date
    /// Aus dem Verbrauch geschätzt, falls das Rad selbst nichts meldet.
    public var estimatedRangeKm: Double?

    public init(reading: BikeReading, updatedAt: Date, estimatedRangeKm: Double? = nil) {
        self.reading = reading
        self.updatedAt = updatedAt
        self.estimatedRangeKm = estimatedRangeKm
    }

    public var rangeKm: Double? { reading.rangeKm ?? estimatedRangeKm }
    public var rangeIsEstimate: Bool { reading.rangeKm == nil && estimatedRangeKm != nil }
}

/// Eine Bluetooth-Verbindung, ohne Bluetooth-Code: Bytes rein, Werte raus.
public struct BikeSession {
    public enum Event: Equatable {
        case nothing
        /// Gültige Antwort; neue Werte stehen in `reading`.
        case data
        /// Das Display meldet einen Fehler im Klartext.
        case displayError(String)
    }

    public private(set) var reading: BikeReading
    public private(set) var lastFrameAt: Date?
    /// Akku und Kilometer stammen beide aus dieser Verbindung.
    public var isFresh: Bool { freshFields.isSuperset(of: [0x1A, 0x17]) }
    public var badCRC: Int { parser.badCRC }

    private let connectedAt: Date
    private var lastChunkAt: Date?
    private var parser = FrameParser()
    private var freshFields: Set<UInt8> = []

    /// `previous` bleibt stehen, bis das Rad neue Werte liefert.
    public init(previous: BikeReading, connectedAt: Date) {
        reading = previous
        self.connectedAt = connectedAt
    }

    public mutating func receive(_ data: [UInt8], at now: Date) -> Event {
        if data.starts(with: Array("AT+".utf8)) {
            let text = String(decoding: data, as: UTF8.self)
            return .displayError(text.trimmingCharacters(in: .whitespacesAndNewlines))
        }
        // Nach einer Pause kommt der Rest eines angefangenen Frames nicht mehr.
        if let last = lastChunkAt, now.timeIntervalSince(last) > 0.5 { parser.dropPartial() }
        lastChunkAt = now

        var gotValue = false
        for frame in parser.feed(data) {
            lastFrameAt = now
            for (field, value) in frame {
                // Direkt nach dem Verbinden meldet das Pro kurz 0 % Akku.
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

/// iOS erlaubt im Hintergrund nur einige Dutzend Widget-Aktualisierungen am Tag.
public struct WidgetReloadPolicy {
    private var shown: BikeReading?
    private var lastReload: Date?

    public init() {}

    /// `final`: die Verbindung ist zu Ende, der letzte Stand muss ins Widget.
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
