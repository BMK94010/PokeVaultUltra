import CoreBluetooth
import Foundation
import Observation

struct KardsDiscoveredPrinter: Identifiable, Equatable {
    let id: UUID
    let name: String
    let rssi: Int
}

/// Connects to a BLE label printer (e.g. FlashLabel Y41BT) and streams raster jobs to its writable characteristic.
@Observable
final class KardsBluetoothPrinter: NSObject {
    static let shared = KardsBluetoothPrinter()

    enum Status: Equatable {
        case idle
        case bluetoothOff
        case unauthorized
        case scanning
        case connecting(String)
        case connected(String)
        case printing(Double)
        case failed(String)
    }

    private enum Keys {
        static let peripheralID = "pv.printer.peripheralID.v1"
        static let peripheralName = "pv.printer.peripheralName.v1"
        static let language = "pv.printer.language.v1"
    }

    /// Write characteristics used by common label-printer BLE modules (ISSC, FF00, 18F0, AE30, FFE0).
    private static let preferredWriteUUIDs: Set<CBUUID> = [
        CBUUID(string: "49535343-8841-43F4-A8D4-ECBE34729BB3"),
        CBUUID(string: "BEF8D6C9-9C21-4C9E-B632-BD58C1009F9F"),
        CBUUID(string: "FF02"), CBUUID(string: "2AF1"), CBUUID(string: "AE01"), CBUUID(string: "FFE1")
    ]
    private static let knownServiceUUIDs: [CBUUID] = [
        CBUUID(string: "49535343-FE7D-4AE5-8FA9-9FAFD205E455"),
        CBUUID(string: "E7810A71-73AE-499D-8C15-FAA9AEF0C3F2"),
        CBUUID(string: "FF00"), CBUUID(string: "18F0"), CBUUID(string: "AE30"), CBUUID(string: "FFE0")
    ]
    private static let restoreIdentifier = "com.pokevault.ultra.printer"
    private static let maxChunk = 180
    private static let chunksPerTick = 8

    private(set) var status: Status = .idle
    private(set) var discovered: [KardsDiscoveredPrinter] = []
    private(set) var savedPrinterName: String?
    var language: ThermalPrinterLanguage {
        didSet { defaults.set(language.rawValue, forKey: Keys.language) }
    }

