import BikeKit
import SwiftUI
import WidgetKit

// More widgets, Lock Screen only. Each one shows up separately in the gallery.
// The German `kind` values stay: changing them would drop widgets people have already placed.

/// A single value, round or as a line above the clock.
enum Metric {
    case total, trip, range

    var title: String {
        switch self {
        case .total: "Total"
        case .trip: "Trip"
        case .range: "Range"
        }
    }

    var icon: String {
        switch self {
        case .total: "road.lanes"
        case .trip: "flag.checkered"
        case .range: "arrow.left.and.right"
        }
    }

    func text(_ snapshot: BikeSnapshot?) -> String {
        let reading = snapshot?.reading
        switch self {
        case .total: return BikeSnapshot.km(reading?.odometerKm, digits: 0)
        case .trip: return BikeSnapshot.km(reading?.tripKm, digits: 1)
        case .range: return snapshot?.shortRangeText ?? "–"
        }
    }

    func configuration(kind: String, description: String) -> some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: Provider()) { entry in
            MetricView(metric: self, snapshot: entry.snapshot)
                .containerBackground(.clear, for: .widget)
        }
        .configurationDisplayName(title)
        .description(description)
        .supportedFamilies([.accessoryCircular, .accessoryInline])
    }
}

struct TotalWidget: Widget {
    var body: some WidgetConfiguration {
        Metric.total.configuration(kind: "AkkuradGesamt", description: "Odometer of your bike")
    }
}

struct TripWidget: Widget {
    var body: some WidgetConfiguration {
        Metric.trip.configuration(kind: "AkkuradStrecke", description: "Distance since the last reset")
    }
}

struct RangeWidget: Widget {
    var body: some WidgetConfiguration {
        Metric.range.configuration(kind: "AkkuradReichweite", description: "Remaining range, estimated if needed")
    }
}

private struct MetricView: View {
    @Environment(\.widgetFamily) private var family
    let metric: Metric
    let snapshot: BikeSnapshot?

    var body: some View {
        let text = metric.text(snapshot)
        if family == .accessoryInline {
            Label("\(metric.title) \(text)", systemImage: "bicycle")
        } else {
            ZStack {
                AccessoryWidgetBackground()
                VStack(spacing: 0) {
                    Image(systemName: metric.icon).font(.system(size: 12))
                    Text(text.replacingOccurrences(of: " km", with: ""))
                        .font(.system(size: 17, weight: .bold, design: .rounded))
                        .lineLimit(1).minimumScaleFactor(0.6)
                        .widgetAccentable()
                    Text("km").font(.system(size: 10))
                }
                .padding(.horizontal, 5)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(metric.title) \(text)")
        }
    }
}

/// Closed ring with a bike instead of a number.
struct RingWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "AkkuradRing", provider: Provider()) { entry in
            Gauge(value: entry.snapshot?.batteryFraction ?? 0) {
                Text("Battery")
            } currentValueLabel: {
                Image(systemName: "bicycle")
            }
            .gaugeStyle(.accessoryCircularCapacity)
            .accessibilityLabel("Battery \(entry.snapshot?.batteryText ?? "unknown")")
            .containerBackground(.clear, for: .widget)
        }
        .configurationDisplayName("Battery ring")
        .description("Battery as a ring around the bike")
        .supportedFamilies([.accessoryCircular])
    }
}

/// The half circle from the app, with the odometer next to it.
struct ArcWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "AkkuradHalbkreis", provider: Provider()) { entry in
            LockScreenContent(snapshot: entry.snapshot) { snapshot in
                HStack(spacing: 8) {
                    BikeArc(snapshot: snapshot, width: 90)
                    // One "km" below both values so that even 12,345 fits next to the half circle.
                    VStack(alignment: .leading, spacing: 0) {
                        Text(snapshot.odometerText.replacingOccurrences(of: " km", with: ""))
                        if snapshot.rangeKm != nil {
                            // The icon sits inside the text so that both shrink together instead of truncating.
                            Text("\(Image(systemName: "arrow.left.and.right")) \(snapshot.shortRangeText.replacingOccurrences(of: " km", with: ""))")
                                .accessibilityLabel("Range \(snapshot.rangeText)")
                        }
                        Text("km").font(.caption)
                    }
                    .font(.headline)
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
        .configurationDisplayName("Half circle")
        .description("Battery above the bike, plus odometer and range")
        .supportedFamilies([.accessoryRectangular])
    }
}

/// All values in a list.
struct OverviewWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "AkkuradUebersicht", provider: Provider()) { entry in
            LockScreenContent(snapshot: entry.snapshot) { snapshot in
                VStack(spacing: 1) {
                    row("Battery", snapshot.batteryText).font(.headline).widgetAccentable()
                    row(Metric.total.title, Metric.total.text(snapshot))
                    if snapshot.rangeKm != nil {
                        row(Metric.range.title, Metric.range.text(snapshot))
                    } else {
                        row(Metric.trip.title, Metric.trip.text(snapshot))
                    }
                }
                .font(.subheadline)
            }
        }
        .configurationDisplayName("Overview")
        .description("Battery, odometer and range")
        .supportedFamilies([.accessoryRectangular])
    }

    private func row(_ title: String, _ value: String) -> some View {
        HStack {
            Text(title)
            Spacer(minLength: 4)
            Text(value).monospacedDigit()
        }
        .lineLimit(1)
        .minimumScaleFactor(0.7)
    }
}

private struct LockScreenContent<Content: View>: View {
    let snapshot: BikeSnapshot?
    @ViewBuilder let content: (BikeSnapshot) -> Content

    var body: some View {
        Group {
            if let snapshot {
                content(snapshot)
            } else {
                Label("No values yet", systemImage: "bicycle")
            }
        }
        .containerBackground(.clear, for: .widget)
    }
}
