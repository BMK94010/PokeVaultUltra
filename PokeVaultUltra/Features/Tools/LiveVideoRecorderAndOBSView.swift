import SwiftUI
import SwiftData
import AVFoundation
import AudioToolbox
import CoreImage
import UIKit

// MARK: - Pro Camera Settings for TikTok 9:16, Live OBS USB & Photo Vinted HD

enum ProCameraPreset: String, CaseIterable, Identifiable, Codable {
    case tiktok1Booster = "TikTok 1 Booster"
    case liveOBSUSB = "Live OBS USB"
    case photoVintedHD = "Photo Vinted HD"

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .tiktok1Booster: return "music.note.tv.fill"
        case .liveOBSUSB: return "dot.radiowaves.left.and.right"
        case .photoVintedHD: return "camera.aperture"
        }
    }
}

enum ProWhiteBalancePreset: String, CaseIterable, Identifiable, Codable {
    case auto = "Auto"
    case studio5500K = "Studio 5500K"
    case coolLED6500K = "LED 6500K"
    case warm4000K = "Chaude 4000K"

    var id: String { rawValue }

    var kelvin: Float? {
        switch self {
        case .auto: return nil
        case .studio5500K: return 5500
        case .coolLED6500K: return 6500
        case .warm4000K: return 4000
        }
    }
}

enum ProColorLook: String, CaseIterable, Identifiable, Codable {
    case natural = "Naturel"
    case studioPokePoka = "Studio PokéPoka"
    case holoPop = "Holo Pop"

    var id: String { rawValue }
}

enum ProStabilizationMode: String, CaseIterable, Identifiable, Codable {
    case off = "Off"
    case standard = "Standard"
    case cinematic = "Cinématique"

    var id: String { rawValue }

    var avMode: AVCaptureVideoStabilizationMode {
        switch self {
        case .off: return .off
        case .standard: return .standard
        case .cinematic: return .cinematic
        }
    }
}

struct ProCameraSettings: Codable, Equatable {
    var preset: ProCameraPreset = .tiktok1Booster
    var lockAFAE: Bool = false
    var exposureEV: Float = 0.0
    var whiteBalance: ProWhiteBalancePreset = .auto
    var zoomFactor: Double = 1.0
    var torchLevel: Float = 0.0
    var targetFPS: Int = 60
    var stabilization: ProStabilizationMode = .cinematic
    var colorLook: ProColorLook = .studioPokePoka
    var showGrid3x3: Bool = false
    var showTikTokSafeZone: Bool = true
    var obsStream1080p: Bool = false
    var obsJPEGQuality: Double = 0.70

    private static let storageKey = "pv.proCameraSettings.v1"

    static func load() -> ProCameraSettings {
        guard let data = UserDefaults.standard.data(forKey: storageKey),
              let decoded = try? JSONDecoder().decode(ProCameraSettings.self, from: data) else {
            return ProCameraSettings()
        }
        return decoded
    }

    func save() {
        if let data = try? JSONEncoder().encode(self) {
            UserDefaults.standard.set(data, forKey: Self.storageKey)
        }
    }

    mutating func applyPreset(_ p: ProCameraPreset) {
        preset = p
        switch p {
        case .tiktok1Booster:
            targetFPS = 60
            stabilization = .cinematic
            colorLook = .studioPokePoka
            whiteBalance = .auto
            exposureEV = -0.1
            lockAFAE = false
            showTikTokSafeZone = true
            showGrid3x3 = false
            obsStream1080p = false
            obsJPEGQuality = 0.72
        case .liveOBSUSB:
            targetFPS = 30
            stabilization = .standard
            colorLook = .studioPokePoka
            whiteBalance = .studio5500K
            exposureEV = -0.2
            lockAFAE = true
            showTikTokSafeZone = false
            showGrid3x3 = false
            obsStream1080p = true
            obsJPEGQuality = 0.75
        case .photoVintedHD:
            targetFPS = 30
            stabilization = .off
            colorLook = .natural
            whiteBalance = .studio5500K
            exposureEV = 0.0
            lockAFAE = false
            showTikTokSafeZone = false
            showGrid3x3 = true
            obsStream1080p = true
            obsJPEGQuality = 0.85
        }
    }
}

// MARK: - Live 9:16 Booster Video Recorder + Auto Card Quote Recognition Controller