    var isReady: Bool {
        if case .connected = status { return true }
        return false
    }

    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private var central: CBCentralManager?
    @ObservationIgnored private var peripherals: [UUID: CBPeripheral] = [:]
    @ObservationIgnored private var active: CBPeripheral?
    @ObservationIgnored private var writer: CBCharacteristic?
    @ObservationIgnored private var writerScore = -1
    @ObservationIgnored private var servicesLeft = 0
    @ObservationIgnored private var chunks: [Data] = []
    @ObservationIgnored private var totalChunks = 0
    @ObservationIgnored private var queuedJob: Data?
    @ObservationIgnored private var completion: ((Bool) -> Void)?
    @ObservationIgnored private var queuedCompletion: ((Bool) -> Void)?
    @ObservationIgnored private var pumpScheduled = false

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        self.language = defaults.string(forKey: Keys.language).flatMap(ThermalPrinterLanguage.init(rawValue:)) ?? .tspl
        self.savedPrinterName = defaults.string(forKey: Keys.peripheralName)
        super.init()
    }

    /// Creates the Bluetooth manager lazily so the permission prompt only appears when the user opens the printer screen.
    func activate() {
        guard central == nil else { reconnectSaved(); return }
        central = CBCentralManager(delegate: self, queue: nil, options: [
            CBCentralManagerOptionShowPowerAlertKey: true,
            CBCentralManagerOptionRestoreIdentifierKey: Self.restoreIdentifier
        ])
    }

    /// Starts Bluetooth only when a printer was paired before, so launching the app never shows the permission prompt.
    func activateIfPaired() {
        guard savedPrinterName != nil else { return }
        activate()
    }

    func startScan() {
        activate()
        guard let central, central.state == .poweredOn else { return }
        discovered = []
        for peripheral in central.retrieveConnectedPeripherals(withServices: Self.knownServiceUUIDs) {
            remember(peripheral, name: peripheral.name, rssi: 0)
        }
        status = .scanning
        central.scanForPeripherals(withServices: nil, options: [CBCentralManagerScanOptionAllowDuplicatesKey: false])
        Task { @MainActor [weak self] in
            do { try await Task.sleep(nanoseconds: 15_000_000_000) } catch { return }
            self?.stopScan()
        }
    }

    func stopScan() {
        if let central, central.state == .poweredOn, central.isScanning { central.stopScan() }
        if status == .scanning { status = .idle }
    }

    func connect(_ id: UUID) {
        guard let central, central.state == .poweredOn, let peripheral = peripherals[id] ?? central.retrievePeripherals(withIdentifiers: [id]).first else { return }
        central.stopScan()
        if let active, active.identifier != id { central.cancelPeripheralConnection(active) }
        active = peripheral
        writer = nil
        writerScore = -1
        status = .connecting(peripheral.name ?? "Imprimante")
        central.connect(peripheral)
    }

    func forget() {
        let previous = active
        active = nil
        if let previous { central?.cancelPeripheralConnection(previous) }
        writer = nil
        defaults.removeObject(forKey: Keys.peripheralID)
        defaults.removeObject(forKey: Keys.peripheralName)
        savedPrinterName = nil
        status = .idle
    }

    /// Sends a raw command job; if the printer is not connected yet, the job waits for the saved printer to reconnect.
    func send(_ job: Data, completion: ((Bool) -> Void)? = nil) {
        guard chunks.isEmpty else {
            completion?(false)
            return
        }
        guard let active, let writer, active.state == .connected else {
            queuedCompletion?(false)
            queuedJob = job
            queuedCompletion = completion
            activate()
            if savedPrinterName == nil { status = .failed("Aucune imprimante associée. Lance une recherche.") }
            return
        }
        self.completion = completion
        let type: CBCharacteristicWriteType = writer.properties.contains(.writeWithoutResponse) ? .withoutResponse : .withResponse
        let size = max(20, min(Self.maxChunk, active.maximumWriteValueLength(for: type)))
        chunks = stride(from: 0, to: job.count, by: size).map { job.subdata(in: $0..<min($0 + size, job.count)) }
        totalChunks = chunks.count
        status = .printing(0)
        pump()
    }

    private func reconnectSaved() {
        if let active, active.state == .connected, writer == nil {
            active.delegate = self
            active.discoverServices(nil)
            return
        }
        guard let central, central.state == .poweredOn, active?.state != .connected,
              let raw = defaults.string(forKey: Keys.peripheralID), let id = UUID(uuidString: raw) else { return }
        if let peripheral = central.retrievePeripherals(withIdentifiers: [id]).first {
            peripherals[id] = peripheral
            connect(id)
        }
    }

    private func remember(_ peripheral: CBPeripheral, name: String?, rssi: Int) {
        guard let name, !name.trimmingCharacters(in: .whitespaces).isEmpty else { return }
        peripherals[peripheral.identifier] = peripheral
        let entry = KardsDiscoveredPrinter(id: peripheral.identifier, name: name, rssi: rssi)
        if let index = discovered.firstIndex(where: { $0.id == entry.id }) {
            discovered[index] = entry
        } else {
            discovered.append(entry)
        }
        discovered.sort { Self.looksLikePrinter($0.name) != Self.looksLikePrinter($1.name) ? Self.looksLikePrinter($0.name) : $0.rssi > $1.rssi }
    }

    static func looksLikePrinter(_ name: String) -> Bool {
        let lower = name.lowercased()
        return ["y41", "print", "label", "flash", "thermal", "_le", "bt"].contains { lower.contains($0) }
    }

    private func pump() {
        guard let active, let writer else { return }
        let withoutResponse = writer.properties.contains(.writeWithoutResponse)
        var sent = 0
        while !chunks.isEmpty {
            if withoutResponse {
                guard active.canSendWriteWithoutResponse, sent < Self.chunksPerTick else { break }
                active.writeValue(chunks.removeFirst(), for: writer, type: .withoutResponse)
                sent += 1
            } else {
                active.writeValue(chunks.removeFirst(), for: writer, type: .withResponse)
                updateProgress()
                return
            }
        }
        updateProgress()
        if chunks.isEmpty {
            status = .connected(active.name ?? "Imprimante")
            finish(true)
        } else if withoutResponse, !pumpScheduled {
            pumpScheduled = true
            Task { @MainActor [weak self] in
                do { try await Task.sleep(nanoseconds: 15_000_000) } catch { return }
                self?.pumpScheduled = false
                self?.pump()
            }
        }
    }

    private func finish(_ success: Bool) {
        let done = completion
        completion = nil
        done?(success)
    }

    private func updateProgress() {
        guard totalChunks > 0, !chunks.isEmpty else { return }
        status = .printing(Double(totalChunks - chunks.count) / Double(totalChunks))
    }

    private func didFindWriter(on peripheral: CBPeripheral) {
        let name = peripheral.name ?? "Imprimante"
        defaults.set(peripheral.identifier.uuidString, forKey: Keys.peripheralID)
        defaults.set(name, forKey: Keys.peripheralName)
        savedPrinterName = name
        status = .connected(name)
        if let job = queuedJob {
            let done = queuedCompletion
            queuedJob = nil
            queuedCompletion = nil
            send(job, completion: done)
        } else {
            KardsPrintQueue.shared.printerBecameReady()
        }
    }
}

