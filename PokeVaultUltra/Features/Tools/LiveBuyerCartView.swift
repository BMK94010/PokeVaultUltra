import SwiftUI
import UIKit

// MARK: - Live Selling Buyer Cart Manager (TikTok / OBS Live · v7.1)

struct LiveBuyerCartItem: Codable, Identifiable, Equatable, Sendable {
    var id: UUID = UUID()
    var cardTitle: String
    var priceEUR: Double
    var addedAt: Date = Date()
}

struct LiveBuyerCart: Codable, Identifiable, Equatable, Sendable {
    var id: UUID = UUID()
    var buyerHandle: String
    var items: [LiveBuyerCartItem] = []
    var isPaid: Bool = false

    var subtotalEUR: Double {
        items.reduce(0) { $0 + $1.priceEUR }
    }

    /// Shop2Shop relay 3,90 € — FREE over 100 € (PokéPoka rule)
    var shippingEUR: Double {
        subtotalEUR >= 100.0 || subtotalEUR <= 0 ? 0.0 : 3.90
    }

    var grandTotalEUR: Double {
        subtotalEUR + shippingEUR
    }

    func formattedRecap() -> String {
        let lines = items.map { "• \($0.cardTitle) : \(String(format: "%.2f €", $0.priceEUR).replacingOccurrences(of: ".", with: ","))" }
        let shipStr = shippingEUR == 0 ? "OFFERT (>= 100 €)" : String(format: "%.2f € (Shop2Shop)", shippingEUR).replacingOccurrences(of: ".", with: ",")
        let totalStr = String(format: "%.2f €", grandTotalEUR).replacingOccurrences(of: ".", with: ",")
        return """
        Récap Live PokéPoka — \(buyerHandle)
        \(lines.joined(separator: "\n"))
        Sous-total : \(String(format: "%.2f €", subtotalEUR).replacingOccurrences(of: ".", with: ","))
        Port : \(shipStr)
        TOTAL : \(totalStr)
        Paiement / Commande : pokepoka.com
        """
    }
}

@MainActor
final class LiveBuyerCartStore: ObservableObject {
    static let shared = LiveBuyerCartStore()
    @Published var carts: [LiveBuyerCart] = []

    private let fileURL: URL = {
        SocialVideoCloudStore.videosDirectory.appendingPathComponent("live_buyer_carts.json")
    }()

    private init() {
        load()
    }

    func addPurchase(buyerHandle: String, cardTitle: String, priceEUR: Double) {
        let cleanHandle = buyerHandle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanHandle.isEmpty, priceEUR > 0 else { return }
        let item = LiveBuyerCartItem(cardTitle: cardTitle.isEmpty ? "Carte Live" : cardTitle, priceEUR: priceEUR)
        if let idx = carts.firstIndex(where: { $0.buyerHandle.lowercased() == cleanHandle.lowercased() }) {
            carts[idx].items.append(item)
        } else {
            carts.insert(LiveBuyerCart(buyerHandle: cleanHandle, items: [item]), at: 0)
        }
        save()
    }

    func togglePaid(id: UUID) {
        guard let idx = carts.firstIndex(where: { $0.id == id }) else { return }
        carts[idx].isPaid.toggle()
        save()
    }

    func deleteCart(id: UUID) {
        carts.removeAll { $0.id == id }
        save()
    }

    private func load() {
        guard let data = try? Data(contentsOf: fileURL),
              let decoded = try? JSONDecoder().decode([LiveBuyerCart].self, from: data) else { return }
        carts = decoded
    }

    private func save() {
        if let data = try? JSONEncoder().encode(carts) {
            try? data.write(to: fileURL, options: .atomic)
        }
    }
}

