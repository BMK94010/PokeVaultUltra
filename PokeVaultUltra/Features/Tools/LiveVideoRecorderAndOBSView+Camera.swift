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
        let statusColor = st.isProfitable ? KardsTokens.gain : KardsTokens.loss
        return VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 5) {
                Text(st.boosterTitle)
                    .font(.caption2.bold())
                    .foregroundStyle(.white.opacity(0.82))
                    .lineLimit(3)
                Spacer(minLength: 4)
                Text(st.isProfitable ? "Rentable" : "En cours")
                    .kardsFont(8.5, weight: .black, design: .rounded)
                    .foregroundStyle(statusColor)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(statusColor.opacity(0.20), in: Capsule())
            }

            HStack {
                Text("Départ")
                    .kardsFont(10, weight: .medium)
                    .foregroundStyle(.white.opacity(0.65))
                Spacer()
                Text(st.totalCostEUR.formattedEUR())
                    .font(.system(.caption2, design: .rounded, weight: .bold).monospacedDigit())
                    .foregroundStyle(.white)
            }

            HStack {
                Text("Cotes")
                    .kardsFont(10, weight: .medium)
                    .foregroundStyle(.white.opacity(0.65))
                Spacer()
                Text(st.totalQuotesEUR.formattedEUR())
                    .font(.system(.caption2, design: .rounded, weight: .bold).monospacedDigit())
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
                                    ? [KardsTokens.gain, KardsTokens.vinted]
                                    : [KardsTokens.warning, KardsTokens.loss],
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
                    .kardsFont(10, weight: .semibold)
                    .foregroundStyle(.white.opacity(0.78))
                Spacer()
                Text(st.netProfitEUR.formattedSignedEUR())
                    .font(.system(.footnote, design: .rounded, weight: .black).monospacedDigit())
                    .foregroundStyle(statusColor)
            }

            if let latest = st.hits.first {
                Text("\(latest.cardName) · \(latest.quoteEUR.formattedEUR())")
                    .kardsFont(9, weight: .semibold)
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
        .frame(maxWidth: 180)
        .background(
            ZStack {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(.ultraThinMaterial)
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(KardsTokens.canvas.opacity(0.78))
            }
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(st.isProfitable ? KardsTokens.gain.opacity(0.65) : Color.white.opacity(0.18), lineWidth: 1)
        )
        .shadow(color: .black.opacity(0.42), radius: 14, y: 6)
    }

    // MARK: - Bottom Control Dock

    var bottomControlDock: some View {
        VStack(spacing: 12) {
            // Booster start price + count + auto-scan toggle
            ScrollView(.horizontal, showsIndicators: false) {
                boosterControls
            }
            quickAmounts
            recordingControls
        }
        .padding(14)
        .background(.black.opacity(0.68), in: RoundedRectangle(cornerRadius: KardsMetrics.rL, style: .continuous))
        .padding(.horizontal, 10)
        .padding(.bottom, 8)
    }

    private var boosterControls: some View {
            HStack(spacing: 8) {
                HStack(spacing: 5) {
                    Text("€")
                        .kardsFont(11, weight: .bold)
                        .foregroundStyle(.white.opacity(0.65))
                    TextField("5,50", text: Binding(get: { boosterPriceText.replacingOccurrences(of: ".", with: ",") }, set: { boosterPriceText = $0 }))
                        .keyboardType(.decimalPad)
                        .font(.system(.caption, design: .rounded, weight: .bold).monospacedDigit())
                        .foregroundStyle(.white)
                        .frame(minWidth: 54, minHeight: 44)
                        .accessibilityLabel("Prix d’un booster en euros")
                }
                .padding(.horizontal, 9)
                .background(.white.opacity(0.12), in: Capsule())
                .overlay(Capsule().strokeBorder(.white.opacity(0.14), lineWidth: 1))

                Button {
                    boostersCount += 1
                    Haptics.selection()
                } label: {
                    Text("×\(boostersCount) +1")
                        .kardsFont(11, weight: .bold, design: .rounded)
                        .foregroundStyle(.white)
                        .padding(.horizontal, 10)
                        .frame(minWidth: 44, minHeight: 44)
                        .background(.white.opacity(0.14), in: Capsule())
                }
                .accessibilityLabel("Ajouter un booster")
                .accessibilityValue("\(boostersCount)")

                Button {
                    camera.isAutoScanEnabled.toggle()
                    Haptics.selection()
                } label: {
                    Label(camera.isAutoScanEnabled ? "Cote auto" : "Manuel", systemImage: "sparkles")
                        .kardsFont(11, weight: .bold)
                        .foregroundStyle(camera.isAutoScanEnabled ? KardsTokens.onAccentColor(for: .pro) : .white)
                        .padding(.horizontal, 10)
                        .frame(minWidth: 44, minHeight: 44)
                        .background(camera.isAutoScanEnabled ? KardsTokens.gain : Color.white.opacity(0.14), in: Capsule())
                }

                .accessibilityLabel("Cote automatique")
                .accessibilityValue(camera.isAutoScanEnabled ? "Activée" : "Désactivée")

                Button {
                    hits = []
                    detectedCardIdsInBooster = []
                    boostersCount = 1
                    obsServer.updateState(currentState)
                    Haptics.impact(.light)
                    showToast("Nouveau booster prêt")
                } label: {
                    Image(systemName: "arrow.counterclockwise")
                        .kardsFont(12, weight: .bold)
                        .foregroundStyle(.white)
                        .frame(width: 44, height: 44)
                        .background(.white.opacity(0.14), in: Circle())
                }
                .accessibilityLabel("Réinitialiser le booster et les cartes détectées")
            }
    }

    private var quickAmounts: some View {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    Button {
                        showManualHitSheet = true
                    } label: {
                        Label("Carte", systemImage: "plus")
                            .kardsFont(11, weight: .bold)
                            .foregroundStyle(KardsTokens.onAccentColor(for: .perso))
                            .padding(.horizontal, 11)
                            .frame(minHeight: 44)
                            .background(KardsTokens.accent(.perso), in: Capsule())
                    }

                    ForEach([2.0, 5.0, 15.0, 30.0, 50.0, 100.0], id: \.self) { amount in
                        Button {
                            addHit(name: "Hit rapide", set: boosterTitle, quote: amount)
                        } label: {
                            Text("+\(amount.formattedEUR(fractionDigits: 0))")
                                .font(.system(.caption2, design: .rounded, weight: .bold).monospacedDigit())
                                .foregroundStyle(.white)
                                .padding(.horizontal, 10)
                                .frame(minWidth: 44, minHeight: 44)
                                .background(.white.opacity(0.12), in: Capsule())
                                .overlay(Capsule().strokeBorder(.white.opacity(0.12), lineWidth: 0.75))
                        }
                    }
                }
            }

    }

    private var recordingControls: some View {
            HStack(spacing: KardsMetrics.s2) {
                if exportedMP4URL != nil {
                    Button {
                        showShareExportedVideo = true
                    } label: {
                        Image(systemName: "square.and.arrow.up")
                            .kardsFont(12, weight: .bold)
                            .foregroundStyle(KardsTokens.onAccentColor(for: .pro))
                            .frame(width: 44, height: 44)
                            .background(KardsTokens.accent(.pro), in: Capsule())
                    }
                    .accessibilityLabel("Partager la vidéo")
                    .frame(maxWidth: .infinity, alignment: .leading)
                } else {
                    Text("9:16")
                        .kardsFont(11, weight: .bold, design: .rounded)
                        .foregroundStyle(.white.opacity(0.65))
                        .frame(maxWidth: .infinity, alignment: .leading)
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
                                .fill(KardsTokens.loss)
                                .frame(width: 28, height: 28)
                                .shadow(color: KardsTokens.loss.opacity(0.65), radius: 10)
                        } else {
                            Circle()
                                .fill(
                                    LinearGradient(
                                        colors: [KardsTokens.loss, KardsTokens.loss.opacity(0.8)],
                                        startPoint: .topLeading,
                                        endPoint: .bottomTrailing
                                    )
                                )
                                .frame(width: 58, height: 58)
                                .shadow(color: KardsTokens.loss.opacity(0.55), radius: 12)
                        }
                    }
                }
                .accessibilityLabel(camera.isRecording ? "Arrêter l’enregistrement" : "Enregistrer une vidéo")
                .disabled(!camera.isRecording && (!camera.isRunning || isExportingBurnIn))

                HStack {
                    Spacer()
                    Button {
                        soundEnabled.toggle()
                        Haptics.selection()
                    } label: {
                        Image(systemName: soundEnabled ? "speaker.wave.2.fill" : "speaker.slash.fill")
                            .kardsFont(13, weight: .bold)
                            .foregroundStyle(soundEnabled ? .white : .white.opacity(0.55))
                            .frame(width: 44, height: 44)
                            .background(.white.opacity(0.14), in: Circle())
                    }
                    .accessibilityLabel(soundEnabled ? "Couper les sons" : "Activer les sons")
                }
                .frame(maxWidth: .infinity)
            }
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

        let enriched = await matcher.enrichWithLivePrice(best, language: extraction.detectedLanguage)
        guard camera.isAutoScanEnabled, camera.onSampleFrameForAutoQuote != nil, !Task.isCancelled else { return }
        detectedCardIdsInBooster.insert(best.id)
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
            showToast("MAXI HIT +50€ : \(name) (+\(quote.formattedEUR()))")
        } else if quote >= 20 {
            Haptics.hitJackpot()
            showToast("GROS HIT : \(name) (+\(quote.formattedEUR()))")
        } else {
            Haptics.notification(.success)
            showToast("Cote auto : \(name) (+\(quote.formattedEUR()))")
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
            let studio = await SocialVideoCloudStore.shared.importVideo(from: finalURL, state: currentState, isEditedWithAI: false)
            let saved = await VideoHUDBurnInExporter.saveVideoToPhotosLibrary(url: finalURL)
            Haptics.notification(studio != nil || saved ? .success : .error)
            showToast(SocialVideoCloudStore.saveMessage(studio: studio != nil, photos: saved))
        } catch {
            exportedMP4URL = rawURL
            showToast("Vidéo brute prête (incrustation : \(error.localizedDescription))")
        }
    }

    // MARK: - OBS PC Wi-Fi Bridge & Prompt Sheet
}
