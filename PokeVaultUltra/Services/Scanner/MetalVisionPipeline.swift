import Foundation
import CoreGraphics
/// Thermal Governor — dynamically scales scan cadence for 4h+ marathon scanning without overheating
final class ThermalGovernor: @unchecked Sendable {
    static let shared = ThermalGovernor()

    struct Profile: Sendable {
        let minFrameInterval: CFAbsoluteTime
        let label: String
        let allowAutoInference: Bool
        let allowLiveCentering: Bool
    }

    var currentState: ProcessInfo.ThermalState {
        ProcessInfo.processInfo.thermalState
    }

    var currentProfile: Profile {
        switch currentState {
        case .nominal:
            return Profile(minFrameInterval: 0.14, label: "Nominal · 100%", allowAutoInference: true, allowLiveCentering: true)
        case .fair:
            return Profile(minFrameInterval: 0.22, label: "Tiède · Eco", allowAutoInference: true, allowLiveCentering: false)
        case .serious:
            return Profile(minFrameInterval: 0.40, label: "Chaud · 10 Hz", allowAutoInference: true, allowLiveCentering: false)
        case .critical:
            return Profile(minFrameInterval: 1.0, label: "Surchauffe · Pause", allowAutoInference: false, allowLiveCentering: false)
        @unknown default:
            return Profile(minFrameInterval: 0.20, label: "Auto", allowAutoInference: true, allowLiveCentering: true)
        }
    }
}

/// ByteTrack-inspired temporal tracker with 2D smoothing & anti-double-scan cooldown per physical card
struct CardByteTracker: Sendable {
    enum TrackState: Sendable, Equatable {
        case acquiring
        case locked(cardId: String)
        case cooldown(cardId: String)
    }

    struct Track: Sendable {
        let id: Int
        var box: CGRect
        var state: TrackState
        var missedFrames: Int
        var seenFrames: Int
    }

    private var nextId: Int = 1
    private var tracks: [Track] = []
    private let maxMissedFrames: Int = 15

    mutating func update(detectedBox: CGRect?) -> Track? {
        guard let box = detectedBox else {
            for i in tracks.indices {
                tracks[i].missedFrames += 1
            }
            tracks.removeAll { $0.missedFrames > maxMissedFrames }
            return nil
        }

        // Find best IoU match among active tracks
        var bestIdx: Int?
        var bestIoU: CGFloat = 0.28
        for i in tracks.indices {
            let iou = Self.iou(tracks[i].box, box)
            if iou > bestIoU {
                bestIoU = iou
                bestIdx = i
            }
        }

        if let idx = bestIdx {
            // Exponential smoothing (lightweight 2D Kalman approximation)
            let alpha: CGFloat = 0.45
            let old = tracks[idx].box
            tracks[idx].box = CGRect(
                x: old.origin.x * (1 - alpha) + box.origin.x * alpha,
                y: old.origin.y * (1 - alpha) + box.origin.y * alpha,
                width: old.width * (1 - alpha) + box.width * alpha,
                height: old.height * (1 - alpha) + box.height * alpha
            )
            tracks[idx].missedFrames = 0
            tracks[idx].seenFrames += 1
            for i in tracks.indices where i != idx {
                tracks[i].missedFrames += 1
            }
            tracks.removeAll { $0.missedFrames > maxMissedFrames }
            return tracks.first { $0.id == tracks[safe: idx]?.id } ?? tracks.first
        } else {
            let newTrack = Track(id: nextId, box: box, state: .acquiring, missedFrames: 0, seenFrames: 1)
            nextId += 1
            tracks.append(newTrack)
            return newTrack
        }
    }

    mutating func markCooldown(trackId: Int, cardId: String) {
        if let idx = tracks.firstIndex(where: { $0.id == trackId }) {
            tracks[idx].state = .cooldown(cardId: cardId)
        }
    }

    func isInCooldown(trackId: Int, cardId: String) -> Bool {
        guard let t = tracks.first(where: { $0.id == trackId }) else { return false }
        return t.state == .cooldown(cardId: cardId)
    }

    mutating func reset() {
        tracks.removeAll()
    }

    static func iou(_ a: CGRect, _ b: CGRect) -> CGFloat {
        let inter = a.intersection(b)
        if inter.isNull || inter.isEmpty { return 0 }
        let interArea = inter.width * inter.height
        let unionArea = (a.width * a.height) + (b.width * b.height) - interArea
        return unionArea > 0 ? (interArea / unionArea) : 0
    }
}

private extension Array {
    subscript(safe index: Int) -> Element? {
        indices.contains(index) ? self[index] : nil
    }
}
