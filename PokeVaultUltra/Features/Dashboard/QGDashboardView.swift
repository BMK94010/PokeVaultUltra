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
    @State private var showQuickAdd = false
    @State private var showQuickSale = false
    @State private var showIntelligenceSuite = false
    @State private var showSuperAI = false
    @State private var showListingGen = false
    @State private var showWishlistRadar = false

    var body: some View {
        let scopedItems = items.filter { container.activeWorkspace.matches(isPersonal: $0.isPersonal) }
        let proSales = sales.filter { !$0.isPersonal }
        let microSummary = MicroEnterpriseCalculator.summarize(
            sales: proSales,
            urssafRatePercent: container.urssafRatePercent
        )
        let dormantCount = scopedItems.reduce(0) { $0 + ($1.isDormant ? 1 : 0) }
        let parcelsPending = parcels.reduce(0) { $0 + ($1.status == .toPrepare ? 1 : 0) }
        let lowSupplies = supplies.reduce(0) { $0 + ($1.isLowStock ? 1 : 0) }
        let wishlistHits = wishlist.reduce(0) { $0 + ($1.isTargetReached ? 1 : 0) }

        NavigationStack {
            ScrollView {
                LazyVStack(spacing: 14) {
                    WorkspaceScopeBar()

                    if container.pricingService.isSyncing {
                        ProgressBanner(
                            title: "Actualisation des cotes TCGdex…",
                            progress: container.pricingService.progress,
                            detail: container.pricingService.statusDetail
                        )
                        .transition(.move(edge: .top).combined(with: .opacity))
                    }

                    PortfolioHeaderCard(
                        totalValue: viewModel.portfolioValue(items: scopedItems),
                        totalCost: viewModel.portfolioCost(items: scopedItems),
                        unrealizedProfit: viewModel.unrealizedProfit(items: scopedItems),
                        unrealizedPercent: viewModel.unrealizedProfitPercent(items: scopedItems),
                        monthlyNetProfit: container.activeWorkspace == .perso ? 0 : microSummary.monthlyNetAfterTaxEUR
                    )

                    quickActionStrip

                    proPowerToolsStrip

                    MultiStockSummaryStrip(items: scopedItems) { _ in
                        withAnimation(PVTheme.snappySpring) {
                            container.selectedTab = .stocks
                        }
                    }

                    PortfolioEvolutionChart(
                        snapshots: viewModel.filteredSnapshots(snapshots),
                        timeframe: $viewModel.selectedTimeframe
                    )

                    TopMoversCard(items: scopedItems)

                    if container.activeWorkspace != .perso {
                        MicroEnterpriseCockpitCard(summary: microSummary)
                    }

                    QuickAlertsSection(
                        parcelsToPrepare: parcelsPending,
                        lowSuppliesCount: lowSupplies,
                        dormantItemsCount: dormantCount,
                        wishlistHitsCount: wishlistHits,
                        onOpenSales: {
                            withAnimation(PVTheme.snappySpring) { container.selectedTab = .sales }
                        },
                        onOpenStocks: {
                            withAnimation(PVTheme.snappySpring) { container.selectedTab = .stocks }
                        }
                    )

                    if items.isEmpty {
                        Button {
                            withAnimation(PVTheme.snappySpring) {
                                MockData.seedDemoData(into: modelContext)
                            }
                            Haptics.notification(.success)
                        } label: {
                            Label("Charger des données de démonstration FR", systemImage: "sparkles")
                                .font(.subheadline.weight(.semibold))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 13)
                                .foregroundStyle(.white)
                                .background(PVTheme.holoGradient)
                                .clipShape(RoundedRectangle(cornerRadius: PVTheme.cornerMedium, style: .continuous))
                        }
                        .buttonStyle(PVScaleButtonStyle())
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
            }
            .scrollIndicators(.hidden)
            .refreshable {
                _ = await container.pricingService.refreshAllQuotes(items: items, context: modelContext)
                Haptics.notification(.success)
            }
            .background(PVProAmbientBackdrop(accent: PVTheme.accentPrimary))
            .navigationTitle("QG PokéVault")
            .toolbar {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button {
                        withAnimation(PVTheme.snappySpring) {
                            privacyManager.toggleBlur()
                        }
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
            .sheet(isPresented: $showQuickAdd) { EditItemSheet(existingItem: nil) }
            .sheet(isPresented: $showQuickSale) { QuickSaleSheet(item: nil) }
            .sheet(isPresented: $showIntelligenceSuite) { ProIntelligenceSuiteView() }
            .sheet(isPresented: $showSuperAI) { SuperVisionAIView() }
            .sheet(isPresented: $showListingGen) { ProductListingGeneratorView() }
            .sheet(isPresented: $showWishlistRadar) { WishlistPriceRadarView() }
        }
    }

    private var proPowerToolsStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                proChip(title: "Intelligence (10)", icon: "brain.head.profile", tint: PVTheme.accentPrimary) {
                    showIntelligenceSuite = true
                }
                proChip(title: "Super IA Vision", icon: "sparkles", tint: PVTheme.accentViolet) {
                    showSuperAI = true
                }
                proChip(title: "Fiches Pro/Perso", icon: "doc.text.fill", tint: PVTheme.accentGold) {
                    showListingGen = true
                }
                proChip(title: "Radar Prix", icon: "bell.badge.fill", tint: PVTheme.positive) {
                    showWishlistRadar = true
                }
            }
        }
    }

    private func proChip(title: String, icon: String, tint: Color, action: @escaping () -> Void) -> some View {
        Button {
            Haptics.selection()
            action()
        } label: {
            Label(title, systemImage: icon)
                .font(.caption.bold())
                .foregroundStyle(PVTheme.textPrimary)
                .padding(.horizontal, 12)
                .padding(.vertical, 9)
                .background(PVTheme.bgSurface, in: Capsule())
                .overlay(Capsule().strokeBorder(tint.opacity(0.45), lineWidth: 1))
        }
        .buttonStyle(PVScaleButtonStyle())
    }

    private var quickActionStrip: some View {
        HStack(spacing: 10) {
            quickActionButton(title: "Scanner", icon: "camera.viewfinder", tint: PVTheme.accentPrimary) {
                Haptics.selection()
                withAnimation(PVTheme.snappySpring) { container.selectedTab = .scanner }
            }
            quickActionButton(title: "Ajouter", icon: "plus.rectangle.on.rectangle", tint: PVTheme.accentViolet) {
                Haptics.selection()
                showQuickAdd = true
            }
            quickActionButton(title: "Vendre", icon: "eurosign.circle.fill", tint: PVTheme.positive) {
                Haptics.selection()
                showQuickSale = true
            }
        }
    }

    private func quickActionButton(title: String, icon: String, tint: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 7) {
                Image(systemName: icon)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(tint)
                Text(title)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(PVTheme.textPrimary)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 11)
            .background(PVTheme.bgSurface)
            .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 13, style: .continuous)
                    .strokeBorder(PVTheme.borderSubtle, lineWidth: 1)
            )
        }
        .buttonStyle(PVScaleButtonStyle())
    }
}
