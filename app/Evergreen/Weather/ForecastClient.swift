import Foundation

/// Where a forecast comes from. Tests hand in recorded answers.
protocol ForecastProviding: Sendable {
    func forecast(at place: Coordinate, now: Date) async throws -> Forecast
}

/// Open-Meteo's free forecast: no key, no account. Only the place, rounded to
/// about a kilometre, is sent.
struct ForecastClient: ForecastProviding {
    static let endpoint = "https://api.open-meteo.com/v1/forecast"

    /// Keeps nothing on disk: no cache, no cookies.
    private static let session = URLSession(configuration: .ephemeral)

    private static let timeout: TimeInterval = 15
    private static let okStatus = 200
    /// Today and the two days after it, as far as the rain check looks (`RainCheck.horizon`).
    private static let forecastDays = 3

    /// An answer that isn't a forecast.
    struct Refused: Error, Equatable {
        var status: Int
    }

    /// Fetches a URL's body, given how long it may take; the network in the app, a recorded answer in tests.
    var fetch: @Sendable (URL, TimeInterval) async throws -> Data = { url, limit in
        var request = URLRequest(url: url)
        request.timeoutInterval = limit
        let (data, response) = try await Self.session.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard status == Self.okStatus else { throw Refused(status: status) }
        return data
    }
    /// How a forecast that didn't come is tried again.
    var tries = ReadTries()

    static func url(for place: Coordinate) -> URL? {
        let place = place.rounded
        var parts = URLComponents(string: endpoint)
        parts?.queryItems = [
            URLQueryItem(name: "latitude", value: String(format: "%.2f", place.latitude)),
            URLQueryItem(name: "longitude", value: String(format: "%.2f", place.longitude)),
            URLQueryItem(name: "hourly", value: "precipitation_probability,precipitation"),
            URLQueryItem(name: "timezone", value: "auto"),
            URLQueryItem(name: "forecast_days", value: String(forecastDays)),
        ]
        return parts?.url
    }

    func forecast(at place: Coordinate, now: Date) async throws -> Forecast {
        guard let url = Self.url(for: place) else { throw URLError(.badURL) }
        let data = try await tries.run(mayPass: Self.mayPass) { left in
            guard left > 0 else { throw URLError(.timedOut) }
            return try await fetch(url, min(Self.timeout, left))
        }
        return try Forecast(openMeteo: data, fetchedAt: now, place: place.rounded)
    }

    /// No network, too many requests and trouble at the service may be gone a moment later; a refusal stays one.
    static func mayPass(_ error: any Error) -> Bool {
        if let refused = error as? Refused { return AITransport.mayPass(refused.status) }
        return (error as? URLError).map { $0.code != .cancelled } ?? false
    }
}
