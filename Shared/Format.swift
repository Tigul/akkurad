import BikeKit
import SwiftUI

extension BikeSnapshot {
    var batteryText: String { reading.battery.map { "\($0)%" } ?? "–" }
    var batteryFraction: Double { Double(reading.battery ?? 0) / 100 }
    var odometerText: String { Self.km(reading.odometerKm, digits: 0) }

    var rangeText: String { (rangeIsEstimate ? "approx. " : "") + Self.km(rangeKm, digits: 0) }
    /// For narrow spots.
    var shortRangeText: String { (rangeIsEstimate ? "~" : "") + Self.km(rangeKm, digits: 0) }

    /// "Today" would be wrong in the widget after midnight, hence weekday or date.
    var timeText: String {
        let recent = Date.now.timeIntervalSince(updatedAt) < 6 * 86_400
        let day: Date.FormatStyle = recent
            ? .dateTime.weekday(.abbreviated)
            : .dateTime.day().month(.twoDigits)
        let time = Date.FormatStyle.dateTime.hour().minute()
        return "\(updatedAt.formatted(day)) \(updatedAt.formatted(time))"
    }

    var batteryColor: Color {
        switch reading.battery ?? 100 {
        case ...15: .red
        case ...35: .orange
        default: .green
        }
    }

    static func km(_ value: Double?, digits: Int) -> String {
        guard let value else { return "–" }
        let style = FloatingPointFormatStyle<Double>.number.precision(.fractionLength(digits))
        return "\(value.formatted(style)) km"
    }
}