struct LiveBuyerCartView: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var store = LiveBuyerCartStore.shared

    @State private var buyerHandle: String = ""
    @State private var cardTitle: String = ""
    @State private var priceText: String = ""
    @State private var toast: String? = nil
    @State private var cartPendingDeletion: LiveBuyerCart?

    private var totalLiveRevenue: Double {
        store.carts.reduce(0) { $0 + $1.subtotalEUR }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    HStack(spacing: 10) {
                        KardsStatTile(label: "Acheteurs", value: "\(store.carts.count)", tint: KardsTokens.accent())
                        KardsStatTile(
                            label: "Total Live",
                            value: String(format: "%.2f €", totalLiveRevenue).replacingOccurrences(of: ".", with: ","),
                            tint: KardsTokens.gain
                        )
                    }

                    // Quick Add Purchase during Live
                    VStack(alignment: .leading, spacing: 10) {
                        KardsSection("Attribuer une carte en Live")
                        TextField("Pseudo acheteur (ex : @lucas_tcg)", text: $buyerHandle)
                            .textFieldStyle(.roundedBorder)
                        HStack(spacing: 8) {
                            TextField("Carte / Booster", text: $cardTitle)
                                .textFieldStyle(.roundedBorder)
                            TextField("Prix €", text: $priceText)
                                .keyboardType(.decimalPad)
                                .textFieldStyle(.roundedBorder)
                                .frame(width: 90)
                        }
                        Button {
                            let price = Double(priceText.replacingOccurrences(of: ",", with: ".")) ?? 0
                            if price > 0 && !buyerHandle.trimmingCharacters(in: .whitespaces).isEmpty {
                                store.addPurchase(buyerHandle: buyerHandle, cardTitle: cardTitle, priceEUR: price)
                                cardTitle = ""
                                priceText = ""
                                Haptics.success()
                                showToast("Ajouté au panier de \(buyerHandle)")
                            }
                        } label: {
                            Label("Ajouter au panier acheteur", systemImage: "cart.badge.plus")
                                .font(.subheadline.bold())
                                .foregroundStyle(KardsTokens.onAccent)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 11)
                                .background(KardsTokens.gain, in: RoundedRectangle(cornerRadius: KardsMetrics.rS, style: .continuous))
                        }
                    }
                    .kardsCard()

                    // Buyer Carts
                    ForEach(store.carts) { cart in
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Text(cart.buyerHandle)
                                    .font(.headline)
                                Spacer()
                                KardsPill(
                                    text: cart.isPaid ? "Payé ✓" : String(format: "%.2f €", cart.grandTotalEUR).replacingOccurrences(of: ".", with: ","),
                                    tint: cart.isPaid ? KardsTokens.gain : KardsTokens.warning
                                )
                            }
                            ForEach(cart.items) { item in
                                HStack {
                                    Text("• \(item.cardTitle)")
                                        .font(.footnote)
                                        .foregroundStyle(KardsTokens.textSecondary)
                                    Spacer()
                                    Text(String(format: "%.2f €", item.priceEUR).replacingOccurrences(of: ".", with: ","))
                                        .font(.footnote.bold().monospacedDigit())
                                }
                            }
                            Text(cart.shippingEUR == 0 ? "Port Shop2Shop OFFERT (>= 100 €)" : "Port Shop2Shop : 3,90 €")
                                .font(.caption)
                                .foregroundStyle(cart.shippingEUR == 0 ? KardsTokens.gain : KardsTokens.textSecondary)

                            HStack(spacing: 8) {
                                Button {
                                    UIPasteboard.general.string = cart.formattedRecap()
                                    Haptics.selection()
                                    showToast("Récap copié pour \(cart.buyerHandle) !")
                                } label: {
                                    Label("Copier Récap", systemImage: "doc.on.doc")
                                        .font(.footnote.bold())
                                        .frame(maxWidth: .infinity, minHeight: 44)
                                        .background(KardsTokens.surfaceElevated, in: RoundedRectangle(cornerRadius: KardsMetrics.rS, style: .continuous))
                                }

                                Button {
                                    store.togglePaid(id: cart.id)
                                    Haptics.selection()
                                } label: {
                                    Text(cart.isPaid ? "Non payé" : "Marquer Payé")
                                        .font(.footnote.bold())
                                        .foregroundStyle(KardsTokens.onAccent)
                                        .padding(.horizontal, 12)
                                        .frame(minHeight: 44)
                                        .background(cart.isPaid ? KardsTokens.textSecondary : KardsTokens.gain, in: RoundedRectangle(cornerRadius: KardsMetrics.rS, style: .continuous))
                                }

                                Button(role: .destructive) {
                                    cartPendingDeletion = cart
                                } label: {
                                    Image(systemName: "trash")
                                        .font(.footnote)
                                        .frame(minWidth: 44, minHeight: 44)
                                        .background(KardsTokens.loss.opacity(0.15), in: RoundedRectangle(cornerRadius: KardsMetrics.rS, style: .continuous))
                                }
                                .accessibilityLabel("Supprimer")
                            }
                        }
                        .kardsCard(padding: 14, radius: 16)
                    }
                }
                .padding(16)
            }
            .background(KardsBackdrop(accent: KardsTokens.loss))
            .navigationTitle("Panier de live")
            .confirmationDialog(
                "Supprimer le panier de \(cartPendingDeletion?.buyerHandle ?? "") ?",
                isPresented: Binding(
                    get: { cartPendingDeletion != nil },
                    set: { if !$0 { cartPendingDeletion = nil } }
                ),
                titleVisibility: .visible,
                presenting: cartPendingDeletion
            ) { cart in
                Button("Supprimer le panier", role: .destructive) {
                    store.deleteCart(id: cart.id)
                    Haptics.selection()
                }
                Button("Annuler", role: .cancel) {}
            } message: { _ in
                Text("Les articles de ce panier seront perdus.")
            }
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

    private func showToast(_ msg: String) {
        toast = msg
        Task {
            try? await Task.sleep(nanoseconds: 2_000_000_000)
            await MainActor.run { if toast == msg { toast = nil } }
        }
    }
}
