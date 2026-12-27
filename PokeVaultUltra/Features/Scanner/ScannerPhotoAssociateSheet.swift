import SwiftUI
import SwiftData
import UIKit

// MARK: - Scanner Photo -> Associate Directly to Any Stock Card (v10.2)

struct ScannerPhotoAssociateSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Environment(AppContainer.self) private var container

    let capturedImage: UIImage
    let suggestedCardName: String?
    var onAssociated: (StockItem) -> Void

    @State private var searchText: String = ""
    @State private var debouncedQuery: String = ""
    @State private var onlyWithoutPhoto: Bool = false
    @State private var isSaving: Bool = false
    @State private var photoNote: String = "Photo Scanner"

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
                ScannerPhotoAssociateResults(
                    workspace: container.activeWorkspace,
                    onlyWithoutPhoto: onlyWithoutPhoto,
                    query: debouncedQuery,
                    isSaving: isSaving,
                    onSelect: attachPhoto(to:)
                )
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
                    debouncedQuery = hint.trimmingCharacters(in: .whitespacesAndNewlines)
                }
            }
            .task(id: searchText) {
                let trimmed = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
                guard trimmed != debouncedQuery else { return }
                try? await Task.sleep(for: .milliseconds(250))
                guard !Task.isCancelled else { return }
                debouncedQuery = trimmed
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

// MARK: - Results (workspace + photo filters pushed into the SwiftData predicate)

private struct ScannerPhotoAssociateResults: View {
    // Workspace + photo predicate is injected in init.
    @Query(sort: \StockItem.updatedAt, order: .reverse) private var items: [StockItem]

    let query: String
    let isSaving: Bool
    let onSelect: (StockItem) -> Void

    private static let resultLimit = 40

    init(workspace: WorkspaceScope, onlyWithoutPhoto: Bool, query: String, isSaving: Bool, onSelect: @escaping (StockItem) -> Void) {
        _items = Query(
            filter: Self.predicate(workspace: workspace, onlyWithoutPhoto: onlyWithoutPhoto),
            sort: \StockItem.updatedAt,
            order: .reverse
        )
        self.query = query
        self.isSaving = isSaving
        self.onSelect = onSelect
    }

    private static func predicate(workspace: WorkspaceScope, onlyWithoutPhoto: Bool) -> Predicate<StockItem>? {
        let noFilename: String? = nil
        let emptyFilename: String? = ""
        switch (workspace, onlyWithoutPhoto) {
        case (.all, false):
            return nil
        case (.all, true):
            return #Predicate<StockItem> { $0.localImageFilename == noFilename || $0.localImageFilename == emptyFilename }
        case (.pro, false), (.perso, false):
            let personal = workspace == .perso
            return #Predicate<StockItem> { $0.isPersonal == personal }
        case (.pro, true), (.perso, true):
            let personal = workspace == .perso
            return #Predicate<StockItem> {
                $0.isPersonal == personal
                    && ($0.localImageFilename == noFilename || $0.localImageFilename == emptyFilename)
            }
        }
    }

    private var visibleItems: [StockItem] {
        guard !query.isEmpty else { return Array(items.prefix(Self.resultLimit)) }
        return Array(items.lazy.filter { item in
            item.name.localizedStandardContains(query)
                || item.setName.localizedStandardContains(query)
                || (item.cardNumber ?? "").localizedStandardContains(query)
                || item.storageLocation.localizedStandardContains(query)
        }.prefix(Self.resultLimit))
    }

    var body: some View {
        let results = visibleItems
        ScrollView {
            LazyVStack(spacing: 8) {
                if results.isEmpty {
                    Text("Aucune carte correspondante dans cet espace.")
                        .font(.footnote)
                        .foregroundStyle(KardsTokens.textSecondary)
                        .padding(.top, 28)
                } else {
                    ForEach(results) { item in
                        row(for: item)
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 20)
        }
    }

    private func row(for item: StockItem) -> some View {
        Button {
            onSelect(item)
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
