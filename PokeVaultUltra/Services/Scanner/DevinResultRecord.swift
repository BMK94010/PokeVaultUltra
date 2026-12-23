import Foundation

/// One Devin answer kept for the « 50 dernières réponses » list in Réglages → Connexion Devin.
struct DevinResultRecord: Codable, Identifiable, Equatable, Sendable {
    var id = UUID()
    var date = Date()
    let channel: String
    let result: SuperAICardAnalysis
    let fromCache: Bool

    private static var fileURL: URL? {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first?
            .appendingPathComponent("devin_recent_results.json")
    }

    static func load() -> [DevinResultRecord] {
        guard let url = fileURL, let data = try? Data(contentsOf: url) else { return [] }
        return (try? JSONDecoder().decode([DevinResultRecord].self, from: data)) ?? []
    }

    static func save(_ records: [DevinResultRecord]) {
        guard let url = fileURL, let data = try? JSONEncoder().encode(records) else { return }
        try? data.write(to: url, options: .atomic)
    }
}
