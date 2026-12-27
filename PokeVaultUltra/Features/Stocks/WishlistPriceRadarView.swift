import SwiftUI
import SwiftData
import UserNotifications

// MARK: - Radar Wishlist & Alertes Prix Cible FR / KR (v7.3)

struct WishlistPriceRadarView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \WishlistItem.createdAt, order: .reverse) private var wishlist: [WishlistItem]

    @State private var newName: String = ""
    @State private var newSet: String = ""
    @State private var targetPriceText: String = ""
    @State private var currentQuoteText: String = ""
    @State private var toast: String? = nil

    private var hitsCount: Int {
        wishlist.filter { $0.isTargetReached }.count
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    HStack(spacing: 10) {
                        KardsStatTile(label: "Cibles suivies", value: "\(wishlist.count)", tint: KardsTokens.accent())
                        KardsStatTile(label: "Alertes Actives", value: "\(hitsCount)", delta: hitsCount > 0 ? "Sous le seuil !" : "RAS", tint: hitsCount > 0 ? KardsTokens.gain : KardsTokens.textSecondary)
                    }

                    // Add new target
                    VStack(alignment: .leading, spacing: 10) {
                        KardsSection("Ajouter une cible FR / KR")
                        TextField("Nom carte ou scellé (ex : Noctali SAR KR)", text: $newName)
                            .textFieldStyle(.roundedBorder)
                        TextField("Série (ex : Terastal Festival KR / 151 FR)", text: $newSet)
                            .textFieldStyle(.roundedBorder)
                        HStack(spacing: 8) {
                            TextField("Prix cible max (€)", text: $targetPriceText)
                                .keyboardType(.decimalPad)
                                .textFieldStyle(.roundedBorder)
                            TextField("Cote actuelle (€)", text: $currentQuoteText)
                                .keyboardType(.decimalPad)
                                .textFieldStyle(.roundedBorder)
                        }
                        Button {
                            let target = Double(targetPriceText.replacingOccurrences(of: ",", with: ".")) ?? 0
                            let current = Double(currentQuoteText.replacingOccurrences(of: ",", with: ".")) ?? target
                            guard !newName.trimmingCharacters(in: .whitespaces).isEmpty, target > 0 else { return }
                            let w = WishlistItem(
                                name: newName.trimmingCharacters(in: .whitespaces),
                                setName: newSet.trimmingCharacters(in: .whitespaces),
                                targetPriceEUR: target,
                                currentMarketPriceEUR: current
                            )
                            modelContext.insert(w)
                            KardsPersistence.save(modelContext)
                            if w.isTargetReached {
                                scheduleLocalPriceAlert(name: w.name, price: current, target: target)
                            }
                            newName = ""; newSet = ""; targetPriceText = ""; currentQuoteText = ""
                            Haptics.success()
                            showToast("Cible ajoutée au Radar Prix !")
                        } label: {
                            Label("Activer l'alerte prix cible", systemImage: "bell.badge.fill")
                                .font(.subheadline.bold())
                                .foregroundStyle(KardsTokens.onAccent)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 11)
                                .background(KardsTokens.accent(), in: RoundedRectangle(cornerRadius: KardsMetrics.rS, style: .continuous))
                        }
                    }
                    .kardsCard()

                    // Watched list
                    ForEach(wishlist) { item in
                        HStack(spacing: 12) {
                            VStack(alignment: .leading, spacing: 3) {
                                HStack(spacing: 6) {
                                    Text(item.name)
                                        .font(.subheadline.bold())
                                    if item.isTargetReached {
                                        KardsPill(text: "ACHETER", tint: KardsTokens.gain, showDot: false)
                                    }
                                }
                                Text("\(item.setName) · Cible ≤ \(formatEUR(item.targetPriceEUR)) · Cote \(formatEUR(item.currentMarketPriceEUR))")
                                    .font(.caption.monospacedDigit())
                                    .foregroundStyle(KardsTokens.textSecondary)
                            }
                            Spacer()
                            Button(role: .destructive) {
                                modelContext.delete(item)
                                KardsPersistence.save(modelContext)
                            } label: {
                                Image(systemName: "trash")
                                    .font(.footnote)
                                    .foregroundStyle(KardsTokens.loss)
                                    .frame(minWidth: 44, minHeight: 44)
                                    .contentShape(Rectangle())
                            }
                            .accessibilityLabel("Supprimer \(item.name) de la wishlist")
                        }
                        .kardsCard(padding: 13, radius: 14)
                    }
                }
                .padding(16)
            }
            .background(KardsBackdrop(accent: KardsTokens.info))
            .navigationTitle("Radar wishlist")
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

    private func scheduleLocalPriceAlert(name: String, price: Double, target: Double) {
        let center = UNUserNotificationCenter.current()
        center.requestAuthorization(options: [.alert, .sound]) { granted, _ in
            guard granted else { return }
            let content = UNMutableNotificationContent()
            content.title = "Alerte Prix PokéVault : \(name)"
            content.body = "Cote \(formatEUR(price)) sous ton seuil cible de \(formatEUR(target)) !"
            content.sound = .default
            let req = UNNotificationRequest(identifier: "pv_radar_\(UUID().uuidString)", content: content, trigger: UNTimeIntervalNotificationTrigger(timeInterval: 2, repeats: false))
            center.add(req)
        }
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
}
