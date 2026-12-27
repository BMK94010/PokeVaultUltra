import SwiftData
import SwiftUI

/// « À faire aujourd'hui » : what is waiting, each line with the button that does it.
struct KardsTodayCard: View {
    @Environment(AppContainer.self) private var container
    @Environment(\.kards) private var k
    @Query private var parcels: [Parcel]
    @Query private var sales: [SaleRecord]
    @Query private var items: [StockItem]
    @Bindable private var queue = KardsPrintQueue.shared
    @State private var activeTool: KardsPortalDestination?

    private var tasks: [TodayTask] {
        let workspace = container.activeWorkspace
        let listed = items.filter {
            $0.quantity > 0 && workspace.matches(isPersonal: $0.isPersonal) && !$0.activeListedPlatforms.isEmpty
        }
        return TodayTasksEngine.tasks(
            parcels: parcels.map { .init(status: $0.status, shippedAt: $0.shippedAt) },
            pendingLabels: queue.pending.count,
            sales: sales.filter { workspace.matches(isPersonal: $0.isPersonal) }
                .map { .init(date: $0.date, hasParcel: $0.parcelId != nil) },
            listings: listed.map { .init(hasPhoto: $0.localImageFilename != nil, listedAt: $0.vintedListedAt) }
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
            .kardsCard(padding: KardsMetrics.s3)
        }
        .sheet(item: $activeTool) { KardsFeatureScreen(destination: $0) }
    }

    private func row(_ task: TodayTask) -> some View {
        Button { perform(task) } label: {
            HStack(spacing: KardsMetrics.s3) {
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
            .frame(minHeight: 52)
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
        case .parcelsToPack, .lateParcels, .salesWithoutParcel:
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
