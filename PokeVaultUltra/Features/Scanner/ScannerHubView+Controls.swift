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

            Button {
                container.showQuickCommand = true
                Haptics.selection()
            } label: {
                Image(systemName: "magnifyingglass")
                    .scannerControlStyle(active: false)
            }
            .accessibilityLabel("Rechercher partout")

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

    /// « File Devin »: queues the current frame for the next Devin batch (triggered by the dock centre button).
    func sendFrameToDevinQueue() {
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
        showToast("Photo ajoutée à la File Devin")
    }

    var scannerToolsRow: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: KardsMetrics.s2) {
                Button {
                    if let cg = viewModel.lastFrameCGImage {
                        capturedPhotoToAssociate = UIImage(cgImage: cg)
                        Haptics.impact(.medium)
                    } else {
                        showToast("Attends une seconde que la caméra affiche une image.")
                    }
                } label: {
                    toolChip("Photo → Carte", icon: "camera.badge.ellipsis")
                }
                .accessibilityLabel("Associer la photo à une carte du stock")

                Button {
                    showSuperAI = true
                    Haptics.selection()
                } label: {
                    toolChip("Devin IA", icon: "sparkles", busy: DevinCardExpertService.shared.isRunning)
                }
                .accessibilityLabel("Analyser avec Devin")

                Button { showSentPhotos = true } label: {
                    toolChip("Photos envoyées", icon: "photo.stack")
                }
                .accessibilityLabel("Voir les photos envoyées à Devin et choisir celles à renvoyer")

                Button { showManualSearch = true } label: {
                    toolChip("Base", icon: "magnifyingglass")
                }
                .accessibilityLabel("Chercher dans la base de cartes")

                Menu {
                    Button("Auto (toutes langues)") {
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
                    toolChip(viewModel.selectedCatalogLanguage?.shortBadge ?? "Auto", icon: "globe",
                             active: viewModel.selectedCatalogLanguage != nil)
                }
                .accessibilityLabel("Langue du catalogue")

                Button {
                    showExposureSlider.toggle()
                    Haptics.selection()
                } label: {
                    toolChip(String(format: "%+.1f EV", cameraManager.exposureBias), icon: "sun.max.fill",
                             active: showExposureSlider)
                }
                .accessibilityLabel("Exposition")

                Button {
                    showExpressNumpad.toggle()
                    Haptics.selection()
                } label: {
                    toolChip("Pavé n°", icon: "number.square.fill", active: showExpressNumpad)
                }
                .accessibilityLabel("Saisir le numéro de carte")
            }
            .padding(.horizontal, KardsMetrics.s4)
        }
    }

    private func toolChip(_ title: String, icon: String, active: Bool = false, busy: Bool = false) -> some View {
        HStack(spacing: KardsMetrics.s1) {
            if busy {
                ProgressView().controlSize(.mini).tint(.white)
            } else {
                Image(systemName: icon)
            }
            Text(title).lineLimit(1)
        }
        .kardsText(.caption)
        .fontWeight(.semibold)
        .padding(.horizontal, KardsMetrics.s3)
        .frame(minHeight: 44)
        .foregroundStyle(active ? KardsTokens.onAccent : .white)
        .background(active ? AnyShapeStyle(KardsTokens.accent()) : AnyShapeStyle(.ultraThinMaterial), in: Capsule())
        .overlay(Capsule().strokeBorder(.white.opacity(active ? 0 : 0.14), lineWidth: 0.75))
        .contentShape(Capsule())
    }
}
