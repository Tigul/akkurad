import Combine
import CoreBluetooth
import Foundation
import BikeKit
import UIKit
import WidgetKit

/// Keeps the Bluetooth connection to the bike, even while the app is in the background.
final class BikeManager: NSObject, ObservableObject {
    static let shared = BikeManager()

    enum Status: Equatable {
        case starting, bluetoothOff, notAllowed, noBike, paused, waiting, connecting, connected
        case failed(String)
    }

    struct FoundBike: Identifiable, Equatable {
        let id: UUID
        let name: String
    }

    @Published private(set) var status = Status.starting
    @Published private(set) var snapshot = BikeStore.load()
    @Published private(set) var found: [FoundBike] = []
    @Published private(set) var isScanning = false
    @Published private(set) var log: [String] = []

    /// Off: the app releases the bike, for example for the Tenways app.
    @Published var autoConnect = UserDefaults.standard.object(forKey: "autoConnect") as? Bool ?? true {
        didSet {
            UserDefaults.standard.set(autoConnect, forKey: "autoConnect")
            failures = 0
            resume()
        }
    }

    var hasBike: Bool { bikeID != nil }

    private static let scanDuration: TimeInterval = 60
    private static let pollInterval: TimeInterval = 5
    private static let silenceLimit: TimeInterval = 20
    private static let maxFailures = 3
    private let service = CBUUID(string: BikeProtocol.serviceUUID)
    private let writeID = CBUUID(string: BikeProtocol.writeUUID)
    private let notifyID = CBUUID(string: BikeProtocol.notifyUUID)

    private var central: CBCentralManager!
    private var peripheral: CBPeripheral?
    private var writer: CBCharacteristic?
    private var session: BikeSession?
    private var sessionStart = Date.distantPast
    private var sessionHadData = false
    private var scanTimeout: DispatchWorkItem?
    private var pollID = 0
    private var failures = 0
    private var reloadPolicy = WidgetReloadPolicy()
    private var rangeEstimator = UserDefaults.standard.data(forKey: "rangeEstimator")
        .flatMap { try? JSONDecoder().decode(RangeEstimator.self, from: $0) } ?? RangeEstimator() {
        didSet { UserDefaults.standard.set(try? JSONEncoder().encode(rangeEstimator), forKey: "rangeEstimator") }
    }

    private var bikeID: UUID? {
        get { UserDefaults.standard.string(forKey: "bikeID").flatMap(UUID.init) }
        set { UserDefaults.standard.set(newValue?.uuidString, forKey: "bikeID") }
    }

    override private init() {
        super.init()
        central = CBCentralManager(delegate: self, queue: .main, options: [
            CBCentralManagerOptionRestoreIdentifierKey: "akkurad.central",
        ])
    }

    // MARK: User actions

    func startScan() {
        guard central.state == .poweredOn else { return }
        found = []
        isScanning = true
        // Some displays do not advertise their service: scan for everything, then filter.
        central.scanForPeripherals(withServices: nil)
        // An earlier scan's timeout must not end this one.
        scanTimeout?.cancel()
        let timeout = DispatchWorkItem { [weak self] in self?.stopScan() }
        scanTimeout = timeout
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.scanDuration, execute: timeout)
    }

    func stopScan() {
        guard isScanning else { return }
        isScanning = false
        central.stopScan()
    }

    func select(_ bike: FoundBike) {
        stopScan()
        release()
        bikeID = bike.id
        failures = 0
        note("Bike selected: \(bike.name)")
        if autoConnect { resume() } else { autoConnect = true }
    }

    func forgetBike() {
        release()
        bikeID = nil
        snapshot = nil
        rangeEstimator = RangeEstimator()
        BikeStore.save(nil)
        WidgetCenter.shared.reloadAllTimelines()
        resume()
    }

    func retry() {
        failures = 0
        resume()
    }

    // MARK: Connection

    private func resume() {
        switch central.state {
        case .poweredOn: break
        case .unauthorized: status = .notAllowed; return
        case .poweredOff, .unsupported: status = .bluetoothOff; return
        default: status = .starting; return
        }
        guard let bikeID else {
            status = .noBike
            startScan()
            return
        }
        guard autoConnect else { release(); status = .paused; return }

        if peripheral?.identifier != bikeID {
            peripheral = central.retrievePeripherals(withIdentifiers: [bikeID]).first
        }
        guard let peripheral else {
            status = .failed("iOS no longer knows this bike. Remove it and search again.")
            return
        }
        peripheral.delegate = self
        if peripheral.state == .connected {
            if session == nil { begin(peripheral) }
        } else {
            // Never times out: iOS connects as soon as the bike is on and nearby.
            status = .waiting
            central.connect(peripheral)
        }
    }

    private func release() {
        let old = peripheral
        endSession()
        peripheral = nil
        if let old { central.cancelPeripheralConnection(old) }
    }

    private func begin(_ peripheral: CBPeripheral) {
        status = .connecting
        sessionStart = .now
        sessionHadData = false
        session = BikeSession(previous: snapshot?.reading ?? BikeReading(), connectedAt: sessionStart)
        peripheral.discoverServices([service])
        // Also watches over the connection setup.
        schedulePoll(after: Self.pollInterval)
    }

    private func endSession() {
        pollID += 1
        writer = nil
        guard session != nil else { return }
        session = nil
        if sessionHadData { publish(final: true) }
    }

    // Each reply wakes the app in the background for a few seconds. The interval
    // must be shorter than that, or the chain of requests breaks.
    private func schedulePoll(after delay: TimeInterval) {
        pollID += 1
        let id = pollID
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
            guard let self, self.pollID == id else { return }
            self.poll()
        }
    }

    private func poll() {
        guard let session, let peripheral else { return }
        let quietSince = session.lastFrameAt ?? sessionStart
        if Date.now.timeIntervalSince(quietSince) > Self.silenceLimit {
            note("No reply, disconnecting")
            central.cancelPeripheralConnection(peripheral)
            return
        }
        if let writer {
            let type: CBCharacteristicWriteType =
                writer.properties.contains(.writeWithoutResponse) ? .withoutResponse : .withResponse
            peripheral.writeValue(Data(BikeProtocol.statusRequest), for: writer, type: type)
            if !sessionHadData { note("→ \(hex(BikeProtocol.statusRequest))") }
        }
        schedulePoll(after: Self.pollInterval)
    }

    private func publish(final: Bool = false) {
        guard let snapshot else { return }
        BikeStore.save(snapshot)
        let foreground = MainActor.assumeIsolated { UIApplication.shared.applicationState == .active }
        if reloadPolicy.shouldReload(snapshot.reading, at: .now, foreground: foreground, final: final) {
            WidgetCenter.shared.reloadAllTimelines()
        }
    }

    private func note(_ text: String) {
        let time = Date.now.formatted(.dateTime.hour().minute().second())
        log.append("\(time)  \(text)")
        if log.count > 200 { log.removeFirst(log.count - 200) }
    }

    private func hex(_ bytes: [UInt8]) -> String {
        bytes.map { String(format: "%02X", $0) }.joined(separator: " ")
    }
}

