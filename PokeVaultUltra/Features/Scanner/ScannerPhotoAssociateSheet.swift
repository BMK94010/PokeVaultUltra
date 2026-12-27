import SwiftUI
import SwiftData
import UIKit

// MARK: - Scanner Photo -> Associate Directly to Any Stock Card (v10.2)

struct ScannerPhotoAssociateSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Environment(AppContainer.self) private var container
    @Query(sort: \StockItem.updatedAt, order: .reverse) private var allItems: [StockItem]

    let capturedImage: UIImage
    let suggestedCardName: String?
    var onAssociated: (StockItem) -> Void

    @State private var searchText: String = ""
    @State private var onlyWithoutPhoto: Bool = false
    @State private var isSaving: Bool = false
    @State private var photoNote: String = "Photo Scanner"

    private var filteredItems: [StockItem] {
        let scoped = allItems.filter { container.activeWorkspace.matches(isPersonal: $0.isPersonal) }
        let photoFiltered = onlyWithoutPhoto
            ? scoped.filter { ($0.localImageFilename ?? "").isEmpty }
            : scoped
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return Array(photoFiltered.prefix(40)) }
        return photoFiltered.filter {
            $0.name.lowercased().contains(q)
            || $0.setName.lowercased().contains(q)
            || ($0.cardNumber ?? "").lowercased().contains(q)
            || $0.storageLocation.lowercased().contains(q)
        }
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 12) {
                // Captured Photo Preview
                HStack(spacing: 14) {
                    Image(uiImage: capturedImage)
                        .resizable()
                        .scaledToFill()
                        .frame(width: 68, height: 94)
                        .clipShape(RoundedRectangle(cornerRadius: KardsMetrics.rS, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: KardsMetrics.rS, style: .continuous).strokeBorder(KardsTokens.hairline, lineWidth: 1))

                    VStack(alignment: .leading, spacing: 6) {
                        KardsMicroLabel(text: "PHOTO CAPTURÉE")
                        Text("Choisis la carte à associer")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(KardsTokens.text)
                        Picker("Type", selection: $photoNote) {
                            Text("Recto").tag("Recto Scanner")
                            Text("Verso").tag("Verso Scanner")
                            Text("Coin").tag("Détail Coin")
                        }
                        .pickerStyle(.segmented)
                    }
                }
                .kardsCard(padding: 12, radius: 18)
                .padding(.horizontal, 16)

                // Search + "Sans photo" Filter
                HStack(spacing: 8) {
                    KardsField(placeholder: "Rechercher une carte du stock…", text: $searchText, icon: "magnifyingglass")
                    Button {
                        onlyWithoutPhoto.toggle()
                        Haptics.selection()
                    } label: {
                        Text("Sans photo")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(onlyWithoutPhoto ? KardsTokens.onAccent : KardsTokens.textSecondary)
                            .padding(.horizontal, 11)
                            .padding(.vertical, 10)
                            .background(onlyWithoutPhoto ? KardsTokens.accent(.pro) : KardsTokens.surface, in: RoundedRectangle(cornerRadius: KardsMetrics.rS, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 16)

                // Matching Stock Cards List
                ScrollView {
                    LazyVStack(spacing: 8) {
                        if filteredItems.isEmpty {
                            Text("Aucune carte correspondante dans cet espace.")
                                .font(.footnote)
                                .foregroundStyle(KardsTokens.textSecondary)
                                .padding(.top, 28)
                        } else {
                            ForEach(filteredItems) { item in
                                Button {
                                    attachPhoto(to: item)
                                } label: {
                                    HStack(spacing: 12) {
                                        AsyncCachedImage(
                                            urlString: item.imageURLString,
                                            localFilename: item.localImageFilename,
                                            fallbackText: item.name,
                                            maxPointSize: 56
                                        )
                                        .frame(width: 40, height: 56)
                                        .clipShape(RoundedRectangle(cornerRadius: KardsMetrics.rXS, style: .continuous))

                                        VStack(alignment: .leading, spacing: 3) {
                                            Text(item.name)
                                                .font(.subheadline.weight(.semibold))
                                                .foregroundStyle(KardsTokens.text)
                                                .lineLimit(1)
                                            Text("\(item.setName) · \(item.language.shortCode) · \(item.condition.code) · \(item.isPersonal ? "Perso" : "Pro")")
                                                .font(.caption)
                                                .foregroundStyle(KardsTokens.textSecondary)
                                                .lineLimit(1)
                                        }
                                        Spacer()
                                        if isSaving {
                                            ProgressView().tint(.white).scaleEffect(0.8)
                                        } else {
                                            Image(systemName: "camera.badge.ellipsis")
                                                .font(.subheadline.weight(.semibold))
                                                .foregroundStyle(KardsTokens.accent(.pro))
                                        }
                                    }
                                    .kardsCard(padding: 10, radius: 14)
                                }
                                .buttonStyle(.plain)
                                .disabled(isSaving)
                            }
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 20)
                }
            }
            .padding(.top, 8)
            .background(KardsTokens.canvas.ignoresSafeArea())
            .navigationTitle("Associer la photo")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Fermer") { dismiss() }
                }
            }
            .onAppear {
                if let hint = suggestedCardName, !hint.isEmpty {
                    searchText = hint
                }
            }
        }
    }

    private func attachPhoto(to item: StockItem) {
        isSaving = true
        Task {
            if let saved = await VaultPhotoGalleryStore.shared.addPhoto(capturedImage, linkedItem: item, note: photoNote) {
                await MainActor.run {
                    // Always set as main card photo for Recto (or if card has no local photo yet)
                    if photoNote == "Recto Scanner" || (item.localImageFilename ?? "").isEmpty {
                        item.localImageFilename = saved.filename
                    }
                    item.updatedAt = Date()
                    KardsPersistence.save(modelContext)
                    Haptics.success()
                    onAssociated(item)
                    dismiss()
                }
            } else {
                await MainActor.run {
                    isSaving = false
                    Haptics.error()
                }
            }
        }
    }
}
