import Foundation

/// Daily count of Devin messages (each one uses credits) vs. results served from the local cache (0 credit).
enum DevinUsageCounter {
    private static let dayKey = "pv.devin.usageDay.v1"
    private static let sentKey = "pv.devin.usageSent.v1"
    private static let cacheKey = "pv.devin.usageCache.v1"
    private static let defaults = UserDefaults.standard

    static var todaySent: Int { rollIfNeeded(); return defaults.integer(forKey: sentKey) }
    static var todayCacheHits: Int { rollIfNeeded(); return defaults.integer(forKey: cacheKey) }

    static func recordSentMessage() { increment(sentKey) }
    static func recordCacheHit() { increment(cacheKey) }

    private static func increment(_ key: String) {
        rollIfNeeded()
        defaults.set(defaults.integer(forKey: key) + 1, forKey: key)
    }

    private static func rollIfNeeded(now: Date = Date()) {
        let today = now.formatted(.iso8601.year().month().day())
        guard defaults.string(forKey: dayKey) != today else { return }
        defaults.set(today, forKey: dayKey)
        defaults.set(0, forKey: sentKey)
        defaults.set(0, forKey: cacheKey)
    }
}