// MARK: - CBCentralManagerDelegate

extension BikeManager: CBCentralManagerDelegate {
    func centralManager(_ central: CBCentralManager, willRestoreState dict: [String: Any]) {
        let restored = dict[CBCentralManagerRestoredStatePeripheralsKey] as? [CBPeripheral] ?? []
        peripheral = restored.first { $0.identifier == bikeID }
        peripheral?.delegate = self
        note("Resumed by iOS in the background")
    }

    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        if central.state != .poweredOn {
            isScanning = false
            endSession()
        }
        resume()
    }

    func centralManager(_ central: CBCentralManager, didDiscover peripheral: CBPeripheral,
                        advertisementData: [String: Any], rssi RSSI: NSNumber) {
        let name = advertisementData[CBAdvertisementDataLocalNameKey] as? String ?? peripheral.name ?? ""
        let services = advertisementData[CBAdvertisementDataServiceUUIDsKey] as? [CBUUID] ?? []
        guard name.uppercased().contains("CGO") || name.uppercased().contains("TENWAYS")
                || services.contains(service),
              !found.contains(where: { $0.id == peripheral.identifier }) else { return }
        found.append(FoundBike(id: peripheral.identifier, name: name.isEmpty ? "Unnamed device" : name))
    }

    func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        guard peripheral.identifier == self.peripheral?.identifier else { return }
        note("Connected to \(peripheral.name ?? "bike")")
        begin(peripheral)
    }

    func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: Error?) {
        guard peripheral.identifier == self.peripheral?.identifier else { return }
        note("Connection failed: \(error?.localizedDescription ?? "unknown")")
        reconnect(worked: false)
    }

    func centralManager(_ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral,
                        error: Error?) {
        guard peripheral.identifier == self.peripheral?.identifier else { return }
        note("Disconnected")
        let worked = sessionHadData
        endSession()
        reconnect(worked: worked)
    }

    /// Gives up after several attempts without data, or the loop would drain the phone battery.
    private func reconnect(worked: Bool) {
        failures = worked ? 0 : failures + 1
        if failures >= Self.maxFailures {
            status = .failed("The bike is not responding. Is the Tenways app closed?")
        } else {
            resume()
        }
    }
}

// MARK: - CBPeripheralDelegate

extension BikeManager: CBPeripheralDelegate {
    func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        guard let uart = peripheral.services?.first(where: { $0.uuid == service }) else {
            note("The expected Bluetooth service is missing")
            central.cancelPeripheralConnection(peripheral)
            return
        }
        peripheral.discoverCharacteristics([writeID, notifyID], for: uart)
    }

    func peripheral(_ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: Error?) {
        let characteristics = service.characteristics ?? []
        writer = characteristics.first { $0.uuid == writeID }
        guard writer != nil, let notify = characteristics.first(where: { $0.uuid == notifyID }) else {
            note("The Bluetooth service is incomplete")
            central.cancelPeripheralConnection(peripheral)
            return
        }
        peripheral.setNotifyValue(true, for: notify)
    }

    func peripheral(_ peripheral: CBPeripheral, didUpdateNotificationStateFor characteristic: CBCharacteristic,
                    error: Error?) {
        if let error { note("Subscribing failed: \(error.localizedDescription)") }
        schedulePoll(after: 0.1)
    }

    func peripheral(_ peripheral: CBPeripheral, didUpdateValueFor characteristic: CBCharacteristic, error: Error?) {
        guard characteristic.uuid == notifyID, let value = characteristic.value, session != nil else { return }
        let bytes = [UInt8](value)
        if !sessionHadData { note("← \(hex(bytes))") }
        let now = Date.now
        switch session?.receive(bytes, at: now) {
        case .data:
            guard let reading = session?.reading else { return }
            if !sessionHadData {
                sessionHadData = true
                failures = 0
                status = .connected
                note("First values: \(reading.battery.map(String.init) ?? "?")% battery")
            }
            if session?.isFresh == true, let battery = reading.battery, let km = reading.odometerKm {
                rangeEstimator.add(battery: battery, odometerKm: km)
            }
            snapshot = BikeSnapshot(reading: reading, updatedAt: now,
                                    estimatedRangeKm: reading.battery.flatMap(rangeEstimator.rangeKm))
            publish()
        case .displayError(let text):
            note("The display reports: \(text)")
        case .nothing, nil:
            break
        }
    }
}
