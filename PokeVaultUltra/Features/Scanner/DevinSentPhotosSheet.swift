import SwiftUI

/// « File Devin » photos: pick the ones to send again to the Devin session.
struct DevinSentPhotosSheet: View {
    @ObservedObject var pipeline: LiveScannerDevinAutoPipeline
    let tcgdex: TCGdexService
    @Environment(\.dismiss) private var dismiss
    @State private var selection: Set<UUID> = []

    private let columns = [GridItem(.adaptive(minimum: 104), spacing: 10)]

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
                        LazyVGrid(columns: columns, spacing: 12) {
                            ForEach(pipeline.sentPhotos) { record in
                                tile(record)
                            }
                        }
                        .padding()
                    }
                }
            }
            .navigationTitle("Photos envoyées")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Fermer") { dismiss() }
                }
                ToolbarItem(placement: .primaryAction) {
                    Button(selection.count == pipeline.sentPhotos.count ? "Aucune" : "Tout") {
                        selection = selection.count == pipeline.sentPhotos.count ? [] : Set(pipeline.sentPhotos.map(\.id))
                    }
                    .disabled(pipeline.sentPhotos.isEmpty)
                    .accessibilityLabel(selection.count == pipeline.sentPhotos.count ? "Tout désélectionner" : "Tout sélectionner")
                }
            }
            .safeAreaInset(edge: .bottom) {
                Button {
                    pipeline.resend(selection, tcgdex: tcgdex)
                    Haptics.impact(.medium)
                    selection = []
                    dismiss()
                } label: {
                    Label("Renvoyer à Devin (\(selection.count))", systemImage: "arrow.clockwise")
                        .font(.headline)
                        .frame(maxWidth: .infinity, minHeight: 50)
                }
                .buttonStyle(.borderedProminent)
                .tint(KardsTokens.accent())
                .disabled(selection.isEmpty)
                .padding()
                .background(.ultraThinMaterial)
                .accessibilityLabel("Renvoyer \(selection.count) photo(s) à Devin")
            }
        }
    }

    private func tile(_ record: DevinSentPhoto) -> some View {
        let selected = selection.contains(record.id)
        return Button {
            if selected { selection.remove(record.id) } else { selection.insert(record.id) }
            Haptics.selection()
        } label: {
            VStack(alignment: .leading, spacing: 4) {
                SentPhotoThumbnail(record: record)
                    .frame(height: 140)
                    .frame(maxWidth: .infinity)
                    .clipShape(RoundedRectangle(cornerRadius: 10))
                    .overlay(
                        RoundedRectangle(cornerRadius: 10)
                            .strokeBorder(selected ? KardsTokens.accent() : Color.clear, lineWidth: 3)
                    )
                    .overlay(alignment: .topTrailing) {
                        Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                            .font(.title3)
                            .foregroundStyle(selected ? KardsTokens.accent() : .white)
                            .shadow(radius: 2)
                            .padding(6)
                    }
                Text(record.statusText)
                    .font(.caption.bold())
                    .lineLimit(1)
                    .foregroundStyle(record.status == .failed ? KardsTokens.loss : .primary)
                Text(record.sentAt.formatted(date: .abbreviated, time: .shortened))
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(record.statusText), envoyée le \(record.sentAt.formatted(date: .abbreviated, time: .shortened))")
        .accessibilityAddTraits(selected ? .isSelected : [])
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
            image = await record.loadImage()?.byPreparingThumbnail(ofSize: CGSize(width: 240, height: 320))
        }
    }
}
