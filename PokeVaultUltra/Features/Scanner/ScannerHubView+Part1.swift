import UIKit
import SwiftUI
import SwiftData
import PhotosUI
import AVFoundation
import AVKit

extension ScannerHubView {
    func existingStockMatch(for card: MatchedCardCandidate) -> StockItem? {
        let targetPersonal = (container.activeWorkspace == .perso)
        return allItems.first { item in
            item.quantity > 0
            && item.apiCardId == card.id
            && (container.activeWorkspace == .all || item.isPersonal == targetPersonal)
        }
    }

    func instantSuggestionCard(_ card: MatchedCardCandidate) -> some View {
        let existing = existingStockMatch(for: card)
        let isWishlisted = wishlistItems.contains {
            ($0.apiCardId != nil && $0.apiCardId == card.id)
            || (!$0.name.isEmpty && $0.name.normalizedForSearch.contains(card.name.normalizedForSearch))
        }
        let buyout65 = card.estimatedEUR > 0 ? (card.estimatedEUR * 0.65) : 0

        return HStack(spacing: 12) {
            AsyncCachedImage(urlString: card.imageURL, localFilename: nil, fallbackText: card.name)
                .frame(width: 56, height: 78)
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(card.name)
                        .font(.subheadline.bold())
                        .foregroundStyle(.white)
                        .lineLimit(1)
                    Text(viewModel.detectedLanguage.shortCode)
                        .kardsFont(9, weight: .bold)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1.5)
                        .background(Color.white.opacity(0.18))
                        .foregroundStyle(.white)
                        .clipShape(Capsule())
                    if viewModel.detectedVariant != .normal {
                        Text(viewModel.detectedVariant.label)
                            .kardsFont(9, weight: .bold)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1.5)
                            .background(KardsTokens.info.opacity(0.55))
                            .foregroundStyle(.white)
                            .clipShape(Capsule())
                    }
                }

                Text("\(card.setName)\(card.cardNumber.map { " · #\($0)" } ?? "")")
                    .font(.caption2)
                    .foregroundStyle(.white.opacity(0.78))
                    .lineLimit(1)

                if isWishlisted {
                    Text("★ WISHLIST")
                        .kardsFont(10, weight: .bold)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(KardsTokens.warning.opacity(0.92))
                        .foregroundStyle(.black)
                        .clipShape(Capsule())
                }

                if let existing {
                    let loc = existing.storageLocation.isEmpty ? existing.stockBucket.shortLabel : existing.storageLocation
                    Text("Déjà ×\(existing.quantity) · \(loc)")
                        .kardsFont(10, weight: .bold)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(KardsTokens.warning.opacity(0.85))
                        .foregroundStyle(.white)
                        .clipShape(Capsule())
                }

                HStack(spacing: 8) {
                    if card.estimatedEUR > 0 {
                        Text(card.estimatedEUR.formattedEUR())
                            .font(.caption.bold())
                            .foregroundStyle(KardsTokens.gain)
                        Text("65%: \(buyout65.formattedEUR())")
                            .kardsFont(10, weight: .semibold)
                            .foregroundStyle(.white.opacity(0.8))
                    } else {
                        Text("Cote en cours…")
                            .font(.caption2)
                            .foregroundStyle(.white.opacity(0.6))
                    }
                    Text("\(Int(card.confidenceScore * 100))%")
                        .kardsFont(10, weight: .bold)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(KardsTokens.accent().opacity(0.4))
                        .foregroundStyle(.white)
                        .clipShape(Capsule())
                }
            }

            Spacer(minLength: 4)

            VStack(spacing: 6) {
                Button {
                    quickAddSuggestion(card)
                } label: {
                    Text(existing != nil ? "+1 Qté" : "Ajouter")
                        .font(.caption.bold())
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .foregroundStyle(KardsTokens.onAccent)
                        .background(existing != nil ? KardsTokens.warning : KardsTokens.gain)
                        .clipShape(Capsule())
                }
                .buttonStyle(KardsPressStyle())

                HStack(spacing: 8) {
                    Button("Détails") {
                        showConfirmation = true
                    }
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.white.opacity(0.85))

                    Button {
                        viewModel.dismissSuggestion()
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.subheadline)
                            .foregroundStyle(.white.opacity(0.7))
                    }
                    .accessibilityLabel("Fermer")
                }
            }
        }
        .padding(10)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(.white.opacity(0.18), lineWidth: 1)
        )
    }

    func showUndo(message: String, action: @escaping () -> Void) {
        KardsMotion.animate(KardsMotion.snappy) {
            undoMessage = message
            undoAction = action
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 5.0) {
            if self.undoMessage == message {
                KardsMotion.animate {
                    self.undoMessage = nil
                    self.undoAction = nil
                }
            }
        }
    }

    func quickAddSuggestion(_ card: MatchedCardCandidate) {
        // Smart anti-duplicate: if exact same card already exists in the active workspace, increment quantity!
        if let existing = existingStockMatch(for: card) {
            existing.quantity += 1
            if card.estimatedEUR > 0 {
                existing.marketQuoteUnit = card.estimatedEUR
            }
            existing.updatedAt = Date()
            try? modelContext.save()
            viewModel.burstSessionCount += 1
            sessionDuplicatesCount += 1
            viewModel.burstSessionValueEUR += card.estimatedEUR
            Haptics.duplicateWarning()
            viewModel.speakCardConfirmation(name: card.name, eurPrice: card.estimatedEUR)
            showUndo(message: "\(card.name) → ×\(existing.quantity)") {
                existing.quantity = max(0, existing.quantity - 1)
                try? modelContext.save()
            }
            viewModel.dismissSuggestion()
            return
        }

        let resolvedLocation = viewModel.lastBurstLocation.isEmpty ? QoLPreferences.lastStorageLocation : viewModel.lastBurstLocation
        QoLPreferences.lastStorageLocation = resolvedLocation
        let targetPrice = QoLPreferences.autoTargetPriceEnabled
            ? QoLPreferences.autoTargetPrice(from: card.estimatedEUR)
            : card.estimatedEUR

        let item = StockItem(
            stockBucket: .binderFR,
            itemType: .singleCard,
            apiCardId: card.id,
            name: card.name,
            setId: card.setId,
            setName: card.setName,
            cardNumber: card.cardNumber,
            rarity: card.rarity,
            imageURLString: card.imageURL,
            language: viewModel.detectedLanguage,
            condition: viewModel.lastBurstCondition,
            variant: viewModel.detectedVariant,
            storageLocation: resolvedLocation,
            quantity: 1,
            purchasePriceUnit: viewModel.defaultBurstPurchasePrice,
            targetSalePriceUnit: targetPrice,
            marketQuoteUnit: card.estimatedEUR
        )
        item.isPersonal = (container.activeWorkspace == .perso)
        modelContext.insert(item)
        try? modelContext.save()
        SpotlightIndexer.index(item: item)
        viewModel.recordSetForAutoLock(setId: card.setId ?? "", setName: card.setName)
        if viewModel.isLotBudgetMode {
            viewModel.lotScannedItemIds.append(item.id)
        }
        if viewModel.autoCapturePhotoAndLabel {
            let autoCode = "PV-\(item.id.uuidString.prefix(6).uppercased())"
            CardLabelLinkStore.shared.link(code: autoCode, to: item)
            if let cg = viewModel.lastFrameCGImage {
                let uiImg = UIImage(cgImage: cg)
                Task {
                    if let saved = await VaultPhotoGalleryStore.shared.addPhoto(uiImg, linkedItem: item, note: "Auto-Scan \(autoCode)") {
                        item.localImageFilename = saved.filename
                        item.updatedAt = Date()
                        try? modelContext.save()
                    }
                }
            }
        }
        viewModel.burstSessionCount += 1
        viewModel.burstSessionValueEUR += card.estimatedEUR
        if card.estimatedEUR >= 50 {
            Haptics.hitJackpot()
        } else {
            Haptics.notification(.success)
        }
        viewModel.speakCardConfirmation(name: card.name, eurPrice: card.estimatedEUR)
        showUndo(message: "+1 \(card.name) (\(item.isPersonal ? "Perso" : "Pro"))") {
            modelContext.delete(item)
            try? modelContext.save()
        }
        viewModel.dismissSuggestion()
    }
}
