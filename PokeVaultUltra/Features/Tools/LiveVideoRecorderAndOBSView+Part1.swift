import SwiftUI
import SwiftData
import AVFoundation
import AudioToolbox
import CoreImage
import UIKit

extension LiveVideoRecorderAndOBSView {
    var currentState: OBSLiveOverlayState {
        let price = Double(boosterPriceText.replacingOccurrences(of: ",", with: ".")) ?? 0
        return OBSLiveOverlayState(
            boosterTitle: boosterTitle.isEmpty ? "Booster" : boosterTitle,
            boosterStartPriceEUR: max(0, price),
            boostersCount: boostersCount,
            hits: hits,
            soundEnabled: soundEnabled,
            updatedAt: Date()
        )
    }

    var compactTopRightHUD: some View {
        let st = currentState
        return VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 4) {
                Text(st.boosterTitle)
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(.white.opacity(0.75))
                    .lineLimit(1)
                Spacer(minLength: 4)
                Text(st.isProfitable ? "RENTABLE" : "EN COURS")
                    .font(.system(size: 8, weight: .black))
                    .foregroundStyle(st.isProfitable ? KardsTokens.gain : KardsTokens.loss)
                    .padding(.horizontal, 5)
                    .padding(.vertical, 2)
                    .background((st.isProfitable ? KardsTokens.gain : KardsTokens.loss).opacity(0.22), in: Capsule())
            }

            HStack {
                Text("Départ")
                    .font(.system(size: 9))
                    .foregroundStyle(.white.opacity(0.7))
                Spacer()
                Text(String(format: "%.2f €", st.totalCostEUR))
                    .font(.system(size: 10, weight: .bold).monospacedDigit())
                    .foregroundStyle(.white)
            }

            HStack {
                Text("Cotes")
                    .font(.system(size: 9))
                    .foregroundStyle(.white.opacity(0.7))
                Spacer()
                Text(String(format: "%.2f €", st.totalQuotesEUR))
                    .font(.system(size: 10, weight: .bold).monospacedDigit())
                    .foregroundStyle(.white)
            }

