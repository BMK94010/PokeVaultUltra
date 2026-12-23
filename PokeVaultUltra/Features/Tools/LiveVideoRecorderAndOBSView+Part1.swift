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
        let statusColor = st.isProfitable ? Color(kardsHex: 0x2CE080) : Color(kardsHex: 0xFF5A65)
        return VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 5) {
                Text(st.boosterTitle)
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(.white.opacity(0.82))
                    .lineLimit(1)
                Spacer(minLength: 4)
                Text(st.isProfitable ? "RENTABLE" : "LIVE")
                    .font(.system(size: 8.5, weight: .black, design: .rounded))
                    .foregroundStyle(statusColor)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(statusColor.opacity(0.20), in: Capsule())
            }

            HStack {
                Text("Départ")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(.white.opacity(0.65))
                Spacer()
                Text(String(format: "%.2f €", st.totalCostEUR))
                    .font(.system(size: 11, weight: .bold, design: .rounded).monospacedDigit())
                    .foregroundStyle(.white)
            }

            HStack {
                Text("Cotes")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(.white.opacity(0.65))
                Spacer()
                Text(String(format: "%.2f €", st.totalQuotesEUR))
                    .font(.system(size: 11, weight: .bold, design: .rounded).monospacedDigit())
                    .foregroundStyle(.white)
            }

            // Jauge de rentabilité en direct (0% → 100% vert néon)
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(.white.opacity(0.14))
                    Capsule()
                        .fill(
                            LinearGradient(
                                colors: st.isProfitable
                                    ? [Color(kardsHex: 0x2CE080), Color(kardsHex: 0x09B1BA)]
                                    : [Color(kardsHex: 0xF5AD32), Color(kardsHex: 0xFF5A65)],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                        .frame(width: max(8, geo.size.width * st.progressToBreakEven))
                        .shadow(color: statusColor.opacity(0.55), radius: 5)
                }
            }
            .frame(height: 6)
            .padding(.vertical, 2)

            Rectangle()
                .fill(.white.opacity(0.12))
                .frame(height: 0.75)

            HStack {
                Text("Bilan")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.78))
                Spacer()
                Text(String(format: "%@%.2f €", st.netProfitEUR >= 0 ? "+" : "", st.netProfitEUR))
                    .font(.system(size: 13, weight: .black, design: .rounded).monospacedDigit())
                    .foregroundStyle(statusColor)
            }

            if let latest = st.hits.first {
                Text("\(latest.cardName) · \(String(format: "%.1f €", latest.quoteEUR))")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.88))
                    .lineLimit(1)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 3)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
            }
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 9)
        .frame(width: 170)
        .background(
            ZStack {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(.ultraThinMaterial)
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(Color(kardsHex: 0x050609).opacity(0.78))
            }
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(st.isProfitable ? Color(kardsHex: 0x2CE080).opacity(0.65) : Color.white.opacity(0.18), lineWidth: 1)
        )
        .shadow(color: .black.opacity(0.42), radius: 14, y: 6)
    }

    // MARK: - Bottom Control Dock

    var bottomControlDock: some View {
        VStack(spacing: 12) {
            // Booster start price + count + auto-scan toggle
            HStack(spacing: 8) {
                HStack(spacing: 5) {
                    Text("€")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(.white.opacity(0.65))
                    TextField("5.50", text: $boosterPriceText)
                        .keyboardType(.decimalPad)
                        .font(.system(size: 12, weight: .bold, design: .rounded).monospacedDigit())
                        .foregroundStyle(.white)
                        .frame(width: 44)
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 6)
                .background(.white.opacity(0.12), in: Capsule())
                .overlay(Capsule().strokeBorder(.white.opacity(0.14), lineWidth: 1))

                Button {
                    boostersCount += 1
                    Haptics.selection()
                } label: {
                    Text("×\(boostersCount) +1")
                        .font(.system(size: 11, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(.white.opacity(0.14), in: Capsule())
                }

                Button {
                    camera.isAutoScanEnabled.toggle()
                    Haptics.selection()
                } label: {
                    Label(camera.isAutoScanEnabled ? "Auto-Cote" : "Manuel", systemImage: "sparkles")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(camera.isAutoScanEnabled ? Color(kardsHex: 0x06080D) : .white)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(camera.isAutoScanEnabled ? Color(kardsHex: 0x2CE080) : Color.white.opacity(0.14), in: Capsule())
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
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 30, height: 30)
                        .background(.white.opacity(0.14), in: Circle())
                }
                .accessibilityLabel("Réinitialiser")
            }

            // Quick manual hit buttons (if a card is very shiny or promo)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    Button {
                        showManualHitSheet = true
                    } label: {
                        Label("Hit", systemImage: "plus")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(Color(kardsHex: 0x12100B))
                            .padding(.horizontal, 11)
                            .padding(.vertical, 6)
                            .background(Color(kardsHex: 0xE5C16E), in: Capsule())
                    }

                    ForEach([2.0, 5.0, 15.0, 30.0, 50.0, 100.0], id: \.self) { amount in
                        Button {
                            addHit(name: "Hit rapide", set: boosterTitle, quote: amount)
                        } label: {
                            Text("+\(Int(amount)) €")
                                .font(.system(size: 11, weight: .bold, design: .rounded).monospacedDigit())
                                .foregroundStyle(.white)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(.white.opacity(0.12), in: Capsule())
                                .overlay(Capsule().strokeBorder(.white.opacity(0.12), lineWidth: 0.75))
                        }
                    }
                }
            }

            // Record / Stop + Export Share button + Sound toggle
            HStack(spacing: 24) {
                if exportedMP4URL != nil {
                    Button {
                        showShareExportedVideo = true
                    } label: {
                        Label("Partager", systemImage: "square.and.arrow.up")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(Color(kardsHex: 0x06080D))
                            .padding(.horizontal, 13)
                            .padding(.vertical, 9)
                            .background(Color(kardsHex: 0x6B93FF), in: Capsule())
                    }
                    .frame(width: 96, alignment: .leading)
                } else {
                    Text(camera.isRecording ? "9:16 REC" : "9:16 PRO")
                        .font(.system(size: 11, weight: .bold, design: .rounded))
                        .foregroundStyle(.white.opacity(0.65))
                        .frame(width: 96, alignment: .leading)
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
                            .strokeBorder(.white.opacity(0.92), lineWidth: 3.5)
                            .frame(width: 72, height: 72)
                        if camera.isRecording {
                            RoundedRectangle(cornerRadius: 9, style: .continuous)
                                .fill(Color(kardsHex: 0xFF4557))
                                .frame(width: 28, height: 28)
                                .shadow(color: Color(kardsHex: 0xFF4557).opacity(0.65), radius: 10)
                        } else {
                            Circle()
                                .fill(
                                    LinearGradient(
                                        colors: [Color(kardsHex: 0xFF4D5E), Color(kardsHex: 0xD92638)],
                                        startPoint: .topLeading,
                                        endPoint: .bottomTrailing
                                    )
                                )
                                .frame(width: 58, height: 58)
                                .shadow(color: Color(kardsHex: 0xFF4557).opacity(0.55), radius: 12)
                        }
                    }
                }

                HStack {
                    Spacer()
                    Button {
                        soundEnabled.toggle()
                        Haptics.selection()
                    } label: {
                        Image(systemName: soundEnabled ? "speaker.wave.2.fill" : "speaker.slash.fill")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(soundEnabled ? .white : .white.opacity(0.55))
                            .frame(width: 38, height: 38)
                            .background(.white.opacity(0.14), in: Circle())
                    }
                    .accessibilityLabel(soundEnabled ? "Couper les sons" : "Activer les sons")
                }
                .frame(width: 96)
            }
        }
        .padding(14)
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
