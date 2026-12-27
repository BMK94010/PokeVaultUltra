import SwiftUI
import PhotosUI
import CryptoKit

/// SOTA Anti-Dispute Parcel Proof — computes cryptographic SHA-256 hash + timestamp of packing photo/video
struct ParcelProofHashView: View {
    @Environment(\.dismiss) private var dismiss

    @State private var trackingNumber: String = ""
    @State private var buyerHandle: String = ""
    @State private var pickedMedia: PhotosPickerItem?
    @State private var sha256Hex: String?
    @State private var fileSizeKB: Int = 0
    @State private var certifiedAt: Date?
    @State private var copiedFeedback = false

    init(buyer: String = "", tracking: String = "") {
        _buyerHandle = State(initialValue: buyer)
        _trackingNumber = State(initialValue: tracking)
    }

    private var certificateText: String {
        guard let hash = sha256Hex, let dt = certifiedAt else { return "" }
        let df = ISO8601DateFormatter()
        return """
        CERTIFICAT DE PREUVE D'EMBALLAGE — KARDS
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
                Section("Informations Colis") {
                    TextField("Pseudo acheteur Vinted / Cardmarket", text: $buyerHandle)
                    TextField("N° de suivi (Mondial Relay, Shop2Shop…)", text: $trackingNumber)
                }

                Section("Média de preuve (Photo ou Vidéo d'emballage)") {
                    PhotosPicker(selection: $pickedMedia, matching: .any(of: [.images, .videos])) {
                        Label("Sélectionner photo / vidéo & signer SHA-256", systemImage: "lock.shield.fill")
                            .font(KardsFont.cardTitle)
                            .foregroundStyle(KardsTokens.accent())
                    }
                }

                if let hash = sha256Hex {
                    Section("Empreinte Cryptographique Certifiée") {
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
                                copiedFeedback ? "Certificat copié !" : "Copier le certificat anti-litige",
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
            .onChange(of: pickedMedia) { _, item in
                guard let item else { return }
                Task { await computeHash(for: item) }
            }
        }
    }

    private func computeHash(for item: PhotosPickerItem) async {
        guard let data = try? await item.loadTransferable(type: Data.self) else { return }
        let digest = SHA256.hash(data: data)
        sha256Hex = digest.map { String(format: "%02x", $0) }.joined()
        fileSizeKB = max(1, data.count / 1024)
        certifiedAt = Date()
        copiedFeedback = false
        Haptics.notification(.success)
    }
}
