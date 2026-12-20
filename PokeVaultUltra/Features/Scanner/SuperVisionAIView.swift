import SwiftUI
import PhotosUI
import UIKit

// MARK: - Devin Expert IA (4 Sessions Fast : Cartes FR, Cartes KR, Scellé FR, Scellé KR · v7.4.3)

struct SuperVisionAIView: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var devin = DevinCardExpertService.shared

    @State private var devinKeyInput: String = ""
    @State private var extraNote: String = ""
    @State private var pickedPhoto: PhotosPickerItem? = nil
    @State private var selectedImage: UIImage? = nil
    @State private var lastResult: SuperAICardAnalysis? = nil
    @State private var statusBanner: String? = nil
    @State private var isErrorBanner: Bool = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    // 1. Devin 4-Session Selector + Keychain API Key
                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            PVProSectionHeader(
                                "Devin IA · Cartes & Scellé",
                                subtitle: "4 sessions Fast séparées · Cache SHA-256 (0 crédit doublon)"
                            )
                            Spacer()
                            PVProPill(
                                text: devin.hasSavedDevinKey ? "Devin connecté ✓" : "Clé requise",
                                tint: devin.hasSavedDevinKey ? PVTheme.positive : PVTheme.accentGold
                            )
                        }

                        // 4 Specialized Channels (FR / KR / Scellé FR / Scellé KR)
                        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                            ForEach(DevinCardChannel.allCases) { ch in
                                Button {
                                    devin.selectedChannel = ch
                                    Haptics.selection()
                                } label: {
                                    HStack(spacing: 6) {
                                        Image(systemName: ch.icon)
                                            .font(.caption.bold())
                                        Text(ch.rawValue)
                                            .font(.caption.bold())
                                    }
                                    .foregroundStyle(devin.selectedChannel == ch ? .white : PVTheme.textSecondary)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 10)
                                    .background(
                                        devin.selectedChannel == ch ? PVTheme.accentViolet : PVTheme.bgElevated,
                                        in: RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    )
                                }
                                .buttonStyle(.plain)
                            }
                        }

                        Text("Session active (\(devin.selectedChannel.rawValue)) : \(devin.sessionID(for: devin.selectedChannel).prefix(12))… · Réutilisation persistante (-90 % ACU)")
                            .font(.caption2.monospaced())
                            .foregroundStyle(PVTheme.textSecondary)

                        HStack(spacing: 8) {
                            SecureField("Clé API Devin (app.devin.ai/settings/api-keys)", text: $devinKeyInput)
                                .textFieldStyle(.roundedBorder)
                            Button("Sauver") {
                                Task {
                                    await devin.saveDevinAPIKey(devinKeyInput)
                                    devinKeyInput = ""
                                    Haptics.success()
                                    isErrorBanner = false
                                    statusBanner = "Clé API Devin enregistrée dans le Keychain iOS ✓"
                                }
                            }
                            .buttonStyle(.borderedProminent)
                            .disabled(devinKeyInput.trimmingCharacters(in: .whitespaces).isEmpty)
                        }
                    }
                    .pvCardSurface()

                    // 2. Photo Picker + Single Primary Devin Analyze CTA
                    VStack(spacing: 12) {
                        if let img = selectedImage {
                            Image(uiImage: img)
                                .resizable()
                                .scaledToFit()
                                .frame(maxHeight: 240)
                                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                        }

                        PhotosPicker(selection: $pickedPhoto, matching: .images) {
                            Label(
                                selectedImage == nil ? "Choisir une photo (\(devin.selectedChannel.rawValue))" : "Changer la photo",
                                systemImage: "photo.on.rectangle.angled"
                            )
                            .font(.subheadline.bold())
                            .foregroundStyle(KardsTokens.onAccent)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                            .background(PVTheme.accentPrimary, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        }

                        TextField("Note optionnelle pour Devin (ex : verso inclus, prix vendeur…)", text: $extraNote)
                            .textFieldStyle(.roundedBorder)

                        Button {
                            guard let img = selectedImage else {
                                isErrorBanner = true
                                statusBanner = "Sélectionne d'abord une photo ci-dessus."
                                return
                            }
                            Task {
                                do {
                                    let res = try await devin.analyzeWithDevin(
                                        image: img,
                                        channel: devin.selectedChannel,
                                        extraNote: extraNote
                                    )
                                    lastResult = res
                                    isErrorBanner = false
                                    statusBanner = devin.lastCacheHit
                                        ? "Cache local SHA-256 (0 crédit consommé) ✓"
                                        : "Reconnu & gradé par Devin (\(devin.selectedChannel.rawValue)) ✓"
                                    Haptics.success()
                                } catch {
                                    isErrorBanner = true
                                    statusBanner = error.localizedDescription
                                    Haptics.error()
                                }
                            }
                        } label: {
                            HStack {
                                if devin.isRunning { ProgressView().tint(.white) }
                                Text(devin.isRunning
                                     ? devin.progressLabel
                                     : "Reconnaître, Grader & Coter via Devin (\(devin.selectedChannel.rawValue))")
                                    .font(.subheadline.bold())
                            }
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 13)
                            .background(PVTheme.crimsonGoldGradient, in: RoundedRectangle(cornerRadius: 13, style: .continuous))
                        }
                        .disabled(devin.isRunning || selectedImage == nil)
                    }
                    .pvCardSurface()

                    if let status = statusBanner {
                        Text(status)
                            .font(.caption.bold())
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(12)
                            .background(
                                (isErrorBanner ? PVTheme.negative : PVTheme.positive).opacity(0.92),
                                in: RoundedRectangle(cornerRadius: 12, style: .continuous)
                            )
                    }

                    // 3. Devin Result Card
                    if let res = lastResult {
                        VStack(alignment: .leading, spacing: 10) {
                            HStack {
                                Text("\(res.cardName) (\(res.language))")
                                    .font(.headline)
                                Spacer()
                                PVProPill(text: "État \(res.conditionGrade)", tint: PVTheme.positive, showDot: false)
                            }
                            Text("\(res.setName) · \(res.cardNumber) · \(res.rarity)")
                                .font(.caption)
                                .foregroundStyle(PVTheme.textSecondary)

                            HStack(spacing: 10) {
                                PVProKPITile(
                                    label: "Cote Devin Estimée",
                                    value: String(format: "%.2f €", res.estimatedMarketEUR).replacingOccurrences(of: ".", with: ","),
                                    tint: PVTheme.accentGold
                                )
                                PVProKPITile(
                                    label: "Authenticité",
                                    value: String(res.authenticityNote.prefix(18)),
                                    tint: PVTheme.positive
                                )
                            }

                            Text("Centrage : \(res.centeringNote)\nDéfauts : \(res.defectsNote)")
                                .font(.caption)
                                .foregroundStyle(PVTheme.textSecondary)

                            if !res.viralTikTokHook.isEmpty {
                                Text("Hook TikTok : « \(res.viralTikTokHook) »")
                                    .font(.caption.bold())
                                    .foregroundStyle(PVTheme.accentViolet)
                            }

                            Button {
                                UIPasteboard.general.string = "\(res.listingTitleSEO)\nÉtat : \(res.conditionGrade) — \(res.defectsNote)"
                                Haptics.selection()
                                isErrorBanner = false
                                statusBanner = "Titre SEO & diagnostic Devin copiés !"
                            } label: {
                                Label("Copier Fiche SEO & Grading Devin", systemImage: "doc.on.doc")
                                    .font(.caption.bold())
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 9)
                                    .background(PVTheme.bgElevated, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                            }
                        }
                        .pvCardSurface()
                    }
                }
                .padding(16)
            }
            .background(PVProAmbientBackdrop(accent: PVTheme.accentViolet))
            .navigationTitle("Devin IA Expert")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Fermer") { dismiss() }
                }
            }
            .onChange(of: pickedPhoto) { _, item in
                guard let item else { return }
                Task {
                    if let data = try? await item.loadTransferable(type: Data.self),
                       let img = UIImage(data: data) {
                        await MainActor.run { selectedImage = img }
                    }
                }
            }
        }
    }
}
