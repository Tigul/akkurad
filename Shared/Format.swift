import RadProtokoll
import SwiftUI

private let german = Locale(identifier: "de_DE")

extension BikeSnapshot {
    var batteryText: String { reading.battery.map { "\($0) %" } ?? "–" }
    var batteryFraction: Double { Double(reading.battery ?? 0) / 100 }
    var odometerText: String { Self.km(reading.odometerKm, digits: 0) }

    var rangeText: String { (rangeIsEstimate ? "ca. " : "") + Self.km(rangeKm, digits: 0) }
    /// Für schmale Stellen.
    var shortRangeText: String { (rangeIsEstimate ? "~" : "") + Self.km(rangeKm, digits: 0) }

    /// „heute“ wäre im Widget nach Mitternacht falsch, darum Wochentag oder Datum.
    var timeText: String {
        let recent = Date.now.timeIntervalSince(updatedAt) < 6 * 86_400
        let day: Date.FormatStyle = recent
            ? .dateTime.weekday(.abbreviated).locale(german)
            : .dateTime.day().month(.twoDigits).locale(german)
        let time = Date.FormatStyle.dateTime.hour().minute().locale(german)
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
        let style = FloatingPointFormatStyle<Double>.number
            .precision(.fractionLength(digits)).locale(german)
        return "\(value.formatted(style)) km"
    }
}
