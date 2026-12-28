import Foundation
import Observation
import SwiftData

/// Only identifiers are persisted. Always recheck stock and workspace on resume.
@MainActor @Observable
final class VintedPublicationQueue {
    static let shared = VintedPublicationQueue()
    private let defaults: UserDefaults
    private var queues: [WorkspaceScope: [UUID]] = [:]

    private static func key(_ scope: WorkspaceScope) -> String {
        "pv.vinted.publication.\(scope.rawValue).v1"
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        for scope in WorkspaceScope.allCases {
            queues[scope] = defaults.stringArray(forKey: Self.key(scope))?.compactMap(UUID.init(uuidString:)) ?? []
        }
    }

    static func eligible(_ item: StockItem, in scope: WorkspaceScope) -> Bool {
        scope.holds(item) && !item.isListedOnVinted && !item.vintedExcludedFromQueue && item.vintedStatus != .sold
    }

    func remaining(_ scope: WorkspaceScope, items: [StockItem]) -> [UUID] {
        let saved = queues[scope] ?? []
        guard !saved.isEmpty else { return [] }
        let ids = Set(items.lazy.filter { Self.eligible($0, in: scope) }.map(\.id))
        return saved.filter(ids.contains)
    }

    @discardableResult
    func start(_ selection: [StockItem], scope: WorkspaceScope) -> Bool {
        let ids = selection.filter { Self.eligible($0, in: scope) }.map(\.id)
        guard !ids.isEmpty else { return false }
        var seen = Set<UUID>()
        save((ids + (queues[scope] ?? [])).filter { seen.insert($0).inserted }, scope)
        return true
    }

    func postpone(_ id: UUID, scope: WorkspaceScope) {
        guard var ids = queues[scope], ids.contains(id) else { return }
        ids.removeAll { $0 == id }
        save(ids + [id], scope)
    }

    func finish(_ id: UUID) {
        for scope in WorkspaceScope.allCases {
            if let ids = queues[scope], ids.contains(id) { save(ids.filter { $0 != id }, scope) }
        }
    }

    func markOnline(_ item: StockItem, link: URL?, scope: WorkspaceScope, context: ModelContext) -> Bool {
        guard scope.holds(item), item.vintedStatus != .sold, item.modelContext === context else { return false }
        let old = (item.vintedListingURL, item.vintedStatusRaw, item.isListedOnVinted,
                   item.vintedListedAt, item.vintedLastRefreshAt, item.updatedAt)
        if let link { item.vintedListingURL = link.absoluteString }
        if item.vintedStatus != .reserved { item.vintedStatus = .online }
        item.vintedListedAt = item.vintedListedAt ?? Date()
        item.vintedLastRefreshAt = Date()
        item.updatedAt = Date()
        guard KardsPersistence.save(context) else {
            (item.vintedListingURL, item.vintedStatusRaw, item.isListedOnVinted,
             item.vintedListedAt, item.vintedLastRefreshAt, item.updatedAt) = old
            return false
        }
        finish(item.id)
        return true
    }

    func save(_ ids: [UUID], _ scope: WorkspaceScope) {
        queues[scope] = ids
        defaults.set(ids.map(\.uuidString), forKey: Self.key(scope))
    }
}
