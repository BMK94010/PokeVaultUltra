import BackgroundTasks
import Foundation
import Observation
import OSLog
import SwiftData

/// Asks the dedicated Devin session (read-only Gmail access) for new Vinted sales, then imports them.
/// Two steps so it also works from a short background refresh: send the request, import the reply on the next run.
@MainActor
@Observable
final class GmailSalesSyncService {
    static let shared = GmailSalesSyncService()
    static let defaultSessionID = "82e2d5cd35b2474a80c6d3b764d1fe9c"
    static let backgroundTaskID = "com.pokevault.ultra.gmailSync"
    static let intervalChoices = [0, 1, 3, 6, 12, 24]
    private static let sessionKey = "pv.gmail.sessionID.v1"
    private static let lastSyncKey = "pv.gmail.lastSync.v1"
    private static let lastRequestKey = "pv.gmail.lastRequest.v1"
    private static let pendingKey = "pv.gmail.pendingBaseline.v1"
    private static let intervalKey = "pv.gmail.intervalHours.v1"

    private(set) var isSyncing = false
    private(set) var status: String?
    private let logger = Logger(subsystem: "com.pokevault.ultra", category: "gmail-sync")
    private var defaults: UserDefaults { QoLPreferences.defaults }

    var sessionID: String {
        let custom = defaults.string(forKey: Self.sessionKey) ?? ""
        return custom.isEmpty ? Self.defaultSessionID : custom
    }

    var lastSync: Date? { defaults.object(forKey: Self.lastSyncKey) as? Date }

    /// 0 = off. Default: every 3 h.
    var intervalHours: Int {
        get { defaults.object(forKey: Self.intervalKey) as? Int ?? 3 }
        set {
            defaults.set(newValue, forKey: Self.intervalKey)
            scheduleBackgroundRefresh()
        }
    }

    // MARK: - Automatic cycle

    /// Imports a reply that arrived since the last run, then sends a new request if the interval has elapsed.
    func runCycle(context: ModelContext) async {
        guard !isSyncing, let apiKey = await apiKey() else { return }
        isSyncing = true
        defer { isSyncing = false }
        do {
            try await collectPending(apiKey: apiKey, context: context)
            guard intervalHours > 0, defaults.object(forKey: Self.pendingKey) == nil else { return }
            let last = defaults.object(forKey: Self.lastRequestKey) as? Date ?? .distantPast
            guard Date().timeIntervalSince(last) >= Double(intervalHours) * 3600 - 300 else { return }
            try await request(apiKey: apiKey)
        } catch {
            report(error)
        }
    }

    /// Manual button: sends now and waits up to about 5 min for Devin's reply.
    func syncNow(context: ModelContext) async {
        guard !isSyncing else { return }
        guard let apiKey = await apiKey() else {
            status = "Clé Devin manquante : Réglages → Connexion Devin."
            return
        }
        isSyncing = true
        defer { isSyncing = false }
        do {
            if defaults.object(forKey: Self.pendingKey) == nil { try await request(apiKey: apiKey) }
            status = "Devin lit tes e-mails Vinted…"
            for _ in 0..<40 {
                try await Task.sleep(for: .seconds(8))
                if try await collectPending(apiKey: apiKey, context: context) { return }
            }
            status = "Devin n'a pas encore répondu : l'import se fera à la prochaine ouverture."
        } catch {
            report(error)
        }
    }

    func scheduleBackgroundRefresh() {
        BGTaskScheduler.shared.cancel(taskRequestWithIdentifier: Self.backgroundTaskID)
        guard intervalHours > 0 else { return }
        let request = BGAppRefreshTaskRequest(identifier: Self.backgroundTaskID)
        request.earliestBeginDate = Date().addingTimeInterval(Double(intervalHours) * 3600)
        do {
            try BGTaskScheduler.shared.submit(request)
        } catch {
            logger.error("Planification synchro Gmail : \(error.localizedDescription, privacy: .public)")
        }
    }

    // MARK: - Steps

    private func request(apiKey: String) async throws {
        let baseline = Self.messageCount(try await fetchSession(apiKey: apiKey))
        let since = (lastSync ?? Date().addingTimeInterval(-365 * 24 * 3600)).addingTimeInterval(-2 * 24 * 3600)
        try await send(Self.prompt(since: since), apiKey: apiKey)
        defaults.set(baseline, forKey: Self.pendingKey)
        defaults.set(Date(), forKey: Self.lastRequestKey)
    }

