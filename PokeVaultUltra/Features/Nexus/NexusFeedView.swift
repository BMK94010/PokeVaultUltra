import SwiftUI
import SwiftData

/// The Fil inside Accueil: what « À faire aujourd'hui » does not cover (cotes, Gmail, photos Devin), then the activity.
struct NexusFeedSection: View {
    @Environment(AppContainer.self) private var container
    @Environment(\.modelContext) private var context
    @Query(sort: \StockItem.updatedAt, order: .reverse) private var items: [StockItem]
    @Query(sort: \SaleRecord.date, order: .reverse) private var sales: [SaleRecord]
    @AppStorage(NexusFeedEngine.snoozeKey) private var snoozedRaw = "{}"
    @State private var busy: NexusTask.Kind?
    @State private var failedPhotos = 0
    /// Tasks sit right under « À faire aujourd'hui », the activity at the bottom of Accueil.
    var showsTasks = true
    var showsActivity = true

    var body: some View {
        let snoozed = NexusFeedEngine.snoozed(snoozedRaw)
        let tasks = !showsTasks ? [] : NexusFeedEngine.tasks(items: items, parcels: [], sales: sales, failedPhotos: failedPhotos,
                                          lastGmailSync: GmailSalesSyncService.shared.lastSync,
                                          workspace: container.activeWorkspace)
            .filter { !snoozed.contains($0.id) && [.requote, .gmail, .devinRetry].contains($0.kind) }
        Group {
            ForEach(tasks) { task in
                NexusTaskCard(task: task, isBusy: busy == task.kind,
                              onAction: { run(task) },
                              onSnooze: { KardsMotion.animate(KardsMotion.snappy) { snoozedRaw = NexusFeedEngine.snooze(task.id, in: snoozedRaw) } })
            }
            if showsActivity {
                NexusActivityList(items: items, sales: sales, workspace: container.activeWorkspace)
            }
        }
        .task { failedPhotos = DevinSentPhoto.load().filter { $0.status == .failed }.count }
    }

    private func run(_ task: NexusTask) {
        Haptics.impact(.medium)
        switch task.kind {
        case .devinRetry: KardsMotion.animate(KardsMotion.snappy) { container.selectedTab = .scanner }
        case .requote:
            busy = .requote
            Task {
                let result = await container.pricingService.refreshAllQuotes(items: items, context: context)
                busy = nil
                container.toastMessage = "Cotes actualisées · \(result.updatedCount) carte(s)"
            }
        case .gmail:
            busy = .gmail
            Task {
                await GmailSalesSyncService.shared.syncNow(context: context)
                busy = nil
                container.toastMessage = "Import Gmail demandé à Devin"
            }
        default: break
        }
    }
}

/// One task: icon, count, detail, main action; swipe left or "Plus tard" hides it for 24 h.
struct NexusTaskCard: View {
    let task: NexusTask
    let isBusy: Bool
    let onAction: () -> Void
    let onSnooze: () -> Void
    @State private var dragX: CGFloat = 0

    var body: some View {
        HStack(spacing: KardsMetrics.s3) {
            Image(systemName: task.icon)
                .font(.title3.weight(.semibold))
                .foregroundStyle(task.tint)
                .frame(width: 48, height: 48)
                .background(task.tint.opacity(0.16), in: RoundedRectangle(cornerRadius: KardsMetrics.rS, style: .continuous))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: KardsMetrics.s1) {
                    Text(task.title).kardsText(.bodyStrong).foregroundStyle(KardsTokens.text)
                        .lineLimit(1).minimumScaleFactor(0.8)
                    if task.count > 0 { KardsPill(text: "\(task.count)", tint: task.tint, showDot: false) }
                }
                Text(task.detail).kardsText(.caption).foregroundStyle(KardsTokens.textSecondary).lineLimit(2)
            }
            .accessibilityElement(children: .combine)
            .accessibilityAction(named: "Reporter à plus tard", onSnooze)
            Spacer(minLength: 0)
            Button(action: onAction) {
                Group {
                    if isBusy { ProgressView() } else { Text(task.actionTitle).kardsText(.callout).fontWeight(.semibold).lineLimit(1).fixedSize() }
                }
                .padding(.horizontal, KardsMetrics.s3)
                .frame(minWidth: 44, minHeight: 44)
                .background(task.tint.opacity(0.18), in: Capsule())
                .foregroundStyle(task.tint)
            }
            .buttonStyle(KardsPressStyle())
            .disabled(isBusy)
            .accessibilityLabel("\(task.actionTitle) : \(task.title)")
        }
        .kardsCard(padding: KardsMetrics.s3)
        .offset(x: dragX)
        .gesture(
            DragGesture(minimumDistance: 24)
                .onChanged { dragX = min(0, $0.translation.width) }
                .onEnded { value in
                    if value.translation.width < -110 { onSnooze() }
                    KardsMotion.animate(KardsMotion.snappy) { dragX = 0 }
                }
        )
        .contextMenu {
            Button("Plus tard (24 h)", systemImage: "moon.zzz", action: onSnooze)
        }
        .accessibilityElement(children: .contain)
        .accessibilityAction(named: "Plus tard") { onSnooze() }
    }
}

/// Latest activity: Devin additions and sales, newest first.
struct NexusActivityList: View {
    let items: [StockItem]
    let sales: [SaleRecord]
    let workspace: WorkspaceScope

    private struct Event: Identifiable {
        let id: String
        let date: Date
        let icon: String
        let title: String
        let detail: String
        let tint: Color
    }

    private var events: [Event] {
        let added: [Event] = items
            .filter { workspace.matches(isPersonal: $0.isPersonal) }
            .sorted { $0.createdAt > $1.createdAt }
            .prefix(8)
            .map { item in
                Event(id: "i\(item.id)", date: item.createdAt, icon: item.notes.contains("Devin") ? "sparkles" : "plus",
                      title: item.name, detail: "Ajouté · \(item.effectiveValuationUnit.formattedEUR())", tint: KardsTokens.info)
            }
        let sold: [Event] = sales
            .filter { workspace.matches(isPersonal: $0.isPersonal) }
            .prefix(8)
            .map { sale in
                Event(id: "s\(sale.id)", date: sale.date, icon: "eurosign", title: sale.itemName,
                      detail: "Vendu · \(sale.grossAmountEUR.formattedEUR())", tint: KardsTokens.gain)
            }
        return Array((added + sold).sorted { $0.date > $1.date }.prefix(10))
    }

    var body: some View {
        let events = events
        if !events.isEmpty {
            KardsSection("Activité")
            VStack(spacing: 0) {
                ForEach(events) { event in
                    HStack(spacing: KardsMetrics.s3) {
                        Image(systemName: event.icon).foregroundStyle(event.tint).frame(width: 28)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(event.title).kardsText(.callout).foregroundStyle(KardsTokens.text).lineLimit(1)
                            Text(event.detail).kardsText(.caption).foregroundStyle(KardsTokens.textSecondary)
                        }
                        Spacer()
                        Text(event.date.kardsRelative)
                            .kardsText(.micro)
                            .foregroundStyle(KardsTokens.textTertiary)
                    }
                    .frame(minHeight: 52)
                    .accessibilityElement(children: .combine)
                }
            }
            .kardsCard(padding: KardsMetrics.s3)
        }
    }
}
