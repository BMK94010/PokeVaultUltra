import Foundation
import CryptoKit
import OSLog

/// Keeps every Vinted delivery slip in `Documents/Vinted/<yyyy-MM-dd>/`, one folder per day,
/// visible in the Files app. The day folder is created the first time the app opens on a new day.
final class VintedDailyArchive: @unchecked Sendable {
    static let shared = VintedDailyArchive()
    static let rootFolderName = "Vinted"

    private let root: URL?
    private let calendar: Calendar
    private let fileManager = FileManager.default
    private let lock = NSLock()
    private let logger = Logger(subsystem: "com.pokevault.ultra", category: "vinted-archive")

    init(root: URL? = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first?
            .appendingPathComponent(VintedDailyArchive.rootFolderName, isDirectory: true),
         calendar: Calendar = .current) {
        self.root = root
        self.calendar = calendar
    }

    static func folderName(for date: Date, calendar: Calendar = .current) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }

    /// Creates `Vinted/<day>/` when it does not exist yet and returns it.
    @discardableResult
    func openDay(_ date: Date = Date()) -> URL? {
        guard let root else { return nil }
        let folder = root.appendingPathComponent(Self.folderName(for: date, calendar: calendar), isDirectory: true)
        do {
            try fileManager.createDirectory(at: folder, withIntermediateDirectories: true)
            return folder
        } catch {
            logger.error("Dossier Vinted du jour impossible à créer : \(error.localizedDescription, privacy: .public)")
            return nil
        }
    }

    /// Saves the original slip and its 100 × 150 crop in the folder of the day.
    /// A file already saved that day with the same content is not written twice.
    @discardableResult
    func store(sourcePDF: Data, thermalPDF: Data?, title: String, date: Date = Date()) -> [URL] {
        lock.lock()
        defer { lock.unlock() }
        guard let folder = openDay(date) else { return [] }
        let base = Self.safeName(title)
        var saved: [URL] = []
        if let url = write(sourcePDF, named: base, in: folder) { saved.append(url) }
        if let thermalPDF, let url = write(thermalPDF, named: "\(base) 100x150", in: folder) { saved.append(url) }
        return saved
    }

    func files(on date: Date = Date()) -> [URL] {
        guard let root else { return [] }
        let folder = root.appendingPathComponent(Self.folderName(for: date, calendar: calendar), isDirectory: true)
        let urls = (try? fileManager.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        return urls.filter { $0.pathExtension.lowercased() == "pdf" }.sorted { $0.lastPathComponent < $1.lastPathComponent }
    }

    static func safeName(_ title: String) -> String {
        var name = title.trimmingCharacters(in: .whitespacesAndNewlines)
        if name.lowercased().hasSuffix(".pdf") { name = String(name.dropLast(4)) }
        let forbidden = CharacterSet(charactersIn: "/\\:?%*|\"<>").union(.newlines).union(.controlCharacters)
        name = name.components(separatedBy: forbidden).joined(separator: "-")
        name = String(name.prefix(80)).trimmingCharacters(in: CharacterSet(charactersIn: " ."))
        return name.isEmpty ? "Bordereau" : name
    }

    private func write(_ data: Data, named base: String, in folder: URL) -> URL? {
        let hash = SHA256.hash(data: data)
        var index = 1
        while index < 1000 {
            let name = index == 1 ? "\(base).pdf" : "\(base) (\(index)).pdf"
            let url = folder.appendingPathComponent(name)
            guard fileManager.fileExists(atPath: url.path) else {
                do {
                    try data.write(to: url, options: .atomic)
                    return url
                } catch {
                    logger.error("Bordereau non enregistré dans le dossier Vinted : \(error.localizedDescription, privacy: .public)")
                    return nil
                }
            }
            if let existing = try? Data(contentsOf: url), SHA256.hash(data: existing) == hash { return url }
            index += 1
        }
        return nil
    }
}
