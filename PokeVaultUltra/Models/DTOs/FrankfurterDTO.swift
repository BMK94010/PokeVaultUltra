import Foundation

struct FrankfurterRatesDTO: Codable, Sendable {
    let amount: Double?
    let base: String
    let date: String
    let rates: [String: Double]
}
