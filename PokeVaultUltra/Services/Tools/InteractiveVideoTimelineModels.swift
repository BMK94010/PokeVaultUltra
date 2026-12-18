import Foundation
import CoreGraphics

// MARK: - Interactive 9:16 Video Timeline Models (v7.0)

enum HitAnimationTier: String, Codable, Sendable {
    case normal   // < 20 €
    case bigHit   // 20 € ..< 50 €
    case maxiHit  // >= 50 €

    static func from(amountEUR: Double) -> HitAnimationTier {
        if amountEUR >= 50.0 { return .maxiHit }
        if amountEUR >= 20.0 { return .bigHit }
        return .normal
    }
}

struct TimedHitEvent: Identifiable, Codable, Equatable, Sendable {
    var id: UUID = UUID()
    var timestamp: Double
    var amountEUR: Double
    var cardName: String = ""
    var customSoundEnabled: Bool = true

    var tier: HitAnimationTier {
        HitAnimationTier.from(amountEUR: amountEUR)
    }

    var popupDuration: Double {
        switch tier {
        case .normal: return 1.15
        case .bigHit: return 1.30
        case .maxiHit: return 1.45
        }
    }

    var formattedDelta: String {
        let rounded = (amountEUR * 100.0).rounded() / 100.0
        if abs(rounded.truncatingRemainder(dividingBy: 1.0)) < 0.001 {
            return String(format: "+%.0f €", rounded)
        }
        return String(format: "+%.2f €", rounded).replacingOccurrences(of: ".", with: ",")
    }
}

struct InteractiveGaugeSnapshot: Equatable, Sendable {
    var boosterCostEUR: Double
    var totalValueEUR: Double
    var netResultEUR: Double
    var roiPercent: Double
    var progressRatio: Double
    var isProfitable: Bool
    var hitCount: Int
    var recentHits: [TimedHitEvent]
    var activePopups: [TimedHitEvent]
}

struct InteractiveVideoTimelineProject: Identifiable, Codable, Equatable, Sendable {
    var id: UUID = UUID()
    var sourceVideoFileName: String
    var boosterTitle: String = "Booster Pokémon"
    var boosterCostEUR: Double = 5.50
    var events: [TimedHitEvent] = []
    var showGaugeOverlay: Bool = true
    var showCentralPopups: Bool = true
    var showHookOverlay: Bool = true
    var hookText: String = "Booster à 5,50 € : rentable ou flop ?"
    var showOutroOverlay: Bool = true
    var outroText: String = "pokepoka.com · Abonne-toi"
    var includeSoundEffects: Bool = true
    var sfxVolume: Float = 0.78
    var originalAudioVolume: Float = 1.0
    var updatedAt: Date = Date()

    func snapshot(at time: Double) -> InteractiveGaugeSnapshot {
        let safeTime = time.isFinite ? max(0, time) : 0
        let activeEvents = events
            .filter { $0.timestamp <= safeTime + 0.015 }
            .sorted { $0.timestamp < $1.timestamp }

        let total = activeEvents.reduce(0.0) { $0 + $1.amountEUR }
        let cost = boosterCostEUR.isFinite ? max(0, boosterCostEUR) : 0
        let net = total - cost
        let roi: Double = cost > 0 ? ((net / cost) * 100.0) : 0.0
        let ratio: Double = cost > 0 ? min(max(total / cost, 0.0), 1.0) : (total > 0 ? 1.0 : 0.0)
        let popups = activeEvents.filter { ev in
            safeTime >= ev.timestamp && safeTime <= (ev.timestamp + ev.popupDuration)
        }

        return InteractiveGaugeSnapshot(
            boosterCostEUR: cost,
            totalValueEUR: total,
            netResultEUR: net,
            roiPercent: roi.isFinite ? roi : 0.0,
            progressRatio: ratio.isFinite ? ratio : 0.0,
            isProfitable: cost > 0 ? (total >= cost) : (total > 0),
            hitCount: activeEvents.count,
            recentHits: Array(activeEvents.suffix(3).reversed()),
            activePopups: popups
        )
    }

    /// Deterministic vertical slot offset so rapid taps (< 1.1s apart) never overlap
    static func popupSlotIndex(for event: TimedHitEvent, in allEvents: [TimedHitEvent]) -> Int {
        let sorted = allEvents.sorted { $0.timestamp < $1.timestamp }
        guard let idx = sorted.firstIndex(where: { $0.id == event.id }) else { return 0 }
        var overlapCount = 0
        if idx > 0 {
            for prevIdx in stride(from: idx - 1, through: 0, by: -1) {
                if event.timestamp - sorted[prevIdx].timestamp < 1.10 {
                    overlapCount += 1
                } else {
                    break
                }
            }
        }
        return overlapCount % 3
    }

    static func popupSlotOffsetY(for event: TimedHitEvent, in allEvents: [TimedHitEvent], step: CGFloat = 135) -> CGFloat {
        switch popupSlotIndex(for: event, in: allEvents) {
        case 1: return step
        case 2: return -step
        default: return 0
        }
    }

    // MARK: - Local Persistence

    nonisolated static var timelinesDirectory: URL {
        let dir = SocialVideoCloudStore.videosDirectory.appendingPathComponent("timelines", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    nonisolated static func fileURL(for sourceVideoFileName: String) -> URL {
        let safeKey = sourceVideoFileName
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: ".", with: "_")
        return timelinesDirectory.appendingPathComponent("\(safeKey).json")
    }

    nonisolated func saveToDisk() {
        let url = Self.fileURL(for: sourceVideoFileName)
        if let data = try? JSONEncoder().encode(self) {
            try? data.write(to: url, options: .atomic)
        }
    }

    nonisolated static func loadFromDisk(sourceVideoFileName: String) -> InteractiveVideoTimelineProject? {
        let url = Self.fileURL(for: sourceVideoFileName)
        guard let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(InteractiveVideoTimelineProject.self, from: data)
    }
}
