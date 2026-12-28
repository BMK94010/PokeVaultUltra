import SwiftUI
import SwiftData
import AVFoundation
import AudioToolbox
import CoreImage
import UIKit

extension LiveVideoRecorderAndOBSView {
    var obsBridgeSetupSheet: some View {
        NavigationStack {
            Form {
                Group {
                Section("Relais Cloud 4G/5G (0 €, sans Wi-Fi ni IP)") {
                    Toggle("Activer la synchro Cloud 4G/5G vers OBS", isOn: $obsServer.isCloudRelayEnabled)
                    TextField("Canal privé OBS", text: $obsServer.cloudChannel)
                        .font(.footnote.monospaced())
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()

                    Button {
                        obsServer.pushToCloudNow()
                        Haptics.notification(.success)
                        showToast("Synchro Cloud OBS envoyée !")
                    } label: {
                        Label("Tester la synchro Cloud vers OBS PC", systemImage: "icloud.and.arrow.up.fill")
                    }

                    if let synced = obsServer.lastCloudSyncAt {
                        Text("Dernière synchro OBS : \(synced.formatted(date: .omitted, time: .standard))")
                            .font(.caption2)
                            .foregroundStyle(KardsTokens.gain)
                    }
                    if let cerr = obsServer.cloudRelayError {
                        Text(cerr).font(.caption2).foregroundStyle(KardsTokens.loss)
                    }
                }

                Section("Serveur Wi-Fi OBS Studio (optionnel, port 8787)") {
                    Toggle("Activer le serveur OBS (port 8787)", isOn: Binding(
                        get: { obsServer.isRunning },
                        set: { on in
                            if on {
                                obsServer.start(port: 8787)
                                obsServer.updateState(currentState)
                            } else {
                                obsServer.stop()
                            }
                        }
                    ))

                    if obsServer.isRunning {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("URL Live OBS (1080×1920) :")
                                .font(.caption)
                                .foregroundStyle(KardsTokens.textSecondary)
                            Text(obsServer.overlayURLString)
                                .font(.footnote.monospaced().bold())
                                .foregroundStyle(KardsTokens.gain)
                                .textSelection(.enabled)

                            Text("URL Vidéo TikTok 1 Booster (jauge + gling + Maxi Hit >50€) :")
                                .font(.caption)
                                .foregroundStyle(KardsTokens.textSecondary)
                                .padding(.top, 4)
                            Text(obsServer.tiktokOverlayURLString)
                                .font(.footnote.monospaced().bold())
                                .foregroundStyle(KardsTokens.warning)
                                .textSelection(.enabled)
                        }

                        Toggle("Sons « gling » & Maxi Hit >50€", isOn: $soundEnabled)

                        Button {
                            UIPasteboard.general.string = currentState.recapText
                            Haptics.notification(.success)
                            showToast("Récap fin de live copié !")
                        } label: {
                            Label("Copier le Récap Fin de Live (TikTok/IG)", systemImage: "list.bullet.clipboard.fill")
                        }

                        Button {
                            UIPasteboard.general.string = obsServer.overlayURLString
                            Haptics.notification(.success)
                        } label: {
                            Label("Copier l'URL pour OBS PC", systemImage: "doc.on.doc.fill")
                        }
                    }

                    if let err = obsServer.lastError {
                        Text(err).font(.caption).foregroundStyle(KardsTokens.loss)
                    }
                }

                Section("Prompt & Guide OBS Vertical 9:16 (TikTok)") {
                    Button {
                        UIPasteboard.general.string = OBSLocalHTTPServer.obsSetupPromptText(overlayURL: obsServer.overlayURLString)
                        Haptics.notification(.success)
                    } label: {
                        Label("Copier le Prompt complet OBS Vertical", systemImage: "text.badge.checkmark")
                    }

                    Text(OBSLocalHTTPServer.obsSetupPromptText(overlayURL: obsServer.overlayURLString))
                        .font(.caption2.monospaced())
                        .foregroundStyle(KardsTokens.textSecondary)
                }
            }
                .listRowBackground(KardsListRowBackground())
            }
            .kardsListStyle()
            .kardsFlat()
            .navigationTitle("Connexion OBS")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Fermer") { showOBSConfigSheet = false }
                }
            }
        }
    }

    var manualHitInputSheet: some View {
        NavigationStack {
            Form {
                Group {
                Section("Ajouter un hit manuellement") {
                    TextField("Nom de la carte (ex: Dracaufeu ex)", text: $manualHitName)
                    TextField("Cote (€)", text: $manualHitPrice)
                        .keyboardType(.decimalPad)
                }
                Section {
                    Button("Ajouter au HUD & OBS") {
                        let val = Double(manualHitPrice.replacingOccurrences(of: ",", with: ".")) ?? 0
                        if val > 0 {
                            addHit(name: manualHitName.isEmpty ? "Hit" : manualHitName, set: boosterTitle, quote: val)
                            manualHitName = ""
                            manualHitPrice = ""
                            showManualHitSheet = false
                        }
                    }
                }
            }
                .listRowBackground(KardsListRowBackground())
            }
            .kardsListStyle()
            .kardsFlat()
            .navigationTitle("Nouveau hit")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Annuler") { showManualHitSheet = false }
                }
            }
        }
    }

    func formatDuration(_ sec: Int) -> String {
        String(format: "%02d:%02d", sec / 60, sec % 60)
    }

    func showToast(_ msg: String) {
        KardsMotion.animate { toastMessage = msg }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.4) {
            KardsMotion.animate {
                if toastMessage == msg { toastMessage = nil }
            }
        }
    }
}

