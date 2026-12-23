import SwiftUI
import SwiftData
import UIKit

extension ScannerHubView {
    @ViewBuilder
    var devinAutoOverlay: some View {
        if let res = devinAuto.latestResult {
            let priceText = String(format: "%.2f €", res.estimatedMarketEUR).replacingOccurrences(of: ".", with: ",")
            HStack(spacing: 12) {
                if let scanURL = devinAuto.latestOfficialScanURL {
                    AsyncCachedImage(urlString: scanURL, localFilename: nil, fallbackText: res.cardName)
                        .frame(width: 48, height: 66)
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                } else if let data = devinAuto.latestCapturedJPEG, let uiImg = UIImage(data: data) {
                    Image(uiImage: uiImg)
                        .resizable()
                        .scaledToFill()
                        .frame(width: 48, height: 66)
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                }
                VStack(alignment: .leading, spacing: 3) {
                    Text("\(res.cardName) [\(res.language)]")
                        .font(.subheadline.bold())
                        .foregroundStyle(.white)
                        .lineLimit(1)
                    Text("\(res.setName) · État \(res.conditionGrade) · \(priceText)")
                        .font(.caption.bold().monospacedDigit())
                        .foregroundStyle(KardsTokens.accent(.perso))
                        .lineLimit(1)
                }
                Spacer()
                Button("Ajouter") {
                    if let saved = devinAuto.saveLatestToStock(
                        modelContext: modelContext,
                        isPersonal: container.activeWorkspace == .perso
                    ) {
                        showUndo(message: "\(saved.item.name) ajouté au stock ✓", action: saved.undo)
                    }
                }
                .font(.caption.bold())
                .foregroundStyle(KardsTokens.onAccent)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(KardsTokens.accent(.pro), in: Capsule())
                Button {
                    devinAuto.latestResult = nil
                } label: {
                    Image(systemName: "xmark")
                        .font(.caption.bold())
                        .foregroundStyle(.white.opacity(0.75))
                }
                .accessibilityLabel("Fermer")
            }
            .padding(12)
            .background(KardsTokens.surface.opacity(0.96), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(KardsTokens.accent(.pro).opacity(0.6), lineWidth: 1))
            .padding(.horizontal, 14)
            .padding(.bottom, 86)
        } else if devinAuto.isProcessing, !devinAuto.statusText.isEmpty {
            HStack(spacing: 8) {
                ProgressView().tint(.white).scaleEffect(0.8)
                Text(devinAuto.statusText)
                    .font(.caption.bold())
                    .foregroundStyle(.white)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
            .background(KardsTokens.surface.opacity(0.94), in: Capsule())
            .padding(.bottom, 86)
        }
    }

    var lotBudgetConfigSheet: some View {
        NavigationStack {
            Form {
                Group {
                Section("Mode Lot à prix global (PRU au prorata)") {
                    TextField("Coût total payé pour le lot (€)", text: $lotBudgetInput)
                        .keyboardType(.decimalPad)
                    if viewModel.isLotBudgetMode {
                        Text("Lot actif : \(String(format: "%.2f €", viewModel.lotBudgetTotalEUR)) • \(viewModel.lotScannedItemIds.count) carte(s) scannée(s)")
                            .font(.caption)
                            .foregroundStyle(KardsTokens.gain)
                    }
                }

                Section {
                    Button {
                        let parsed = Double(lotBudgetInput.replacingOccurrences(of: ",", with: ".")) ?? 0
                        if parsed > 0 {
                            viewModel.lotBudgetTotalEUR = parsed
                            viewModel.isLotBudgetMode = true
                            viewModel.lotScannedItemIds = []
                            showToast("Mode Lot \(String(format: "%.0f €", parsed)) activé")
                            showLotBudgetSheet = false
                        }
                    } label: {
                        Label("Démarrer la pile de scan Lot", systemImage: "play.fill")
                    }

                    if viewModel.isLotBudgetMode && !viewModel.lotScannedItemIds.isEmpty {
                        Button {
                            let scanned = allItems.filter { viewModel.lotScannedItemIds.contains($0.id) }
                            let prus = LotPRUProrataCalculator.allocate(
                                totalCostEUR: viewModel.lotBudgetTotalEUR,
                                marketValues: scanned.map { $0.marketQuoteUnit }
                            )
                            for (idx, it) in scanned.enumerated() where idx < prus.count {
                                it.purchasePriceUnit = prus[idx]
                                it.updatedAt = Date()
                            }
                            try? modelContext.save()
                            viewModel.isLotBudgetMode = false
                            viewModel.lotScannedItemIds = []
                            Haptics.notification(.success)
                            showToast("PRU réparti au prorata sur \(scanned.count) cartes")
                            showLotBudgetSheet = false
                        } label: {
                            Label("Terminer & répartir le PRU sur \(viewModel.lotScannedItemIds.count) cartes", systemImage: "checkmark.seal.fill")
                                .foregroundStyle(KardsTokens.gain)
                        }
                    }
                }
            }
                .listRowBackground(KardsTokens.surface)
            }
            .kardsListStyle()
            .navigationTitle("Lot à prix global")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Fermer") { showLotBudgetSheet = false }
                }
            }
        }
    }
}
