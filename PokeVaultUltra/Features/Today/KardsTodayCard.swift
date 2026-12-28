import SwiftData
import SwiftUI

/// « À faire aujourd'hui » : what is waiting, each line with the button that does it.
struct KardsTodayCard: View {
    @Environment(AppContainer.self) private var container
    @Environment(\.kards) private var k
    @Query private var parcels: [Parcel]
    @Query private var sales: [SaleRecord]
    @ObservedObject private var gallery = VaultPhotoGalleryStore.shared
    @Query private var listed: [StockItem]
    @Bindable private var queue = KardsPrintQueue.shared
    @State private var activeTool: KardsPortalDestination?

    /// Fetches only the rows the card counts: open parcels, recent sales without parcel
    /// and in-stock listed items of the active workspace.
    init(workspace: WorkspaceScope, now: Date = Date(), calendar: Calendar = .current) {
        // Exclusion list, not inclusion: unknown raw values decode as `.toPrepare` and must still count.
        let packed = ParcelStatus.packed.rawValue
        let delivered = ParcelStatus.delivered.rawValue
        let issue = ParcelStatus.issue.rawValue
        _parcels = Query(filter: #Predicate<Parcel> {
            $0.statusRaw != packed && $0.statusRaw != delivered && $0.statusRaw != issue
        })

        let allScopes = workspace == .all
        let personal = workspace == .perso
        let saleLimit = calendar.date(byAdding: .day, value: -TodayTasksEngine.recentSaleDays, to: now) ?? now
        _sales = Query(filter: #Predicate<SaleRecord> {
            $0.parcelId == nil && $0.date >= saleLimit && (allScopes || $0.isPersonal == personal)
        })
        _listed = Query(filter: #Predicate<StockItem> {
            $0.quantity > 0 && (allScopes || $0.isPersonal == personal)
                && ($0.isListedOnVinted || $0.isListedOnCardmarket || $0.isListedOnLeboncoin || $0.isListedInShop)
        })
    }

    private var tasks: [TodayTask] {
        TodayTasksEngine.tasks(
            parcels: parcels.map { .init(status: $0.status, shippedAt: $0.shippedAt) },
            pendingLabels: queue.pending.count,
            sales: sales.map { .init(date: $0.date, hasParcel: $0.parcelId != nil) },
            listings: listed.map { .init(hasPhoto: gallery.primaryPhoto(for: $0) != nil, listedAt: $0.vintedListedAt) }
        )
    }

    var body: some View {
        let tasks = tasks
        VStack(alignment: .leading, spacing: KardsMetrics.s2) {
            KardsSection("À faire aujourd'hui")
            VStack(spacing: 0) {
                if tasks.isEmpty {
                    HStack(spacing: KardsMetrics.s3) {
                        KardsIconBadge(icon: "checkmark.seal.fill", tint: KardsTokens.gain)
                        Text("Rien à faire, tout est à jour")
                            .kardsText(.body)
                            .foregroundStyle(k.text)
                        Spacer(minLength: 0)
                    }
                    .frame(minHeight: 44)
                    .accessibilityElement(children: .combine)
                } else {
                    ForEach(Array(tasks.enumerated()), id: \.element.id) { index, task in
                        row(task)
                        if index < tasks.count - 1 {
                            Rectangle().fill(k.line).frame(height: 1).padding(.leading, 52)
                        }
                    }
                }
            }
            .kardsCard(.hero, padding: KardsMetrics.s4, tint: KardsTokens.accent())
        }
        .sheet(item: $activeTool) { KardsFeatureScreen(destination: $0) }
    }

    private func row(_ task: TodayTask) -> some View {
        Button { perform(task) } label: {
            KardsAdaptiveStack {
                KardsIconBadge(icon: task.icon, tint: tint(task.kind))
                VStack(alignment: .leading, spacing: 2) {
                    Text(task.title).kardsText(.body).fontWeight(.semibold).foregroundStyle(k.text)
                    Text(task.detail).kardsText(.caption).foregroundStyle(k.textMuted)
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: KardsMetrics.s2)
                Text(task.actionTitle)
                    .kardsText(.caption)
                    .fontWeight(.bold)
                    .foregroundStyle(KardsTokens.accent(container.activeWorkspace))
                    .padding(.horizontal, KardsMetrics.s3)
                    .frame(minHeight: 36)
                    .background(KardsTokens.accent(container.activeWorkspace).opacity(0.14), in: Capsule())
                    .fixedSize()
            }
            .padding(.vertical, KardsMetrics.s2)
            .frame(minHeight: KardsMetrics.touch)
            .contentShape(Rectangle())
        }
        .buttonStyle(KardsPressStyle(scale: 0.99))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(task.title), \(task.actionTitle)")
        .accessibilityHint(task.detail)
        .accessibilityAddTraits(.isButton)
    }

    private func tint(_ kind: TodayTask.Kind) -> Color {
        switch kind {
        case .parcelsToPack, .salesWithoutParcel: return KardsTokens.warning
        case .lateParcels: return KardsTokens.loss
        case .labelsToPrint: return KardsTokens.gain
        case .missingPhotos, .dormantListings: return KardsTokens.info
        }
    }

    private func perform(_ task: TodayTask) {
        Haptics.selection()
        switch task.kind {
        case .parcelsToPack, .lateParcels:
            container.selectedTab = .vinted
            container.pendingShortcut = "colis"
        case .salesWithoutParcel:
            KardsMotion.animate(KardsMotion.snappy) { container.selectedTab = .sales }
        case .labelsToPrint:
            if queue.printPending() == 0 { activeTool = .bluetoothPrinter }
        case .missingPhotos:
            activeTool = .photoStudio
        case .dormantListings:
            activeTool = .repricing
        }
    }
}
