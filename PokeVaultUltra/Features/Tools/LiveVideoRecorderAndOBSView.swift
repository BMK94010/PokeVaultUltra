import SwiftUI
import SwiftData
import AVFoundation
import AudioToolbox
import CoreImage
import UIKit

enum ProCameraPreset: String, CaseIterable, Identifiable, Codable {
    case tiktok1Booster = "TikTok 1 Booster"
    case liveOBSUSB = "Live OBS USB"
    case photoVintedHD = "Photo Vinted HD"

    var id: String { rawValue }

    /// Presets offered in the video recorder. Photos live in the separate Vinted photo studio.
    /// The OBS preset left the camera with the OBS module; a saved OBS choice falls back to TikTok.
    static let recorderPresets: [ProCameraPreset] = [.tiktok1Booster]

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
        guard ProCameraPreset.recorderPresets.contains(decoded.preset) else {
            var migrated = decoded
            migrated.applyPreset(.tiktok1Booster)
            return migrated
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
