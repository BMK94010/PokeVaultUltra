import Foundation
import CoreHaptics
import UIKit

// MARK: - Dynamic CoreHaptics Rarity & Mini-Deck Feedback Engine (with 600ms Burst Cooldown)

@MainActor
final class RarityHapticEngine {
    static let shared = RarityHapticEngine()

    private var engine: CHHapticEngine?
    private var lastArrivalHapticAt: Date = .distantPast
    private let arrivalCooldownSeconds: TimeInterval = 0.60

    init() {
        prepareEngineIfSupported()
    }

    private func prepareEngineIfSupported() {
        guard CHHapticEngine.capabilitiesForHardware().supportsHaptics else { return }
        do {
            engine = try CHHapticEngine()
            engine?.resetHandler = { [weak self] in
                Task { @MainActor in try? self?.engine?.start() }
            }
            try engine?.start()
        } catch {
            engine = nil
        }
    }

    /// Subtle arrival tick with 600ms cooldown so 10-card bursts never spam vibrations.
    func playCardArrived(isHighValue: Bool) {
        let now = Date()
        guard now.timeIntervalSince(lastArrivalHapticAt) >= arrivalCooldownSeconds else { return }
        lastArrivalHapticAt = now

        if isHighValue {
            playPattern(events: [
                CHHapticEvent(
                    eventType: .hapticTransient,
                    parameters: [
                        CHHapticEventParameter(parameterID: .hapticIntensity, value: 0.65),
                        CHHapticEventParameter(parameterID: .hapticSharpness, value: 0.80)
                    ],
                    relativeTime: 0
                ),
                CHHapticEvent(
                    eventType: .hapticTransient,
                    parameters: [
                        CHHapticEventParameter(parameterID: .hapticIntensity, value: 0.90),
                        CHHapticEventParameter(parameterID: .hapticSharpness, value: 0.95)
                    ],
                    relativeTime: 0.09
                )
            ], fallback: { Haptics.impact(.medium) })
        } else {
            Haptics.impact(.soft)
        }
    }

    /// Scales haptic signature dynamically by card rarity & EUR value (Commune -> Jackpot > 100€).
    func playAcceptFeedback(priceEur: Double, rarity: String) {
        let lower = rarity.lowercased()
        let isJackpot = priceEur >= 100.0 || lower.contains("secret") || lower.contains("special illustration") || lower.contains("alt") || lower.contains("sar") || lower.contains("gold")
        let isUltra = priceEur >= 20.0 || lower.contains("ultra") || lower.contains("ex") || lower.contains("vmax") || lower.contains("vstar") || lower.contains("illustration")
        let isHolo = lower.contains("rare") || lower.contains("holo")

        if isJackpot {
            playPattern(events: [
                CHHapticEvent(
                    eventType: .hapticContinuous,
                    parameters: [
                        CHHapticEventParameter(parameterID: .hapticIntensity, value: 0.55),
                        CHHapticEventParameter(parameterID: .hapticSharpness, value: 0.40)
                    ],
                    relativeTime: 0.0,
                    duration: 0.14
                ),
                CHHapticEvent(
                    eventType: .hapticTransient,
                    parameters: [
                        CHHapticEventParameter(parameterID: .hapticIntensity, value: 1.0),
                        CHHapticEventParameter(parameterID: .hapticSharpness, value: 0.90)
                    ],
                    relativeTime: 0.15
                ),
                CHHapticEvent(
                    eventType: .hapticTransient,
                    parameters: [
                        CHHapticEventParameter(parameterID: .hapticIntensity, value: 0.85),
                        CHHapticEventParameter(parameterID: .hapticSharpness, value: 1.0)
                    ],
                    relativeTime: 0.25
                )
            ], fallback: { Haptics.success() })
        } else if isUltra {
            playPattern(events: [
                CHHapticEvent(
                    eventType: .hapticContinuous,
                    parameters: [
                        CHHapticEventParameter(parameterID: .hapticIntensity, value: 0.45),
                        CHHapticEventParameter(parameterID: .hapticSharpness, value: 0.35)
                    ],
                    relativeTime: 0.0,
                    duration: 0.10
                ),
                CHHapticEvent(
                    eventType: .hapticTransient,
                    parameters: [
                        CHHapticEventParameter(parameterID: .hapticIntensity, value: 0.90),
                        CHHapticEventParameter(parameterID: .hapticSharpness, value: 0.65)
                    ],
                    relativeTime: 0.11
                )
            ], fallback: { Haptics.impact(.heavy) })
        } else if isHolo {
            playPattern(events: [
                CHHapticEvent(
                    eventType: .hapticTransient,
                    parameters: [
                        CHHapticEventParameter(parameterID: .hapticIntensity, value: 0.60),
                        CHHapticEventParameter(parameterID: .hapticSharpness, value: 0.70)
                    ],
                    relativeTime: 0.0
                ),
                CHHapticEvent(
                    eventType: .hapticTransient,
                    parameters: [
                        CHHapticEventParameter(parameterID: .hapticIntensity, value: 0.70),
                        CHHapticEventParameter(parameterID: .hapticSharpness, value: 0.80)
                    ],
                    relativeTime: 0.08
                )
            ], fallback: { Haptics.impact(.medium) })
        } else {
            Haptics.impact(.light)
        }
    }

    func playRejectFeedback() {
        Haptics.notification(.warning)
    }

    func playSelectionTick() {
        Haptics.selection()
    }

    private func playPattern(events: [CHHapticEvent], fallback: () -> Void) {
        guard let engine else {
            fallback()
            return
        }
        do {
            try engine.start()
            let pattern = try CHHapticPattern(events: events, parameters: [])
            let player = try engine.makePlayer(withPattern: pattern)
            try player.start(atTime: 0)
        } catch {
            fallback()
        }
    }
}