struct CameraGrid3x3Overlay: View {
    var body: some View {
        GeometryReader { geo in
            Path { path in
                let w = geo.size.width
                let h = geo.size.height
                path.move(to: CGPoint(x: w / 3, y: 0))
                path.addLine(to: CGPoint(x: w / 3, y: h))
                path.move(to: CGPoint(x: 2 * w / 3, y: 0))
                path.addLine(to: CGPoint(x: 2 * w / 3, y: h))
                path.move(to: CGPoint(x: 0, y: h / 3))
                path.addLine(to: CGPoint(x: w, y: h / 3))
                path.move(to: CGPoint(x: 0, y: 2 * h / 3))
                path.addLine(to: CGPoint(x: w, y: 2 * h / 3))
            }
            .stroke(Color.white.opacity(0.28), lineWidth: 0.8)
        }
    }
}

struct TikTokSafeZoneOverlay: View {
    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .bottomTrailing) {
                // Safe center rectangle avoiding TikTok/Shorts right icons & bottom caption bar
                RoundedRectangle(cornerRadius: 16)
                    .stroke(style: StrokeStyle(lineWidth: 1.2, dash: [6, 5]))
                    .foregroundStyle(KardsTokens.warning.opacity(0.45))
                    .padding(.top, 95)
                    .padding(.bottom, 185)
                    .padding(.leading, 16)
                    .padding(.trailing, 74)

                Text("ZONE SAFE TIKTOK / SHORTS")
                    .kardsFont(8.5, weight: .bold)
                    .foregroundStyle(KardsTokens.warning.opacity(0.65))
                    .padding(.trailing, 82)
                    .padding(.bottom, 190)
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
    }
}

// MARK: - Pro Camera Settings Sheet

