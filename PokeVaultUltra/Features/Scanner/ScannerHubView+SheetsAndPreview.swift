import SwiftUI
import AVFoundation
import AVKit

extension ScannerHubView {
    var aiPreGradingSheet: some View {
        NavigationStack {
            List {
                Group {
                    if let report = aiPreGradingReport {
                        Section("Verdict Gradation IA (On-Device 0 €)") {
                            HStack {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text("\(report.estimatedPSA) · \(report.estimatedPCA)")
                                        .font(KardsFont.sectionTitle)
                                        .foregroundStyle(report.isGradingRecommended ? KardsTokens.gain : KardsTokens.warning)
                                    Text(report.verdict)
                                        .font(KardsFont.caption)
                                        .foregroundStyle(KardsTokens.textSecondary)
                                }
                                Spacer()
                                Text(String(format: "%.1f/10", report.overallScore))
                                    .font(.title2.bold().monospacedDigit())
                                    .foregroundStyle(KardsTokens.accent())
                            }
                        }

                        Section("Sous-notes 4 critères") {
                            LabeledContent("Centrage (G/D · H/B)") {
                                Text("\(report.leftRightRatio) · \(report.topBottomRatio) (\(String(format: "%.1f", report.centeringScore)))")
                                    .monospacedDigit()
                            }
                            LabeledContent("Coins (Whitening)") {
                                Text(String(format: "%.1f / 10", report.cornersScore)).monospacedDigit()
                            }
                            LabeledContent("Bords (Blanchiment \(String(format: "%.1f", report.whiteningPercent))%)") {
                                Text(String(format: "%.1f / 10", report.edgesScore)).monospacedDigit()
                            }
                            LabeledContent("Surface (Rayures / Print lines)") {
                                Text(String(format: "%.1f / 10", report.surfaceScore)).monospacedDigit()
                            }
                        }
                    }
                }
                .listRowBackground(KardsTokens.surface)
            }
            .kardsListStyle()
            .navigationTitle("Pré-grading")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Fermer") { showAIPreGrading = false }
                }
            }
        }
    }

    var aiVisionSetupSheet: some View {
        NavigationStack {
            Form {
                Group {
                    Section("Fournisseur IA Vision") {
                        Picker("Modèle", selection: $aiProvider) {
                            ForEach(AIVisionProvider.allCases) { p in
                                Text(p.label).tag(p)
                            }
                        }
                        .onChange(of: aiProvider) { _, newValue in
                            AIScannerVisionService.selectedProvider = newValue
                        }
                    }

                    Section("Session Devin dédiée (0 €)") {
                        if aiProvider == .devinSession {
                            Text("Le scan IA utilise tes sessions Devin dédiées configurées dans Réglages → Connexion Devin.")
                                .font(.caption2)
                                .foregroundStyle(KardsTokens.textSecondary)
                        } else {
                            SecureField("Colle ta clé OpenAI (sk-...)", text: $aiKeyInput)
                                .autocorrectionDisabled()
                                .textInputAutocapitalization(.never)
                        }
                    }

                    Section {
                        Button("Enregistrer & Activer Boost IA") {
                            Task {
                                AIScannerVisionService.selectedProvider = aiProvider
                                await AIScannerVisionService.shared.saveAPIKey(aiKeyInput)
                                showAISetupSheet = false
                                showToast("Boost IA \(aiProvider.shortLabel) activé")
                            }
                        }
                        .disabled(aiProvider != .devinSession && aiKeyInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                        if AIScannerVisionService.hasAPIKey {
                            Button("Supprimer la clé enregistrée", role: .destructive) {
                                Task {
                                    await AIScannerVisionService.shared.saveAPIKey("")
                                    aiKeyInput = ""
                                    showAISetupSheet = false
                                    showToast("Clé IA supprimée")
                                }
                            }
                        }
                    }
                }
                .listRowBackground(KardsTokens.surface)
            }
            .kardsListStyle()
            .navigationTitle("Analyse renforcée")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Fermer") { showAISetupSheet = false }
                }
            }
        }
    }

    func showToast(_ message: String) {
        KardsMotion.animate(KardsMotion.snappy) {
            feedbackToast = message
        }
        Task {
            try? await Task.sleep(for: .seconds(2.2))
            if feedbackToast == message {
                KardsMotion.animate(KardsMotion.snappy) { feedbackToast = nil }
            }
        }
    }
}

extension View {
    func scannerControlStyle(active: Bool) -> some View {
        self
            .foregroundStyle(active ? .black : .white)
            .frame(width: 38, height: 38)
            .background(active ? KardsTokens.warning : Color.black.opacity(0.55))
            .clipShape(Circle())
    }
}

struct CameraPreviewRepresentable: UIViewRepresentable {
    let session: AVCaptureSession
    var onHardwareCapture: () -> Void

    func makeUIView(context: Context) -> PreviewUIView {
        let view = PreviewUIView()
        view.previewLayer.session = session
        view.previewLayer.videoGravity = .resizeAspectFill
        if #available(iOS 17.2, *) {
            let interaction = AVCaptureEventInteraction { event in
                if event.phase == .ended {
                    onHardwareCapture()
                }
            }
            view.addInteraction(interaction)
        }
        return view
    }

    func updateUIView(_ uiView: PreviewUIView, context: Context) {}

    final class PreviewUIView: UIView {
        override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
        var previewLayer: AVCaptureVideoPreviewLayer {
            (layer as? AVCaptureVideoPreviewLayer) ?? AVCaptureVideoPreviewLayer()
        }
    }
}
