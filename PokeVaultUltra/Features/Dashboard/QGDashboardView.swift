import SwiftUI
import SwiftData

struct QGDashboardView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(AppContainer.self) private var container
    @Environment(PrivacyManager.self) private var privacyManager

    @Query private var items: [StockItem]
    @Query private var sales: [SaleRecord]
    @Query private var parcels: [Parcel]
    @Query private var supplies: [SupplyItem]
    @Query private var wishlist: [WishlistItem]
    @Query(sort: \PriceSnapshot.date) private var snapshots: [PriceSnapshot]

    @State private var viewModel = QGDashboardViewModel()

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    if container.pricingService.isSyncing {
                        ProgressBanner(
                            title: "Actualisation des cotes TCGdex…",
                            progress: container.pricingService.progress,
                            detail: container.pricingService.statusDetail
                        )
                    }

                    let microSummary = MicroEnterpriseCalculator.summarize(
                        sales: sales,
                        urssafRatePercent: container.urssafRatePercent
                    )

                    PortfolioHeaderCard(
                        totalValue: viewModel.portfolioValue(items: items),
                        totalCost: viewModel.portfolioCost(items: items),
                        unrealizedProfit: viewModel.unrealizedProfit(items: items),
                        unrealizedPercent: viewModel.unrealizedProfitPercent(items: items),
                        monthlyNetProfit: microSummary.monthlyNetAfterTaxEUR
                    )

                    MultiStockSummaryStrip(items: items) { _ in
                        container.selectedTab = .stocks
                    }

                    PortfolioEvolutionChart(
                        snapshots: viewModel.filteredSnapshots(snapshots),
                        timeframe: $viewModel.selectedTimeframe
                    )

                    MicroEnterpriseCockpitCard(summary: microSummary)

                    QuickAlertsSection(
                        parcelsToPrepare: parcels.filter { $0.status == .toPrepare }.count,
                        lowSuppliesCount: supplies.filter(\.isLowStock).count,
                        dormantItemsCount: items.filter(\.isDormant).count,
                        wishlistHitsCount: wishlist.filter(\.isTargetReached).count,
                        onOpenSales: { container.selectedTab = .sales },
                        onOpenStocks: { container.selectedTab = .stocks }
                    )

                    if items.isEmpty {
                        Button {
                            MockData.seedDemoData(into: modelContext)
                            Haptics.notification(.success)
                        } label: {
                            Label("Charger des données de démonstration FR", systemImage: "sparkles")
                                .font(.subheadline.weight(.semibold))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 12)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(PVTheme.accentPrimary)
                    }
                }
                .padding()
            }
            .background(PVTheme.bgPrimary)
            .navigationTitle("QG PokéVault")
            .toolbar {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button {
                        privacyManager.toggleBlur()
                    } label: {
                        Image(systemName: privacyManager.isBlurred ? "eye.slash.fill" : "eye.fill")
                    }
                    .accessibilityLabel("Mode discrétion")

                    Button {
                        container.showQuickCommand = true
                    } label: {
                        Image(systemName: "magnifyingglass")
                    }
                    .accessibilityLabel("Commande rapide")

                    Button {
                        Task {
                            _ = await container.pricingService.refreshAllQuotes(items: items, context: modelContext)
                            Haptics.notification(.success)
                        }
                    } label: {
                        Image(systemName: "arrow.clockwise")
                    }
                    .disabled(container.pricingService.isSyncing)
                    .accessibilityLabel("Actualiser les cotes")
                }
            }
        }
    }
}
