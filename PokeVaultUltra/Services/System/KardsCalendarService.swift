import EventKit
import Foundation
import OSLog

/// Writes KARDS deadlines into the iPhone calendar (Google Agenda included when synced). Write-only access, nothing leaves the device.
@MainActor
enum KardsCalendarService {
    enum CalendarError: LocalizedError {
        case denied, noCalendar

        var errorDescription: String? {
            switch self {
            case .denied: return "Accès à l'agenda refusé : Réglages iPhone → KARDS → Calendriers → Ajouter des événements."
            case .noCalendar: return "Aucun agenda par défaut sur cet iPhone (Réglages → Calendrier → Calendrier par défaut)."
            }
        }
    }

    struct Entry: Equatable, Sendable {
        let key: String
        let title: String
        let notes: String
        let start: Date
        let allDay: Bool
        let alarmMinutesBefore: Int
    }

    private static let store = EKEventStore()
    private static let logger = Logger(subsystem: "com.pokevault.ultra", category: "calendar")
    private static let addedKey = "pv.calendar.addedKeys.v1"

    /// Adds the entries not added before; returns how many events were created.
    static func add(_ entries: [Entry]) async throws -> Int {
        let granted = try await store.requestWriteOnlyAccessToEvents()
        guard granted else { throw CalendarError.denied }
        guard let calendar = store.defaultCalendarForNewEvents else { throw CalendarError.noCalendar }
        var added = Set(QoLPreferences.defaults.stringArray(forKey: addedKey) ?? [])
        var created = 0
        for entry in entries where !added.contains(entry.key) {
            let event = EKEvent(eventStore: store)
            event.calendar = calendar
            event.title = entry.title
            event.notes = entry.notes
            event.isAllDay = entry.allDay
            event.startDate = entry.start
            event.endDate = entry.allDay ? entry.start : entry.start.addingTimeInterval(30 * 60)
            event.addAlarm(EKAlarm(relativeOffset: TimeInterval(-entry.alarmMinutesBefore * 60)))
            try store.save(event, span: .thisEvent, commit: false)
            added.insert(entry.key)
            created += 1
        }
        if created > 0 {
            do {
                try store.commit()
            } catch {
                logger.error("Agenda : enregistrement impossible \(error.localizedDescription, privacy: .public)")
                store.reset()
                throw error
            }
            QoLPreferences.defaults.set(Array(added), forKey: addedKey)
        }
        return created
    }

    /// Micro-entreprise quarterly declarations: last day of the month after each quarter.
    nonisolated static func urssafEntries(year: Int, calendar: Calendar = .current) -> [Entry] {
        let deadlines: [(month: Int, day: Int, label: String)] = [
            (1, 31, "T4 \(year - 1)"), (4, 30, "T1 \(year)"), (7, 31, "T2 \(year)"), (10, 31, "T3 \(year)")
        ]
        return deadlines.compactMap { deadline in
            guard let date = calendar.date(from: DateComponents(year: year, month: deadline.month, day: deadline.day)) else { return nil }
            return Entry(
                key: "urssaf-\(year)-\(deadline.month)",
                title: "Déclaration URSSAF \(deadline.label)",
                notes: "Déclare ton chiffre d'affaires sur autoentrepreneur.urssaf.fr (montants dans KARDS → Fiscalité).",
                start: date,
                allDay: true,
                alarmMinutesBefore: 3 * 24 * 60 - 9 * 60
            )
        }
    }

    static func parcelEntries(_ parcels: [Parcel], now: Date = Date()) -> [Entry] {
        parcels.map { parcel in
            let deadline = parcel.shipByDate ?? parcel.createdAt.addingTimeInterval(2 * 24 * 3600)
            let who = parcel.recipientName.isEmpty ? parcel.saleSummary : parcel.recipientName
            let details = [parcel.saleSummary, parcel.carrier, parcel.trackingNumber].filter { !$0.isEmpty }
            return Entry(
                key: "parcel-\(parcel.id.uuidString)",
                title: "Envoyer le colis – \(who.isEmpty ? "vente Vinted" : who)",
                notes: details.joined(separator: " · "),
                start: max(deadline, now.addingTimeInterval(3600)),
                allDay: false,
                alarmMinutesBefore: 60
            )
        }
    }

    static func relistEntry(_ items: [StockItem], staleDays: Int = 21, now: Date = Date()) -> Entry? {
        let cutoff = now.addingTimeInterval(-Double(staleDays) * 24 * 3600)
        let stale = items.filter { $0.isListedOnVinted && ($0.vintedListedAt ?? now) <= cutoff }
        guard !stale.isEmpty else { return nil }
        let tomorrow = Calendar.current.date(bySettingHour: 18, minute: 0, second: 0,
                                             of: now.addingTimeInterval(24 * 3600)) ?? now.addingTimeInterval(24 * 3600)
        return Entry(
            key: "relist-\(Calendar.current.dateComponents([.year, .month, .day], from: now).description)",
            title: "Relances Vinted : \(stale.count) annonce\(stale.count > 1 ? "s" : "") en ligne depuis plus de \(staleDays) j",
            notes: stale.prefix(40).map { "• \($0.name)" }.joined(separator: "\n"),
            start: tomorrow,
            allDay: false,
            alarmMinutesBefore: 0
        )
    }
}
