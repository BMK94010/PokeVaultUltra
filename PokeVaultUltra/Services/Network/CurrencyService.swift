import Foundation

actor CurrencyService {
    private let client: APIClient
    private let cacheKey = "pv.currencyRatesCache"
    private let cacheDateKey = "pv.currencyRatesDate"

    private var cachedRates: [String: Double] = [
        "USD": 1.08,
        "JPY": 162.0,
        "KRW": 1480.0,
        "GBP": 0.85
    ]

    init(client: APIClient = .shared) {
        self.client = client
        if let stored = UserDefaults.standard.dictionary(forKey: cacheKey) as? [String: Double] {
            self.cachedRates = stored
        }
    }

    func refreshIfNeeded() async {
        if let lastDate = UserDefaults.standard.object(forKey: cacheDateKey) as? Date,
           Date().timeIntervalSince(lastDate) < 86_400 {
            return
        }
        do {
            let dto: FrankfurterRatesDTO = try await client.fetch(
                urlString: "https://api.frankfurter.app/latest?from=EUR&to=USD,JPY,KRW,GBP"
            )
            cachedRates = dto.rates
            UserDefaults.standard.set(dto.rates, forKey: cacheKey)
            UserDefaults.standard.set(Date(), forKey: cacheDateKey)
        } catch {
            // Keep cached fallback rates in offline mode
        }
    }

    func convertToEUR(amount: Double, from currencyCode: String) async -> Double {
        if currencyCode.uppercased() == "EUR" { return amount }
        await refreshIfNeeded()
        guard let rate = cachedRates[currencyCode.uppercased()], rate > 0 else {
            return amount
        }
        return amount / rate
    }

    func currentRates() -> [String: Double] {
        cachedRates
    }
}
