import Foundation
import OSLog
import SwiftData

/// Vinted delivery slips (PDF attached to Vinted e-mails) that the Gmail Devin session re-attaches to its reply.
/// KARDS downloads them, files them in `Vinted/<day>/` and queues the 100 × 150 label.
enum VintedGmailLabels {
    struct Label: Equatable {
        let attachmentID: String
        let filename: String
    }

    static let startDateKey = "pv.gmail.startDate.v1"
    static let importedKey = "pv.gmail.importedLabels.v1"
    private static let logger = Logger(subsystem: "com.pokevault.ultra", category: "gmail-labels")

    // MARK: - Date floor

    /// Nothing older than the first day this sync ran is ever read: the floor is stored once and never moves back.
    static func startDate(defaults: UserDefaults, now: Date = Date(), calendar: Calendar = .current) -> Date {
        if let stored = defaults.object(forKey: startDateKey) as? Date { return stored }
        let start = calendar.startOfDay(for: now)
        defaults.set(start, forKey: startDateKey)
        return start
    }

    /// Lower bound of the Gmail search: the day of the last sync, never before the floor.
    static func since(lastSync: Date?, floor: Date, calendar: Calendar = .current) -> Date {
        guard let lastSync else { return floor }
        return max(floor, calendar.startOfDay(for: lastSync))
    }

    // MARK: - Parsing

    /// Devin attachment links (`…/attachments/<uuid>/<name>.pdf`) found in the session messages after `index`.
    static func labels(in json: [String: Any]?, after index: Int) -> [Label] {
        guard let messages = json?["messages"] as? [[String: Any]], messages.count > index else { return [] }
        var found: [Label] = []
        for message in messages[index...] where ((message["type"] as? String) ?? "").contains("devin") {
            guard let data = try? JSONSerialization.data(withJSONObject: message),
                  let text = String(data: data, encoding: .utf8) else { continue }
            for label in labels(inText: text) where !found.contains(where: { $0.attachmentID == label.attachmentID }) {
                found.append(label)
            }
        }
        return found
    }

    static func labels(inText text: String) -> [Label] {
        let unescaped = text.replacingOccurrences(of: "\\/", with: "/")
        let pattern = "attachments/([0-9a-fA-F-]{36})/([^\\s\"'<>)\\\\]+?\\.pdf)"
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return [] }
        let range = NSRange(unescaped.startIndex..., in: unescaped)
        return regex.matches(in: unescaped, range: range).compactMap { match in
            guard let id = Range(match.range(at: 1), in: unescaped), let name = Range(match.range(at: 2), in: unescaped) else { return nil }
            let raw = String(unescaped[name])
            return Label(attachmentID: String(unescaped[id]).lowercased(), filename: raw.removingPercentEncoding ?? raw)
        }
    }

    static func downloadURL(for label: Label) -> URL? {
        let name = label.filename.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? label.filename
        return URL(string: "https://api.devin.ai/v1/attachments/\(label.attachmentID)/\(name)")
    }

    static func isPDF(_ data: Data) -> Bool { data.prefix(5) == Data("%PDF-".utf8) }

    // MARK: - Import

    /// Downloads the slips not imported yet, files them in the folder of the day and queues their label.
    /// Returns how many new labels were queued.
    @MainActor
    static func importLabels(
        _ labels: [Label], apiKey: String, context: ModelContext, defaults: UserDefaults,
        queue: KardsPrintQueue = .shared,
        download: (Label, String) async throws -> Data = VintedGmailLabels.download
    ) async -> Int {
        var imported = defaults.stringArray(forKey: importedKey) ?? []
        var files: [(data: Data, filename: String)] = []
        for label in labels where !imported.contains(label.attachmentID) {
            do {
                let data = try await download(label, apiKey)
                guard isPDF(data) else {
                    logger.error("Pièce jointe Devin non PDF : \(label.filename, privacy: .public)")
                    continue
                }
                files.append((data: data, filename: label.filename))
                imported.append(label.attachmentID)
            } catch {
                logger.error("Téléchargement du bon \(label.filename, privacy: .public) : \(error.localizedDescription, privacy: .public)")
            }
        }
        guard !files.isEmpty else { return 0 }
        let result = queue.enqueueBordereaux(files: files, fallbackPreset: .mondialRelay,
                                             adjustments: ThermalCropAdjustments(), context: context)
        defaults.set(Array(imported.suffix(500)), forKey: importedKey)
        return result.queued
    }

    static func download(_ label: Label, apiKey: String) async throws -> Data {
        guard let url = downloadURL(for: label) else { throw URLError(.badURL) }
        var request = URLRequest(url: url)
        request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        let (data, response) = try await URLSession.shared.data(for: request)
        if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            throw DevinCardAPIError.httpError(http.statusCode, String(data: data.prefix(240), encoding: .utf8) ?? "")
        }
        return data
    }
}
