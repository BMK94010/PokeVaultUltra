import Foundation
import SwiftData

/// Emptying the stock always writes a safety backup first; nothing is deleted when the backup fails.
enum KardsInventoryClearing {
    @MainActor
    @discardableResult
    static func clear(scope: WorkspaceScope, context: ModelContext,
                      safetyDirectory: URL? = KardsSafetyBackup.defaultDirectory) throws -> Int {
        let all = (try? context.fetch(FetchDescriptor<StockItem>())) ?? []
        let targets = all.filter { scope.matches(isPersonal: $0.isPersonal) }
        guard !targets.isEmpty else { return 0 }
        _ = try KardsSafetyBackup.snapshotBeforeReplace(context: context, reason: "vidage-stock",
                                                        directory: safetyDirectory)
        for item in targets { context.delete(item) }
        try context.save()
        return targets.count
    }
}
