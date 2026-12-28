import SwiftUI
import SwiftData
import PhotosUI
import UIKit

/// Sheet to inspect a gallery photo full-size and link it in 1 tap to any StockItem
struct PhotoCardLinkerSheet: View {
    @Environment(\.dismiss) private var dismiss
    let photo: VaultGalleryPhoto
    let stockItems: [StockItem]
    let onLink: (StockItem) -> Void
    let onDelete: () -> Void

    @State private var searchText = ""
    @State private var confirmRemoval = false

    private var matchingItems: [StockItem] {
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        if q.isEmpty { return Array(stockItems.prefix(40)) }
        return stockItems.filter {
            $0.name.localizedCaseInsensitiveContains(q)
            || $0.setName.localizedCaseInsensitiveContains(q)
            || ($0.cardNumber?.localizedCaseInsensitiveContains(q) ?? false)
        }
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 12) {
                AsyncCachedImage(
                    urlString: nil,
                    localFilename: photo.filename,
                    fallbackText: "Photo",
                    contentMode: .fit
                )
                .frame(maxHeight: 240)
                .clipShape(RoundedRectangle(cornerRadius: KardsMetrics.rM, style: .continuous))
                .padding(.horizontal, 16)

                if let linked = photo.linkedCardName {
                    Label("Actuellement associée à : \(linked)", systemImage: "checkmark.seal.fill")
                        .font(KardsFont.caption.bold())
                        .foregroundStyle(KardsTokens.gain)
                }

                List {
                    Group {
                    Section("Associer cette photo à une carte du stock") {
                        ForEach(matchingItems) { item in
                            Button {
                                onLink(item)
                            } label: {
                                HStack(spacing: 10) {
                                    AsyncCachedImage(
                                        urlString: item.imageURLString,
                                        localFilename: item.localImageFilename,
                                        fallbackText: item.name,
                                        maxPointSize: 48
                                    )
                                    .frame(width: 34, height: 48)
                                    .clipShape(RoundedRectangle(cornerRadius: KardsMetrics.rXS))

                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(item.name)
                                            .font(KardsFont.body)
                                            .foregroundStyle(KardsTokens.text)
                                        Text("\(item.setName) \(item.cardNumber.map { "#\($0)" } ?? "") · \(item.condition.code)")
                                            .font(KardsFont.caption)
                                            .foregroundStyle(KardsTokens.textSecondary)
                                    }
                                    Spacer()
                                    Image(systemName: photo.linkedStockItemId == item.id ? "checkmark.circle.fill" : "link.badge.plus")
                                        .foregroundStyle(photo.linkedStockItemId == item.id ? KardsTokens.gain : KardsTokens.accent())
                                }
                            }
                        }
                    }
                }
                    .listRowBackground(KardsListRowBackground())
                }
                .kardsListStyle()
                .searchable(text: $searchText, prompt: "Chercher une carte (nom, set, n°)…")
                .autocorrectionDisabled()
            }
            .navigationTitle("Associer")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Fermer") { dismiss() }
                }
                ToolbarItem(placement: .destructiveAction) {
                    Button(role: .destructive) {
                        confirmRemoval = true
                    } label: {
                        Image(systemName: "trash").frame(width: 44, height: 44)
                    }
                    .accessibilityLabel("Retirer la photo de la galerie")
                    .confirmationDialog("Retirer la photo de la galerie ?", isPresented: $confirmRemoval, titleVisibility: .visible) {
                        Button("Retirer", role: .destructive, action: onDelete)
                        Button("Annuler", role: .cancel) {}
                    }
                }
            }
        }
    }
}
