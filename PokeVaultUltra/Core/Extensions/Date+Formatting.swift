import Foundation

enum ChartTimeframe: String, CaseIterable, Identifiable, Sendable {
    case oneWeek = "1S"
    case oneMonth = "1M"
    case threeMonths = "3M"
    case oneYear = "1A"
    case all = "Tout"

    var id: String { rawValue }

    var startDate: Date? {
        let calendar = Calendar.current
        let now = Date()
        switch self {
        case .oneWeek: return calendar.date(byAdding: .day, value: -7, to: now)
        case .oneMonth: return calendar.date(byAdding: .month, value: -1, to: now)
        case .threeMonths: return calendar.date(byAdding: .month, value: -3, to: now)
        case .oneYear: return calendar.date(byAdding: .year, value: -1, to: now)
        case .all: return nil
        }
    }
}

extension Date {
    var startOfDay: Date {
        Calendar.current.startOfDay(for: self)
    }

    func formattedShortFR() -> String {
        FrenchDateFormatters.short.string(from: self)
    }

    func formattedTimestampFR() -> String {
        FrenchDateFormatters.timestamp.string(from: self)
    }

    func formattedWeekdayDayMonthFR() -> String {
        FrenchDateFormatters.weekdayDayMonth.string(from: self)
    }

    func daysSince(reference: Date = Date()) -> Int {
        Calendar.current.dateComponents([.day], from: self, to: reference).day ?? 0
    }
}

private enum FrenchDateFormatters {
    static let short = make("dd/MM/yyyy")
    static let timestamp = make("dd/MM/yyyy 'à' HH:mm")
    static let weekdayDayMonth = make("EEE d MMM")

    private static func make(_ format: String) -> DateFormatter {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "fr_FR")
        formatter.dateFormat = format
        return formatter
    }
}