extension KardsBluetoothPrinter: CBCentralManagerDelegate {
    func centralManager(_ central: CBCentralManager, willRestoreState dict: [String: Any]) {
        guard let restored = (dict[CBCentralManagerRestoredStatePeripheralsKey] as? [CBPeripheral])?.first else { return }
        peripherals[restored.identifier] = restored
        active = restored
        restored.delegate = self
    }

    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        switch central.state {
        case .poweredOn:
            if case .bluetoothOff = status { status = .idle }
            reconnectSaved()
        case .poweredOff: status = .bluetoothOff
        case .unauthorized: status = .unauthorized
        case .unsupported: status = .failed("Bluetooth indisponible sur cet appareil.")
        default: break
        }
    }

    func centralManager(_ central: CBCentralManager, didDiscover peripheral: CBPeripheral,
                        advertisementData: [String: Any], rssi RSSI: NSNumber) {
        let localName = advertisementData[CBAdvertisementDataLocalNameKey] as? String
        remember(peripheral, name: localName ?? peripheral.name, rssi: RSSI.intValue)
    }

    func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        peripheral.delegate = self
        peripheral.discoverServices(nil)
    }

    func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: Error?) {
        status = .failed("Connexion impossible. Ferme FlashLabel puis réessaie.")
    }

    func centralManager(_ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral, error: Error?) {
        guard peripheral.identifier == active?.identifier else { return }
        writer = nil
        let interrupted = !chunks.isEmpty
        chunks = []
        if interrupted { finish(false) }
        status = interrupted ? .failed("Impression interrompue : imprimante déconnectée.") : .idle
        if KardsPrintQueue.shared.printWhenNearby {
            status = interrupted ? status : .connecting(peripheral.name ?? "Imprimante")
            central.connect(peripheral)
        }
    }
}

extension KardsBluetoothPrinter: CBPeripheralDelegate {
    func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        let services = peripheral.services ?? []
        guard error == nil, !services.isEmpty else {
            status = .failed("Aucun service d'impression trouvé.")
            return
        }
        servicesLeft = services.count
        services.forEach { peripheral.discoverCharacteristics(nil, for: $0) }
    }

    func peripheral(_ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: Error?) {
        for characteristic in service.characteristics ?? [] {
            let props = characteristic.properties
            guard props.contains(.write) || props.contains(.writeWithoutResponse) else { continue }
            let score = (Self.preferredWriteUUIDs.contains(characteristic.uuid) ? 10 : 0)
                + (props.contains(.writeWithoutResponse) ? 2 : 1)
            if score > writerScore {
                writer = characteristic
                writerScore = score
            }
        }
        servicesLeft -= 1
        guard servicesLeft <= 0 else { return }
        if writer != nil {
            didFindWriter(on: peripheral)
        } else {
            status = .failed("Cette imprimante n'expose aucune caractéristique d'écriture.")
        }
    }

    func peripheral(_ peripheral: CBPeripheral, didWriteValueFor characteristic: CBCharacteristic, error: Error?) {
        if let error {
            chunks = []
            status = .failed("Erreur d'envoi : \(error.localizedDescription)")
            finish(false)
            return
        }
        pump()
    }

    func peripheralIsReady(toSendWriteWithoutResponse peripheral: CBPeripheral) {
        if !pumpScheduled { pump() }
    }
}
