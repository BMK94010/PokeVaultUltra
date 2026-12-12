import SwiftUI
import PhotosUI

struct StudioPhotoView: View {
    @Environment(\.dismiss) private var dismiss

    @State private var pickerItem: PhotosPickerItem?
    @State private var sourceImage: UIImage?
    @State private var aspect: PhotoStudioAspect = .portrait45
    @State private var watermark: String = "PokéVault"
    @State private var statusMessage: String?

    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                if let sourceImage {
                    let preview = PhotoStudioService.process(
                        image: sourceImage,
                        aspect: aspect,
                        watermarkText: watermark.isEmpty ? nil : watermark
                    )
                    Image(uiImage: preview)
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .frame(maxHeight: 320)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                } else {
                    EmptyStateView(
                        title: "Studio Photo Vinted",
                        message: "Recadrez vos photos en 1:1 ou 4:5 avec filigrane optionnel.",
                        systemImage: "photo.artframe"
                    )
                }

                VStack(spacing: 12) {
                    Picker("Format", selection: $aspect) {
                        ForEach(PhotoStudioAspect.allCases) { a in Text(a.rawValue).tag(a) }
                    }
                    .pickerStyle(.segmented)

                    TextField("Filigrane (optionnel)", text: $watermark)
                        .textFieldStyle(.roundedBorder)

                    HStack(spacing: 10) {
                        PhotosPicker(selection: $pickerItem, matching: .images) {
                            Label("Choisir photo", systemImage: "photo")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)

                        Button {
                            guard let sourceImage else { return }
                            let processed = PhotoStudioService.process(
                                image: sourceImage,
                                aspect: aspect,
                                watermarkText: watermark.isEmpty ? nil : watermark
                            )
                            Task {
                                do {
                                    try await PhotoStudioService.saveToVintedAlbum(processed)
                                    statusMessage = "Photo enregistrée dans l'album Photos."
                                    Haptics.notification(.success)
                                } catch {
                                    statusMessage = error.localizedDescription
                                }
                            }
                        } label: {
                            Label("Exporter", systemImage: "square.and.arrow.down")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(.teal)
                        .disabled(sourceImage == nil)
                    }

                    if let statusMessage {
                        Text(statusMessage)
                            .font(PVTypography.caption)
                            .foregroundStyle(PVTheme.positive)
                    }
                }
                .pvCardSurface()
            }
            .padding()
            .background(PVTheme.bgPrimary)
            .navigationTitle("Studio Photo Vinted")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Fermer") { dismiss() } }
            }
            .onChange(of: pickerItem) { _, item in
                Task {
                    if let data = try? await item?.loadTransferable(type: Data.self) {
                        sourceImage = UIImage(data: data)
                    }
                }
            }
        }
    }
}
