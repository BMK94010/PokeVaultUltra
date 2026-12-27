import SwiftUI
import SwiftData
import AVFoundation
import Vision
import CoreImage.CIFilterBuiltins
import PhotosUI
import UIKit

struct LabelToCardLinkPickerSheet: View {
    let scannedCode: String
    let allItems: [StockItem]
    let onCardLinked: (StockItem) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var query = ""

    private var filteredItems: [StockItem] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return allItems }
        return allItems.filter {
            $0.name.localizedStandardContains(q) ||
            $0.setName.localizedStandardContains(q) ||
            ($0.cardNumber?.localizedStandardContains(q) ?? false) ||
            $0.storageLocation.localizedStandardContains(q)
        }
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 12) {
                HStack(spacing: 10) {
                    Image(systemName: "tag.fill")
                        .font(.title3)
                        .foregroundStyle(KardsTokens.accent())
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Nouvelle étiquette détectée")
                            .font(.footnote)
                            .foregroundStyle(KardsTokens.textSecondary)
                        Text(scannedCode)
                            .font(.headline.monospacedDigit())
                            .foregroundStyle(KardsTokens.text)
                    }
                    Spacer()
                }
                .padding(14)
                .background(KardsTokens.surface, in: RoundedRectangle(cornerRadius: KardsMetrics.rM, style: .continuous))
                .padding(.horizontal, 16)

                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass")
                        .foregroundStyle(KardsTokens.textSecondary)
                    TextField("Choisir la carte à relier (nom, set, n°)…", text: $query)
                        .autocorrectionDisabled()
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .background(KardsTokens.surface, in: RoundedRectangle(cornerRadius: KardsMetrics.rS, style: .continuous))
                .padding(.horizontal, 16)

                List(filteredItems, id: \.id) { item in
                    Group {
                    Button {
                        onCardLinked(item)
                    } label: {
                        HStack(spacing: 12) {
                            CardPhotoThumbnailView(item: item, size: 44)
                            VStack(alignment: .leading, spacing: 3) {
                                Text(item.name)
                                    .font(.subheadline.bold())
                                    .foregroundStyle(KardsTokens.text)
                                Text("\(item.setName) \(item.cardNumber ?? "") • \(item.condition.label)")
                                    .font(.footnote)
                                    .foregroundStyle(KardsTokens.textSecondary)
                                HStack(spacing: 6) {
                                    Text(item.isPersonal ? "Perso" : "Pro")
                                        .font(.caption.bold())
                                        .foregroundStyle(item.isPersonal ? KardsTokens.info : KardsTokens.accent())
                                    if !item.storageLocation.isEmpty {
                                        Text("• \(item.storageLocation)")
                                            .font(.caption)
                                            .foregroundStyle(KardsTokens.textSecondary)
                                    }
                                }
                            }
                            Spacer()
                            Image(systemName: "link.badge.plus")
                                .foregroundStyle(KardsTokens.accent())
                        }
                    }
                }
                    .listRowBackground(KardsListRowBackground())
                }
                .kardsListStyle()
                .listStyle(.plain)
            }
            .navigationTitle("Relier une étiquette")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Fermer") { dismiss() }
                }
            }
        }
    }
}

// MARK: - Sheet 2: Linked Card → Direct Photos Hub
