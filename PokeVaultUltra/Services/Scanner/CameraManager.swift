import Foundation
import AVFoundation
import UIKit
import Observation

@Observable
@MainActor
final class CameraManager: NSObject {
    nonisolated(unsafe) let session = AVCaptureSession()
    var isRunning: Bool = false
    /// 0 = Off, 1 = 30% Anti-Reflet Sleeve, 2 = 100% Max
    var torchLevelStep: Int = 0
    var isTorchOn: Bool { torchLevelStep > 0 }
    var zoomFactor: CGFloat = 1.0
    var exposureBias: Float = -0.35
    var permissionDenied: Bool = false
    var errorMessage: String?

    private let sessionQueue = DispatchQueue(label: "com.pokevault.camera.session")
    private let outputQueue = DispatchQueue(label: "com.pokevault.camera.output")
    private nonisolated(unsafe) var videoDevice: AVCaptureDevice?
    private nonisolated(unsafe) var isConfigured = false
    private var lastFrameTime: CFAbsoluteTime = 0
    var thermalLabel: String = "Nominal · 100%"

    var onSampleBuffer: ((CVPixelBuffer) -> Void)?

    func start() async {
        let status = AVCaptureDevice.authorizationStatus(for: .video)
        switch status {
        case .authorized:
            configureAndRun()
        case .notDetermined:
            let granted = await AVCaptureDevice.requestAccess(for: .video)
            if granted {
                configureAndRun()
            } else {
                permissionDenied = true
                errorMessage = AppError.cameraPermissionDenied.localizedDescription
            }
        default:
            permissionDenied = true
            errorMessage = AppError.cameraPermissionDenied.localizedDescription
        }
    }

    func stop() {
        sessionQueue.async { [weak self] in
            guard let self, self.session.isRunning else { return }
            self.session.stopRunning()
            Task { @MainActor in self.isRunning = false }
        }
    }

    /// Cycles Off → 30% (Anti-Reflet Sleeve) → 100%
    func toggleTorch() {
        guard let device = videoDevice, device.hasTorch else { return }
        let nextStep = (torchLevelStep + 1) % 3
        do {
            try device.lockForConfiguration()
            switch nextStep {
            case 0:
                device.torchMode = .off
            case 1:
                try device.setTorchModeOn(level: 0.30)
            default:
                try device.setTorchModeOn(level: 1.0)
            }
            device.unlockForConfiguration()
            torchLevelStep = nextStep
            Haptics.selection()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func toggleZoom() {
        guard let device = videoDevice else { return }
        let maxZoom = device.activeFormat.videoMaxZoomFactor
        let target: CGFloat
        if zoomFactor < 1.4 {
            target = min(1.5, maxZoom)
        } else if zoomFactor < 1.9 {
            target = min(2.0, maxZoom)
        } else {
            target = 1.0
        }
        do {
            try device.lockForConfiguration()
            device.ramp(toVideoZoomFactor: target, withRate: 8.0)
            device.unlockForConfiguration()
            zoomFactor = target
            Haptics.selection()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    /// #5 Live Exposure Bias slider (-2.0 EV to +1.0 EV) for shiny sleeves & bright overhead LEDs
    func setExposureBias(_ bias: Float) {
        guard let device = videoDevice else { return }
        let clamped = max(device.minExposureTargetBias, min(device.maxExposureTargetBias, bias))
        do {
            try device.lockForConfiguration()
            device.setExposureTargetBias(clamped, completionHandler: nil)
            device.unlockForConfiguration()
            exposureBias = clamped
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    /// #5 Tap-to-Focus at normalized device point
    func focus(at point: CGPoint) {
        guard let device = videoDevice else { return }
        do {
            try device.lockForConfiguration()
            if device.isFocusPointOfInterestSupported {
                device.focusPointOfInterest = point
                device.focusMode = .autoFocus
            }
            if device.isExposurePointOfInterestSupported {
                device.exposurePointOfInterest = point
                device.exposureMode = .continuousAutoExposure
            }
            device.unlockForConfiguration()
            Haptics.selection()
        } catch {}
    }

    private func configureAndRun() {
        sessionQueue.async { [weak self] in
            guard let self else { return }
            if !self.isConfigured {
                self.session.beginConfiguration()
                self.session.sessionPreset = .hd1920x1080 // 1080p SOTA crisp text + low GPU memory (<180 MB)

                // Prefer iPhone Pro Triple Camera for automatic Macro switching on sleeves & card numbers
                let device = AVCaptureDevice.default(.builtInTripleCamera, for: .video, position: .back)
                    ?? AVCaptureDevice.default(.builtInDualWideCamera, for: .video, position: .back)
                    ?? AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back)

                guard let device,
                      let input = try? AVCaptureDeviceInput(device: device),
                      self.session.canAddInput(input) else {
                    self.session.commitConfiguration()
                    Task { @MainActor in
                        self.errorMessage = AppError.cameraSetupFailed("Caméra arrière indisponible (Simulateur ?).").localizedDescription
                    }
                    return
                }

                if (try? device.lockForConfiguration()) != nil {
                    if device.isFocusModeSupported(.continuousAutoFocus) {
                        device.focusMode = .continuousAutoFocus
                    }
                    if device.isAutoFocusRangeRestrictionSupported {
                        device.autoFocusRangeRestriction = .near
                    }
                    if device.isExposureModeSupported(.continuousAutoExposure) {
                        device.exposureMode = .continuousAutoExposure
                        // Slight negative exposure bias (-0.35 EV) prevents specular white clipping on Holo/Sleeves
                        let bias = max(device.minExposureTargetBias, min(device.maxExposureTargetBias, -0.35))
                        device.setExposureTargetBias(bias, completionHandler: nil)
                    }
                    device.unlockForConfiguration()
                }

                self.videoDevice = device
                self.session.addInput(input)

                let output = AVCaptureVideoDataOutput()
                output.videoSettings = [
                    kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA
                ]
                output.alwaysDiscardsLateVideoFrames = true
                output.setSampleBufferDelegate(self, queue: self.outputQueue)
                if self.session.canAddOutput(output) {
                    self.session.addOutput(output)
                }

                self.session.commitConfiguration()
                self.isConfigured = true
            }

            if !self.session.isRunning {
                self.session.startRunning()
                Task { @MainActor in self.isRunning = true }
            }
        }
    }
}

extension CameraManager: AVCaptureVideoDataOutputSampleBufferDelegate {
    nonisolated func captureOutput(
        _ output: AVCaptureOutput,
        didOutput sampleBuffer: CMSampleBuffer,
        from connection: AVCaptureConnection
    ) {
        let now = CFAbsoluteTimeGetCurrent()
        let profile = ThermalGovernor.shared.currentProfile
        Task { @MainActor in
            if self.thermalLabel != profile.label {
                self.thermalLabel = profile.label
            }
            guard profile.allowAutoInference else { return }
            guard now - self.lastFrameTime >= profile.minFrameInterval else { return }
            self.lastFrameTime = now
            if let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) {
                self.onSampleBuffer?(pixelBuffer)
            }
        }
    }
}
