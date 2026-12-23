import Foundation
import Observation
import OSLog

/// Session counter + bounded local log of every automatic stock add (scan → stock latency, source, confidence).
@MainActor
@Observable
final class KardsAutoAddLog {
    static let shared = KardsAutoAddLog()

    struct Entry: Codable, Identifiable, Sendable, Equatable {
        var id = UUID()
        let date: Date
        let name: String
        let confidence: Double
        let source: String
        let quantity: Int
        let latencySeconds: Double?
        var valueEUR: Double? = nil
    }

    private(set) var sessionCount = 0
    private let sessionStart = Date()
    private(set) var entries: [Entry] = []
    private let maxEntries = 500
    private let persist: Bool
    private let logger = Logger(subsystem: "com.pokevault.ultra", category: "autoadd")

    init(persist: Bool = true) {
        self.persist = persist
        if persist { load() }
    }

    /// Mean scan → stock latency over the last 50 adds (Devin time excluded).
    var averageLatency: Double? {
        let values = entries.prefix(50).compactMap(\.latencySeconds)
        guard !values.isEmpty else { return nil }
        return values.reduce(0, +) / Double(values.count)
    }

    /// Shareable end-of-session summary: cards, total value, duplicates (quantity > 1).
    var sessionSummary: String {
        let session = entries.filter { $0.date >= sessionStart }
        let value = session.compactMap(\.valueEUR).reduce(0, +)
        let duplicates = session.filter { $0.quantity > 1 }.count
        return "Session KARDS : \(session.count) carte(s) ajoutée(s) · \(value.formatted(.currency(code: "EUR"))) · \(duplicates) doublon(s)"
    }

    func record(name: String, confidence: Double, source: String, quantity: Int, latency: Double?, value: Double? = nil) {
        sessionCount += 1
        entries.insert(
            Entry(date: Date(), name: name, confidence: confidence, source: source, quantity: quantity, latencySeconds: latency, valueEUR: value),
            at: 0
        )
        if entries.count > maxEntries {
            entries.removeLast(entries.count - maxEntries)
        }
        save()
    }

    func clear() {
        sessionCount = 0
        entries = []
        save()
    }

    private static var fileURL: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        return base.appendingPathComponent("KardsMiniDeck", isDirectory: true)
            .appendingPathComponent("autoadd_log.json")
    }

    private func load() {
        guard FileManager.default.fileExists(atPath: Self.fileURL.path) else { return }
        do {
            entries = try JSONDecoder().decode([Entry].self, from: Data(contentsOf: Self.fileURL))
        } catch {
            logger.error("Lecture du journal d'auto-ajout impossible : \(error.localizedDescription, privacy: .public)")
        }
    }

    private func save() {
        guard persist else { return }
        do {
            try FileManager.default.createDirectory(at: Self.fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            try JSONEncoder().encode(entries).write(to: Self.fileURL, options: .atomic)
        } catch {
            logger.error("Écriture du journal d'auto-ajout impossible : \(error.localizedDescription, privacy: .public)")
        }
    }
}
