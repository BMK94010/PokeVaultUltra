import Foundation
import SwiftUI
import UIKit
import Vision

// MARK: - 3. Consumables Stock Store (#45)

struct ConsumableSupply: Codable, Identifiable, Equatable {
    let id: UUID
    var name: String
    var quantity: Int
    var lowThreshold: Int
    var unitCostEUR: Double
}

final class ConsumablesStore: ObservableObject {
    static let shared = ConsumablesStore()
    @Published var items: [ConsumableSupply] = []

    private var url: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
            .appendingPathComponent("pokevault_consumables.json")
    }

    init() {
        load()
        if items.isEmpty {
            items = [
                ConsumableSupply(id: UUID(), name: "Sleeves souples", quantity: 200, lowThreshold: 50, unitCostEUR: 0.02),
                ConsumableSupply(id: UUID(), name: "Toploaders 35pt", quantity: 80, lowThreshold: 20, unitCostEUR: 0.14),
                ConsumableSupply(id: UUID(), name: "Enveloppes bulles", quantity: 40, lowThreshold: 10, unitCostEUR: 0.25),
                ConsumableSupply(id: UUID(), name: "Cartons colis scellés", quantity: 15, lowThreshold: 5, unitCostEUR: 0.85),
                ConsumableSupply(id: UUID(), name: "Étiquettes thermiques", quantity: 250, lowThreshold: 50, unitCostEUR: 0.02)
            ]
            save()
        }
    }

    func load() {
        guard let data = try? Data(contentsOf: url),
              let decoded = try? JSONDecoder().decode([ConsumableSupply].self, from: data) else { return }
        items = decoded
    }

    func save() {
        if let data = try? JSONEncoder().encode(items) {
            try? data.write(to: url, options: .atomic)
        }
    }

    func adjust(id: UUID, delta: Int) {
        guard let idx = items.firstIndex(where: { $0.id == id }) else { return }
        items[idx].quantity = max(0, items[idx].quantity + delta)
        save()
    }
}

// MARK: - 4. Flea Market / Salon Journal (#74)

struct FleaMarketLogEntry: Codable, Identifiable, Equatable {
    let id: UUID
    let date: Date
    var location: String
    var travelCostEUR: Double
    var spentEUR: Double
    var estimatedValueEUR: Double
    var notes: String

    var netROI: Double {
        let totalIn = spentEUR + travelCostEUR
        guard totalIn > 0 else { return 0 }
        return ((estimatedValueEUR - totalIn) / totalIn) * 100
    }
}

final class FleaMarketJournalStore: ObservableObject {
    static let shared = FleaMarketJournalStore()
    @Published var entries: [FleaMarketLogEntry] = []

    private var url: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
            .appendingPathComponent("pokevault_brocantes.json")
    }

    init() { load() }

    func load() {
        guard let data = try? Data(contentsOf: url),
              let decoded = try? JSONDecoder().decode([FleaMarketLogEntry].self, from: data) else { return }
        entries = decoded.sorted { $0.date > $1.date }
    }

    func add(_ entry: FleaMarketLogEntry) {
        entries.insert(entry, at: 0)
        persist()
    }

    func delete(id: UUID) {
        entries.removeAll { $0.id == id }
        persist()
    }

    private func persist() {
        if let data = try? JSONEncoder().encode(entries) {
            try? data.write(to: url, options: .atomic)
        }
    }
}

// MARK: - 5. Buyer replies and safety tips

enum UltraBusinessCalculators {
    /// Quick canned buyer replies for Vinted / Cardmarket / Leboncoin (#39).
    static let buyerQuickReplies: [(title: String, body: String)] = [
        ("Envoi rapide & protégé", "Bonjour ! La carte part sous sleeve + toploader + carton rigide dans une enveloppe bulle dès demain matin. Bonne journée !"),
        ("Photos HD supplémentaires", "Bonjour ! Je viens de vous préparer les photos gros plan Recto/Verso et des 4 coins sous bonne lumière, je vous les envoie de suite."),
        ("Contre-offre ferme", "Bonjour, merci pour votre offre ! Compte tenu de l'état et de la cote actuelle, je ne peux pas descendre en dessous de ce prix, mais l'envoi sera ultra soigné."),
        ("Retard Mondial Relay", "Bonjour, j'ai bien vérifié le suivi : le colis est toujours en cours d'acheminement chez Mondial Relay. Je garde la preuve photo d'emballage si besoin."),
        ("Lot personnalisé", "Bonjour ! Si plusieurs cartes vous intéressent, dites-moi lesquelles et je vous crée une annonce groupée avec frais de port uniques et une petite remise.")
    ]

    /// Vinted anti-scam checklist items (#40).
    static let vintedAntiScamChecklist: [String] = [
        "Profil acheteur vérifié (au moins 3 avis positifs récents)",
        "Photo preuve Recto/Verso + étiquette QR prise avant emballage",
        "Photo du colis fermé avec bordereau lisible (hash SHA-256 enregistré)",
        "Si montant > 100 € : vidéo continue d'emballage jusqu'au scellage",
        "Vérification que le numéro de carte correspond à l'étiquette scannée"
    ]
}