    @discardableResult
    private func collectPending(apiKey: String, context: ModelContext) async throws -> Bool {
        guard let baseline = defaults.object(forKey: Self.pendingKey) as? Int else { return false }
        let json = try await fetchSession(apiKey: apiKey)
        guard let rows = Self.rowsFromMessages(json, after: baseline) else {
            let sent = defaults.object(forKey: Self.lastRequestKey) as? Date ?? .distantPast
            if Date().timeIntervalSince(sent) > 3600 { defaults.removeObject(forKey: Self.pendingKey) }
            return false
        }
        let existing = try context.fetch(FetchDescriptor<SaleRecord>())
        let outcome = SalesCSVService.importRows(rows, existing: existing, context: context)
        defaults.removeObject(forKey: Self.pendingKey)
        defaults.set(Date(), forKey: Self.lastSyncKey)
        status = "Gmail : \(outcome.added) nouvelle\(outcome.added > 1 ? "s" : "") vente\(outcome.added > 1 ? "s" : "") · \(outcome.skipped) déjà présente\(outcome.skipped > 1 ? "s" : "")"
        if outcome.added > 0 { Haptics.notification(.success) }
        return true
    }

    private func apiKey() async -> String? {
        let key = (await KeychainManager.shared.readString(for: .devinAPIKey) ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return key.isEmpty ? nil : key
    }

    private func report(_ error: Error) {
        logger.error("Synchro Gmail : \(error.localizedDescription, privacy: .public)")
        status = "Synchro Gmail impossible : \(error.localizedDescription)"
    }

    // MARK: - Parsing

    nonisolated static func prompt(since: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "Europe/Paris")
        formatter.dateFormat = "yyyy/MM/dd"
        return """
        /queue [KARDS ventes v1] Cherche dans Gmail (lecture seule) : from:vinted subject:"Ton article s'est vendu" after:\(formatter.string(from: since)). \
        Pour chaque mail : date (YYYY-MM-DD, heure de Paris), article, montant (prix de l'article en euros, nombre), acheteur (pseudo), \
        commande = "VNT-" + messageId Gmail, pokemon = true si c'est un article Pokémon (cartes, scellé), sinon false. \
        Réponds UNIQUEMENT ce JSON, sans texte : {"sales":[{"date","article","montant","acheteur","commande","pokemon"}]}. \
        N'envoie, ne modifie et ne supprime aucun mail. Puis attends.
        """
    }

    nonisolated static func messageCount(_ json: [String: Any]?) -> Int {
        (json?["messages"] as? [[String: Any]])?.count ?? 0
    }

    nonisolated static func rowsFromMessages(_ json: [String: Any]?, after index: Int) -> [SalesCSVService.Row]? {
        guard let messages = json?["messages"] as? [[String: Any]], messages.count > index else { return nil }
        for message in messages[index...].reversed() where ((message["type"] as? String) ?? "").contains("devin") {
            if let rows = parseSales(in: (message["message"] as? String) ?? "") { return rows }
        }
        return nil
    }

    nonisolated static func parseSales(in text: String) -> [SalesCSVService.Row]? {
        guard let start = text.firstIndex(of: "{"), let end = text.lastIndex(of: "}"), start < end,
              let data = String(text[start...end]).data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let sales = object["sales"] as? [[String: Any]] else { return nil }
        return sales.compactMap { sale in
            let item = (sale["article"] as? String ?? "").trimmingCharacters(in: .whitespaces)
            let amount = (sale["montant"] as? NSNumber)?.doubleValue ?? StockCSVService.double(sale["montant"] as? String ?? "")
            guard !item.isEmpty, amount > 0 else { return nil }
            return SalesCSVService.Row(
                date: SalesCSVService.date(sale["date"] as? String ?? "") ?? Date(),
                itemName: item,
                amountEUR: amount,
                buyer: sale["acheteur"] as? String ?? "",
                orderRef: sale["commande"] as? String ?? "",
                channel: .vinted,
                isPersonal: !((sale["pokemon"] as? Bool) ?? true)
            )
        }
    }

    // MARK: - Devin API

    private func send(_ message: String, apiKey: String) async throws {
        guard let url = URL(string: "https://api.devin.ai/v1/sessions/\(sessionID)/message") else { return }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: ["message": message])
        let (data, response) = try await URLSession.shared.data(for: request)
        try Self.validate(response, data: data)
    }

    private func fetchSession(apiKey: String) async throws -> [String: Any]? {
        guard let url = URL(string: "https://api.devin.ai/v1/sessions/\(sessionID)") else { return nil }
        var request = URLRequest(url: url)
        request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        let (data, response) = try await URLSession.shared.data(for: request)
        try Self.validate(response, data: data)
        return try JSONSerialization.jsonObject(with: data) as? [String: Any]
    }

    private nonisolated static func validate(_ response: URLResponse, data: Data) throws {
        guard let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) else { return }
        throw DevinCardAPIError.httpError(http.statusCode, String(data: data.prefix(240), encoding: .utf8) ?? "")
    }
}
