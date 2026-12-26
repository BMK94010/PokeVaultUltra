import CryptoKit
import Foundation
import Observation
import OSLog
import PDFKit
import SwiftData
import UIKit

struct KardsPrintJob: Codable, Identifiable, Equatable {
    let id: UUID
    var title: String
    let filename: String
    let createdAt: Date
    var printedAt: Date?
    var parcelID: UUID?
    let contentHash: String
}

/// Persistent 100 × 150 label queue plus the in-app printing automations (print on open, print when the printer is nearby).
@Observable
final class KardsPrintQueue {
    static let shared = KardsPrintQueue()
    static let historyLimit = 30

    enum Trigger { case manual, nearby, shortcut }

    private enum Keys {
        static let options = "pv.printer.options.v1"
        static let printOnOpen = "pv.printer.autoPrintOnOpen.v1"
        static let printWhenNearby = "pv.printer.autoPrintNearby.v1"
        static let quietHours = "pv.printer.quietHours.v1"
        static let linkParcels = "pv.printer.linkParcels.v1"
        static let thankYou = "pv.printer.thankYou.v1"
        static let thankYouMessage = "pv.printer.thankYouMessage.v1"
    }

    static let quietStartHour = 22
    static let quietEndHour = 8
    static let defaultThankYou = "Merci pour ta commande ! Un petit avis Vinted m'aide beaucoup."

    private(set) var jobs: [KardsPrintJob] = []
    private(set) var lastMessage: String?
    private(set) var isPrinting = false

    var options: ThermalPrintOptions { didSet { store(options, key: Keys.options) } }
    var printOnOpen: Bool { didSet { defaults.set(printOnOpen, forKey: Keys.printOnOpen) } }
    var printWhenNearby: Bool {
        didSet {
            defaults.set(printWhenNearby, forKey: Keys.printWhenNearby)
            if printWhenNearby { printer.activateIfPaired() }
        }
    }
    var quietHours: Bool { didSet { defaults.set(quietHours, forKey: Keys.quietHours) } }
    var linkParcels: Bool { didSet { defaults.set(linkParcels, forKey: Keys.linkParcels) } }
    var thankYouAfterLabel: Bool { didSet { defaults.set(thankYouAfterLabel, forKey: Keys.thankYou) } }
    var thankYouMessage: String { didSet { defaults.set(thankYouMessage, forKey: Keys.thankYouMessage) } }

    var pending: [KardsPrintJob] { jobs.filter { $0.printedAt == nil } }
    var history: [KardsPrintJob] {
        jobs.filter { $0.printedAt != nil }.sorted { ($0.printedAt ?? .distantPast) > ($1.printedAt ?? .distantPast) }
    }

    @ObservationIgnored private let directory: URL?
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let printer: KardsBluetoothPrinter
    @ObservationIgnored private let logger = Logger(subsystem: "com.pokevault.ultra", category: "print-queue")

    init(directory: URL? = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first?
            .appendingPathComponent("KardsPrintQueue", isDirectory: true),
         defaults: UserDefaults = .standard,
         printer: KardsBluetoothPrinter = .shared) {
        self.directory = directory
        self.defaults = defaults
        self.printer = printer
        self.options = defaults.data(forKey: Keys.options)
            .flatMap { try? JSONDecoder().decode(ThermalPrintOptions.self, from: $0) } ?? ThermalPrintOptions()
        self.printOnOpen = defaults.object(forKey: Keys.printOnOpen) as? Bool ?? false
        self.printWhenNearby = defaults.object(forKey: Keys.printWhenNearby) as? Bool ?? true
        self.quietHours = defaults.object(forKey: Keys.quietHours) as? Bool ?? true
        self.linkParcels = defaults.object(forKey: Keys.linkParcels) as? Bool ?? true
        self.thankYouAfterLabel = defaults.object(forKey: Keys.thankYou) as? Bool ?? false
        self.thankYouMessage = defaults.string(forKey: Keys.thankYouMessage) ?? Self.defaultThankYou
        self.jobs = loadIndex()
    }

