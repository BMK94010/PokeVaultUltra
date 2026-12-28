import PhotosUI
import SwiftUI

/// Ajout #4 — on-device straightening and light correction, then saved to the KARDS photo gallery.
struct StudioPhotoAIView: View {
    @State private var pickerItem: PhotosPickerItem?
    @State private var sourceData: Data?
    @State private var previewRequest = 0
    @State private var saving = false
    @State private var original: UIImage?
    @State private var processed: UIImage?
    @State private var options = StudioPhotoOptions()
    @State private var isWorking = false
    @State private var statusMessage: String?

    var body: some View {
        KardsScreen("Studio Photo IA") {
            Text("Redressement de la carte, lumière et netteté calculés sur l'iPhone, sans réseau. Les scellés restent en photo simple et plate.")
                .kardsText(.callout)
                .foregroundStyle(KardsTokens.textSecondary)

            PhotosPicker(selection: $pickerItem, matching: .images) {
                Label(original == nil ? "Choisir une photo" : "Changer de photo", systemImage: "photo.on.rectangle")
                    .frame(maxWidth: .infinity, minHeight: 44)
            }
            .buttonStyle(.borderedProminent)
            .tint(KardsTokens.accent())
            .disabled(saving)

            VStack(alignment: .leading, spacing: KardsMetrics.s2) {
                KardsToggleRow(title: "Redresser la carte", isOn: $options.straighten)
                KardsToggleRow(title: "Corriger la lumière", isOn: $options.autoLight)
                KardsToggleRow(title: "Netteté douce", isOn: $options.sharpen)
                KardsToggleRow(title: "Produit scellé (photo plate)", isOn: $options.isSealedProduct)
            }
            .disabled(saving)
            .kardsCard(padding: KardsMetrics.s3)

            if isWorking {
                ProgressView("Traitement…").frame(maxWidth: .infinity)
            }
            if let original {
                HStack(spacing: KardsMetrics.s3) {
                    preview(original, title: "Avant")
                    if let processed {
                        preview(processed, title: "Après")
                    }
                }
            }
            if let statusMessage {
                Text(statusMessage).kardsText(.callout).foregroundStyle(KardsTokens.textSecondary)
            }
            if processed != nil && !isWorking {
                Button {
                    save()
                } label: {
                    Label(saving ? "Enregistrement…" : "Enregistrer dans la galerie KARDS", systemImage: "square.and.arrow.down")
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(.borderedProminent)
                .tint(KardsTokens.gain)
                .disabled(saving)
                .accessibilityLabel(Text("Enregistrer la photo traitée dans la galerie KARDS"))
            }
        }
        .task(id: pickerItem) { await load(pickerItem) }
        .onChange(of: options) { _, _ in
            processed = nil
            statusMessage = nil
            previewRequest &+= 1
        }
        .task(id: previewRequest) {
            guard let original else { return }
            do { try await Task.sleep(for: .milliseconds(120)) } catch { return }
            await run(original)
        }
    }

    private func preview(_ image: UIImage, title: String) -> some View {
        VStack(spacing: KardsMetrics.s1) {
            Image(uiImage: image)
                .resizable()
                .scaledToFit()
                .frame(maxHeight: 260)
                .clipShape(RoundedRectangle(cornerRadius: KardsMetrics.rS, style: .continuous))
                .accessibilityLabel(Text("Photo \(title.lowercased())"))
            Text(title).kardsText(.caption).foregroundStyle(KardsTokens.textSecondary)
        }
        .frame(maxWidth: .infinity)
    }

    @MainActor
    private func load(_ item: PhotosPickerItem?) async {
        guard let item else { return }
        statusMessage = nil
        original = nil
        sourceData = nil
        processed = nil
        previewRequest &+= 1
        isWorking = true
        do {
            guard let data = try await item.loadTransferable(type: Data.self),
                  let image = await ImageCacheManager.importPhoto(data, maxDimension: 900) else {
                throw CocoaError(.fileReadCorruptFile)
            }
            guard !Task.isCancelled else { return }
            sourceData = data
            original = image
            previewRequest &+= 1
        } catch {
            guard !Task.isCancelled else { return }
            isWorking = false
            statusMessage = "Import impossible : \(error.localizedDescription)"
        }
    }

    @MainActor
    private func run(_ source: UIImage) async {
        isWorking = true
        defer { if !Task.isCancelled { isWorking = false } }
        let currentOptions = options
        let start = Date()
        do {
            let result = try await Task.detached(priority: .userInitiated) {
                try OnDeviceCardPhotoProcessor.process(source, options: currentOptions)
            }.value
            guard !Task.isCancelled else { return }
            processed = result
            statusMessage = "Traité en \(Int(Date().timeIntervalSince(start) * 1000)) ms."
        } catch {
            guard !Task.isCancelled else { return }
            statusMessage = error.localizedDescription
        }
    }

    private func save() {
        guard let sourceData, !saving else { return }
        let settings = options
        saving = true
        Task { @MainActor in
            defer { saving = false }
            let processed: UIImage
            do {
                processed = try await Task.detached(priority: .userInitiated) {
                    guard let full = UIImage(data: sourceData) else { throw CocoaError(.fileReadCorruptFile) }
                    return try OnDeviceCardPhotoProcessor.process(full, options: settings)
                }.value
            } catch {
                statusMessage = "Traitement impossible. Réessaie avec une autre photo."
                return
            }
            let saved = await VaultPhotoGalleryStore.shared.addPhoto(processed, note: "Studio Photo IA")
            statusMessage = saved == nil ? "Enregistrement impossible." : "Photo enregistrée. Associe-la à une carte depuis la galerie."
            if saved != nil {
                Haptics.success()
                KardsAnnouncer.announce("Photo enregistrée dans la galerie")
            }
        }
    }
}
