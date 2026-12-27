import Foundation
import SwiftUI
import AVFoundation
import MediaPlayer

// MARK: - 1. Volume Button / Bluetooth Shutter Trigger (0€ Hardware Trigger)

final class VolumeButtonTriggerMonitor: NSObject {
    private var observation: NSKeyValueObservation?
    private var lastTriggerTime: Date = .distantPast
    private var lastVolume: Float = -1
    var onTrigger: (() -> Void)?

    func start() {
        let session = AVAudioSession.sharedInstance()
        try? session.setActive(true)
        lastVolume = session.outputVolume
        observation = session.observe(\.outputVolume, options: [.new]) { [weak self] _, change in
            guard let self, let newVal = change.newValue else { return }
            let now = Date()
            if abs(newVal - self.lastVolume) > 0.001 && now.timeIntervalSince(self.lastTriggerTime) >= 0.45 {
                self.lastVolume = newVal
                self.lastTriggerTime = now
                DispatchQueue.main.async {
                    self.onTrigger?()
                }
            }
        }
    }

    func stop() {
        observation?.invalidate()
        observation = nil
    }
}

// MARK: - 2. Lot PRU Pro-Rata Calculator

struct LotPRUProrataCalculator {
    /// Distributes a global lot cost across scanned cards proportionally to their market quote.
    /// Falls back to an equal split if market quotes are all 0.
    static func allocate(totalCostEUR: Double, marketValues: [Double]) -> [Double] {
        guard totalCostEUR > 0, !marketValues.isEmpty else {
            return Array(repeating: 0, count: marketValues.count)
        }
        let sumMarket = marketValues.reduce(0) { $0 + max(0, $1) }
        if sumMarket <= 0.001 {
            let equal = (totalCostEUR / Double(marketValues.count) * 100).rounded() / 100
            return Array(repeating: equal, count: marketValues.count)
        }
        return marketValues.map { val in
            let share = (max(0, val) / sumMarket) * totalCostEUR
            return (share * 100).rounded() / 100
        }
    }
}

// MARK: - 3. Auto Set Lock Tracker (locks set after 2 consecutive cards from same set)

struct AutoSetLockTracker {
    private(set) var lastSetId: String?
    private(set) var consecutiveCount: Int = 0

    mutating func record(setId: String, setName: String) -> (id: String, name: String)? {
        let cleanId = setId.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanId.isEmpty else { return nil }
        if lastSetId == cleanId {
            consecutiveCount += 1
        } else {
            lastSetId = cleanId
            consecutiveCount = 1
        }
        if consecutiveCount >= 2 {
            return (cleanId, setName)
        }
        return nil
    }

    mutating func reset() {
        lastSetId = nil
        consecutiveCount = 0
    }
}

// MARK: - 4. Turbo Rafale Cooldown Evaluator (< 0.6s on card change, 2.5s anti-duplicate on same card)

struct TurboBurstEvaluator {
    static func shouldAutoAdd(
        candidateId: String,
        confidence: Double,
        isTurboMode: Bool,
        isBurstMode: Bool,
        isHandsFree: Bool,
        lastCardId: String?,
        lastAddedAt: Date,
        now: Date = Date(),
        threshold baseThreshold: Double? = nil
    ) -> Bool {
        guard isTurboMode || isBurstMode || isHandsFree else { return false }
        let base = baseThreshold ?? QoLPreferences.autoAddThreshold
        let threshold: Double = isTurboMode ? min(0.85, base) : base
        guard confidence >= threshold else { return false }

        let elapsed = now.timeIntervalSince(lastAddedAt)
        let isNewCard = (candidateId != lastCardId)
        if isTurboMode {
            return isNewCard ? (elapsed >= 0.55) : (elapsed >= 2.6)
        } else if isBurstMode {
            return isNewCard ? (elapsed >= 1.0) : (elapsed >= 2.2)
        } else {
            return isNewCard ? (elapsed >= 1.5) : (elapsed >= 3.5)
        }
    }
}