    static func isQuietHour(_ date: Date, calendar: Calendar = .current,
                            start: Int = quietStartHour, end: Int = quietEndHour) -> Bool {
        let hour = calendar.component(.hour, from: date)
        return start > end ? (hour >= start || hour < end) : (hour >= start && hour < end)
    }

    // MARK: - Queue

    /// Adds a 100 × 150 PDF; the same PDF already waiting is never queued twice.
    @discardableResult
    func enqueue(pdf: Data, title: String, parcelID: UUID? = nil) -> KardsPrintJob? {
        let hash = SHA256.hash(data: pdf).map { String(format: "%02x", $0) }.joined()
        if let existing = pending.first(where: { $0.contentHash == hash }) { return existing }
        guard let directory else { return nil }
        let job = KardsPrintJob(id: UUID(), title: title, filename: "\(UUID().uuidString).pdf",
                                createdAt: Date(), printedAt: nil, parcelID: parcelID, contentHash: hash)
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            try pdf.write(to: directory.appendingPathComponent(job.filename), options: .atomic)
        } catch {
            fail("Impossible d'ajouter l'étiquette à la file.", error)
            return nil
        }
        jobs.append(job)
        persist()
        lastMessage = "« \(title) » ajouté à la file d'impression."
        return job
    }

    /// Crops a Vinted PDF to 100 × 150, links it to the matching parcel and queues it.
    @discardableResult
    func enqueueBordereau(sourcePDF: Data, preset: ThermalCarrierPreset, adjustments: ThermalCropAdjustments,
                          title: String, context: ModelContext?) -> KardsPrintJob? {
        guard let thermal = ThermalLabelCropperService.cropPDFToThermal(sourceData: sourcePDF, preset: preset, adjustments: adjustments) else {
            lastMessage = "Ce PDF ne contient aucun bordereau lisible."
            return nil
        }
        var parcelID: UUID?
        if linkParcels, let context, let text = PDFDocument(data: sourcePDF)?.string {
            parcelID = ParcelLabelLinker.attach(thermalPDF: thermal, sourceText: text, context: context)
        }
        return enqueue(pdf: thermal, title: title, parcelID: parcelID)
    }

    func remove(_ job: KardsPrintJob) {
        jobs.removeAll { $0.id == job.id }
        deleteFile(job)
        persist()
    }

    // MARK: - Printing

    /// Prints every waiting label in one Bluetooth job; returns how many labels were sent.
    @discardableResult
    func printPending(trigger: Trigger = .manual) -> Int {
        guard !isPrinting else { return pending.count }
        let batch = pending
        guard !batch.isEmpty else { return 0 }
        var images: [UIImage] = []
        for job in batch {
            images += pages(of: job)
            if thankYouAfterLabel { images.append(ThermalLabelTemplates.thankYou(message: thankYouMessage, shopName: "KARDS")) }
        }
        let ids = Set(batch.map(\.id))
        let sent = send(images) { [weak self] in
            guard let self else { return }
            let now = Date()
            for index in jobs.indices where ids.contains(jobs[index].id) { jobs[index].printedAt = now }
            trimHistory()
            persist()
            lastMessage = "\(batch.count) étiquette\(batch.count > 1 ? "s" : "") imprimée\(batch.count > 1 ? "s" : "")."
            if trigger != .manual {
                NotificationManager.scheduleLocalAlert(title: "Étiquettes imprimées",
                                                       body: "\(batch.count) bordereau\(batch.count > 1 ? "x" : "") 100×150 imprimé\(batch.count > 1 ? "s" : "") sur \(printer.savedPrinterName ?? "ton imprimante").")
            }
        }
        return sent ? batch.count : 0
    }

    func reprint(_ job: KardsPrintJob) {
        _ = send(pages(of: job)) { [weak self] in self?.lastMessage = "« \(job.title) » réimprimé." }
    }

    func reprint(fileAt url: URL, title: String) {
        do {
            let images = ThermalLabelTemplates.pageImages(fromPDF: try Data(contentsOf: url))
            _ = send(images) { [weak self] in self?.lastMessage = "« \(title) » réimprimé." }
        } catch {
            fail("Bordereau introuvable pour ce colis.", error)
        }
    }

    /// Prints ready-made labels (packing slip, product labels) without queueing them.
    func printImages(_ images: [UIImage], label: String) {
        _ = send(images) { [weak self] in self?.lastMessage = "\(label) imprimé." }
    }

    /// Called by the printer once connected: empties the queue automatically unless it is quiet time.
    func printerBecameReady() {
        guard printWhenNearby, !pending.isEmpty, !(quietHours && Self.isQuietHour(Date())) else { return }
        printPending(trigger: .nearby)
    }

    /// Used by the Shortcuts action: waits for the paired printer, then prints the queue.
    @MainActor
    func printPendingWhenReady(timeout: TimeInterval = 15) async -> Int {
        guard !pending.isEmpty else { return 0 }
        printer.activateIfPaired()
        let deadline = Date().addingTimeInterval(timeout)
        while !printer.isReady, !isPrinting, Date() < deadline {
            do { try await Task.sleep(nanoseconds: 500_000_000) } catch { return 0 }
        }
        if isPrinting { return pending.count }
        return printer.isReady ? printPending(trigger: .shortcut) : 0
    }

    private func send(_ images: [UIImage], onSuccess: @escaping () -> Void) -> Bool {
        guard let job = ThermalPrinterCommands.job(for: images, language: printer.language, options: options) else {
            lastMessage = "Rien à imprimer."
            return false
        }
        isPrinting = true
        printer.send(job) { [weak self] success in
            self?.isPrinting = false
            if success { onSuccess() } else { self?.lastMessage = "Impression interrompue : la file est conservée." }
        }
        return true
    }

    private func pages(of job: KardsPrintJob) -> [UIImage] {
        guard let directory, let data = FileManager.default.contents(atPath: directory.appendingPathComponent(job.filename).path) else { return [] }
        return ThermalLabelTemplates.pageImages(fromPDF: data)
    }

    // MARK: - Storage

    private var indexURL: URL? { directory?.appendingPathComponent("index.json") }

    private func loadIndex() -> [KardsPrintJob] {
        guard let indexURL, let data = FileManager.default.contents(atPath: indexURL.path) else { return [] }
        do {
            return try JSONDecoder().decode([KardsPrintJob].self, from: data)
        } catch {
            logger.error("Print queue index unreadable: \(String(describing: error), privacy: .public)")
            return []
        }
    }

    private func persist() {
        guard let directory, let indexURL else { return }
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            try JSONEncoder().encode(jobs).write(to: indexURL, options: .atomic)
        } catch {
            fail("Impossible d'enregistrer la file d'impression.", error)
        }
    }

    private func trimHistory() {
        let printed = history
        guard printed.count > Self.historyLimit else { return }
        for job in printed.dropFirst(Self.historyLimit) {
            jobs.removeAll { $0.id == job.id }
            deleteFile(job)
        }
    }

    private func deleteFile(_ job: KardsPrintJob) {
        guard let directory else { return }
        do {
            try FileManager.default.removeItem(at: directory.appendingPathComponent(job.filename))
        } catch {
            logger.notice("Print file already gone: \(job.filename, privacy: .public)")
        }
    }

    private func store(_ options: ThermalPrintOptions, key: String) {
        do { defaults.set(try JSONEncoder().encode(options), forKey: key) } catch { fail("Réglages non enregistrés.", error) }
    }

    private func fail(_ message: String, _ error: Error) {
        lastMessage = message
        logger.error("\(message, privacy: .public) \(String(describing: error), privacy: .public)")
    }
}
