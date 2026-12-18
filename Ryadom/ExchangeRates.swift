import Foundation

struct ExchangeRateTable: Codable, Equatable {
    let day: String
    // Each quote is the number of units per EUR, the reference currency of the table.
    let quotes: [String: Decimal]

    static func dayKey(for date: Date) -> String {
        let parts = Calendar(identifier: .gregorian).dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }

    func convert(_ cents: Int64, from source: Currency, to destination: Currency) -> Int64? {
        if source == destination { return cents }
        guard var amount = convertedValue(Decimal(cents), from: source, to: destination),
              amount >= 0, amount <= 1_000_000_000_000 else { return nil }
        var rounded = Decimal()
        NSDecimalRound(&rounded, &amount, 0, .plain)
        return NSDecimalNumber(decimal: rounded).int64Value
    }

    /// Account totals can contain negative balances and round once after adding all positions.
    func convertedValue(_ cents: Decimal, from source: Currency, to destination: Currency) -> Decimal? {
        if source == destination { return cents }
        guard let from = quote(for: source), let to = quote(for: destination) else { return nil }
        let value = cents * to / from
        return value.isNaN ? nil : value
    }

    func fillingMissingQuotes(from other: Self) -> Self {
        guard day == other.day else { return self }
        return Self(day: day, quotes: quotes.merging(other.quotes) { saved, _ in saved })
    }

    private func quote(for currency: Currency) -> Decimal? {
        if currency == .eur { return 1 }
        guard let rate = quotes[currency.rawValue], !rate.isNaN, rate > 0 else { return nil }
        return rate
    }
}

actor ExchangeRateService {
    static let shared = ExchangeRateService()

    private struct Row: Decodable {
        let date: String
        let base: Currency
        let quote: Currency
        let rate: Decimal
    }

    private struct CachedTable: Codable {
        let table: ExchangeRateTable
        let fetchedAt: Date
    }

    private static let cacheKey = "ryadom.exchange-rates.v2"
    private var cache = UserDefaults.standard.data(forKey: cacheKey)
        .flatMap { try? JSONDecoder().decode([String: CachedTable].self, from: $0) } ?? [:]
    private var requests: [String: Task<ExchangeRateTable?, Error>] = [:]

    func table(for day: String) async throws -> ExchangeRateTable? {
        guard day <= ExchangeRateTable.dayKey(for: .now) else { return nil }
        let cached = cache[day]
        if let cached, cached.fetchedAt.timeIntervalSinceNow > -4 * 3600 { return cached.table }
        if let request = requests[day] {
            return try resolved(await request.result, fallback: cached?.table)
        }
        let request = Task { try await Self.download(day: day) }
        requests[day] = request
        defer { requests[day] = nil }
        let result = await request.result
        if case .success(let table?) = result {
            cache[day] = CachedTable(table: table, fetchedAt: .now)
            if cache.count > 120, let oldest = cache.min(by: { $0.value.fetchedAt < $1.value.fetchedAt })?.key {
                cache[oldest] = nil
            }
            if let encoded = try? JSONEncoder().encode(cache) {
                UserDefaults.standard.set(encoded, forKey: Self.cacheKey)
            }
        }
        return try resolved(result, fallback: cached?.table)
    }

    private func resolved(_ result: Result<ExchangeRateTable?, Error>, fallback: ExchangeRateTable?) throws -> ExchangeRateTable? {
        switch result {
        case .success(let table): return table ?? fallback
        case .failure(let error):
            if let fallback { return fallback }
            throw error
        }
    }

    /// Official National Bank of Belarus rates come first: they are what Belarusian banks
    /// and receipts use. Frankfurter (ECB and other central banks) fills in the rest.
    private static func download(day: String) async throws -> ExchangeRateTable? {
        let official = Task { try await nationalBankQuotes(day: day) }
        let reference = Task { try await frankfurterQuotes(day: day) }
        let officialQuotes = try? await official.value
        let referenceResult = await reference.result
        var quotes = (try? referenceResult.get()) ?? [:]
        if let officialQuotes { quotes.merge(officialQuotes) { _, official in official } }
        if quotes.isEmpty {
            if officialQuotes == nil, case .failure(let error) = referenceResult { throw error }
            return nil
        }
        return ExchangeRateTable(day: day, quotes: quotes)
    }

    private static func frankfurterQuotes(day: String) async throws -> [String: Decimal] {
        var endpoint = URLComponents()
        endpoint.scheme = "https"
        endpoint.host = "api.frankfurter.dev"
        endpoint.path = "/v2/rates"
        endpoint.queryItems = [
            URLQueryItem(name: "base", value: Currency.eur.rawValue),
            URLQueryItem(name: "quotes", value: Currency.allCases.filter { $0 != .eur }.map(\.rawValue).joined(separator: ",")),
            URLQueryItem(name: "date", value: day)
        ]
        guard let url = endpoint.url else { throw URLError(.badURL) }
        let (data, response) = try await URLSession.shared.data(for: URLRequest(url: url, timeoutInterval: 8))
        guard let response = response as? HTTPURLResponse else { throw URLError(.badServerResponse) }
        if response.statusCode == 404 { return [:] }
        guard response.statusCode == 200 else { throw URLError(.badServerResponse) }
        let rows = try JSONDecoder().decode([Row].self, from: data)
        var quotes: [String: Decimal] = [:]
        for row in rows where row.date == day && row.base == .eur && !row.rate.isNaN && row.rate > 0 {
            quotes[row.quote.rawValue] = row.rate
        }
        return quotes
    }

    private struct NationalBankRow: Decodable {
        let abbreviation: String
        let scale: Decimal
        let rate: Decimal

        enum CodingKeys: String, CodingKey {
            case abbreviation = "Cur_Abbreviation", scale = "Cur_Scale", rate = "Cur_OfficialRate"
        }
    }

    private static func nationalBankQuotes(day: String) async throws -> [String: Decimal] {
        var endpoint = URLComponents()
        endpoint.scheme = "https"
        endpoint.host = "api.nbrb.by"
        endpoint.path = "/exrates/rates"
        endpoint.queryItems = [URLQueryItem(name: "ondate", value: day), URLQueryItem(name: "periodicity", value: "0")]
        guard let url = endpoint.url else { throw URLError(.badURL) }
        let (data, response) = try await URLSession.shared.data(for: URLRequest(url: url, timeoutInterval: 8))
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
        let rows = try JSONDecoder().decode([NationalBankRow].self, from: data)
        return nationalBankTable(rows.map { ($0.abbreviation, $0.scale, $0.rate) })
    }

    /// Converts "BYN for `scale` units" rates into units per EUR, the table's reference.
    static func nationalBankTable(_ rows: [(code: String, scale: Decimal, rate: Decimal)]) -> [String: Decimal] {
        var bynPerUnit: [String: Decimal] = [:]
        for row in rows where row.scale > 0 && row.rate > 0 && !row.rate.isNaN {
            bynPerUnit[row.code] = row.rate / row.scale
        }
        guard let bynPerEUR = bynPerUnit[Currency.eur.rawValue] else { return [:] }
        var quotes: [String: Decimal] = [Currency.byn.rawValue: bynPerEUR]
        for currency in Currency.allCases where currency != .eur && currency != .byn {
            if let perUnit = bynPerUnit[currency.rawValue] { quotes[currency.rawValue] = bynPerEUR / perUnit }
        }
        return quotes
    }
}
