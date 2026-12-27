import Observation
import SwiftData

/// Search index over live SwiftData models. Building it observes every indexed field,
/// so an edit that keeps the row count unchanged still invalidates it.
struct KardsLiveSearchIndex<Model: PersistentModel> where Model.ID == UUID {
    private(set) var entries: [KardsDataSearch.Entry] = []
    private var byId: [UUID: Model] = [:]

    init() {}

    /// `onChange` runs once, on the main actor, after the first change to an indexed field.
    @MainActor
    init(_ models: [Model], fields: (Model) -> [String?], onChange: @escaping @MainActor @Sendable () -> Void) {
        entries = withObservationTracking {
            models.map { KardsDataSearch.entry($0.id, fields($0)) }
        } onChange: {
            Task { @MainActor in onChange() }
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
