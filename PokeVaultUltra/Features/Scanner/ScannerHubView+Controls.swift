import UIKit
import SwiftUI
import SwiftData
import PhotosUI

extension ScannerHubView {
    var scannerTopBar: some View {
        VStack(alignment: .trailing, spacing: 6) {
        HStack(spacing: 8) {
            Button {
                showSuperAI = true
                Haptics.selection()
            } label: {
                Image(systemName: "sparkles")
                    .scannerControlStyle(active: true)
            }
            .accessibilityLabel("Analyser")

            Button { cameraManager.toggleTorch() } label: {
                Group {
                    if cameraManager.torchLevelStep == 1 {
                        Text("30%").kardsFont(10, weight: .bold)
                    } else {
                        Image(systemName: cameraManager.isTorchOn ? "bolt.fill" : "bolt.slash.fill")
                    }
                }
                .scannerControlStyle(active: cameraManager.isTorchOn)
            }

            Button { cameraManager.toggleZoom() } label: {
                let label = cameraManager.zoomFactor >= 1.9 ? "2×" : (cameraManager.zoomFactor >= 1.4 ? "1.5×" : "1×")
                Text(label)
                    .font(.caption.bold())
                    .scannerControlStyle(active: cameraManager.zoomFactor > 1.1)
            }

            PhotosPicker(selection: $selectedPhotos, maxSelectionCount: 24, matching: .images) {
                Image(systemName: "photo.on.rectangle")
                    .scannerControlStyle(active: false)
            }
            .accessibilityLabel("Choisir une ou plusieurs photos à envoyer à Devin")

            Spacer()

            Button { showRecentScans = true } label: {
                Image(systemName: "clock.arrow.circlepath")
                    .scannerControlStyle(active: !viewModel.recentScans.isEmpty)
            }
            .accessibilityLabel("Historique")

            Button { showScanGuide = true } label: {
                Image(systemName: "info.circle")
                    .scannerControlStyle(active: false)
            }
            .accessibilityLabel("Informations")
        }
            HStack(spacing: 8) {
                devinQueueButton

                if KardsAutoAddLog.shared.sessionCount > 0 {
                    Label("\(KardsAutoAddLog.shared.sessionCount)", systemImage: "bolt.fill")
                        .font(.caption.bold())
                        .lineLimit(1)
                        .fixedSize()
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(KardsTokens.gain.opacity(0.9), in: Capsule())
                        .foregroundStyle(.white)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel("Auto-ajout : \(KardsAutoAddLog.shared.sessionCount) cartes cette session")
                }

                if let store = validationStore, !store.addedHistory.isEmpty {
                    Button {
                        if let removed = store.removeLastAdded() {
                            showToast("Retiré du stock : \(removed.name)")
                        }
                    } label: {
                        Label("Retirer", systemImage: "minus.circle.fill")
                            .font(.caption.bold())
                            .lineLimit(1)
                            .fixedSize()
                            .padding(.horizontal, 12)
                            .frame(minHeight: 44)
                            .background(KardsTokens.loss, in: Capsule())
                            .foregroundStyle(.white)
                    }
                    .buttonStyle(KardsPressStyle())
                    .accessibilityLabel("Retirer du stock la dernière carte ajoutée")
                }

                if viewModel.burstSessionCount > 0 {
                    Button {
                        viewModel.burstSessionCount = 0
                        viewModel.burstSessionValueEUR = 0
                        sessionDuplicatesCount = 0
                        Haptics.selection()
                    } label: {
                        Text("\(viewModel.burstSessionCount) · \(viewModel.burstSessionValueEUR.formattedEUR())\(sessionDuplicatesCount > 0 ? " · ↺\(sessionDuplicatesCount)" : "") ✕")
                            .kardsFont(11, weight: .bold, design: .rounded)
                            .lineLimit(1)
                            .fixedSize()
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(KardsTokens.gain.opacity(0.9))
                            .foregroundStyle(.white)
                            .clipShape(Capsule())
                    }
                    .accessibilityLabel("Réinitialiser le compteur de la rafale")
                }

            }
        }
        .padding(.horizontal)
        .padding(.top, 8)
    }

