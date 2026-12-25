import SwiftUI
import SwiftData

struct KardsCalendarView: View {
    @Query(filter: #Predicate<Parcel> { $0.statusRaw == "toPrepare" || $0.statusRaw == "packed" })
    private var parcelsToShip: [Parcel]
    @Query(filter: #Predicate<StockItem> { $0.isListedOnVinted })
    private var listedOnVinted: [StockItem]
    @State private var status: String?
    @State private var working = false
    @State private var staleDays = 21

    private var year: Int { Calendar.current.component(.year, from: Date()) }

    var body: some View {
        Form {
            Section {
                Text("KARDS ajoute les événements dans l'agenda par défaut de l'iPhone. Si ton Google Agenda est synchronisé sur l'iPhone, ils y apparaissent aussi. Un événement déjà ajouté n'est jamais recréé.")
                    .kardsText(.callout)
                    .foregroundStyle(.secondary)
            }
            Section("Fiscalité") {
                addButton("Échéances URSSAF \(String(year))", systemImage: "building.columns") {
                    KardsCalendarService.urssafEntries(year: year) + KardsCalendarService.urssafEntries(year: year + 1).prefix(1)
                }
            }
            Section("Colis") {
                addButton("Colis à envoyer (\(parcelsToShip.count))", systemImage: "shippingbox") {
                    KardsCalendarService.parcelEntries(parcelsToShip)
                }
                .disabled(parcelsToShip.isEmpty)
            }
            Section("Vinted") {
                Stepper("Annonce en ligne depuis plus de \(staleDays) jours", value: $staleDays, in: 7...60, step: 7)
                    .frame(minHeight: 44)
                addButton("Rappel de relance demain 18 h", systemImage: "arrow.uturn.down.circle") {
                    KardsCalendarService.relistEntry(listedOnVinted, staleDays: staleDays).map { [$0] } ?? []
                }
            }
            if let status {
                Section { Text(status).kardsText(.callout) }
            }
        }
        .kardsListStyle()
        .navigationTitle("Agenda iPhone")
    }

    private func addButton(_ title: String, systemImage: String, entries: @escaping () -> [KardsCalendarService.Entry]) -> some View {
        Button {
            Task { await add(entries()) }
        } label: {
            Label(title, systemImage: systemImage)
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        }
        .disabled(working)
        .accessibilityLabel("Ajouter à l'agenda : \(title)")
    }

    private func add(_ entries: [KardsCalendarService.Entry]) async {
        guard !entries.isEmpty else {
            status = "Rien à ajouter pour l'instant."
            return
        }
        working = true
        defer { working = false }
        do {
            let created = try await KardsCalendarService.add(entries)
            status = created == 0 ? "Déjà dans ton agenda." : "\(created) événement\(created > 1 ? "s" : "") ajouté\(created > 1 ? "s" : "") à l'agenda."
            Haptics.notification(.success)
        } catch {
            status = error.localizedDescription
            Haptics.notification(.error)
        }
    }
}
