import SwiftUI
import UIKit

// MARK: - Compact Inline Devin Inspector Sheet (45% Detent · Auto-Routed FR/KR/Scellé · Idea #9 · v8.0)

struct DevinInlineInspectorSheet: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var devin = DevinCardExpertService.shared

    let capturedImage: UIImage?
    let initialHintText: String
    let isSealedProduct: Bool
    var onApplyResult: ((SuperAICardAnalysis) -> Void)? = nil

    @State private var selectedChannel: DevinCardChannel = .fr
    @State private var result: SuperAICardAnalysis? = nil
    @State private var statusMessage: String? = nil
    @State private var isError: Bool = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        PVProPill(text: "Auto-routé : \(selectedChannel.rawValue)", tint: PVTheme.accentViolet)
                        Spacer()
                        if devin.lastCacheHit {
                            PVProPill(text: "Cache 0 ACU ✓", tint: PVTheme.positive, showDot: false)
                        }
                    }

                    // Manual override pills (4 Fast sessions)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            ForEach(DevinCardChannel.allCases) { ch in
                                Button {
                                    selectedChannel = ch
                                    Haptics.selection()
                                } label: {
                                    Text(ch.rawValue)
                                        .font(.caption2.bold())
                                        .foregroundStyle(selectedChannel == ch ? .white : PVTheme.textSecondary)
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 6)
                                        .background(selectedChannel == ch ? PVTheme.accentViolet : PVLiquidTokens.bgLayer2, in: Capsule())
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }

                    if let img = capturedImage {
                        HStack(spacing: 12) {
                            Image(uiImage: img)
                                .resizable()
                                .scaledToFill()
                                .frame(width: 64, height: 88)
                                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                            VStack(alignment: .leading, spacing: 6) {
                                Text("Frame prête (compression 768px)")
                                    .font(.caption.bold())
                                Button {
                                    runDevin(image: img)
                                } label: {
                                    HStack {
                                        if devin.isRunning { ProgressView().tint(.white).scaleEffect(0.8) }
                                        Text(devin.isRunning ? devin.progressLabel : "Analyser via Devin Fast")
                                            .font(.caption.bold())
                                    }
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 9)
                                    .background(PVTheme.crimsonGoldGradient, in: Capsule())
                                }
                                .disabled(devin.isRunning)
                            }
                        }
                        .pvLiquidSurface(cornerRadius: 14, padding: 10)
                    }

                    if let statusMessage {
                        Text(statusMessage)
                            .font(.caption.bold())
                            .foregroundStyle(isError ? PVTheme.negative : PVTheme.positive)
                    }

                    if let res = result {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Text("\(res.cardName) (\(res.language))")
                                    .font(.subheadline.bold())
                                Spacer()
                                PVProPill(text: "\(res.conditionGrade) · \(String(format: "%.2f €", res.estimatedMarketEUR).replacingOccurrences(of: ".", with: ","))", tint: PVTheme.accentGold, showDot: false)
                            }
                            Text("\(res.setName) · \(res.cardNumber) · \(res.defectsNote)")
                                .font(.caption2)
                                .foregroundStyle(PVTheme.textSecondary)

                            if let onApplyResult {
                                Button {
                                    onApplyResult(res)
                                    Haptics.success()
                                    dismiss()
                                } label: {
                                    Label("Appliquer à la fiche (1-Tap)", systemImage: "checkmark.circle.fill")
                                        .font(.caption.bold())
                                        .foregroundStyle(.white)
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 10)
                                        .background(PVTheme.positive, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                                }
                            }
                        }
                        .pvLiquidSurface(cornerRadius: 14, padding: 12, accentGlow: PVTheme.positive)
                    }
                }
                .padding(16)
            }
            .background(PVLiquidTokens.bgLayer0.ignoresSafeArea())
            .navigationTitle("Devin Inline")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Fermer") { dismiss() }
                }
            }
            .onAppear {
                selectedChannel = DevinAutoRouter.inferChannel(
                    ocrText: initialHintText,
                    isSealedProduct: isSealedProduct
                )
            }
        }
        .presentationDetents([.medium, .large])
    }

    private func runDevin(image: UIImage) {
        Task {
            do {
                let res = try await devin.analyzeWithDevin(image: image, channel: selectedChannel)
                result = res
                isError = false
                statusMessage = devin.lastCacheHit ? "Résultat en cache (0 crédit) ✓" : "Analyse Devin terminée ✓"
                Haptics.success()
            } catch {
                isError = true
                statusMessage = error.localizedDescription
                Haptics.error()
            }
        }
    }
}