struct ProCameraSettingsSheet: View {
    @Binding var settings: ProCameraSettings
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Group {
                Section("Préréglages 1-Tap") {
                    HStack(spacing: 8) {
                        ForEach(ProCameraPreset.recorderPresets) { preset in
                            Button {
                                var copy = settings
                                copy.applyPreset(preset)
                                settings = copy
                                Haptics.selection()
                            } label: {
                                VStack(spacing: 5) {
                                    Image(systemName: preset.icon)
                                        .font(.title3)
                                    Text(preset.rawValue)
                                        .font(.caption2.bold())
                                        .multilineTextAlignment(.center)
                                        .lineLimit(2)
                                }
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 10)
                                .background(
                                    settings.preset == preset
                                        ? KardsTokens.accent().opacity(0.22)
                                        : Color.secondary.opacity(0.12),
                                    in: RoundedRectangle(cornerRadius: 12)
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 12)
                                        .strokeBorder(settings.preset == preset ? KardsTokens.accent() : .clear, lineWidth: 1.5)
                                )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.vertical, 4)
                }

                Section("Optique, Exposition & Lumière") {
                    Toggle("Verrouiller Mise au Point & Expo (AF/AE)", isOn: $settings.lockAFAE)

                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text("Exposition (anti-reflets holo)")
                            Spacer()
                            Text(String(format: "%+.1f EV", settings.exposureEV))
                                .font(.caption.monospacedDigit().bold())
                                .foregroundStyle(KardsTokens.accent())
                        }
                        Slider(value: $settings.exposureEV, in: -2.0...2.0, step: 0.1)
                    }

                    Picker("Balance des blancs", selection: $settings.whiteBalance) {
                        ForEach(ProWhiteBalancePreset.allCases) { wb in
                            Text(wb.rawValue).tag(wb)
                        }
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text("Zoom optique")
                            Spacer()
                            Text(String(format: "%.1f×", settings.zoomFactor))
                                .font(.caption.monospacedDigit().bold())
                        }
                        HStack(spacing: 8) {
                            ForEach([1.0, 1.5, 2.0, 3.0], id: \.self) { z in
                                Button {
                                    settings.zoomFactor = z
                                    Haptics.selection()
                                } label: {
                                    Text(String(format: "%.1f×", z))
                                        .font(.caption.bold())
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 6)
                                        .background(abs(settings.zoomFactor - z) < 0.05 ? KardsTokens.accent() : Color.secondary.opacity(0.15), in: Capsule())
                                        .foregroundStyle(abs(settings.zoomFactor - z) < 0.05 ? .white : .primary)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text("Torche diffuse graduée")
                            Spacer()
                            Text("\(Int(settings.torchLevel * 100)) %")
                                .font(.caption.monospacedDigit().bold())
                        }
                        Slider(value: $settings.torchLevel, in: 0.0...1.0, step: 0.05)
                    }
                }

                Section("Vidéo 9:16, Rendu & Cadrage") {
                    Picker("Fluidité (FPS)", selection: $settings.targetFPS) {
                        Text("30 FPS (Live / Economie)").tag(30)
                        Text("60 FPS (TikTok / Shorts fluide)").tag(60)
                    }
                    .pickerStyle(.segmented)

                    Picker("Stabilisation", selection: $settings.stabilization) {
                        ForEach(ProStabilizationMode.allCases) { st in
                            Text(st.rawValue).tag(st)
                        }
                    }

                    Picker("Rendu couleur temps réel", selection: $settings.colorLook) {
                        ForEach(ProColorLook.allCases) { lk in
                            Text(lk.rawValue).tag(lk)
                        }
                    }

                    Toggle("Zone Safe TikTok / YouTube Shorts", isOn: $settings.showTikTokSafeZone)
                    Toggle("Grille règle des tiers (3×3)", isOn: $settings.showGrid3x3)
                }

                Section("Qualité Flux Caméra OBS USB") {
                    Toggle("Flux OBS 1080p HD (sinon 720p ultra-fluide)", isOn: $settings.obsStream1080p)
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text("Qualité JPEG OBS")
                            Spacer()
                            Text("\(Int(settings.obsJPEGQuality * 100)) %")
                                .font(.caption.monospacedDigit().bold())
                        }
                        Slider(value: $settings.obsJPEGQuality, in: 0.50...0.90, step: 0.05)
                    }
                }
            }
                .listRowBackground(KardsListRowBackground())
            }
            .kardsListStyle()
            .navigationTitle("Réglages caméra")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Terminer") { dismiss() }
                }
            }
        }
    }
}
