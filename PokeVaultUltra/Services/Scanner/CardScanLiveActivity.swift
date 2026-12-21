import Foundation

#if canImport(ActivityKit)
import ActivityKit

// MARK: - Dynamic Island & Lock Screen Live Activity Attributes for KARDS Scan Sessions

struct CardScanActivityAttributes: ActivityAttributes {
    public struct ContentState: Codable, Hashable {
        var scannedCount: Int
        var latestCardName: String
        var latestPriceEur: Double
        var sessionTotalEur: Double
        var statusText: String
    }

    var sessionName: String
}

@MainActor
final class CardScanLiveActivityManager {
    static let shared = CardScanLiveActivityManager()
    private var currentActivity: Activity<CardScanActivityAttributes>?

    func startOrUpdate(
        scannedCount: Int,
        latestCardName: String,
        latestPriceEur: Double,
        sessionTotalEur: Double,
        statusText: String
    ) {
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        let state = CardScanActivityAttributes.ContentState(
            scannedCount: scannedCount,
            latestCardName: latestCardName,
            latestPriceEur: latestPriceEur,
            sessionTotalEur: sessionTotalEur,
            statusText: statusText
        )

        if let activity = currentActivity {
            Task {
                await activity.update(ActivityContent(state: state, staleDate: nil))
            }
        } else {
            let attrs = CardScanActivityAttributes(sessionName: "Session Scan KARDS")
            currentActivity = try? Activity<CardScanActivityAttributes>.request(
                attributes: attrs,
                content: ActivityContent(state: state, staleDate: nil),
                pushType: nil
            )
        }
    }

    func endSession() {
        guard let activity = currentActivity else { return }
        currentActivity = nil
        Task {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
    }
}
#endif
