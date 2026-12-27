import SwiftUI

/// « File Devin » photos: pick the ones to send again to the Devin session.
struct DevinSentPhotosSheet: View {
    @ObservedObject var pipeline: LiveScannerDevinAutoPipeline
    let tcgdex: TCGdexService
    @Environment(\.dismiss) private var dismiss
    @State private var selection: Set<UUID> = []
    @State private var filter: Filter = .all

    enum Filter: String, CaseIterable, Identifiable {
        case all = "Toutes", done = "Reconnues", failed = "Échecs"
        var id: String { rawValue }
    }

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 10), count: 3)

    private var visible: [DevinSentPhoto] {
        switch filter {
        case .all: return pipeline.sentPhotos
        case .done: return pipeline.sentPhotos.filter { $0.status == .done }
        case .failed: return pipeline.sentPhotos.filter { $0.status == .failed }
        }
    }

    var body: some View {
        NavigationStack {
            Group {
                if pipeline.sentPhotos.isEmpty {
                    ContentUnavailableView(
                        "Aucune photo envoyée",
                        systemImage: "tray",
                        description: Text("Les photos envoyées avec « File Devin » apparaissent ici.")
                    )
                } else {
                    ScrollView {
                        VStack(alignment: .leading, spacing: KardsMetrics.s4) {
                            KardsSegmented(items: Filter.allCases, selection: $filter, title: { label(for: $0) })
                            LazyVGrid(columns: columns, spacing: 12) {
                                ForEach(visible) { record in
                                    tile(record)
                                }
                            }
                            creditNote
                        }
                        .padding(.horizontal, KardsMetrics.s5)
                        .padding(.vertical, KardsMetrics.s3)
                    }
                }
            }
            .background(KardsTokens.canvas.ignoresSafeArea())
            .navigationTitle("Photos envoyées")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Fermer") { dismiss() }
                }
                ToolbarItem(placement: .primaryAction) {
                    let allSelected = !visible.isEmpty && Set(visible.map(\.id)).isSubset(of: selection)
                    Button(allSelected ? "Aucune" : "Tout") {
                        if allSelected { selection.subtract(visible.map(\.id)) } else { selection.formUnion(visible.map(\.id)) }
                    }
                    .disabled(visible.isEmpty)
                    .accessibilityLabel(allSelected ? "Tout désélectionner" : "Tout sélectionner")
                }
            }
            .safeAreaInset(edge: .bottom) {
                Button {
                    pipeline.resend(selection, tcgdex: tcgdex)
                    Haptics.impact(.medium)
                    selection = []
                    dismiss()
                } label: {
                    Text(selection.isEmpty ? "Sélectionne les photos à renvoyer" : "Renvoyer \(selection.count) photo(s) à Devin")
                        .font(.headline)
                        .frame(maxWidth: .infinity, minHeight: 52)
                }
                .buttonStyle(KardsButtonStyle(kind: .primary))
                .disabled(selection.isEmpty)
                .padding(.horizontal, KardsMetrics.s5)
                .padding(.vertical, KardsMetrics.s3)
                .background(.ultraThinMaterial)
                .accessibilityLabel("Renvoyer \(selection.count) photo(s) à Devin")
            }
        }
    }

    private func label(for filter: Filter) -> String {
        switch filter {
        case .all: return "Toutes · \(pipeline.sentPhotos.count)"
        case .done: return "Reconnues"
        case .failed:
            let failed = pipeline.sentPhotos.filter { $0.status == .failed }.count
            return failed > 0 ? "Échecs · \(failed)" : "Échecs"
        }
    }

    private var creditNote: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "arrow.clockwise")
                .foregroundStyle(KardsTokens.warning)
            Text("Un renvoi ignore le cache : Devin regarde à nouveau la photo et consomme des crédits.")
                .font(.footnote.weight(.medium))
                .foregroundStyle(KardsTokens.textSecondary)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(KardsTokens.warning.opacity(0.08), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .accessibilityElement(children: .combine)
    }

    private func tile(_ record: DevinSentPhoto) -> some View {
        let selected = selection.contains(record.id)
        return Button {
            if selected { selection.remove(record.id) } else { selection.insert(record.id) }
            Haptics.selection()
        } label: {
            VStack(alignment: .leading, spacing: 4) {
                SentPhotoThumbnail(record: record)
                    .frame(height: 150)
                    .frame(maxWidth: .infinity)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .strokeBorder(selected ? KardsTokens.accent() : KardsTokens.hairline, lineWidth: selected ? 3 : 1)
                    )
                    .overlay(alignment: .topTrailing) {
                        Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                            .font(.title3)
                            .foregroundStyle(selected ? KardsTokens.accent() : .white)
                            .shadow(radius: 2)
                            .padding(6)
                    }
                HStack(spacing: 5) {
                    Circle()
                        .fill(statusColor(record.status))
                        .frame(width: 7, height: 7)
                    Text(record.statusText)
                        .font(.caption.bold())
                        .lineLimit(1)
                        .foregroundStyle(record.status == .done ? KardsTokens.text : statusColor(record.status))
                }
                Text(record.sentAt.formatted(date: .abbreviated, time: .shortened))
                    .font(.caption2)
                    .foregroundStyle(KardsTokens.textTertiary)
                    .lineLimit(1)
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(record.statusText), envoyée le \(record.sentAt.formatted(date: .abbreviated, time: .shortened))")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

private func statusColor(_ status: DevinSentPhoto.Status) -> Color {
    switch status {
    case .done: return KardsTokens.gain
    case .pending: return KardsTokens.warning
    case .failed: return KardsTokens.loss
    }
}

private struct SentPhotoThumbnail: View {
    let record: DevinSentPhoto
    @State private var image: UIImage?

    var body: some View {
        ZStack {
            Color.secondary.opacity(0.15)
            if let image {
                Image(uiImage: image).resizable().scaledToFill()
            } else {
                Image(systemName: "photo").foregroundStyle(.secondary)
            }
        }
        .task(id: record.id) {
            let thumbnail = await record.loadThumbnail(maxPixelSize: 480)
            guard !Task.isCancelled else { return }
            image = thumbnail
        }
    }
}
