import PhotosUI
import RadProtokoll
import SwiftUI
import WidgetKit

struct ContentView: View {
    @EnvironmentObject private var bike: BikeManager
    @State private var confirmForget = false
    @State private var photo = BikeStore.loadPhoto()

    var body: some View {
        NavigationStack {
            List {
                if let snapshot = bike.snapshot {
                    Section { ReadingView(snapshot: snapshot, photo: photo) }
                }
                Section {
                    StatusRow(status: bike.status)
                    if case .failed = bike.status, bike.hasBike {
                        Button("Erneut versuchen") { bike.retry() }
                    }
                    if bike.hasBike {
                        Toggle("Automatisch verbinden", isOn: $bike.autoConnect)
                    }
                } footer: {
                    if bike.hasBike {
                        Text("Ausschalten, wenn du die Tenways-App nutzen willst. Das Rad kann immer nur mit einer App verbunden sein.")
                    }
                }
                if !bike.hasBike { SearchSection() }
                if !BikeStore.isShared {
                    Section {
                        Label("Das Widget kann die Werte nicht lesen. Die App Group fehlt in der Signierung.",
                              systemImage: "exclamationmark.triangle")
                    }
                }
                PhotoSection(photo: $photo)
                Section {
                    NavigationLink("Verbindungsprotokoll") { LogView() }
                    if bike.hasBike {
                        Button("Rad entfernen", role: .destructive) { confirmForget = true }
                    }
                }
            }
            .navigationTitle("Akkurad")
            .confirmationDialog("Rad entfernen?", isPresented: $confirmForget, titleVisibility: .visible) {
                Button("Entfernen", role: .destructive) { bike.forgetBike() }
            } message: {
                Text("Der gespeicherte Stand wird gelöscht. Du kannst das Rad danach neu suchen.")
            }
        }
    }
}

private struct ReadingView: View {
    let snapshot: BikeSnapshot
    let photo: UIImage?

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            BikeArc(snapshot: snapshot, photo: photo, width: 270)
                .frame(maxWidth: .infinity)
            LabeledContent("Kilometerstand", value: snapshot.odometerText)
            LabeledContent("Strecke", value: BikeSnapshot.km(snapshot.reading.tripKm, digits: 1))
            LabeledContent("Reichweite", value: snapshot.rangeKm == nil ? "noch zu wenig gefahren" : snapshot.rangeText)
            if snapshot.rangeIsEstimate {
                Text("Reichweite geschätzt aus dem Verbrauch der letzten \(Int(RangeEstimator.windowKm)) km.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            Text("Stand: \(snapshot.timeText)").font(.footnote).foregroundStyle(.secondary)
        }
        .padding(.vertical, 8)
    }
}

private struct PhotoSection: View {
    @Binding var photo: UIImage?
    @State private var selection: PhotosPickerItem?
    @State private var isWorking = false
    @State private var failed = false

    var body: some View {
        Section {
            PhotosPicker(selection: $selection, matching: .images) {
                HStack {
                    Text(photo == nil ? "Foto deines Rads wählen" : "Anderes Foto wählen")
                    Spacer()
                    if isWorking { ProgressView() }
                }
            }
            .disabled(isWorking)
            if photo != nil {
                Button("Zeichnung statt Foto zeigen") { store(nil) }
            }
        } footer: {
            Text(failed ? "Das Foto ließ sich nicht laden."
                        : "Am besten von der Seite. Der Hintergrund wird entfernt, das Foto bleibt auf dem iPhone.")
        }
        .onChange(of: selection) { _, item in
            guard let item else { return }
            isWorking = true
            Task { @MainActor in
                let data = try? await item.loadTransferable(type: Data.self)
                let png = await Task.detached { data.flatMap(BikePhoto.prepare) }.value
                failed = png == nil
                if let png { store(png) }
                isWorking = false
                selection = nil
            }
        }
    }

    private func store(_ png: Data?) {
        BikeStore.savePhoto(png)
        photo = png.flatMap(UIImage.init(data:))
        WidgetCenter.shared.reloadAllTimelines()
    }
}

private struct StatusRow: View {
    let status: BikeManager.Status

    var body: some View {
        switch status {
        case .starting: Label("Bluetooth startet", systemImage: "hourglass")
        case .bluetoothOff: Label("Bluetooth ist aus", systemImage: "antenna.radiowaves.left.and.right.slash")
        case .notAllowed:
            Label("Bluetooth ist für Akkurad nicht erlaubt. Du kannst es in den iOS-Einstellungen freigeben.",
                  systemImage: "hand.raised")
        case .noBike: Label("Noch kein Rad gewählt", systemImage: "bicycle")
        case .paused: Label("Verbindung pausiert", systemImage: "pause.circle")
        case .waiting: Label("Wartet, bis das Rad an ist", systemImage: "bicycle")
        case .connecting: Label("Verbindet", systemImage: "dot.radiowaves.left.and.right")
        case .connected: Label("Verbunden", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
        case .failed(let text): Label(text, systemImage: "exclamationmark.triangle")
        }
    }
}

private struct SearchSection: View {
    @EnvironmentObject private var bike: BikeManager

    var body: some View {
        Section {
            ForEach(bike.found) { item in
                Button { bike.select(item) } label: { Label(item.name, systemImage: "bicycle") }
            }
            if bike.isScanning {
                HStack { Text("Sucht"); Spacer(); ProgressView() }
            } else {
                Button("Rad suchen") { bike.startScan() }
            }
        } footer: {
            Text("Schalte das Rad ein und schließe die Tenways-App.")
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
                Text("Enthält die Seriennummer deines Rads. Achte darauf, bevor du es weitergibst.")
            }
        }
        .navigationTitle("Protokoll")
        .toolbar { ShareLink(item: bike.log.joined(separator: "\n")) }
    }
}
