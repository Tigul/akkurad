import Foundation

/// Estimates the range from consumption over the most recent kilometres.
///
/// The window counts kilometres, not days: the estimate adapts to cold, headwind
/// or a different assist level, no matter how often you ride.
public struct RangeEstimator: Codable, Equatable, Sendable {
    /// How many kilometres count towards consumption.
    public static let windowKm = 30.0
    /// Any earlier would be a guess, because the battery only reports whole percent.
    public static let minimumKm = 5.0
    static let minimumPercent = 5
    private static let stepKm = 0.5

    struct Point: Codable, Equatable, Sendable {
        var km: Double
        var battery: Int
        /// No consumption between the previous point and this one, e.g. after charging.
        var startsNew: Bool
    }

    private(set) var points: [Point] = []
    private var latest: Point?

    public init() {}

    /// Only call with freshly read values, or battery and distance do not match.
    public mutating func add(battery: Int, odometerKm km: Double) {
        guard let last = latest, let anchor = points.last else {
            restart(battery: battery, km: km)
            return
        }
        let driven = km - last.km
        let rise = battery - last.battery
        if driven < 0 {
            // Different bike or reset display.
            points = []
            restart(battery: battery, km: km)
        } else if rise >= 3 || (driven < 0.05 && abs(rise) >= 2) || driven > 100 {
            // Charged, changed while parked, or not connected for too long.
            if last.km > anchor.km { points.append(last) }
            restart(battery: battery, km: km)
        } else {
            latest = Point(km: km, battery: battery, startsNew: false)
            if km - anchor.km >= Self.stepKm { points.append(latest!) }
        }
        dropOld()
    }

    /// Consumption in percent per kilometre, once enough has been ridden.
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
