import SwiftUI
import PhotosUI
import UIKit

// MARK: - Super IA Vision Multimodale UI (Gemini 2.5 Flash Gratuit / GPT-4o / OpenRouter · v7.3)

struct SuperVisionAIView: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var ai = SuperVisionAIService.shared
    @ObservedObject private var devin = DevinCardExpertService.shared

    @State private var apiKeyInput: String = ""
    @State private var devinKeyInput: String = ""
    @State private var pickedPhoto: PhotosPickerItem? = nil
    @State private var selectedImage: UIImage? = nil
    @State private var statusBanner: String? = nil

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    // Devin Multi-Session Card Expert (FR / KR / JP / Scellé · Credit-Optimized)
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            PVProSectionHeader("Devin Expert (Cartes & Scellé FR / KR)", subtitle: "4 sessions Fast séparées · Cache SHA-256 (0 crédit si doublon)")
                            Spacer()
                            PVProPill(text: devin.hasSavedDevinKey ? "Devin actif ✓" : "Clé Devin", tint: devin.hasSavedDevinKey ? PVTheme.positive : PVTheme.accentGold)
                        }

                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                ForEach(DevinCardChannel.allCases) { ch in
                                    Button {
                                        devin.selectedChannel = ch
                                        Haptics.selection()
                                    } label: {
                                        Label(ch.rawValue, systemImage: ch.icon)
                                            .font(.caption.bold())
                                            .foregroundStyle(devin.selectedChannel == ch ? .white : PVTheme.textSecondary)
                                            .padding(.horizontal, 11)
                                            .padding(.vertical, 8)
                                            .background(devin.selectedChannel == ch ? PVTheme.accentViolet : PVTheme.bgElevated, in: Capsule())
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }

                        Text("Session dédiée active (\(devin.selectedChannel.rawValue)) : \(devin.sessionID(for: devin.selectedChannel).prefix(12))… · Réutilisation persistante (-90 % ACU)")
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
                                    statusBanner = "Clé Devin enregistrée dans le Keychain ✓"
                                }
                            }
                            .buttonStyle(.borderedProminent)
                            .disabled(devinKeyInput.trimmingCharacters(in: .whitespaces).isEmpty)
                        }

                        if let img = selectedImage {
                            Button {
                                Task {
                                    do {
                                        let res = try await devin.analyzeWithDevin(image: img, channel: devin.selectedChannel)
                                        ai.lastResult = res
                                        Haptics.success()
                                        statusBanner = devin.lastCacheHit
                                            ? "Cache local (0 crédit consommé) ✓"
                                            : "Reconnu & gradé par Devin (\(devin.selectedChannel.rawValue)) ✓"
                                    } catch {
                                        statusBanner = error.localizedDescription
                                        Haptics.error()
                                    }
                                }
                            } label: {
                                HStack {
                                    if devin.isRunning { ProgressView().tint(.white) }
                                    Text(devin.isRunning ? devin.progressLabel : "Reconnaître & Grader via Devin (\(devin.selectedChannel.rawValue))")
                                        .font(.subheadline.bold())
                                }
                                .foregroundStyle(.white)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 12)
                                .background(PVTheme.accentViolet, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                            }
                            .disabled(devin.isRunning)
                        }
                    }
                    .pvCardSurface()

                    // Provider & Keychain Card
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            PVProSectionHeader("Moteur IA Multimodal", subtitle: "Clé chiffrée dans le Keychain iOS")
                            Spacer()
                            PVProPill(text: ai.hasSavedKey ? "Clé active ✓" : "À configurer", tint: ai.hasSavedKey ? PVTheme.positive : PVTheme.warning)
                        }

                        Picker("Fournisseur IA", selection: Binding(
                            get: { ai.provider },
                            set: { ai.setProvider($0) }
                        )) {
                            ForEach(SuperAIProvider.allCases) { p in
                                Text(p.rawValue).tag(p)
                            }
                        }
                        .pickerStyle(.menu)

                        Text("Recommandé 0 € : crée une clé gratuite en 10 s sur aistudio.google.com/apikey (Gemini 2.5 Flash) et colle-la ici.")
                            .font(.caption2)
                            .foregroundStyle(PVTheme.textSecondary)

                        HStack(spacing: 8) {
                            SecureField("Colle ta clé API (AIza… / sk-…)", text: $apiKeyInput)
                                .textFieldStyle(.roundedBorder)
                            Button("Sauver") {
                                Task {
                                    await ai.saveAPIKey(apiKeyInput)
                                    apiKeyInput = ""
                                    Haptics.success()
                                    statusBanner = "Clé IA enregistrée dans le Keychain ✓"
                                }
                            }
                            .buttonStyle(.borderedProminent)
                            .disabled(apiKeyInput.trimmingCharacters(in: .whitespaces).isEmpty)
                        }
                    }
                    .pvCardSurface()

                    // Photo Picker & Analyze Button
                    VStack(spacing: 12) {
                        if let img = selectedImage {
                            Image(uiImage: img)
                                .resizable()
                                .scaledToFit()
                                .frame(maxHeight: 240)
                                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                        }

                        PhotosPicker(selection: $pickedPhoto, matching: .images) {
                            Label(selectedImage == nil ? "Choisir une photo de carte (FR/EN/JP/KR)" : "Changer la photo", systemImage: "photo.on.rectangle.angled")
                                .font(.subheadline.bold())
                                .foregroundStyle(.white)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 12)
                                .background(PVTheme.accentPrimary, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        }

                        if let img = selectedImage {
                            Button {
                                Task {
                                    do {
                                        _ = try await ai.analyzeCard(image: img)
                                        Haptics.success()
                                    } catch {
                                        statusBanner = error.localizedDescription
                                        Haptics.error()
                                    }
                                }
                            } label: {
                                HStack {
                                    if ai.isAnalyzing { ProgressView().tint(.white) }
                                    Text(ai.isAnalyzing ? "Analyse IA Vision en cours…" : "Analyser Carte + Grading + Cote (IA)")
                                        .font(.subheadline.bold())
                                }
                                .foregroundStyle(.white)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 13)
                                .background(PVTheme.crimsonGoldGradient, in: RoundedRectangle(cornerRadius: 13, style: .continuous))
                            }
                            .disabled(ai.isAnalyzing)
                        }
                    }
                    .pvCardSurface()

                    if let status = statusBanner {
                        Text(status)
                            .font(.caption.bold())
                            .foregroundStyle(PVTheme.accentGold)
                    }

                    // Analysis Result Card
                    if let res = ai.lastResult {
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
                                    label: "Cote IA Estimée",
                                    value: String(format: "%.2f €", res.estimatedMarketEUR).replacingOccurrences(of: ".", with: ","),
                                    tint: PVTheme.accentGold
                                )
                                PVProKPITile(label: "Authenticité", value: res.authenticityNote.prefix(16).description, tint: PVTheme.positive)
                            }

                            Text("Centrage : \(res.centeringNote)\nDéfauts : \(res.defectsNote)")
                                .font(.caption)
                                .foregroundStyle(PVTheme.textSecondary)

                            Text("Hook TikTok : « \(res.viralTikTokHook) »")
                                .font(.caption.bold())
                                .foregroundStyle(PVTheme.accentViolet)

                            Button {
                                UIPasteboard.general.string = "\(res.listingTitleSEO)\nÉtat : \(res.conditionGrade) — \(res.defectsNote)"
                                Haptics.selection()
                                statusBanner = "Titre SEO & diagnostic copiés !"
                            } label: {
                                Label("Copier Fiche SEO & Grading", systemImage: "doc.on.doc")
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
            .navigationTitle("Super IA Vision")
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
