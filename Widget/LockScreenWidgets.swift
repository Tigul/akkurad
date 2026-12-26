import RadProtokoll
import SwiftUI
import WidgetKit

// Weitere Widgets nur für den Sperrbildschirm. Jedes erscheint einzeln in der Auswahl.

/// Ein einzelner Wert, rund oder als Zeile über der Uhr.
enum Metric {
    case total, trip, range

    var title: String {
        switch self {
        case .total: "Gesamt"
        case .trip: "Strecke"
        case .range: "Reichweite"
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
        Metric.total.configuration(kind: "AkkuradGesamt", description: "Kilometerstand deines Rads")
    }
}

struct TripWidget: Widget {
    var body: some WidgetConfiguration {
        Metric.trip.configuration(kind: "AkkuradStrecke", description: "Strecke seit dem letzten Zurücksetzen")
    }
}

struct RangeWidget: Widget {
    var body: some WidgetConfiguration {
        Metric.range.configuration(kind: "AkkuradReichweite", description: "Restreichweite, bei Bedarf geschätzt")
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

/// Geschlossener Ring mit Rad statt Zahl.
struct RingWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "AkkuradRing", provider: Provider()) { entry in
            Gauge(value: entry.snapshot?.batteryFraction ?? 0) {
                Text("Akku")
            } currentValueLabel: {
                Image(systemName: "bicycle")
            }
            .gaugeStyle(.accessoryCircularCapacity)
            .accessibilityLabel("Akku \(entry.snapshot?.batteryText ?? "unbekannt")")
            .containerBackground(.clear, for: .widget)
        }
        .configurationDisplayName("Akkuring")
        .description("Akku als Ring um das Rad")
        .supportedFamilies([.accessoryCircular])
    }
}

/// Der Halbkreis aus der App, daneben der Kilometerstand.
struct ArcWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "AkkuradHalbkreis", provider: Provider()) { entry in
            LockScreenContent(snapshot: entry.snapshot) { snapshot in
                HStack(spacing: 8) {
                    // Die Zeichnung ist hier besser lesbar als ein einfarbiges Foto.
                    BikeArc(snapshot: snapshot, photo: nil, width: 100)
                    // „km“ steht darunter, damit auch 12.345 neben den Halbkreis passt.
                    VStack(alignment: .leading, spacing: 0) {
                        Text(snapshot.odometerText.replacingOccurrences(of: " km", with: ""))
                            .font(.headline).lineLimit(1).minimumScaleFactor(0.7)
                        Text("km").font(.caption)
                        if snapshot.rangeKm != nil {
                            RangeText(snapshot: snapshot).font(.caption).padding(.top, 4)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
        .configurationDisplayName("Halbkreis")
        .description("Akku über dem Rad, dazu Kilometerstand und Reichweite")
        .supportedFamilies([.accessoryRectangular])
    }
}

/// Alle Werte untereinander.
struct OverviewWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "AkkuradUebersicht", provider: Provider()) { entry in
            LockScreenContent(snapshot: entry.snapshot) { snapshot in
                VStack(spacing: 1) {
                    row("Akku", snapshot.batteryText).font(.headline).widgetAccentable()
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
        .configurationDisplayName("Übersicht")
        .description("Akku, Kilometerstand und Reichweite")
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
                Label("Noch keine Werte", systemImage: "bicycle")
            }
        }
        .containerBackground(.clear, for: .widget)
    }
}
