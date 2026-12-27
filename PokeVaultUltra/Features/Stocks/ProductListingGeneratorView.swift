import SwiftUI
import SwiftData
import UIKit

// MARK: - Générateur de Fiches Produit 1-Tap (pokepoka.com & Vinted · PRO & PERSO · v7.3)

struct ProductListingGeneratorView: View {
    @Environment(\.dismiss) private var dismiss
    @Query(filter: #Predicate<StockItem> { $0.quantity > 0 }, sort: \StockItem.updatedAt, order: .reverse)
    private var availableItems: [StockItem]

    enum ListingScope: String, CaseIterable, Identifiable {
        case all = "Tout (Pro + Perso)"
        case pro = "Pro · Revente"
        case perso = "Perso · Collection"
        var id: String { rawValue }
    }

    enum TargetPlatform: String, CaseIterable, Identifiable {
        case pokepoka = "pokepoka.com"
        case vinted = "Vinted"
        var id: String { rawValue }
    }

    @State private var scope: ListingScope = .all
    @State private var platform: TargetPlatform = .pokepoka
    @State private var selectedItemID: UUID? = nil
    @State private var urssafPercent: Double = 12.3
    @State private var toast: String? = nil

    private var filteredItems: [StockItem] {
        switch scope {
        case .all: return availableItems
        case .pro: return availableItems.filter { !$0.isPersonal }
        case .perso: return availableItems.filter { $0.isPersonal }
        }
    }

    private func activeItem(in items: [StockItem]) -> StockItem? {
        if let id = selectedItemID, let found = items.first(where: { $0.id == id }) {
            return found
        }
        return items.first
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    let items = filteredItems
                    KardsSegmented(items: ListingScope.allCases, selection: $scope, title: { $0.rawValue })
                    KardsSegmented(items: TargetPlatform.allCases, selection: $platform, title: { $0.rawValue })

                    if items.isEmpty {
                        Text("Aucune carte disponible dans ce filtre (Pro / Perso).")
                            .font(.subheadline)
                            .foregroundStyle(KardsTokens.textSecondary)
                            .kardsCard()
                    } else if let item = activeItem(in: items) {
                        // Item picker
                        VStack(alignment: .leading, spacing: 8) {
                            KardsSection("Carte sélectionnée (\(item.isPersonal ? "PERSO" : "PRO"))")
                            Picker("Carte", selection: Binding(
                                get: { item.id },
                                set: { selectedItemID = $0 }
                            )) {
                                ForEach(items.prefix(60)) { it in
                                    Text("\(it.name) · \(it.language.shortCode) · \(it.condition.code) (\(it.isPersonal ? "Perso" : "Pro"))")
                                        .tag(it.id)
                                }
                            }
                            .pickerStyle(.menu)
                        }
                        .kardsCard()

                        let pricing = computeRecommendedPricing(for: item)
                        HStack(spacing: 10) {
                            KardsStatTile(label: "Prix Conseillé", value: formatEUR(pricing.recommendedEUR), tint: KardsTokens.warning)
                            KardsStatTile(label: "Prix Plancher", value: formatEUR(pricing.floorEUR), delta: "Marge nette \(formatSignedEUR(pricing.netMarginEUR))", tint: pricing.netMarginEUR >= 0 ? KardsTokens.gain : KardsTokens.loss)
                        }

                        let seoTitle = buildSEOTitle(for: item)
                        let seoDesc = buildDescription(for: item, priceEUR: pricing.recommendedEUR)

                        VStack(alignment: .leading, spacing: 10) {
                            KardsSection("Titre SEO (\(platform.rawValue))")
                            Text(seoTitle)
                                .font(.subheadline.bold())
                                .textSelection(.enabled)
                            Button {
                                UIPasteboard.general.string = seoTitle
                                Haptics.selection()
                                showToast("Titre SEO copié !")
                            } label: {
                                Label("Copier le titre", systemImage: "doc.on.doc")
                                    .font(.footnote.bold())
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 9)
                                    .background(KardsTokens.surfaceElevated, in: RoundedRectangle(cornerRadius: KardsMetrics.rS, style: .continuous))
                            }
                        }
                        .kardsCard()

                        VStack(alignment: .leading, spacing: 10) {
                            KardsSection("Description Complète")
                            Text(seoDesc)
                                .font(.footnote)
                                .foregroundStyle(KardsTokens.textSecondary)
                                .textSelection(.enabled)
                            Button {
                                UIPasteboard.general.string = "\(seoTitle)\n\n\(seoDesc)"
                                Haptics.success()
                                showToast("Fiche complète copiée (Titre + Description) !")
                            } label: {
                                Label("Copier Fiche Complète 1-Tap", systemImage: "sparkles")
                                    .font(.subheadline.bold())
                                    .foregroundStyle(KardsTokens.onAccent)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 11)
                                    .background(KardsTokens.accent(), in: RoundedRectangle(cornerRadius: KardsMetrics.rS, style: .continuous))
                            }
                        }
                        .kardsCard()
                    }
                }
                .padding(16)
            }
            .background(KardsBackdrop(accent: KardsTokens.warning))
            .navigationTitle("Fiches produit")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Fermer") { dismiss() }
                }
            }
            .overlay(alignment: .top) {
                if let toast {
                    Text(toast)
                        .font(.footnote.bold())
                        .foregroundStyle(KardsTokens.onAccent)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background(KardsTokens.gain.opacity(0.95), in: Capsule())
                        .padding(.top, 8)
                }
            }
        }
    }

    private func computeRecommendedPricing(for item: StockItem) -> (recommendedEUR: Double, floorEUR: Double, netMarginEUR: Double) {
        let baseQuote = max(item.marketQuoteUnit, item.targetSalePriceUnit, item.purchasePriceUnit * 1.35)
        let platformFeePct = platform == .pokepoka ? 0.029 : 0.0
        let taxPct = item.isPersonal ? 0.0 : (urssafPercent / 100.0)
        let recommended = max(1.0, (baseQuote * 1.05).rounded())
        let floor = max(1.0, item.purchasePriceUnit / max(0.5, (1.0 - platformFeePct - taxPct)) + 0.50)
        let netMargin = recommended * (1.0 - platformFeePct - taxPct) - item.purchasePriceUnit
        return (recommended, floor, netMargin)
    }

    private func buildSEOTitle(for item: StockItem) -> String {
        let num = item.cardNumber.map { " \($0)" } ?? ""
        let set = item.setName.isEmpty ? "" : " — \(item.setName)"
        return "Carte Pokémon \(item.name)\(num)\(set) [\(item.language.shortCode) · \(item.condition.code)]"
    }

    private func buildDescription(for item: StockItem, priceEUR: Double) -> String {
        let scopeTag = item.isPersonal ? "Issu de ma collection personnelle." : "Vendeur professionnel — Boutique pokepoka.com."
        return """
        Carte Pokémon 100 % authentique : \(item.name) (\(item.setName) \(item.cardNumber ?? ""))
        • Langue : \(item.language.label) (\(item.language.shortCode))
        • État constaté : \(item.condition.label)
        • Protection : expédiée sous sleeve + toploader rigide + enveloppe bulles sécurisée.
        • Prix conseillé : \(formatEUR(priceEUR))
        \(scopeTag)
        \(platform == .vinted ? "Envoi rapide sous 24h · Lots possibles avec réduction." : "Livraison Shop2Shop offerte dès 100 € sur pokepoka.com.")
        """
    }

    private func showToast(_ msg: String) {
        toast = msg
        Task {
            try? await Task.sleep(nanoseconds: 2_000_000_000)
            await MainActor.run { if toast == msg { toast = nil } }
        }
    }

    private func formatEUR(_ v: Double) -> String {
        String(format: "%.2f €", v).replacingOccurrences(of: ".", with: ",")
    }

    private func formatSignedEUR(_ v: Double) -> String {
        String(format: "%+.2f €", v).replacingOccurrences(of: ".", with: ",")
    }
}
