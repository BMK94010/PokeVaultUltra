import Foundation
import Observation
import SwiftData

/// Edit counter of a live search index. Indexes only hold it weakly, so a closed search frees it.
@Observable
final class KardsSearchRevision {
    private(set) var value = 0

    func bump() { value &+= 1 }
}

/// Search index over live SwiftData models. Building it observes every indexed field,
/// so an edit that keeps the row count unchanged still invalidates it.
struct KardsLiveSearchIndex<Model: PersistentModel> where Model.ID == UUID {
    private struct WeakRevision: @unchecked Sendable {
        weak var target: KardsSearchRevision?
    }

    private(set) var entries: [KardsDataSearch.Entry] = []
    private var byId: [UUID: Model] = [:]

    init() {}

    /// Bumps `revision` once, on the main actor, after the first change to an indexed field.
    @MainActor
    init(_ models: [Model], fields: (Model) -> [String?], revision: KardsSearchRevision) {
        let weakRevision = WeakRevision(target: revision)
        entries = withObservationTracking {
            models.map { KardsDataSearch.entry($0.id, fields($0)) }
        } onChange: {
            Task { @MainActor in weakRevision.target?.bump() }
        }
        byId = Dictionary(models.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
    }

    func hits(_ query: String, limit: Int) -> [Model] {
        KardsDataSearch.ids(in: entries, query: query, limit: limit).compactMap { byId[$0] }
    }
}

/// Rebuild key for a live index: the fetched rows (identity, not just count) plus an edit revision.
struct KardsLiveSearchIndexKey<Model: PersistentModel>: Equatable {
    let models: [Model]
    let revision: Int
}
