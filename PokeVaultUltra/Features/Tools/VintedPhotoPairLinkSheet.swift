import SwiftData
import SwiftUI

/// Card list shown after the front and back photos: one tap attaches both to a card.
struct VintedPhotoPairLinkSheet: View {
    let front: UIImage
    let back: UIImage
    let isSaving: Bool
    let onLink: (StockItem?) -> Void
    let onRetake: () -> Void

    @Environment(\.kards) private var k
    @Query(filter: #Predicate<StockItem> { $0.quantity > 0 }, sort: \StockItem.updatedAt, order: .reverse)
    private var items: [StockItem]
    @State private var query = ""
    @State private var index: [KardsDataSearch.Entry] = []
    @ObservedObject private var gallery = VaultPhotoGalleryStore.shared
    @State private var onlyWithoutPhoto = false

    private static let maxRows = 60

    private var visibleItems: [StockItem] {
        let ids = query.normalizedForSearch.isEmpty ? nil : Set(KardsDataSearch.ids(in: index, query: query, limit: items.count))
        return Array(items.lazy.filter { item in
            (!onlyWithoutPhoto || gallery.primaryPhoto(for: item) == nil) && (ids?.contains(item.id) ?? true)
        }.prefix(Self.maxRows))
    }

    var body: some View {
        NavigationStack {
            KardsScreen("Associer à une fiche", spacing: KardsMetrics.s4) {
                HStack(spacing: KardsMetrics.s3) {
                    preview(front, "Devant")
                    preview(back, "Dos")
                    VStack(alignment: .leading, spacing: KardsMetrics.s2) {
                        Text("Touche la carte photographiée.")
                            .font(KardsFont.body)
                            .foregroundStyle(k.text)
                        Text("Le devant devient sa photo principale.")
                            .font(KardsFont.caption)
                            .foregroundStyle(k.textMuted)
                    }
                    Spacer(minLength: 0)
                }

                KardsSearchField(placeholder: "Nom, série, numéro, emplacement", text: $query)
                HStack(spacing: KardsMetrics.s2) {
                    KardsChip("Toutes", isSelected: !onlyWithoutPhoto) { onlyWithoutPhoto = false }
                    KardsChip("Sans photo", icon: "photo.badge.plus", isSelected: onlyWithoutPhoto) { onlyWithoutPhoto = true }
                    Spacer(minLength: 0)
                }

                let rows = visibleItems
                if rows.isEmpty {
                    KardsEmptyState(title: items.isEmpty ? "Aucune carte en stock" : "Aucune carte trouvée",
                                    message: items.isEmpty
                                        ? "Scanne d'abord la carte, ou garde les photos dans la galerie pour les associer plus tard."
                                        : "Vérifie l'orthographe ou retire le filtre « Sans photo ».")
                } else {
                    VStack(spacing: 0) {
                        ForEach(rows) { item in
                            Button { onLink(item) } label: { row(item) }
                                .buttonStyle(.plain)
                                .disabled(isSaving)
                            if item.id != rows.last?.id { Divider().overlay(k.line) }
                        }
                    }
                    .kardsCard()
                }
            } actionBar: {
                KardsActionBar(
                    primary: .init("Plus tard", icon: "photo.stack", isEnabled: !isSaving) { onLink(nil) },
                    secondary: .init("Reprendre", icon: "arrow.counterclockwise", isEnabled: !isSaving, handler: onRetake)
                )
            }
            .navigationBarTitleDisplayMode(.inline)
            .onChange(of: items, initial: true) { _, items in
                index = items.map { KardsDataSearch.entry($0.id, [$0.name, $0.setName, $0.cardNumber, $0.storageLocation]) }
            }
        }
        .interactiveDismissDisabled(isSaving)
    }

    private func preview(_ image: UIImage, _ label: String) -> some View {
        VStack(spacing: KardsMetrics.s1) {
            Image(uiImage: image)
                .resizable()
                .scaledToFill()
                .frame(width: 56, height: 78)
                .clipShape(RoundedRectangle(cornerRadius: KardsMetrics.rXS, style: .continuous))
            Text(label).font(KardsFont.micro).foregroundStyle(k.textMuted)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Photo : \(label)")
    }

    private func row(_ item: StockItem) -> some View {
        let filename = gallery.primaryPhoto(for: item)
        let hasPhoto = filename != nil
        return HStack(spacing: KardsMetrics.s3) {
            AsyncCachedImage(urlString: item.imageURLString, localFilename: filename, fallbackText: "", maxPointSize: 56)
                .frame(width: 40, height: 56)
                .clipShape(RoundedRectangle(cornerRadius: KardsMetrics.rXS, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text(item.name).font(KardsFont.cardTitle).foregroundStyle(k.text).lineLimit(2)
                Text([item.setName, item.cardNumber.map { "n° \($0)" }, item.condition.code].compactMap { $0 }.joined(separator: " · "))
                    .font(KardsFont.caption)
                    .foregroundStyle(k.textMuted)
                    .lineLimit(1)
                Label(hasPhoto ? "A déjà une photo" : "Sans photo", systemImage: hasPhoto ? "photo.fill" : "photo.badge.plus")
                    .font(KardsFont.micro)
                    .foregroundStyle(hasPhoto ? k.textFaint : k.warn)
            }
            Spacer(minLength: KardsMetrics.s2)
            Image(systemName: "link").foregroundStyle(k.textMuted)
        }
        .padding(.vertical, KardsMetrics.s2)
        .padding(.horizontal, KardsMetrics.s3)
        .frame(minHeight: 60)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Associer à \(item.name), \(item.setName), \(hasPhoto ? "a déjà une photo" : "sans photo")")
    }
}