final class LiveBoosterCameraController: NSObject, ObservableObject, AVCaptureFileOutputRecordingDelegate, AVCaptureVideoDataOutputSampleBufferDelegate {
    @Published var isRunning = false
    @Published var isRecording = false
    @Published var isTorchOn = false
    @Published var isAutoScanEnabled = true
    @Published var recordingSeconds: Int = 0
    @Published var lastRecordedURL: URL? = nil
    @Published var statusText: String = "Prêt · Montre une carte pour mettre à jour la cote auto"
    @Published var proSettings: ProCameraSettings = ProCameraSettings.load()

    let session = AVCaptureSession()
    private let sessionQueue = DispatchQueue(label: "com.pokevault.livevideo.session")
    private let videoDataQueue = DispatchQueue(label: "com.pokevault.livevideo.frames")
    private let movieOutput = AVCaptureMovieFileOutput()
    private let videoDataOutput = AVCaptureVideoDataOutput()
    private let ciContext = CIContext(options: [.useSoftwareRenderer: false])

    private var isConfigured = false
    private var recordingTimer: Timer?
    private var lastFrameAnalysisDate: Date = .distantPast
    private var lastStreamFrameDate: Date = .distantPast
    private var isAnalyzingFrame = false
    private let srgbColorSpace = CGColorSpaceCreateDeviceRGB()

    /// Called on MainActor when a CGImage frame is ready for live OCR/card matching
    var onSampleFrameForAutoQuote: ((CGImage) -> Void)?
    /// Called on MainActor when raw video file finishes recording
    var onRecordingFinished: ((URL) -> Void)?