// MARK: - 5. Express Mini Numpad Overlay (type "199" -> 1-tap Add on locked/all sets)

struct ExpressNumpadOverlayView: View {
    let lockedSetId: String?
    let lockedSetName: String?
    let onSelectCard: (MatchedCardCandidate) -> Void
    let onClose: () -> Void

    @State private var digits: String = ""

    private var quickMatches: [MatchedCardCandidate] {
        let q = digits.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return [] }
        let results = PriorityBlocksCatalog.shared.search(query: q, limit: 20)
        if let lockedSetId, !lockedSetId.isEmpty {
            let filtered = results.filter { $0.setId == lockedSetId }
            if !filtered.isEmpty { return Array(filtered.prefix(5)) }
        }
        return Array(results.prefix(5))
    }

    private let rows: [[String]] = [
        ["1", "2", "3"],
        ["4", "5", "6"],
        ["7", "8", "9"],
        ["/", "0", "⌫"]
    ]

    var body: some View {
        VStack(spacing: 10) {
            HStack {
                Label(
                    lockedSetName.map { "Pavé Express · \($0)" } ?? "Pavé Express (n° carte)",
                    systemImage: "number.square.fill"
                )
                .font(.caption.bold())
                .foregroundStyle(.white)
                Spacer()
                Text(digits.isEmpty ? "Ex: 199" : "#\(digits)")
                    .font(.headline.monospacedDigit().bold())
                    .foregroundStyle(digits.isEmpty ? .white.opacity(0.4) : KardsTokens.accent())
                Button(action: onClose) {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.white.opacity(0.75))
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel("Fermer le pavé")
            }

            if !quickMatches.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(quickMatches) { card in
                            Button {
                                onSelectCard(card)
                                digits = ""
                                Haptics.notification(.success)
                            } label: {
                                HStack(spacing: 6) {
                                    VStack(alignment: .leading, spacing: 1) {
                                        Text(card.name)
                                            .font(.caption.bold())
                                            .foregroundStyle(.white)
                                            .lineLimit(1)
                                        Text("\(card.setName) #\(card.cardNumber ?? "")")
                                            .font(.caption2)
                                            .foregroundStyle(.white.opacity(0.75))
                                            .lineLimit(1)
                                    }
                                    Image(systemName: "plus.circle.fill")
                                        .foregroundStyle(KardsTokens.gain)
                                }
                                .padding(.horizontal, 10)
                                .padding(.vertical, 7)
                                .background(Color.white.opacity(0.14), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                            }
                        }
                    }
                }
            }

            VStack(spacing: 6) {
                ForEach(rows, id: \.self) { row in
                    HStack(spacing: 6) {
                        ForEach(row, id: \.self) { key in
                            Button {
                                Haptics.impact(.light)
                                if key == "⌫" {
                                    if !digits.isEmpty { digits.removeLast() }
                                } else if digits.count < 8 {
                                    digits.append(key)
                                }
                            } label: {
                                Text(key)
                                    .font(.headline.bold())
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 10)
                                    .background(Color.white.opacity(0.14), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                                    .foregroundStyle(.white)
                            }
                            .accessibilityLabel(key == "⌫" ? "Effacer" : key)
                        }
                    }
                }

                if let first = quickMatches.first {
                    Button {
                        onSelectCard(first)
                        digits = ""
                        Haptics.notification(.success)
                    } label: {
                        Label("Ajouter \(first.name) (#\(first.cardNumber ?? ""))", systemImage: "checkmark.circle.fill")
                            .font(.subheadline.bold())
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 11)
                            .background(KardsTokens.gain, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                            .foregroundStyle(.white)
                    }
                }
            }
        }
        .padding(12)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(.white.opacity(0.2), lineWidth: 1)
        )
        .padding(.horizontal, 14)
    }
}
