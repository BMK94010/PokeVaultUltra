import Foundation
import SwiftData

enum KardsSafetyBackupError: LocalizedError {
    case unavailable
    case emptySource

    var errorDescription: String? {
        switch self {
        case .unavailable: return "Sauvegarde de sécurité impossible : remplacement annulé, rien n'a été supprimé."
        case .emptySource: return "Le fichier ne contient aucun objet : remplacement refusé, rien n'a été supprimé."
        }
    }
}

struct BackupImportResult: Equatable {
    let importedCount: Int
    let safetyBackupURL: URL?
}

/// Full JSON copy of the collection written right before any "replace everything" import.
/// The replace is aborted when this copy cannot be written, so a failed backup never costs data.
enum KardsSafetyBackup {
    static let keepCount = 10
    static let filePrefix = "avant-remplacement-"
    private static let lastKey = "kards.safetyBackup.last.v1"

    static var defaultDirectory: URL? { KardsAutoBackup.directory }

    static var lastSafetyBackupDate: Date? {
        UserDefaults.standard.object(forKey: lastKey) as? Date
    }

    @MainActor
    static func snapshotBeforeReplace(context: ModelContext, reason: String,
                                      directory: URL? = defaultDirectory, now: Date = Date()) throws -> URL {
        guard let directory else { throw KardsSafetyBackupError.unavailable }
        let data = try JSONBackupManager.exportBackupData(context: context)
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyyMMdd-HHmmss"
        let url = directory.appendingPathComponent("\(filePrefix)\(reason)-\(formatter.string(from: now)).json")
        let fm = FileManager.default
        do {
            try fm.createDirectory(at: directory, withIntermediateDirectories: true)
            try data.write(to: url, options: .atomic)
        } catch {
            throw KardsSafetyBackupError.unavailable
        }
        try? fm.setAttributes([.protectionKey: FileProtectionType.complete], ofItemAtPath: url.path)
        UserDefaults.standard.set(now, forKey: lastKey)
        prune(directory: directory)
        return url
    }

    private static func prune(directory: URL) {
        let fm = FileManager.default
        guard let files = try? fm.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil) else { return }
        let backups = files
            .filter { $0.lastPathComponent.hasPrefix(filePrefix) && $0.pathExtension == "json" }
            .sorted { timestamp($0) > timestamp($1) }
        for old in backups.dropFirst(keepCount) {
            try? fm.removeItem(at: old)
        }
    }

    /// Trailing `yyyyMMdd-HHmmss` of the file name, so the order does not depend on the reason.
    private static func timestamp(_ url: URL) -> String {
        String(url.deletingPathExtension().lastPathComponent.suffix(15))
    }
}
