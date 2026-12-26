import RadProtokoll
import SwiftUI
import WidgetKit

@main
struct AkkuradWidgets: WidgetBundle {
    var body: some Widget {
        AkkuradWidget()
        RingWidget()
        TotalWidget()
        TripWidget()
        RangeWidget()
        ArcWidget()
        OverviewWidget()
    }
}

struct AkkuradWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: BikeStore.widgetKind, provider: Provider()) { entry in
            WidgetView(snapshot: entry.snapshot)
                .containerBackground(.background, for: .widget)
        }
        .configurationDisplayName("Akkurad")
        .description("Akku und Kilometer deines Rads")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular, .accessoryRectangular, .accessoryInline])
    }
}

struct Entry: TimelineEntry {
    let date: Date
    let snapshot: BikeSnapshot?
}

struct Provider: TimelineProvider {
    private static let sample = BikeSnapshot(
        reading: BikeReading(battery: 72, odometerKm: 1234, tripKm: 8.4, rangeKm: 55), updatedAt: .now)

    func placeholder(in context: Context) -> Entry { Entry(date: .now, snapshot: Self.sample) }

    func getSnapshot(in context: Context, completion: @escaping (Entry) -> Void) {
        completion(Entry(date: .now, snapshot: BikeStore.load() ?? (context.isPreview ? Self.sample : nil)))
    }

    // Neue Werte stößt die App selbst an, sobald das Rad sie liefert.
    func getTimeline(in context: Context, completion: @escaping (Timeline<Entry>) -> Void) {
        let entry = Entry(date: .now, snapshot: BikeStore.load())
        completion(Timeline(entries: [entry], policy: .after(.now.addingTimeInterval(3 * 3600))))
    }
}

/// Reichweite mit Pfeil statt Wort, für schmale Stellen.
struct RangeText: View {
    let snapshot: BikeSnapshot

    var body: some View {
        HStack(spacing: 2) {
            Image(systemName: "arrow.left.and.right").imageScale(.small)
            Text(snapshot.shortRangeText)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Reichweite \(snapshot.rangeText)")
    }
}

struct WidgetView: View {
    @Environment(\.widgetFamily) private var family
    let snapshot: BikeSnapshot?

    var body: some View {
        if let snapshot {
            switch family {
            case .accessoryCircular: circular(snapshot)
            case .accessoryInline: Text("\(snapshot.batteryText) · \(snapshot.odometerText)")
            case .accessoryRectangular: rectangular(snapshot)
            case .systemMedium: medium(snapshot)
            default: small(snapshot)
            }
        } else {
            switch family {
            case .accessoryCircular: Image(systemName: "bicycle").accessibilityLabel("Noch keine Werte")
            case .accessoryInline: Text("Noch keine Werte")
            default:
                VStack(spacing: 8) {
                    Image(systemName: "bicycle").font(.title2)
                    Text("Rad in der App verbinden").font(.footnote).multilineTextAlignment(.center)
                }
            }
        }
    }

    private func small(_ s: BikeSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            battery(s)
            Spacer(minLength: 8)
            Text(s.odometerText).font(.title3.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.7)
            HStack(spacing: 6) {
                if s.rangeKm != nil { RangeText(snapshot: s).layoutPriority(1) }
                Text(s.timeText).lineLimit(1).minimumScaleFactor(0.7)
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    private func medium(_ s: BikeSnapshot) -> some View {
        HStack(spacing: 14) {
            VStack(spacing: 0) {
                BikeArc(snapshot: s, photo: BikeStore.loadPhoto(), width: 188)
                Spacer(minLength: 4)
                Text("Stand: \(s.timeText)").font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            VStack(alignment: .leading, spacing: 8) {
                value("Gesamt", s.odometerText)
                value("Strecke", BikeSnapshot.km(s.reading.tripKm, digits: 1))
                if s.rangeKm != nil {
                    value("Reichweite", s.rangeText)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func battery(_ s: BikeSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(s.batteryText)
                .font(.system(size: 38, weight: .bold, design: .rounded))
                .lineLimit(1).minimumScaleFactor(0.6)
                .widgetAccentable()
            ProgressView(value: s.batteryFraction).tint(s.batteryColor)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Akku \(s.batteryText)")
    }

    private func value(_ title: String, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            Text(text).font(.headline).lineLimit(1).minimumScaleFactor(0.7)
        }
    }

    private func circular(_ s: BikeSnapshot) -> some View {
        Gauge(value: s.batteryFraction) { Image(systemName: "bicycle") } currentValueLabel: {
            Text(s.reading.battery.map(String.init) ?? "–")
        }
        .gaugeStyle(.accessoryCircular)
        .accessibilityLabel("Akku \(s.batteryText)")
    }

    private func rectangular(_ s: BikeSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("Akku \(s.batteryText)").font(.headline).widgetAccentable()
            ProgressView(value: s.batteryFraction)
            Text("\(s.odometerText) · \(s.timeText)").font(.caption).lineLimit(1).minimumScaleFactor(0.7)
        }
    }
}
