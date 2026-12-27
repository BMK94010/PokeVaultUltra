import SwiftUI
import SwiftData

extension StocksContainerView {
    @ToolbarContentBuilder
    func stockToolbar(filtered: [StockItem]) -> some ToolbarContent {
        if isPresented {
            ToolbarItem(placement: .cancellationAction) {
                Button("Fermer") { dismiss() }
            }
        }
        ToolbarItemGroup(placement: .topBarTrailing) {
            Button {
                KardsMotion.animate(KardsMotion.quick) {
                    isSelecting.toggle()
                    if !isSelecting { viewModel.selectedForLabels = [] }
                }
            } label: {
                if isSelecting { Text("Terminé").bold() } else { Image(systemName: "checkmark.circle") }
            }
            .accessibilityLabel(isSelecting ? "Terminer la sélection" : "Sélectionner plusieurs articles")

            if !isSelecting {
            Menu {
                Button("Grille", systemImage: "square.grid.2x2") {
                    viewModel.displayMode = .grid
                    useSwipeListMode = false
                    useCompact3x3Grid = false
                }
                Button("Grille dense", systemImage: "square.grid.3x3") {
                    viewModel.displayMode = .grid
                    useSwipeListMode = false
                    useCompact3x3Grid = true
                }
                Button("Liste", systemImage: "list.bullet.rectangle") {
                    useSwipeListMode = true
                }
                Button("Classeur 3D", systemImage: "book.pages") {
                    show3DBinder = true
                }
            } label: {
                Image(systemName: useSwipeListMode ? "list.bullet.rectangle" : (useCompact3x3Grid ? "square.grid.3x3" : "square.grid.2x2"))
            }
            .accessibilityLabel("Affichage du stock")

            Button {
                showFilters = true
            } label: {
                Image(systemName: "line.3.horizontal.decrease.circle")
            }
            .accessibilityLabel("Filtres")
            }

            Menu {
                Button("Ajouter au stock", systemImage: "plus") { showAddItem = true }
                Button("Vendre", systemImage: "eurosign") { showFreeSale = true }
                Button("Solder en masse", systemImage: "percent") { showBulkDiscount = true }
                Button("Modifier en masse", systemImage: "slider.horizontal.3") { showBatchEdit = true }
                Button("Exporter CSV (PRU, cote, marge)", systemImage: "tablecells") {
                    do {
                        csvExportURL = try StockCSVService.writeFile(allItems)
                    } catch {
                        csvStatus = "Export CSV impossible : \(error.localizedDescription)"
                    }
                }
                Button("Importer CSV / Cardmarket", systemImage: "square.and.arrow.down") { showCSVImporter = true }
                Button("Simuler une offre", systemImage: "function") { showOfferSimulator = true }
                Button("Composer un lot", systemImage: "square.stack.3d.up") { showLotComposer = true }
                Button("Mode présentation", systemImage: "play.rectangle") { showPresentation = true }
                Divider()
                Button("Actualiser toutes les cotes", systemImage: "arrow.clockwise") {
                    Task { _ = await container.pricingService.refreshAllQuotes(items: allItems, context: modelContext) }
                }
                Button("Exporter en CSV Excel FR", systemImage: "square.and.arrow.up") {
                    let csv = CSVExportManager.exportStockCSV(items: filtered)
                    csvShareURL = try? CSVExportManager.writeTemporaryFile(content: csv, filename: "PokeVault_Stocks.csv")
                }
                Button("Imprimer étiquettes QR", systemImage: "qrcode") {
                    showLabelPrinter = true
                }
                Divider()
                Button("Vider l'inventaire…", systemImage: "trash", role: .destructive) {
                    showClearInventoryConfirm = true
                }
            } label: {
                Image(systemName: "ellipsis.circle")
            }
            .accessibilityLabel("Actions du stock")
        }
    }
}
