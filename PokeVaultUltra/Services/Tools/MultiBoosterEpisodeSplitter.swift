import Foundation
import AVFoundation

// MARK: - Multi-Booster ~1 Min Episode Splitter (Always Cuts Strictly on Booster End · v9.1)

struct BoosterEpisodeSegment: Identifiable, Equatable, Sendable {
    let id: Int // 1-based episode index
    let startSeconds: Double
    let endSeconds: Double
    let firstBoosterIndex: Int // 1-based
    let lastBoosterIndex: Int  // 1-based

    var durationSeconds: Double { max(0, endSeconds - startSeconds) }
    var boosterCount: Int { max(1, lastBoosterIndex - firstBoosterIndex + 1) }

    var label: String {
        if firstBoosterIndex == lastBoosterIndex {
            return "Partie \(id) · Booster \(firstBoosterIndex)"
        }
        return "Partie \(id) · Boosters \(firstBoosterIndex)–\(lastBoosterIndex)"
    }
}

enum MultiBoosterEpisodeSplitter {
    /// Groups consecutive whole boosters into episodes targeting `targetSeconds` (~60s)
    /// while ALWAYS cutting strictly at a booster-end boundary (never mid-booster).
    nonisolated static func computeEpisodes(
        totalDurationSeconds: Double,
        boosterEndTimestamps: [Double],
        targetSeconds: Double = 60.0,
        playbackSpeed: Double = 1.0
    ) -> [BoosterEpisodeSegment] {
        guard totalDurationSeconds > 1.0 else { return [] }
        let speed = max(0.5, playbackSpeed)

        // Build clean sorted list of booster end boundaries within (0.5 ..< totalDurationSeconds - 0.5)
        var ends = boosterEndTimestamps
            .filter { $0 > 0.5 && $0 < totalDurationSeconds - 0.5 }
            .sorted()
        // Deduplicate markers closer than 1.5s
        var cleanEnds: [Double] = []
        for t in ends {
            if let last = cleanEnds.last, (t - last) < 1.5 { continue }
            cleanEnds.append(t)
        }
        // Final boundary is always totalDurationSeconds
        cleanEnds.append(totalDurationSeconds)

        // Build individual booster intervals [(start, end, boosterIndex)]
        var boosters: [(start: Double, end: Double, index: Int)] = []
        var cursor = 0.0
        for (idx, endT) in cleanEnds.enumerated() {
            if endT > cursor + 0.3 {
                boosters.append((start: cursor, end: endT, index: idx + 1))
                cursor = endT
            }
        }
        guard !boosters.isEmpty else { return [] }

        var episodes: [BoosterEpisodeSegment] = []
        var epStart = boosters[0].start
        var epFirstBooster = boosters[0].index
        var epLastBooster = boosters[0].index
        var epCurrentEnd = boosters[0].end

        for i in 1..<boosters.count {
            let b = boosters[i]
            let currentOutDur = (epCurrentEnd - epStart) / speed
            let candidateOutDur = (b.end - epStart) / speed

            // Decide whether adding this whole booster gets closer to targetSeconds (~60s)
            // or if we should cut cleanly RIGHT HERE at epCurrentEnd.
            let distKeep = abs(targetSeconds - currentOutDur)
            let distAdd = abs(targetSeconds - candidateOutDur)

            if candidateOutDur <= targetSeconds * 1.15 && distAdd <= distKeep {
                epCurrentEnd = b.end
                epLastBooster = b.index
            } else if currentOutDur < targetSeconds * 0.45 && candidateOutDur <= targetSeconds * 1.35 {
                // Avoid tiny <27s episode when adding next booster still stays reasonable
                epCurrentEnd = b.end
                epLastBooster = b.index
            } else {
                // Cut cleanly at the exact end of epLastBooster!
                episodes.append(BoosterEpisodeSegment(
                    id: episodes.count + 1,
                    startSeconds: epStart,
                    endSeconds: epCurrentEnd,
                    firstBoosterIndex: epFirstBooster,
                    lastBoosterIndex: epLastBooster
                ))
                epStart = b.start
                epFirstBooster = b.index
                epLastBooster = b.index
                epCurrentEnd = b.end
            }
        }

        // Flush final episode
        episodes.append(BoosterEpisodeSegment(
            id: episodes.count + 1,
            startSeconds: epStart,
            endSeconds: epCurrentEnd,
            firstBoosterIndex: epFirstBooster,
            lastBoosterIndex: epLastBooster
        ))
        return episodes
    }

    /// Exports all computed ~1 min episodes sequentially, each with its own exact booster count & remapped hits.
    static func exportAllEpisodes(
        sourceVideoURL: URL,
        baseProject: InteractiveVideoTimelineProject,
        episodes: [BoosterEpisodeSegment],
        onProgress: @escaping @Sendable (Int, Int, Double) -> Void
    ) async throws -> [URL] {
        var exportedURLs: [URL] = []

        for (idx, ep) in episodes.enumerated() {
            var epProject = baseProject
            epProject.trimStartSeconds = ep.startSeconds
            epProject.trimEndSeconds = ep.endSeconds
            epProject.boostersCount = ep.boosterCount
            epProject.currentBoosterIndex = ep.firstBoosterIndex
            epProject.boosterTitle = "\(baseProject.boosterTitle) (\(ep.label))"
            epProject.events = baseProject.events.filter {
                $0.timestamp >= ep.startSeconds && $0.timestamp <= ep.endSeconds
            }

            let url = try await InteractiveGaugeVideoExporter.export(
                sourceVideoURL: sourceVideoURL,
                project: epProject,
                progressHandler: { p in
                    onProgress(idx + 1, episodes.count, p)
                }
            )
            exportedURLs.append(url)

            let finalState = epProject
            await MainActor.run {
                var state = OBSLiveOverlayState()
                state.boosterTitle = finalState.boosterTitle
                state.boosterStartPriceEUR = finalState.totalBoosterCostEUR
                state.hits = finalState.events.map {
                    OBSLiveHit(id: $0.id, cardName: $0.cardName.isEmpty ? "Hit" : $0.cardName, setName: ep.label, quoteEUR: $0.amountEUR, timestamp: Date())
                }
                _ = SocialVideoCloudStore.shared.importVideo(from: url, state: state, isEditedWithAI: true)
            }
        }
        return exportedURLs
    }
}