    func startSession() {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            configureAndStart()
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { [weak self] granted in
                if granted {
                    self?.configureAndStart()
                }
            }
        default:
            break
        }
    }

    private func configureAndStart() {
        sessionQueue.async { [weak self] in
            guard let self else { return }
            if !self.isConfigured {
                self.session.beginConfiguration()
                self.session.sessionPreset = .hd1920x1080

                if let cam = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back),
                   let camInput = try? AVCaptureDeviceInput(device: cam),
                   self.session.canAddInput(camInput) {
                    self.session.addInput(camInput)
                }

                if let mic = AVCaptureDevice.default(for: .audio),
                   let micInput = try? AVCaptureDeviceInput(device: mic),
                   self.session.canAddInput(micInput) {
                    self.session.addInput(micInput)
                }

                if self.session.canAddOutput(self.movieOutput) {
                    self.session.addOutput(self.movieOutput)
                }

                self.videoDataOutput.alwaysDiscardsLateVideoFrames = true
                self.videoDataOutput.setSampleBufferDelegate(self, queue: self.videoDataQueue)
                if self.session.canAddOutput(self.videoDataOutput) {
                    self.session.addOutput(self.videoDataOutput)
                }

                self.session.commitConfiguration()
                self.isConfigured = true
            }

            if !self.session.isRunning {
                self.session.startRunning()
            }
            self.applyProSettingsInternal(self.proSettings)
            DispatchQueue.main.async {
                self.isRunning = self.session.isRunning
            }
        }
    }

    func stopSession() {
        sessionQueue.async { [weak self] in
            guard let self else { return }
            if self.movieOutput.isRecording {
                self.movieOutput.stopRecording()
            }
            if self.session.isRunning {
                self.session.stopRunning()
            }
            DispatchQueue.main.async {
                self.isRunning = false
                self.isRecording = false
                self.recordingTimer?.invalidate()
            }
        }
    }

    func updateProSettings(_ newSettings: ProCameraSettings) {
        proSettings = newSettings
        newSettings.save()
        sessionQueue.async { [weak self] in
            self?.applyProSettingsInternal(newSettings)
        }
    }

    private func applyProSettingsInternal(_ s: ProCameraSettings) {
        guard let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back) else { return }
        do {
            try device.lockForConfiguration()
            // Focus & Exposure Lock
            let focusMode: AVCaptureDevice.FocusMode = s.lockAFAE ? .locked : .continuousAutoFocus
            if device.isFocusModeSupported(focusMode) {
                device.focusMode = focusMode
            }
            let expMode: AVCaptureDevice.ExposureMode = s.lockAFAE ? .locked : .continuousAutoExposure
            if device.isExposureModeSupported(expMode) {
                device.exposureMode = expMode
            }
            // Exposure EV bias
            let clampedEV = max(device.minExposureTargetBias, min(device.maxExposureTargetBias, s.exposureEV))
            device.setExposureTargetBias(clampedEV, completionHandler: nil)

            // White Balance
            if let kelvin = s.whiteBalance.kelvin, device.isWhiteBalanceModeSupported(.locked) {
                let tt = AVCaptureDevice.WhiteBalanceTemperatureAndTintValues(temperature: kelvin, tint: 0)
                var gains = device.deviceWhiteBalanceGains(for: tt)
                let maxGain = device.maxWhiteBalanceGain
                gains.redGain = max(1.0, min(maxGain, gains.redGain))
                gains.greenGain = max(1.0, min(maxGain, gains.greenGain))
                gains.blueGain = max(1.0, min(maxGain, gains.blueGain))
                device.setWhiteBalanceModeLocked(with: gains, completionHandler: nil)
            } else if device.isWhiteBalanceModeSupported(.continuousAutoWhiteBalance) {
                device.whiteBalanceMode = .continuousAutoWhiteBalance
            }

            // Zoom
            let maxZoom = min(6.0, device.activeFormat.videoMaxZoomFactor)
            device.videoZoomFactor = max(1.0, min(maxZoom, CGFloat(s.zoomFactor)))

            // Graduated Torch
            if device.hasTorch {
                if s.torchLevel > 0.02 {
                    try? device.setTorchModeOn(level: max(0.05, min(1.0, s.torchLevel)))
                    DispatchQueue.main.async { self.isTorchOn = true }
                } else if device.torchMode != .off {
                    device.torchMode = .off
                    DispatchQueue.main.async { self.isTorchOn = false }
                }
            }

            // Target FPS (30 or 60)
            let desiredFPS = Double(s.targetFPS)
            let supported = device.activeFormat.videoSupportedFrameRateRanges.contains {
                $0.minFrameRate <= desiredFPS && desiredFPS <= $0.maxFrameRate
            }
            if supported {
                let frameDur = CMTime(value: 1, timescale: CMTimeScale(s.targetFPS))
                device.activeVideoMinFrameDuration = frameDur
                device.activeVideoMaxFrameDuration = frameDur
            }

            device.unlockForConfiguration()
        } catch {}

        if let conn = self.movieOutput.connection(with: .video), conn.isVideoStabilizationSupported {
            conn.preferredVideoStabilizationMode = s.stabilization.avMode
        }
    }

    func toggleTorch() {
        sessionQueue.async { [weak self] in
            guard let self,
                  let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back),
                  device.hasTorch else { return }
            let next = !self.isTorchOn
            try? device.lockForConfiguration()
            if next {
                try? device.setTorchModeOn(level: 0.6)
            } else {
                device.torchMode = .off
            }
            device.unlockForConfiguration()
            DispatchQueue.main.async { self.isTorchOn = next }
        }
    }

    func startRecording() {
        sessionQueue.async { [weak self] in
            guard let self, !self.movieOutput.isRecording else { return }
            if let conn = self.movieOutput.connection(with: .video), conn.isVideoRotationAngleSupported(90) {
                conn.videoRotationAngle = 90
            }
            let outURL = FileManager.default.temporaryDirectory
                .appendingPathComponent("PokeVault_Raw_\(Int(Date().timeIntervalSince1970)).mov")
            try? FileManager.default.removeItem(at: outURL)
            self.movieOutput.startRecording(to: outURL, recordingDelegate: self)
            DispatchQueue.main.async {
                self.isRecording = true
                self.recordingSeconds = 0
                self.recordingTimer?.invalidate()
                self.recordingTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
                    self?.recordingSeconds += 1
                }
            }
        }
    }

    func stopRecording() {
        sessionQueue.async { [weak self] in
            guard let self, self.movieOutput.isRecording else { return }
            self.movieOutput.stopRecording()
        }
    }

    // MARK: - AVCaptureFileOutputRecordingDelegate

    func fileOutput(
        _ output: AVCaptureFileOutput,
        didFinishRecordingTo outputFileURL: URL,
        from connections: [AVCaptureConnection],
        error: Error?
    ) {
        DispatchQueue.main.async {
            self.isRecording = false
            self.recordingTimer?.invalidate()
            if error == nil {
                self.lastRecordedURL = outputFileURL
                self.onRecordingFinished?(outputFileURL)
            } else {
                self.statusText = "Erreur enregistrement : \(error?.localizedDescription ?? "inconnue")"
            }
        }
    }

    // MARK: - AVCaptureVideoDataOutputSampleBufferDelegate (Live Auto Card Recognition)

    func captureOutput(
        _ output: AVCaptureOutput,
        didOutput sampleBuffer: CMSampleBuffer,
        from connection: AVCaptureConnection
    ) {
        guard let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        let now = Date()

        // 1. Live 9:16 HD MJPEG Camera Stream directly to OBS Studio (~25 FPS over USB or Wi-Fi)
        if OBSLocalHTTPServer.shared.hasActiveVideoClients,
           now.timeIntervalSince(lastStreamFrameDate) >= 0.04 {
            lastStreamFrameDate = now
            var oriented = CIImage(cvPixelBuffer: pixelBuffer).oriented(.right)
            // Apply real-time CoreImage color look if selected
            switch proSettings.colorLook {
            case .natural:
                break
            case .studioPokePoka:
                oriented = oriented.applyingFilter("CIColorControls", parameters: [
                    kCIInputContrastKey: 1.07,
                    kCIInputSaturationKey: 1.12,
                    kCIInputBrightnessKey: 0.02
                ])
            case .holoPop:
                oriented = oriented.applyingFilter("CIColorControls", parameters: [
                    kCIInputContrastKey: 1.15,
                    kCIInputSaturationKey: 1.24,
                    kCIInputBrightnessKey: 0.03
                ])
            }
            let targetW: CGFloat = proSettings.obsStream1080p ? 1080.0 : 720.0
            let scale = min(1.0, targetW / max(1.0, oriented.extent.width))
            let resized = scale < 0.99
                ? oriented.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
                : oriented
            let q = max(0.45, min(0.92, proSettings.obsJPEGQuality))
            if let jpeg = ciContext.jpegRepresentation(
                of: resized,
                colorSpace: srgbColorSpace,
                options: [kCGImageDestinationLossyCompressionQuality as CIImageRepresentationOption: q]
            ) {
                OBSLocalHTTPServer.shared.pushLiveCameraJPEG(jpeg)
            }
        }

        // 2. Live Auto Card Quote Recognition (~1 FPS, zero conflict with streaming!)
        guard isAutoScanEnabled, !isAnalyzingFrame else { return }
        guard now.timeIntervalSince(lastFrameAnalysisDate) >= 0.95 else { return }

        lastFrameAnalysisDate = now
        isAnalyzingFrame = true

        let ciImage = CIImage(cvPixelBuffer: pixelBuffer).oriented(.right)
        guard let cgImage = ciContext.createCGImage(ciImage, from: ciImage.extent) else {
            isAnalyzingFrame = false
            return
        }

        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.onSampleFrameForAutoQuote?(cgImage)
            // Release lock after a brief guard window; caller also throttles async work
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.85) {
                self.isAnalyzingFrame = false
            }
        }
    }
}

