import SwiftUI
import SwiftData
import AVFoundation
import AudioToolbox
import CoreImage
import UIKit

struct LiveVideoRecorderAndOBSView: View {
    @Environment(AppContainer.self) var container
    @Environment(\.dismiss) var dismiss
    @StateObject var camera = LiveBoosterCameraController()
    @StateObject var obsServer = OBSLocalHTTPServer.shared
    @AppStorage(StudioBoosterDefaults.titleKey) var boosterTitle: String = StudioBoosterDefaults.title
    @AppStorage(StudioBoosterDefaults.priceKey) var boosterPriceText: String = StudioBoosterDefaults.price
    @State var boostersCount: Int = 1
    @State var hits: [OBSLiveHit] = []
    @State var soundEnabled: Bool = true
    @State var detectedCardIdsInBooster: Set<String> = []
    @State var isExportingBurnIn = false
    @State var exportedMP4URL: URL? = nil
    @State var showShareExportedVideo = false
    @State var showOBSConfigSheet = false
    @State var showProCameraSettingsSheet = false
    @State var showManualHitSheet = false
    @State var manualHitName = ""
    @State var manualHitPrice = ""
    @State var toastMessage: String? = nil
    /// Set by the dock Studio button: the camera starts recording as soon as it is ready.
    var autoStartRecording = false
    var body: some View {
        NavigationStack {
            ZStack {
                Color.black.ignoresSafeArea()

                // Full-screen 9:16 camera preview
                LiveBoosterPreviewLayerView(session: camera.session)
                    .ignoresSafeArea()

                // Optional Rule-of-Thirds Grid & TikTok Safe Zone (visual guide only, never burned into MP4!)
                if camera.proSettings.showGrid3x3 {
                    CameraGrid3x3Overlay()
                        .allowsHitTesting(false)
                        .ignoresSafeArea()
                }
                if camera.proSettings.showTikTokSafeZone {
                    TikTokSafeZoneOverlay()
                        .allowsHitTesting(false)
                        .ignoresSafeArea()
                }

                // TOP-RIGHT COMPACT QUOTES & PROFITABILITY HUD (Matches Burn-In & OBS Overlay!)
                VStack {
                    HStack(alignment: .top) {
                        // Top-left cinema glass controls
                        VStack(alignment: .leading, spacing: 8) {
                            HStack(spacing: 8) {
                                Button {
                                    dismiss()
                                } label: {
                                    Image(systemName: "xmark")
                                        .kardsFont(13, weight: .bold)
                                        .foregroundStyle(.white)
                                        .frame(width: 36, height: 36)
                                        .background(.ultraThinMaterial, in: Circle())
                                        .overlay(Circle().strokeBorder(.white.opacity(0.18), lineWidth: 1))
                                }
                                .accessibilityLabel("Fermer")

                                Button {
                                    camera.toggleTorch()
                                } label: {
                                    Image(systemName: camera.isTorchOn ? "bolt.fill" : "bolt.slash.fill")
                                        .kardsFont(13, weight: .bold)
                                        .foregroundStyle(camera.isTorchOn ? KardsTokens.onAccentColor(for: .perso) : .white)
                                        .frame(width: 36, height: 36)
                                        .background(camera.isTorchOn ? KardsTokens.accent(.perso) : Color.black.opacity(0.45), in: Circle())
                                        .overlay(Circle().strokeBorder(.white.opacity(0.18), lineWidth: 1))
                                }
                                .accessibilityLabel(camera.isTorchOn ? "Éteindre la lampe" : "Allumer la lampe")

                                Button {
                                    showProCameraSettingsSheet = true
                                    Haptics.selection()
                                } label: {
                                    Image(systemName: "slider.horizontal.3")
                                        .kardsFont(13, weight: .bold)
                                        .foregroundStyle(.white)
                                        .frame(width: 36, height: 36)
                                        .background(.ultraThinMaterial, in: Circle())
                                        .overlay(Circle().strokeBorder(.white.opacity(0.18), lineWidth: 1))
                                }
                                .accessibilityLabel("Réglages")

                                Button {
                                    showOBSConfigSheet = true
                                } label: {
                                    let obsActive = obsServer.isCloudRelayEnabled || obsServer.isRunning
                                    Label(obsServer.isCloudRelayEnabled ? "OBS 4G/5G" : (obsServer.isRunning ? "OBS Wi-Fi" : "OBS"), systemImage: "dot.radiowaves.left.and.right")
                                        .kardsFont(11, weight: .bold)
                                        .lineLimit(1)
                                        .fixedSize()
                                        .foregroundStyle(obsActive ? KardsTokens.onAccentColor(for: .pro) : .white)
                                        .padding(.horizontal, 11)
                                        .frame(height: 36)
                                        .background(obsActive ? KardsTokens.gain : Color.black.opacity(0.45), in: Capsule())
                                        .overlay(Capsule().strokeBorder(.white.opacity(0.18), lineWidth: 1))
                                }
                            }

                            if camera.isRecording {
                                HStack(spacing: 6) {
                                    Circle()
                                        .fill(KardsTokens.loss)
                                        .frame(width: 8, height: 8)
                                        .shadow(color: KardsTokens.loss, radius: 5)
                                    Text("REC · \(formatDuration(camera.recordingSeconds))")
                                        .font(.system(.caption, design: .rounded, weight: .bold).monospacedDigit())
                                        .foregroundStyle(.white)
                                }
                                .padding(.horizontal, 11)
                                .padding(.vertical, 6)
                                .background(Color.black.opacity(0.72), in: Capsule())
                                .overlay(Capsule().strokeBorder(KardsTokens.loss.opacity(0.55), lineWidth: 1))
                            }
                        }

                        Spacer()

                        // SMALL COMPACT TOP-RIGHT HUD (Cotes & Rentabilité Booster)
                        compactTopRightHUD
                    }
                    .padding(.horizontal, 12)
                    .padding(.top, 10)

                    Spacer()

                    if let toast = toastMessage {
                        Text(toast)
                            .font(.caption.bold())
                            .foregroundStyle(KardsTokens.onAccent)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 7)
                            .background(KardsTokens.accent().opacity(0.92), in: Capsule())
                    }

                    if isExportingBurnIn {
                        HStack(spacing: 8) {
                            ProgressView().tint(.white)
                            Text("Incrustation du filtre cotes dans la vidéo…")
                                .font(.caption.bold())
                                .foregroundStyle(.white)
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 9)
                        .background(.black.opacity(0.8), in: Capsule())
                    }

                    // Bottom Control Dock: Booster Start Price + Auto-Scan + Quick Hits + Record Button
                    bottomControlDock
                }
            }
            .onAppear {
                UIApplication.shared.isIdleTimerDisabled = true
                if !obsServer.isRunning {
                    obsServer.start(port: 8787)
                }
                obsServer.updateState(currentState)
                camera.onSampleFrameForAutoQuote = { cgImage in
                    Task { await analyzeLiveFrameForCardQuote(cgImage) }
                }
                camera.onRecordingFinished = { rawURL in
                    Task { await burnInHUDAndSave(rawURL: rawURL) }
                }
                camera.recordOnStart = autoStartRecording
                camera.startSession()
            }
            .onDisappear {
                UIApplication.shared.isIdleTimerDisabled = false
                camera.stopSession()
            }
            .onChange(of: boosterPriceText) { _, _ in obsServer.updateState(currentState) }
            .onChange(of: boosterTitle) { _, _ in obsServer.updateState(currentState) }
            .onChange(of: boostersCount) { _, _ in obsServer.updateState(currentState) }
            .onChange(of: hits) { _, _ in obsServer.updateState(currentState) }
            .onChange(of: soundEnabled) { _, _ in obsServer.updateState(currentState) }
            .sheet(isPresented: $showOBSConfigSheet) {
                obsBridgeSetupSheet
            }
            .sheet(isPresented: $showProCameraSettingsSheet) {
                ProCameraSettingsSheet(
                    settings: Binding(
                        get: { camera.proSettings },
                        set: { camera.updateProSettings($0) }
                    )
                )
            }
            .sheet(isPresented: $showManualHitSheet) {
                manualHitInputSheet
            }
            .sheet(isPresented: $showShareExportedVideo) {
                if let url = exportedMP4URL {
                    ShareSheet(activityItems: [url])
                }
            }
        }
    }

    // MARK: - Small Top-Right HUD (Written Small in Top-Right Corner)
}
