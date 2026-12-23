import SwiftUI
import PhotosUI
import UIKit

// MARK: - Devin Expert IA (4 Sessions Fast : Cartes FR, Cartes KR, Scellé FR, Scellé KR · v7.4.3)

struct SuperVisionAIView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Environment(AppContainer.self) private var container: AppContainer?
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
                            KardsSection(
                                "Devin IA · Cartes & Scellé",
                                subtitle: "4 sessions Fast séparées · Cache SHA-256 (0 crédit doublon)"
                            )
                            Spacer()
                            KardsPill(
                                text: devin.hasSavedDevinKey ? "Devin connecté ✓" : "Clé requise",
                                tint: devin.hasSavedDevinKey ? KardsTokens.gain : KardsTokens.warning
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
                                            .font(.footnote.bold())
                                        Text(ch.rawValue)
                                            .font(.footnote.bold())
                                    }
                                    .foregroundStyle(devin.selectedChannel == ch ? KardsTokens.onAccent : KardsTokens.textSecondary)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 10)
                                    .background(
                                        devin.selectedChannel == ch ? KardsTokens.info : KardsTokens.surfaceElevated,
                                        in: RoundedRectangle(cornerRadius: KardsMetrics.rS, style: .continuous)
                                    )
                                }
                                .buttonStyle(.plain)
                            }
                        }

                        Text("Session active (\(devin.selectedChannel.rawValue)) : \(devin.sessionID(for: devin.selectedChannel).prefix(12))… · Réutilisation persistante (-90 % ACU)")
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(KardsTokens.textSecondary)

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
                            .buttonStyle(KardsProminentStyle())
                            .disabled(devinKeyInput.trimmingCharacters(in: .whitespaces).isEmpty)
                        }
                    }
                    .kardsCard()

                    // 2. Photo Picker + Single Primary Devin Analyze CTA
                    VStack(spacing: 12) {
                        if let img = selectedImage {
                            Image(uiImage: img)
                                .resizable()
                                .scaledToFit()
                                .frame(maxHeight: 240)
                                .clipShape(RoundedRectangle(cornerRadius: KardsMetrics.rM, style: .continuous))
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
                            .background(KardsTokens.accent(), in: RoundedRectangle(cornerRadius: KardsMetrics.rS, style: .continuous))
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
                                    if DevinStockAutoAdder.isEnabled,
                                       let added = DevinStockAutoAdder.add(
                                           res,
                                           imageURL: res.cardImageURL,
                                           modelContext: modelContext,
                                           isPersonal: container?.activeWorkspace == .perso
                                       ) {
                                        statusBanner = "\(added.item.name) ajouté au stock (\(added.item.quantity)) ✓"
                                    }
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
                            .foregroundStyle(KardsTokens.onAccent)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 13)
                            .background(KardsTokens.accent(), in: RoundedRectangle(cornerRadius: KardsMetrics.rS, style: .continuous))
                        }
                        .disabled(devin.isRunning || selectedImage == nil)
                    }
                    .kardsCard()

                    if let status = statusBanner {
                        Text(status)
                            .font(.footnote.bold())
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(12)
                            .background(
                                (isErrorBanner ? KardsTokens.loss : KardsTokens.gain).opacity(0.92),
                                in: RoundedRectangle(cornerRadius: KardsMetrics.rS, style: .continuous)
                            )
                    }

                    // 3. Devin Result Card
                    if let res = lastResult {
                        VStack(alignment: .leading, spacing: 10) {
                            HStack {
                                Text("\(res.cardName) (\(res.language))")
                                    .font(.headline)
                                Spacer()
                                KardsPill(text: "État \(res.conditionGrade)", tint: KardsTokens.gain, showDot: false)
                            }
                            Text("\(res.setName) · \(res.cardNumber) · \(res.rarity)")
                                .font(.footnote)
                                .foregroundStyle(KardsTokens.textSecondary)

                            HStack(spacing: 10) {
                                KardsStatTile(
                                    label: "Cote Devin Estimée",
                                    value: String(format: "%.2f €", res.estimatedMarketEUR).replacingOccurrences(of: ".", with: ","),
                                    tint: KardsTokens.warning
                                )
                                KardsStatTile(
                                    label: "Authenticité",
                                    value: String(res.authenticityNote.prefix(18)),
                                    tint: KardsTokens.gain
                                )
                            }

                            Text("Centrage : \(res.centeringNote)\nDéfauts : \(res.defectsNote)")
                                .font(.footnote)
                                .foregroundStyle(KardsTokens.textSecondary)

                            if !res.viralTikTokHook.isEmpty {
                                Text("Hook TikTok : « \(res.viralTikTokHook) »")
                                    .font(.footnote.bold())
                                    .foregroundStyle(KardsTokens.info)
                            }

                            Button {
                                UIPasteboard.general.string = "\(res.listingTitleSEO)\nÉtat : \(res.conditionGrade) — \(res.defectsNote)"
                                Haptics.selection()
                                isErrorBanner = false
                                statusBanner = "Titre SEO & diagnostic Devin copiés !"
                            } label: {
                                Label("Copier Fiche SEO & Grading Devin", systemImage: "doc.on.doc")
                                    .font(.footnote.bold())
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 9)
                                    .background(KardsTokens.surfaceElevated, in: RoundedRectangle(cornerRadius: KardsMetrics.rS, style: .continuous))
                            }
                        }
                        .kardsCard()
                    }
                }
                .padding(16)
            }
            .background(KardsBackdrop(accent: KardsTokens.info))
            .navigationTitle("Analyse par Devin")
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
