import Foundation

/// Schätzt die Reichweite aus dem Verbrauch der zuletzt gefahrenen Kilometer.
///
/// Das Fenster zählt Kilometer statt Tage: So passt sich die Schätzung an Kälte,
/// Gegenwind oder eine andere Unterstützungsstufe an, egal wie oft du fährst.
public struct RangeEstimator: Codable, Equatable, Sendable {
    /// So viele Kilometer zählen für den Verbrauch.
    public static let windowKm = 30.0
    /// Vorher wäre die Schätzung geraten, denn der Akku meldet nur ganze Prozent.
    public static let minimumKm = 5.0
    static let minimumPercent = 5
    private static let stepKm = 0.5

    struct Point: Codable, Equatable, Sendable {
        var km: Double
        var battery: Int
        /// Kein Verbrauch zwischen dem Punkt davor und diesem, etwa nach dem Laden.
        var startsNew: Bool
    }

    private(set) var points: [Point] = []
    private var latest: Point?

    public init() {}

    /// Nur mit frisch gelesenen Werten aufrufen, sonst passen Akku und Kilometer nicht zusammen.
    public mutating func add(battery: Int, odometerKm km: Double) {
        guard let last = latest, let anchor = points.last else {
            restart(battery: battery, km: km)
            return
        }
        let driven = km - last.km
        let rise = battery - last.battery
        if driven < 0 {
            // Anderes Rad oder zurückgesetztes Display.
            points = []
            restart(battery: battery, km: km)
        } else if rise >= 3 || (driven < 0.05 && abs(rise) >= 2) || driven > 100 {
            // Geladen, im Stand verändert oder zu lange nicht verbunden.
            if last.km > anchor.km { points.append(last) }
            restart(battery: battery, km: km)
        } else {
            latest = Point(km: km, battery: battery, startsNew: false)
            if km - anchor.km >= Self.stepKm { points.append(latest!) }
        }
        dropOld()
    }

    /// Verbrauch in Prozent je Kilometer, sobald genug gefahren ist.
    public var percentPerKm: Double? {
        var all = points
        if let latest, let anchor = points.last, latest.km > anchor.km { all.append(latest) }
        var km = 0.0
        var percent = 0
        for (from, to) in zip(all, all.dropFirst()).reversed() where !to.startsNew {
            km += to.km - from.km
            percent += from.battery - to.battery
            if km >= Self.windowKm { break }
        }
        guard km >= Self.minimumKm, percent >= Self.minimumPercent else { return nil }
        return Double(percent) / km
    }

    public func rangeKm(battery: Int) -> Double? {
        percentPerKm.map { Double(battery) / $0 }
    }

    private mutating func restart(battery: Int, km: Double) {
        let point = Point(km: km, battery: battery, startsNew: true)
        points.append(point)
        latest = point
    }

    private mutating func dropOld() {
        var km = 0.0
        for i in points.indices.dropFirst().reversed() {
            if !points[i].startsNew { km += points[i].km - points[i - 1].km }
            if km >= Self.windowKm {
                points.removeFirst(i - 1)
                return
            }
        }
    }
}
