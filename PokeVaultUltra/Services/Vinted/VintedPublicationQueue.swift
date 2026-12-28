import Foundation
import Observation
import SwiftData

/// Only identifiers are persisted. Always recheck stock and workspace on resume.
@MainActor @Observable
final class VintedPublicationQueue {
    static let shared = VintedPublicationQueue()
    private let defaults: UserDefaults
    private var queues: [WorkspaceScope: [UUID]] = [:]
    private static let uncheckedKey = "pv.vinted.unconfirmed.v1"
    private(set) var unconfirmed: Set<UUID>

    private static func key(_ scope: WorkspaceScope) -> String {
        "pv.vinted.publication.\(scope.rawValue).v1"
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        unconfirmed = Set(defaults.stringArray(forKey: Self.uncheckedKey)?.compactMap(UUID.init(uuidString:)) ?? [])
        for scope in WorkspaceScope.allCases {
            queues[scope] = defaults.stringArray(forKey: Self.key(scope))?.compactMap(UUID.init(uuidString:)) ?? []
        }
    }

    func flagUnconfirmed(_ id: UUID, _ value: Bool) {
        if value { unconfirmed.insert(id) } else { unconfirmed.remove(id) }
        defaults.set(unconfirmed.map(\.uuidString), forKey: Self.uncheckedKey)
    }

    static func eligible(_ item: StockItem, in scope: WorkspaceScope) -> Bool {
        scope.holds(item) && !item.isListedOnVinted && !item.vintedExcludedFromQueue && item.vintedStatus != .sold
    }

    static func canRecover(_ item: StockItem, in scope: WorkspaceScope) -> Bool {
        scope.holds(item) && !item.isListedOnVinted && item.vintedStatus != .sold &&
            item.vintedStatus?.isActiveOnVinted != true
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
        flagUnconfirmed(item.id, false)
        finish(item.id)
        return true
    }

    func save(_ ids: [UUID], _ scope: WorkspaceScope) {
        queues[scope] = ids
        defaults.set(ids.map(\.uuidString), forKey: Self.key(scope))
    }
}

struct VintedDraftStep: Identifiable, Equatable {
    let id: UUID
    let name: String
    let draft: VintedWebDraft
    let files: [String]
    let needsCheck: Bool
    let hasLink: Bool

    var issue: String? {
        if needsCheck { return "Brouillon à vérifier sur Vinted" }
        if hasLink { return "Annonce déjà liée" }
        if !draft.price.isFinite || draft.price < 0.01 { return "Prix à renseigner" }
        if draft.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ||
            draft.description.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return "Texte à compléter" }
        if files.isEmpty { return "Photo à ajouter" }
        if files.count > 10 { return "Plus de 10 photos" }
        return nil
    }

    static func amount(_ text: String) -> Double? {
        let value = text.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: ",", with: ".")
        guard value.range(of: #"^[0-9]{1,7}(\.[0-9]{1,2})?$"#, options: .regularExpression) != nil,
              let price = Double(value), price > 0 else { return nil }
        return price
    }
}
