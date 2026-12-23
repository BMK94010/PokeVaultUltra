import Foundation
import OSLog
import SwiftData

/// Weekly automatic `.kards` backup (stock, sales, photos) in Documents/KardsBackups.
/// Files use iOS Data Protection `.complete`: encrypted on disk and unreadable while the iPhone is locked.
/// The 4 most recent backups are kept; they are visible in the Fichiers app.
enum KardsAutoBackup {
    static let interval: TimeInterval = 7 * 24 * 3600
    static let keepCount = 4
    private static let lastKey = "kards.autoBackup.last.v1"
    private static let logger = Logger(subsystem: "com.pokevault.ultra", category: "backup")

    static var directory: URL? {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first?
            .appendingPathComponent("KardsBackups", isDirectory: true)
    }

    static var lastBackupDate: Date? {
        UserDefaults.standard.object(forKey: lastKey) as? Date
    }

    static func isDue(now: Date = Date(), last: Date?) -> Bool {
        guard let last else { return true }
        return now.timeIntervalSince(last) >= interval
    }

    @MainActor
    static func runIfDue(context: ModelContext) async {
        guard isDue(last: lastBackupDate), let directory else { return }
        do {
            let items = try context.fetch(FetchDescriptor<StockItem>())
            guard !items.isEmpty else { return }
            let sales = try context.fetch(FetchDescriptor<SaleRecord>())
            let result = try await KardsBackupService.export(items: items, sales: sales)
            let fm = FileManager.default
            try fm.createDirectory(at: directory, withIntermediateDirectories: true)
            let destination = directory.appendingPathComponent(result.url.lastPathComponent)
            if fm.fileExists(atPath: destination.path) {
                try fm.removeItem(at: destination)
            }
            try fm.moveItem(at: result.url, to: destination)
            try fm.setAttributes([.protectionKey: FileProtectionType.complete], ofItemAtPath: destination.path)
            UserDefaults.standard.set(Date(), forKey: lastKey)
            try prune(directory: directory)
        } catch {
            logger.error("Sauvegarde automatique impossible : \(error.localizedDescription, privacy: .public)")
        }
    }

    private static func prune(directory: URL) throws {
        let fm = FileManager.default
        let files = try fm.contentsOfDirectory(at: directory, includingPropertiesForKeys: [.creationDateKey])
            .filter { $0.pathExtension == "kards" }
            .sorted { $0.lastPathComponent > $1.lastPathComponent }
        for old in files.dropFirst(keepCount) {
            try fm.removeItem(at: old)
        }
    }
}
