import Foundation
import AVFoundation
import UIKit
import Observation

@Observable
@MainActor
final class CameraManager: NSObject {
    nonisolated(unsafe) let session = AVCaptureSession()
    var isRunning: Bool = false
    var isTorchOn: Bool = false
    var zoomFactor: CGFloat = 1.0
    var permissionDenied: Bool = false
    var errorMessage: String?

    private let sessionQueue = DispatchQueue(label: "com.pokevault.camera.session")
    private let outputQueue = DispatchQueue(label: "com.pokevault.camera.output")
    private nonisolated(unsafe) var videoDevice: AVCaptureDevice?
    private nonisolated(unsafe) var isConfigured = false
    private var lastFrameTime: CFAbsoluteTime = 0
    private let throttleInterval: CFAbsoluteTime = 0.35 // 350 ms OCR throttle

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

    func toggleTorch() {
        guard let device = videoDevice, device.hasTorch else { return }
        do {
            try device.lockForConfiguration()
            device.torchMode = isTorchOn ? .off : .on
            device.unlockForConfiguration()
            isTorchOn.toggle()
            Haptics.selection()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func toggleZoom() {
        guard let device = videoDevice else { return }
        let target: CGFloat = zoomFactor < 1.5 ? min(2.0, device.activeFormat.videoMaxZoomFactor) : 1.0
        do {
            try device.lockForConfiguration()
            device.videoZoomFactor = target
            device.unlockForConfiguration()
            zoomFactor = target
            Haptics.selection()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func configureAndRun() {
        sessionQueue.async { [weak self] in
            guard let self else { return }
            if !self.isConfigured {
                self.session.beginConfiguration()
                self.session.sessionPreset = .high

                guard let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back),
                      let input = try? AVCaptureDeviceInput(device: device),
                      self.session.canAddInput(input) else {
                    self.session.commitConfiguration()
                    Task { @MainActor in
                        self.errorMessage = AppError.cameraSetupFailed("Caméra arrière indisponible (Simulateur ?).").localizedDescription
                    }
                    return
                }

                // Optimize exposure / continuous autofocus for under-sleeve scanning
                if (try? device.lockForConfiguration()) != nil {
                    if device.isFocusModeSupported(.continuousAutoFocus) {
                        device.focusMode = .continuousAutoFocus
                    }
                    if device.isExposureModeSupported(.continuousAutoExposure) {
                        device.exposureMode = .continuousAutoExposure
                    }
                    device.unlockForConfiguration()
                }

                self.videoDevice = device
                self.session.addInput(input)

                let output = AVCaptureVideoDataOutput()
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
        Task { @MainActor in
            guard now - self.lastFrameTime >= self.throttleInterval else { return }
            self.lastFrameTime = now
            if let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) {
                self.onSampleBuffer?(pixelBuffer)
            }
        }
    }
}
