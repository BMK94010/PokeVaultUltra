import SwiftUI
import PhotosUI
import CryptoKit
import UniformTypeIdentifiers

struct ParcelMediaDigest: Transferable, Sendable {
    let hex: String
    let bytes: Int

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(importedContentType: .movie) { try await read($0.file) }
        FileRepresentation(importedContentType: .image) { try await read($0.file) }
    }

    nonisolated static func read(_ url: URL) async throws -> Self {
        let file = try FileHandle(forReadingFrom: url)
        defer { file.closeFile() }
        var hash = SHA256()
        var size = 0
        while let chunk = try file.read(upToCount: 1_048_576), !chunk.isEmpty {
            try Task.checkCancellation()
            hash.update(data: chunk)
            size += chunk.count
        }
        guard size > 0 else { throw CocoaError(.fileReadCorruptFile) }
        return Self(hex: hash.finalize().map { String(format: "%02x", $0) }.joined(), bytes: size)
    }
}

struct ParcelProofHashView: View {
    @Environment(\.dismiss) private var dismiss

    @State private var trackingNumber: String = ""
    @State private var buyerHandle: String = ""
    @State private var pickedMedia: PhotosPickerItem?
    @State private var sha256Hex: String?
    @State private var fileSizeKB: Int = 0
    @State private var certifiedAt: Date?
    @State private var copiedFeedback = false
    @State private var isReading = false
    @State private var readError = false

    init(buyer: String = "", tracking: String = "") {
        _buyerHandle = State(initialValue: buyer)
        _trackingNumber = State(initialValue: tracking)
    }

    private var certificateText: String {
        guard let hash = sha256Hex, let dt = certifiedAt else { return "" }
        let df = ISO8601DateFormatter()
        return """
        EMPREINTE DU MÉDIA D’EMBALLAGE — KARDS
        Date (UTC) : \(df.string(from: dt))
        Acheteur : \(buyerHandle.isEmpty ? "Non précisé" : buyerHandle)
        N° Suivi : \(trackingNumber.isEmpty ? "Non précisé" : trackingNumber)
        Taille média : \(fileSizeKB) Ko
        Empreinte SHA-256 : \(hash)
        """
    }

    var body: some View {
        NavigationStack {
            Form {
                Group {
                Section("Colis") {
                    TextField("Pseudo de l’acheteur", text: $buyerHandle)
                    TextField("Numéro de suivi", text: $trackingNumber)
                }

                Section("Photo ou vidéo de l’emballage") {
                    PhotosPicker(selection: $pickedMedia, matching: .any(of: [.images, .videos])) {
                        Label("Choisir une photo ou une vidéo", systemImage: "photo.on.rectangle")
                            .font(KardsFont.cardTitle)
                            .foregroundStyle(KardsTokens.accent())
                    }
                    if isReading { ProgressView("Calcul de l’empreinte…") }
                    if readError { Text("Lecture impossible. Choisis à nouveau le fichier.") }
                    Text("Garde le fichier original. L’empreinte permet de vérifier qu’il n’a pas changé, sans certifier la date de prise de vue.")
                        .font(KardsFont.caption)
                        .foregroundStyle(KardsTokens.textSecondary)
                }

                if let hash = sha256Hex {
                    Section("Empreinte du fichier") {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("SHA-256 (\(fileSizeKB) Ko)")
                                .font(KardsFont.caption)
                                .foregroundStyle(KardsTokens.gain)
                            Text(hash)
                                .font(.system(.caption2))
                                .foregroundStyle(KardsTokens.text)
                                .textSelection(.enabled)
                        }
                        Button {
                            UIPasteboard.general.string = certificateText
                            copiedFeedback = true
                            Haptics.notification(.success)
                        } label: {
                            Label(
                                copiedFeedback ? "Récapitulatif copié" : "Copier le récapitulatif",
                                systemImage: copiedFeedback ? "checkmark.circle.fill" : "doc.on.doc"
                            )
                        }
                    }
                }
            }
                .listRowBackground(KardsListRowBackground())
            }
            .kardsListStyle()
            .navigationTitle("Preuve de colis")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Fermer") { dismiss() }
                }
            }
            .onChange(of: buyerHandle) { copiedFeedback = false }
            .onChange(of: trackingNumber) { copiedFeedback = false }
            .task(id: pickedMedia) {
                guard let pickedMedia else { return }
                await computeHash(for: pickedMedia)
            }
        }
    }

    private func computeHash(for item: PhotosPickerItem) async {
        isReading = true
        readError = false
        sha256Hex = nil
        copiedFeedback = false
        defer {
            if !Task.isCancelled {
                isReading = false
                pickedMedia = nil
            }
        }
        do {
            guard let digest = try await item.loadTransferable(type: ParcelMediaDigest.self) else {
                throw CocoaError(.fileReadCorruptFile)
            }
            try Task.checkCancellation()
            sha256Hex = digest.hex
            fileSizeKB = max(1, digest.bytes / 1024)
            certifiedAt = Date()
            Haptics.notification(.success)
        } catch {
            if !Task.isCancelled { readError = true }
        }
    }
}