    var devinQueueButton: some View {
        Button {
            guard DevinCardExpertService.shared.hasSavedDevinKey else {
                showToast("Ajoute ta clé Devin dans Réglages → Connexion Devin")
                return
            }
            guard let cg = viewModel.lastFrameCGImage else {
                showToast("Vise une carte d'abord")
                return
            }
            devinAuto.enqueueToDevin(
                image: UIImage(cgImage: cg),
                ocrHint: viewModel.devinRoutingHint,
                isSealed: viewModel.mode == .sealedEAN,
                tcgdex: container.tcgdexService
            )
            Haptics.impact(.medium)
            showToast("Photo envoyée à Devin (/queue)")
        } label: {
            HStack(spacing: 6) {
                Circle()
                    .fill(devinStateColor)
                    .frame(width: 8, height: 8)
                Label(
                    devinAuto.queuedCount > 0 ? "File Devin · \(devinAuto.queuedCount)" : "File Devin",
                    systemImage: "tray.and.arrow.up.fill"
                )
            }
            .font(.caption.bold())
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, 12)
            .frame(minHeight: 44)
            .background(KardsTokens.accent(), in: Capsule())
            .foregroundStyle(KardsTokens.onAccent)
        }
        .buttonStyle(KardsPressStyle())
        .accessibilityLabel("Envoyer la photo à Devin en file d'attente, puis l'ajouter au stock. Devin : \(devinStateText)")
    }

    /// FR card session state for the scanner indicator (« prête », « en veille », « réveil… »).
    var devinStateText: String {
        if devinService.isRunning { return "réveil ou analyse en cours" }
        return devinService.sessionStates[DevinCardChannel.fr.rawValue] ?? "état inconnu"
    }

    var devinStateColor: Color {
        switch devinStateText {
        case "prête": return KardsTokens.gain
        case "en veille": return KardsTokens.warning
        case "terminée", "erreur": return KardsTokens.loss
        default: return KardsTokens.info
        }
    }

    var scannerToolsRow: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                Button {
                    if let cg = viewModel.lastFrameCGImage {
                        capturedPhotoToAssociate = UIImage(cgImage: cg)
                        Haptics.impact(.medium)
                    } else {
                        showToast("Attends 1 seconde que la caméra affiche une image…")
                    }
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "camera.badge.ellipsis")
                        Text("Photo → Carte")
                    }
                    .kardsFont(11, weight: .bold)
                    .padding(.horizontal, 11)
                    .padding(.vertical, 7)
                    .background(Color(kardsHex: 0xE5C16E), in: Capsule())
                    .foregroundStyle(Color(kardsHex: 0x12100B))
                }

                Button {
                    showSuperAI = true
                    Haptics.selection()
                } label: {
                    HStack(spacing: 4) {
                        if DevinCardExpertService.shared.isRunning {
                            ProgressView().tint(.white).scaleEffect(0.7)
                        } else {
                            Image(systemName: "sparkles")
                        }
                        Text("Devin IA")
                    }
                    .font(.caption2.bold())
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(DevinCardExpertService.shared.hasSavedDevinKey ? KardsTokens.info : KardsTokens.info.opacity(0.75))
                    .foregroundStyle(.white)
                    .clipShape(Capsule())
                }

                Button { showSentPhotos = true } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "photo.stack")
                        Text("Photos envoyées")
                    }
                    .font(.caption2.bold())
                    .padding(.horizontal, 10)
                    .frame(minHeight: 44)
                    .background(KardsTokens.accent().opacity(0.85))
                    .foregroundStyle(KardsTokens.onAccent)
                    .clipShape(Capsule())
                }
                .accessibilityLabel("Voir les photos envoyées à Devin et choisir celles à renvoyer")

                Button { showManualSearch = true } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "magnifyingglass")
                        Text("Base")
                    }
                    .font(.caption2.bold())
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(Color.black.opacity(0.62))
                    .foregroundStyle(.white)
                    .clipShape(Capsule())
                }

                Menu {
                    Button("Auto (Toutes langues)") {
                        viewModel.selectedCatalogLanguage = nil
                        Haptics.selection()
                    }
                    ForEach(CatalogLanguage.allCases) { lang in
                        Button(lang.displayName) {
                            viewModel.selectedCatalogLanguage = lang
                            viewModel.detectedLanguage = lang.cardLanguage
                            Haptics.selection()
                        }
                    }
                } label: {
                    Label(
                        viewModel.selectedCatalogLanguage?.shortBadge ?? "Auto",
                        systemImage: "globe"
                    )
                    .font(.caption2.bold())
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(viewModel.selectedCatalogLanguage == nil ? Color.black.opacity(0.62) : KardsTokens.accent())
                    .foregroundStyle(.white)
                    .clipShape(Capsule())
                }

                Button {
                    showExposureSlider.toggle()
                    Haptics.selection()
                } label: {
                    Label(String(format: "%+.1f EV", cameraManager.exposureBias), systemImage: "sun.max.fill")
                        .font(.caption2.bold())
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(showExposureSlider ? KardsTokens.warning : Color.black.opacity(0.55))
                        .foregroundStyle(showExposureSlider ? .black : .white)
                        .clipShape(Capsule())
                }

                Button {
                    showExpressNumpad.toggle()
                    Haptics.selection()
                } label: {
                    Label("Pavé n°", systemImage: "number.square.fill")
                        .font(.caption2.bold())
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(showExpressNumpad ? KardsTokens.accent() : Color.black.opacity(0.55))
                        .foregroundStyle(.white)
                        .clipShape(Capsule())
                }
            }
            .padding(.horizontal)
        }
    }
}