// MARK: - Preview Layer Wrapper

struct LiveBoosterPreviewLayerView: UIViewRepresentable {
    let session: AVCaptureSession

    func makeUIView(context: Context) -> PreviewUIView {
        let view = PreviewUIView()
        view.previewLayer.session = session
        view.previewLayer.videoGravity = .resizeAspectFill
        return view
    }

    func updateUIView(_ uiView: PreviewUIView, context: Context) {}

    final class PreviewUIView: UIView {
        override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
        var previewLayer: AVCaptureVideoPreviewLayer { layer as! AVCaptureVideoPreviewLayer }
    }
}

// MARK: - Main View: 9:16 Video Recorder with Top-Right Quotes HUD + OBS PC Bridge

struct LiveVideoRecorderAndOBSView: View {
    @Environment(AppContainer.self) private var container
    @Environment(\.dismiss) private var dismiss

    @StateObject private var camera = LiveBoosterCameraController()
    @StateObject private var obsServer = OBSLocalHTTPServer.shared

    @State private var boosterTitle: String = "Booster 30e Anniversaire"
    @State private var boosterPriceText: String = "5.50"
    @State private var boostersCount: Int = 1
    @State private var hits: [OBSLiveHit] = []
    @State private var soundEnabled: Bool = true
    @State private var detectedCardIdsInBooster: Set<String> = []
    @State private var isExportingBurnIn = false
    @State private var exportedMP4URL: URL? = nil
    @State private var showShareExportedVideo = false
    @State private var showOBSConfigSheet = false
    @State private var showProCameraSettingsSheet = false
    @State private var showManualHitSheet = false
    @State private var manualHitName = ""
    @State private var manualHitPrice = ""
    @State private var toastMessage: String? = nil

