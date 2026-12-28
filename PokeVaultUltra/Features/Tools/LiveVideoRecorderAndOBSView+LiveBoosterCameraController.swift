import SwiftUI
import SwiftData
import AVFoundation
import AudioToolbox
import CoreImage
import UIKit

final class LiveBoosterCameraController: NSObject, ObservableObject, AVCaptureFileOutputRecordingDelegate, AVCaptureVideoDataOutputSampleBufferDelegate {
    @Published var isRunning = false
    @Published var cameraError: String?
    @Published var isRecording = false
    @Published var isTorchOn = false
    @Published var isAutoScanEnabled = true {
        didSet {
            let enabled = isAutoScanEnabled
            videoDataQueue.async { self.scanFrames = enabled }
        }
    }
    private var scanFrames = true
    @Published var recordingSeconds: Int = 0
    @Published var lastRecordedURL: URL? = nil
    @Published var statusText: String = "Prêt · Montre une carte pour mettre à jour la cote auto"
    @Published private(set) var proSettings: ProCameraSettings
    private var frameSettings: ProCameraSettings
    private let streamServer: OBSLocalHTTPServer

    @MainActor override init() {
        let settings = ProCameraSettings.load()
        proSettings = settings
        frameSettings = settings
        streamServer = .shared
        super.init()
    }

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
    @MainActor var onSampleFrameForAutoQuote: (@MainActor (CGImage) async -> Void)?
    /// Called on MainActor when raw video file finishes recording
    var onRecordingFinished: ((URL) -> Void)?
    /// Starts recording as soon as the session runs (dock Studio button: one tap = record).
    var recordOnStart = false

    @MainActor func startSession() async {
        cameraError = nil
        let granted = await AVCaptureDevice.requestAccess(for: .video)
        guard !Task.isCancelled else { return }
        guard granted else {
            cameraError = "Autorise la caméra dans les réglages de l’iPhone, puis rouvre la caméra."
            return
        }
        configureAndStart()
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
                self.isConfigured = self.movieOutput.connection(with: .video) != nil
                guard self.isConfigured else {
                    DispatchQueue.main.async { self.cameraError = "Caméra indisponible. Ferme cet écran et réessaie." }
                    return
                }
            }

            if !self.session.isRunning {
                self.session.startRunning()
            }
            self.applyProSettingsInternal(ProCameraSettings.load())
            if self.recordOnStart && self.session.isRunning {
                self.recordOnStart = false
                self.startRecording()
            }
            let running = self.session.isRunning
            DispatchQueue.main.async {
                self.isRunning = running
                if !running { self.cameraError = "La caméra n’a pas démarré. Ferme cet écran et réessaie." }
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
        videoDataQueue.async { [weak self] in self?.frameSettings = newSettings }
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
            guard let self, !self.movieOutput.isRecording, self.movieOutput.connection(with: .video) != nil else { return }
            if let conn = self.movieOutput.connection(with: .video), conn.isVideoRotationAngleSupported(90) {
                conn.videoRotationAngle = 90
            }
            let outURL = FileManager.default.temporaryDirectory
                .appendingPathComponent("PokeVault_Raw_\(UUID().uuidString).mov")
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

    private func finishAnalysis() {
        videoDataQueue.async { [weak self] in self?.isAnalyzingFrame = false }
    }

    func captureOutput(
        _ output: AVCaptureOutput,
        didOutput sampleBuffer: CMSampleBuffer,
        from connection: AVCaptureConnection
    ) {
        guard let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        let now = Date()

        // 1. Live 9:16 HD MJPEG Camera Stream directly to OBS Studio (~25 FPS over USB or Wi-Fi)
        if streamServer.hasActiveVideoClients,
           now.timeIntervalSince(lastStreamFrameDate) >= 0.04 {
            lastStreamFrameDate = now
            var oriented = CIImage(cvPixelBuffer: pixelBuffer).oriented(.right)
            // Apply real-time CoreImage color look if selected
            switch frameSettings.colorLook {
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
            let targetW: CGFloat = frameSettings.obsStream1080p ? 1080.0 : 720.0
            let scale = min(1.0, targetW / max(1.0, oriented.extent.width))
            let resized = scale < 0.99
                ? oriented.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
                : oriented
            let q = max(0.45, min(0.92, frameSettings.obsJPEGQuality))
            if let jpeg = ciContext.jpegRepresentation(
                of: resized,
                colorSpace: srgbColorSpace,
                options: [kCGImageDestinationLossyCompressionQuality as CIImageRepresentationOption: q]
            ) {
                streamServer.pushLiveCameraJPEG(jpeg)
            }
        }

        // 2. Live Auto Card Quote Recognition (~1 FPS, zero conflict with streaming!)
        guard scanFrames, !isAnalyzingFrame else { return }
        guard now.timeIntervalSince(lastFrameAnalysisDate) >= 0.95 else { return }

        lastFrameAnalysisDate = now
        isAnalyzingFrame = true

        let ciImage = CIImage(cvPixelBuffer: pixelBuffer).oriented(.right)
        guard let cgImage = ciContext.createCGImage(ciImage, from: ciImage.extent) else {
            isAnalyzingFrame = false
            return
        }

        Task { @MainActor [weak self] in
            guard let self else { return }
            defer { self.finishAnalysis() }
            guard isAutoScanEnabled else { return }
            await onSampleFrameForAutoQuote?(cgImage)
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
