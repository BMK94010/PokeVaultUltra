import Foundation
import MetricKit
import OSLog

/// Keeps Apple MetricKit reports (crashes, hangs, launch time) on the device only — nothing is sent anywhere.
final class KardsMetricKitObserver: NSObject, MXMetricManagerSubscriber, @unchecked Sendable {
    static let shared = KardsMetricKitObserver()
    private let logger = Logger(subsystem: "com.pokevault.ultra", category: "metrickit")
    private var started = false

    func start() {
        guard !started else { return }
        started = true
        MXMetricManager.shared.add(self)
    }

    static var directory: URL? {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first?
            .appendingPathComponent("KardsMetricKit", isDirectory: true)
    }

    func didReceive(_ payloads: [MXMetricPayload]) {
        payloads.forEach { store($0.jsonRepresentation(), prefix: "metrics") }
    }

    func didReceive(_ payloads: [MXDiagnosticPayload]) {
        payloads.forEach { store($0.jsonRepresentation(), prefix: "diagnostics") }
    }

    private func store(_ data: Data, prefix: String) {
        guard let dir = Self.directory else { return }
        do {
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            try data.write(to: dir.appendingPathComponent("\(prefix)-\(Int(Date().timeIntervalSince1970)).json"), options: .atomic)
            let files = try FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)
                .sorted { $0.lastPathComponent > $1.lastPathComponent }
            for old in files.dropFirst(30) { try? FileManager.default.removeItem(at: old) }
        } catch {
            logger.error("MetricKit : écriture impossible \(error.localizedDescription, privacy: .public)")
        }
    }
}
