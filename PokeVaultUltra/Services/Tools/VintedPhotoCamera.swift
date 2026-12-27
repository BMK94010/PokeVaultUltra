import AVFoundation
import SwiftUI
import UIKit

/// Still-photo camera for the Vinted photo studio. Independent from the OBS recorder: no overlay, no stream.
final class VintedPhotoCamera: NSObject, ObservableObject, AVCapturePhotoCaptureDelegate {
    enum Availability: Equatable { case checking, ready, denied, unavailable }

    @Published private(set) var availability: Availability = .checking
    @Published private(set) var isTorchOn = false
    @Published private(set) var isCapturing = false

    let session = AVCaptureSession()
    private let output = AVCapturePhotoOutput()
    private let queue = DispatchQueue(label: "kards.vinted.photo.camera")
    private var device: AVCaptureDevice?
    private var isConfigured = false
    private var completion: ((UIImage?) -> Void)?

    func start() {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            configureAndRun()
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { [weak self] granted in
                if granted { self?.configureAndRun() } else { self?.publish(.denied) }
            }
        default:
            publish(.denied)
        }
    }

    func stop() {
        queue.async { [session] in
            if session.isRunning { session.stopRunning() }
        }
        if isTorchOn { toggleTorch() }
    }

    func toggleTorch() {
        guard let device, device.hasTorch, (try? device.lockForConfiguration()) != nil else { return }
        device.torchMode = device.torchMode == .on ? .off : .on
        let isOn = device.torchMode == .on
        device.unlockForConfiguration()
        isTorchOn = isOn
    }

    func capture(_ completion: @escaping (UIImage?) -> Void) {
        guard availability == .ready, !isCapturing else { return }
        isCapturing = true
        self.completion = completion
        queue.async { [output] in
            let settings = AVCapturePhotoSettings()
            settings.flashMode = .off
            output.capturePhoto(with: settings, delegate: self)
        }
    }

    func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?) {
        let image = photo.fileDataRepresentation().flatMap(UIImage.init(data:))
        Task { @MainActor [weak self] in
            guard let self else { return }
            self.isCapturing = false
            let done = self.completion
            self.completion = nil
            done?(image)
        }
    }

    private func configureAndRun() {
        queue.async { [weak self] in
            guard let self else { return }
            if !self.isConfigured {
                guard let camera = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back),
                      let input = try? AVCaptureDeviceInput(device: camera),
                      self.session.canAddInput(input), self.session.canAddOutput(self.output) else {
                    self.publish(.unavailable)
                    return
                }
                self.session.beginConfiguration()
                self.session.sessionPreset = .photo
                self.session.addInput(input)
                self.session.addOutput(self.output)
                self.session.commitConfiguration()
                self.device = camera
                self.isConfigured = true
            }
            if !self.session.isRunning { self.session.startRunning() }
            self.publish(.ready)
        }
    }

    private func publish(_ value: Availability) {
        Task { @MainActor [weak self] in self?.availability = value }
    }
}

struct VintedPhotoCameraPreview: UIViewRepresentable {
    let session: AVCaptureSession

    final class PreviewView: UIView {
        override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
    }

    func makeUIView(context: Context) -> PreviewView {
        let view = PreviewView()
        view.backgroundColor = .black
        if let layer = view.layer as? AVCaptureVideoPreviewLayer {
            layer.session = session
            layer.videoGravity = .resizeAspect
        }
        return view
    }

    func updateUIView(_ uiView: PreviewView, context: Context) {}
}

/// Front then back, then association: the order of the Vinted photo studio.
struct VintedPhotoPairFlow {
    enum Side: String, CaseIterable {
        case front = "Devant"
        case back = "Dos"
    }

    private(set) var front: UIImage?
    private(set) var back: UIImage?

    var nextSide: Side? {
        if front == nil { return .front }
        if back == nil { return .back }
        return nil
    }

    var isComplete: Bool { nextSide == nil }

    mutating func add(_ image: UIImage) {
        switch nextSide {
        case .front: front = image
        case .back: back = image
        case nil: break
        }
    }

    mutating func retake(_ side: Side) {
        switch side {
        case .front: front = nil
        case .back: back = nil
        }
    }

    mutating func reset() {
        front = nil
        back = nil
    }
}