            // Jauge de rentabilité en direct (0% → 100% vert néon)
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(.white.opacity(0.16))
                    Capsule()
                        .fill(st.isProfitable ? KardsTokens.gain : KardsTokens.warning)
                        .frame(width: max(6, geo.size.width * st.progressToBreakEven))
                }
            }
            .frame(height: 5)
            .padding(.vertical, 2)

            Divider().background(.white.opacity(0.2))

            HStack {
                Text("Bilan")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.8))
                Spacer()
                Text(String(format: "%@%.2f €", st.netProfitEUR >= 0 ? "+" : "", st.netProfitEUR))
                    .font(.system(size: 12, weight: .black).monospacedDigit())
                    .foregroundStyle(st.isProfitable ? KardsTokens.gain : KardsTokens.loss)
            }

            if let latest = st.hits.first {
                Text("\(latest.cardName) (\(String(format: "%.1f€", latest.quoteEUR)))")
                    .font(.system(size: 8.5, weight: .medium))
                    .foregroundStyle(.white.opacity(0.82))
                    .lineLimit(1)
            }
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 7)
        .frame(width: 158)
        .background(Color.black.opacity(0.74), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(st.isProfitable ? KardsTokens.gain.opacity(0.75) : Color.white.opacity(0.2), lineWidth: 1)
        )
    }

    // MARK: - Bottom Control Dock

    var bottomControlDock: some View {
        VStack(spacing: 10) {
            // Booster start price + count + auto-scan toggle
            HStack(spacing: 8) {
                HStack(spacing: 4) {
                    Text("Booster €")
                        .font(.caption2.bold())
                        .foregroundStyle(.white.opacity(0.75))
                    TextField("5.50", text: $boosterPriceText)
                        .keyboardType(.decimalPad)
                        .font(.caption.bold().monospacedDigit())
                        .foregroundStyle(.white)
                        .frame(width: 48)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 4)
                        .background(.white.opacity(0.16), in: RoundedRectangle(cornerRadius: 6))
                }

                Button {
                    boostersCount += 1
                    Haptics.selection()
                } label: {
                    Text("×\(boostersCount) +1")
                        .font(.caption2.bold())
                        .foregroundStyle(.white)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 5)
                        .background(.white.opacity(0.18), in: Capsule())
                }

                Button {
                    camera.isAutoScanEnabled.toggle()
                    Haptics.selection()
                } label: {
                    Label(camera.isAutoScanEnabled ? "Auto-Cote ON" : "Auto-Cote OFF", systemImage: "sparkles")
                        .font(.caption2.bold())
                        .foregroundStyle(camera.isAutoScanEnabled ? .black : .white)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 5)
                        .background(camera.isAutoScanEnabled ? KardsTokens.gain : Color.white.opacity(0.18), in: Capsule())
                }

                Spacer()

                Button {
                    hits = []
                    detectedCardIdsInBooster = []
                    boostersCount = 1
                    obsServer.updateState(currentState)
                    Haptics.impact(.light)
                    showToast("Nouveau booster prêt")
                } label: {
                    Image(systemName: "arrow.counterclockwise")
                        .font(.caption.bold())
                        .foregroundStyle(.white)
                        .padding(7)
                        .background(.white.opacity(0.18), in: Circle())
                }
                .accessibilityLabel("Réinitialiser")
            }

            // Quick manual hit buttons (if a card is very shiny or promo)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    Button {
                        showManualHitSheet = true
                    } label: {
                        Label("+ Hit", systemImage: "plus.circle.fill")
                            .font(.caption2.bold())
                            .foregroundStyle(KardsTokens.onAccent)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(KardsTokens.accent(), in: Capsule())
                    }

                    ForEach([2.0, 5.0, 15.0, 30.0, 50.0, 100.0], id: \.self) { amount in
                        Button {
                            addHit(name: "Hit rapide", set: boosterTitle, quote: amount)
                        } label: {
                            Text("+\(Int(amount)) €")
                                .font(.caption2.bold())
                                .foregroundStyle(.white)
                                .padding(.horizontal, 9)
                                .padding(.vertical, 6)
                                .background(.white.opacity(0.16), in: Capsule())
                        }
                    }
                }
            }

            // Record / Stop + Export Share button
            HStack(spacing: 24) {
                if exportedMP4URL != nil {
                    Button {
                        showShareExportedVideo = true
                    } label: {
                        Label("Partager", systemImage: "square.and.arrow.up")
                            .font(.caption.bold())
                            .foregroundStyle(KardsTokens.onAccent)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 9)
                            .background(KardsTokens.accent(), in: Capsule())
                    }
                } else {
                    Color.clear.frame(width: 84, height: 34)
                }

                Button {
                    if camera.isRecording {
                        camera.stopRecording()
                        Haptics.impact(.medium)
                    } else {
                        camera.startRecording()
                        Haptics.notification(.success)
                    }
                } label: {
                    ZStack {
                        Circle()
                            .strokeBorder(.white, lineWidth: 4)
                            .frame(width: 68, height: 68)
                        if camera.isRecording {
                            RoundedRectangle(cornerRadius: 8)
                                .fill(KardsTokens.loss)
                                .frame(width: 28, height: 28)
                        } else {
                            Circle()
                                .fill(KardsTokens.loss)
                                .frame(width: 54, height: 54)
                        }
                    }
                }

                Text(camera.isRecording ? "REC 9:16" : "Vidéo 9:16")
                    .font(.caption2.bold())
                    .foregroundStyle(.white.opacity(0.8))
                    .frame(width: 84)
            }
        }
        .padding(12)
        .background(.black.opacity(0.68), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .padding(.horizontal, 10)
        .padding(.bottom, 8)
    }

    // MARK: - Live Auto Card Quote Recognition

    @MainActor
    func analyzeLiveFrameForCardQuote(_ cgImage: CGImage) async {
        let smart = await VisionOCRService.recognizeCardSmart(in: cgImage, fastMode: true)
        guard !smart.isBlurry else { return }
        let extraction = smart.extraction
        guard extraction.candidateName != nil || extraction.cardNumber != nil else { return }

        let matcher = CardMatcherService(tcgdex: container.tcgdexService)
        let top5 = await matcher.matchTop5(
            extraction: extraction,
            lockedSetId: nil,
            rectifiedCard: smart.rectifiedCard,
            language: extraction.detectedLanguage
        )
        guard let best = top5.first, best.confidenceScore >= 0.86 else { return }
        guard !detectedCardIdsInBooster.contains(best.id) else { return }

        detectedCardIdsInBooster.insert(best.id)
        let enriched = await matcher.enrichWithLivePrice(best, language: extraction.detectedLanguage)
        let quote = enriched.estimatedEUR > 0 ? enriched.estimatedEUR : max(0.50, best.estimatedEUR)
        addHit(name: enriched.name, set: enriched.setName, quote: quote)
    }

    func addHit(name: String, set: String, quote: Double) {
        let hit = OBSLiveHit(
            id: UUID(),
            cardName: name,
            setName: set,
            quoteEUR: quote,
            timestamp: Date()
        )
        KardsMotion.animate {
            hits.insert(hit, at: 0)
        }
        obsServer.updateState(currentState)
        if soundEnabled {
            if quote >= 50 {
                // Son MAXI HIT (> 50 €) distinct
                AudioServicesPlaySystemSound(1025)
            } else {
                // Petit son "gling" cristallin pour chaque carte
                AudioServicesPlaySystemSound(1057)
            }
        }
        if quote >= 50 {
            Haptics.hitJackpot()
            showToast("MAXI HIT +50€ : \(name) (+\(String(format: "%.2f €", quote)))")
        } else if quote >= 20 {
            Haptics.hitJackpot()
            showToast("GROS HIT : \(name) (+\(String(format: "%.2f €", quote)))")
        } else {
            Haptics.notification(.success)
            showToast("Cote auto : \(name) (+\(String(format: "%.2f €", quote)))")
        }
    }

    @MainActor
    func burnInHUDAndSave(rawURL: URL) async {
        isExportingBurnIn = true
        defer { isExportingBurnIn = false }
        do {
            let finalURL = try await VideoHUDBurnInExporter.exportVideoWithTopRightHUD(
                sourceURL: rawURL,
                state: currentState
            )
            exportedMP4URL = finalURL
            SocialVideoCloudStore.shared.importVideo(from: finalURL, state: currentState, isEditedWithAI: false)
            let saved = await VideoHUDBurnInExporter.saveVideoToPhotosLibrary(url: finalURL)
            Haptics.notification(.success)
            showToast(saved ? "Vidéo 9:16 sauvegardée dans Photos & onglet Réseaux !" : "Vidéo ajoutée à l'onglet Réseaux")
        } catch {
            exportedMP4URL = rawURL
            showToast("Vidéo brute prête (incrustation : \(error.localizedDescription))")
        }
    }

    // MARK: - OBS PC Wi-Fi Bridge & Prompt Sheet
}
