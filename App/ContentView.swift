import BikeKit
import SwiftUI

struct ContentView: View {
    @EnvironmentObject private var bike: BikeManager
    @State private var confirmForget = false

    var body: some View {
        NavigationStack {
            List {
                if let snapshot = bike.snapshot {
                    Section { ReadingView(snapshot: snapshot) }
                }
                if bike.status == .noBike {
                    SearchSection()
                } else {
                    Section {
                        StatusRow(status: bike.status)
                        if case .failed = bike.status, bike.hasBike {
                            Button("Try again") { bike.retry() }
                        }
                        if bike.hasBike {
                            Toggle("Connect automatically", isOn: $bike.autoConnect)
                        }
                    } footer: {
                        if bike.hasBike {
                            Text("Turn this off to use the Tenways app. The bike can only be connected to one app at a time.")
                        }
                    }
                }
                if !BikeStore.isShared {
                    Section {
                        Label("The widget cannot read the values. The app group is missing from the signature.",
                              systemImage: "exclamationmark.triangle")
                    }
                }
                Section {
                    NavigationLink("Connection log") { LogView() }
                    if bike.hasBike {
                        Button("Remove bike", role: .destructive) { confirmForget = true }
                    }
                }
            }
            .navigationTitle("Akkurad")
            .confirmationDialog("Remove bike?", isPresented: $confirmForget, titleVisibility: .visible) {
                Button("Remove", role: .destructive) { bike.forgetBike() }
            } message: {
                Text("The saved values will be deleted. You can search for the bike again afterwards.")
            }
        }
    }
}

private struct ReadingView: View {
    let snapshot: BikeSnapshot

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            BikeArc(snapshot: snapshot, width: 270)
                .frame(maxWidth: .infinity)
            LabeledContent("Odometer", value: snapshot.odometerText)
            LabeledContent("Trip", value: BikeSnapshot.km(snapshot.reading.tripKm, digits: 1))
            LabeledContent("Range", value: snapshot.rangeKm == nil ? "not enough riding yet" : snapshot.rangeText)
            if snapshot.rangeIsEstimate {
                Text("Range estimated from consumption over the last \(Int(RangeEstimator.windowKm)) km.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            Text("Updated: \(snapshot.timeText)").font(.footnote).foregroundStyle(.secondary)
        }
        .padding(.vertical, 8)
    }
}

private struct StatusRow: View {
    let status: BikeManager.Status

    var body: some View {
        switch status {
        case .starting: Label("Bluetooth is starting", systemImage: "hourglass")
        case .bluetoothOff: Label("Bluetooth is off", systemImage: "antenna.radiowaves.left.and.right.slash")
        case .notAllowed:
            Label("Akkurad is not allowed to use Bluetooth. You can change this in the iOS Settings.",
                  systemImage: "hand.raised")
        case .noBike: Label("No bike selected yet", systemImage: "bicycle")
        case .paused: Label("Connection paused", systemImage: "pause.circle")
        case .waiting: Label("Waiting for the bike to turn on", systemImage: "bicycle")
        case .connecting: Label("Connecting", systemImage: "dot.radiowaves.left.and.right")
        case .connected: Label("Connected", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
        case .failed(let text): Label(text, systemImage: "exclamationmark.triangle")
        }
    }
}

private struct SearchSection: View {
    @EnvironmentObject private var bike: BikeManager

    var body: some View {
        Section {
            ForEach(bike.found) { item in
                Button { bike.select(item) } label: {
                    HStack {
                        Label(item.name, systemImage: "bicycle")
                        Spacer()
                        Text("Connect")
                    }
                }
            }
            if bike.isScanning {
                HStack {
                    Text(bike.found.isEmpty ? "Searching for your bike…" : "Searching for more bikes…")
                    Spacer()
                    ProgressView()
                }
            } else {
                if bike.found.isEmpty {
                    Label("No bike found", systemImage: "exclamationmark.triangle")
                }
                Button("Search again") { bike.startScan() }
            }
        } header: {
            Text("Connect your bike")
        } footer: {
            Text("1. Turn on the bike and stay close to it.\n2. Close the Tenways app.\n3. Tap your bike as soon as it appears here.")
        }
    }
}

private struct LogView: View {
    @EnvironmentObject private var bike: BikeManager

    var body: some View {
        List {
            Section {
                ForEach(Array(bike.log.enumerated()), id: \.offset) { _, line in
                    Text(line).font(.caption.monospaced())
                }
            } footer: {
                Text("Contains your bike's serial number. Keep that in mind before sharing it.")
            }
        }
        .navigationTitle("Log")
        .toolbar { ShareLink(item: bike.log.joined(separator: "\n")) }
    }
}
