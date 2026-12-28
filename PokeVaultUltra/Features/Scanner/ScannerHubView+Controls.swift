import UIKit
import SwiftUI
import SwiftData
import PhotosUI

extension ScannerHubView {
    var scannerTopBar: some View {
        VStack(alignment: .trailing, spacing: 6) {
        HStack(spacing: 8) {
            Button { cameraManager.toggleTorch() } label: {
                Group {
                    if cameraManager.torchLevelStep == 1 {
                        Text("30 %").font(.caption.bold())
                    } else {
                        Image(systemName: cameraManager.isTorchOn ? "bolt.fill" : "bolt.slash.fill")
                    }
                }
                .scannerControlStyle(active: cameraManager.isTorchOn)
            }

            .accessibilityLabel("Lampe torche")
            .accessibilityValue(cameraManager.isTorchOn ? "Allumée" : "Éteinte")

            Button { cameraManager.toggleZoom() } label: {
                let label = cameraManager.zoomFactor >= 1.9 ? "2×" : (cameraManager.zoomFactor >= 1.4 ? "1,5×" : "1×")
                Text(label)
                    .font(.caption.bold())
                    .scannerControlStyle(active: cameraManager.zoomFactor > 1.1)
            }

            .accessibilityLabel("Changer le zoom")
            .accessibilityValue(String(format: "%.1f fois", locale: Locale(identifier: "fr_FR"), cameraManager.zoomFactor))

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
            .accessibilityLabel("Historique du scan")
            Menu {
                Button { showScanGuide = true } label: { Label("Guide du scan", systemImage: "info.circle") }
                Button { container.showQuickCommand = true } label: { Label("Rechercher partout", systemImage: "magnifyingglass") }
                Button { showSentPhotos = true } label: { Label("Photos envoyées à Devin", systemImage: "photo.stack") }
                Button { showExposureSlider.toggle() } label: { Label("Exposition", systemImage: "sun.max.fill") }
                Button { showExpressNumpad.toggle() } label: { Label("Saisir un numéro", systemImage: "number.square") }
            } label: {
                Image(systemName: "ellipsis").scannerControlStyle(active: showExposureSlider || showExpressNumpad)
            }
            .accessibilityLabel("Guide, recherche et outils du scan")
        }
        .kardsFlat()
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
                        .kardsFlat()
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
                    .kardsFlat()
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
                    .kardsFlat()
                }

            }
            .kardsFlat()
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
                    showSuperAI = true
                    Haptics.selection()
                } label: {
                    toolChip("Analyser", icon: "sparkles", busy: DevinCardExpertService.shared.isRunning)
                }
                .accessibilityLabel("Analyser avec Devin")

                Button {
                    if let cg = viewModel.lastFrameCGImage {
                        capturedPhotoToAssociate = UIImage(cgImage: cg)
                        Haptics.impact(.medium)
                    } else {
                        showToast("Attends une seconde que la caméra affiche une image.")
                    }
                } label: {
                    toolChip("Associer", icon: "camera.badge.ellipsis")
                }
                .accessibilityLabel("Associer la photo à une carte du stock")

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

            }
            .padding(.horizontal, KardsMetrics.s4)
        }
        .kardsFlat()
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
        .kardsFlat()
    }
}
