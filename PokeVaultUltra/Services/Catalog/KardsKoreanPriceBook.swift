import Foundation
import UserNotifications

/// One price the user saw for a Korean card (Bunjang or elsewhere).
struct KoreanPriceObservation: Codable, Identifiable, Sendable, Hashable {
    var id: UUID = UUID()
    var date: Date = Date()
    var priceEUR: Double
    /// Amount typed in won, when the price was entered in won.
    var priceKRW: Double?
    var source: String = "Bunjang"
    var note: String = ""
}

/// The user's own Korean price history. No free feed publishes Korean market prices,
/// so these observations take priority over the estimate derived from Japanese quotes.
actor KardsKoreanPriceBook {
    static let shared = KardsKoreanPriceBook()

    /// Observations older than this are kept in the history but no longer drive the quote.
    static let freshnessDays = 120

    private var book: [String: [KoreanPriceObservation]] = [:]
    private var loaded = false
    private let fileURL: URL = {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
        return docs.appendingPathComponent("kards_korean_prices.json")
    }()

    /// Same key for a stock item and for the catalog card it came from.
    static func key(cardId: String?, name: String, number: String?) -> String {
        if let cardId, !cardId.isEmpty { return "id:" + cardId.lowercased() }
        let cleanName = name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return "name:\(cleanName)|\((number ?? "").lowercased())"
    }

    private func load() {
        guard !loaded else { return }
        loaded = true
        guard let data = try? Data(contentsOf: fileURL) else { return }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        book = (try? decoder.decode([String: [KoreanPriceObservation]].self, from: data)) ?? [:]
    }

    private func persist() {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        if let data = try? encoder.encode(book) {
            try? data.write(to: fileURL, options: .atomic)
        }
    }

    func observations(for key: String) -> [KoreanPriceObservation] {
        load()
        return (book[key] ?? []).sorted { $0.date > $1.date }
    }

    func add(_ observation: KoreanPriceObservation, for key: String) {
        load()
        book[key, default: []].append(observation)
        persist()
    }

    func remove(id: UUID, for key: String) {
        load()
        book[key]?.removeAll { $0.id == id }
        if book[key]?.isEmpty == true { book[key] = nil }
        persist()
    }

    /// Quote built from the recent observations: median as market price, lowest as quick-sale price.
    func quote(for key: String, now: Date = Date()) -> KardsQuote? {
        let cutoff = now.addingTimeInterval(-Double(Self.freshnessDays) * 86_400)
        let recent = observations(for: key).filter { $0.date >= cutoff && $0.priceEUR > 0 }
        guard let latest = recent.first else { return nil }
        let prices = recent.map(\.priceEUR).sorted()
        let median = prices.count % 2 == 1
            ? prices[prices.count / 2]
            : (prices[prices.count / 2 - 1] + prices[prices.count / 2]) / 2
        return KardsQuote(
            quickSaleEUR: prices.first ?? median,
            marketEUR: (median * 100).rounded() / 100,
            mintEUR: prices.last ?? median,
            reverseMarketEUR: nil,
            confidence: prices.count >= 3 ? .a : .b,
            liquidity: min(100, prices.count * 20),
            source: "manual:\(prices.count)",
            updatedAt: latest.date
        )
    }
}

/// Local notification when cards of the stock gained value at the last quote refresh.
enum KardsRiseAlerts {
    private static let enabledKey = "kards.alerts.rise.enabled"
    private static let thresholdKey = "kards.alerts.rise.thresholdPercent"

    static var isEnabled: Bool {
        get { UserDefaults.standard.bool(forKey: enabledKey) }
        set { UserDefaults.standard.set(newValue, forKey: enabledKey) }
    }

    /// Minimum rise, in percent, between two quote refreshes.
    static var thresholdPercent: Double {
        get {
            let stored = UserDefaults.standard.double(forKey: thresholdKey)
            return stored > 0 ? stored : 15
        }
        set { UserDefaults.standard.set(newValue, forKey: thresholdKey) }
    }

    struct Rise: Sendable {
        let name: String
        let oldEUR: Double
        let newEUR: Double
        var percent: Double { (newEUR - oldEUR) / oldEUR * 100 }
    }

    /// A rise counts when the card is worth at least 2 € and gained at least the threshold.
    static func rise(name: String, oldEUR: Double, newEUR: Double) -> Rise? {
        guard isEnabled, oldEUR > 0, newEUR >= 2 else { return nil }
        let candidate = Rise(name: name, oldEUR: oldEUR, newEUR: newEUR)
        return candidate.percent >= thresholdPercent ? candidate : nil
    }

    static func requestAuthorization() async -> Bool {
        (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])) ?? false
    }

    static func notify(_ rises: [Rise]) {
        guard isEnabled, !rises.isEmpty else { return }
        let top = rises.sorted { $0.percent > $1.percent }.prefix(3)
        let content = UNMutableNotificationContent()
        content.title = rises.count == 1 ? "1 carte en hausse" : "\(rises.count) cartes en hausse"
        content.body = top
            .map { "\($0.name) +\(Int($0.percent.rounded())) % (\(String(format: "%.2f", $0.newEUR)) €)" }
            .joined(separator: " · ")
        content.sound = .default
        let request = UNNotificationRequest(identifier: "kards.rise.\(Int(Date().timeIntervalSince1970))",
                                            content: content, trigger: nil)
        UNUserNotificationCenter.current().add(request)
    }
}
