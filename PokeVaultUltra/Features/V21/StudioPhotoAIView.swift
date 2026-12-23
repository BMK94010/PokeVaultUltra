import PhotosUI
import SwiftUI

/// Ajout #4 — on-device straightening and light correction, then saved to the KARDS photo gallery.
struct StudioPhotoAIView: View {
    @State private var pickerItem: PhotosPickerItem?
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

            VStack(alignment: .leading, spacing: KardsMetrics.s2) {
                Toggle("Redresser la carte", isOn: $options.straighten)
                Toggle("Corriger la lumière", isOn: $options.autoLight)
                Toggle("Netteté douce", isOn: $options.sharpen)
                Toggle("Produit scellé (photo plate)", isOn: $options.isSealedProduct)
            }
            .kardsText(.callout)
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
            if processed != nil {
                Button {
                    save()
                } label: {
                    Label("Enregistrer dans la galerie KARDS", systemImage: "square.and.arrow.down")
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(.borderedProminent)
                .tint(KardsTokens.gain)
                .accessibilityLabel(Text("Enregistrer la photo traitée dans la galerie KARDS"))
            }
        }
        .onChange(of: pickerItem) { _, newItem in
            Task { await load(newItem) }
        }
        .onChange(of: options) { _, _ in
            Task { await run() }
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
        do {
            guard let data = try await item.loadTransferable(type: Data.self), let image = UIImage(data: data) else {
                statusMessage = "Photo illisible."
                return
            }
            original = image
            processed = nil
            await run()
        } catch {
            statusMessage = "Import impossible : \(error.localizedDescription)"
        }
    }

    @MainActor
    private func run() async {
        guard let source = original else { return }
        isWorking = true
        defer { isWorking = false }
        let currentOptions = options
        let start = Date()
        do {
            let result = try await Task.detached(priority: .userInitiated) {
                try OnDeviceCardPhotoProcessor.process(source, options: currentOptions)
            }.value
            processed = result
            statusMessage = "Traité en \(Int(Date().timeIntervalSince(start) * 1000)) ms."
        } catch {
            statusMessage = error.localizedDescription
        }
    }

    private func save() {
        guard let processed else { return }
        Task { @MainActor in
            let saved = await VaultPhotoGalleryStore.shared.addPhoto(processed, note: "Studio Photo IA")
            statusMessage = saved == nil ? "Enregistrement impossible." : "Photo enregistrée. Associe-la à une carte depuis la galerie."
            if saved != nil {
                Haptics.success()
                KardsAnnouncer.announce("Photo enregistrée dans la galerie")
            }
        }
    }
}