    private var currentState: OBSLiveOverlayState {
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
                        // Top-left minimal controls
                        VStack(alignment: .leading, spacing: 8) {
                            HStack(spacing: 8) {
                                Button {
                                    dismiss()
                                } label: {
                                    Image(systemName: "xmark")
                                        .font(.caption.bold())
                                        .foregroundStyle(.white)
                                        .padding(9)
                                        .background(.black.opacity(0.6), in: Circle())
                                }
                                .accessibilityLabel("Fermer")

                                Button {
                                    camera.toggleTorch()
                                } label: {
                                    Image(systemName: camera.isTorchOn ? "bolt.fill" : "bolt.slash.fill")
                                        .font(.caption.bold())
                                        .foregroundStyle(camera.isTorchOn ? .black : .white)
                                        .padding(9)
                                        .background(camera.isTorchOn ? KardsTokens.warning : Color.black.opacity(0.6), in: Circle())
                                }

                                Button {
                                    showProCameraSettingsSheet = true
                                    Haptics.selection()
                                } label: {
                                    Image(systemName: "slider.horizontal.3")
                                        .font(.caption.bold())
                                        .foregroundStyle(.white)
                                        .padding(9)
                                        .background(.black.opacity(0.65), in: Circle())
                                }
                                .accessibilityLabel("Réglages")

                                Button {
                                    showOBSConfigSheet = true
                                } label: {
                                    let obsActive = obsServer.isCloudRelayEnabled || obsServer.isRunning
                                    Label(obsServer.isCloudRelayEnabled ? "OBS 4G/5G" : (obsServer.isRunning ? "OBS Wi-Fi" : "OBS"), systemImage: "dot.radiowaves.left.and.right")
                                        .font(.caption2.bold())
                                        .foregroundStyle(KardsTokens.onAccent)
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 7)
                                        .background(obsActive ? KardsTokens.gain : Color.black.opacity(0.65), in: Capsule())
                                }
                            }

                            if camera.isRecording {
                                HStack(spacing: 6) {
                                    Circle().fill(KardsTokens.loss).frame(width: 8, height: 8)
                                    Text(formatDuration(camera.recordingSeconds))
                                        .font(.caption.monospacedDigit().bold())
                                        .foregroundStyle(.white)
                                }
                                .padding(.horizontal, 10)
                                .padding(.vertical, 5)
                                .background(.black.opacity(0.7), in: Capsule())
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

    private var compactTopRightHUD: some View {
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

    private var bottomControlDock: some View {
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
    private func analyzeLiveFrameForCardQuote(_ cgImage: CGImage) async {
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

    private func addHit(name: String, set: String, quote: Double) {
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
    private func burnInHUDAndSave(rawURL: URL) async {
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

    private var obsBridgeSetupSheet: some View {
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
                .listRowBackground(KardsTokens.surface)
            }
            .kardsListStyle()
            .navigationTitle("Connexion OBS")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Fermer") { showOBSConfigSheet = false }
                }
            }
        }
    }

    private var manualHitInputSheet: some View {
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
                .listRowBackground(KardsTokens.surface)
            }
            .kardsListStyle()
            .navigationTitle("Nouveau hit")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Annuler") { showManualHitSheet = false }
                }
            }
        }
    }

    private func formatDuration(_ sec: Int) -> String {
        String(format: "%02d:%02d", sec / 60, sec % 60)
    }

    private func showToast(_ msg: String) {
        KardsMotion.animate { toastMessage = msg }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.4) {
            KardsMotion.animate {
                if toastMessage == msg { toastMessage = nil }
            }
        }
    }
}

// MARK: - Visual Guides (Rule of Thirds & TikTok/Shorts Safe Zone — Never Burned Into MP4)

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
                    .font(.system(size: 8.5, weight: .bold))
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
                        ForEach(ProCameraPreset.allCases) { preset in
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
                .listRowBackground(KardsTokens.surface)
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
