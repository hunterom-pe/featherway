import CoreLocation
import Foundation

struct RoundWeather: Codable {
    let observedAt: Date
    let station: String
    let condition: String?
    let temperatureCelsius: Double?
    let windKilometersPerHour: Double?
}

enum RoundWeatherService {
    private static let session: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 5
        config.timeoutIntervalForResource = 7
        return URLSession(configuration: config)
    }()

    static func snapshot(at course: CLLocation) async throws -> RoundWeather? {
        // A course location rounded to roughly a kilometer is enough for station lookup.
        let point = String(format: "%.2f,%.2f", locale: Locale(identifier: "en_US_POSIX"),
                           course.coordinate.latitude, course.coordinate.longitude)
        let properties = try await get(Feature<Point>.self, path: "/points/\(point)").properties
        guard let stationListURL = URL(string: properties.observationStations),
              stationListURL.scheme == "https", stationListURL.host == "api.weather.gov" else { return nil }

        let collection = try await get(Stations.self, path: stationListURL.path)
        let nearby = collection.features.compactMap { station -> (id: String, distance: CLLocationDistance)? in
            let coordinate = station.geometry.coordinates
            guard coordinate.count >= 2 else { return nil }
            let location = CLLocation(latitude: coordinate[1], longitude: coordinate[0])
            let distance = course.distance(from: location)
            let id = station.properties.stationIdentifier
            guard distance <= 50_000, !id.isEmpty, id.utf8.allSatisfy({
                (48...57).contains($0) || (65...90).contains($0)
            }) else { return nil }
            return (id, distance)
        }.sorted { $0.distance < $1.distance }

        for station in nearby.prefix(3) {
            try Task.checkCancellation()
            let path = "/stations/\(station.id)/observations/latest"
            if let response = try? await get(Feature<Observation>.self, path: path),
               let weather = response.properties.snapshot(station: station.id, now: .now) {
                return weather
            }
        }
        return nil
    }

    private static func get<Value: Decodable>(_ type: Value.Type, path: String) async throws -> Value {
        var url = URLComponents()
        url.scheme = "https"
        url.host = "api.weather.gov"
        url.path = path
        guard let endpoint = url.url else { throw URLError(.badURL) }
        var request = URLRequest(url: endpoint)
        request.setValue("application/geo+json", forHTTPHeaderField: "Accept")
        request.setValue("Featherway (https://unrivaled-nasturtium-c7d722.netlify.app/)",
                         forHTTPHeaderField: "User-Agent")
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
            throw URLError(.badServerResponse)
        }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode(type, from: data)
    }

    private struct Feature<Properties: Decodable>: Decodable {
        let properties: Properties
    }

    private struct Point: Decodable {
        let observationStations: String
    }

    private struct Stations: Decodable {
        struct Station: Decodable {
            struct Geometry: Decodable { let coordinates: [Double] }
            struct Properties: Decodable { let stationIdentifier: String }
            let geometry: Geometry
            let properties: Properties
        }

        let features: [Station]
    }

    struct Observation: Decodable {
        struct Quantity: Decodable {
            let value: Double?
            let unitCode: String
        }

        let timestamp: Date
        let textDescription: String
        let temperature: Quantity
        let windSpeed: Quantity

        func snapshot(station: String, now: Date) -> RoundWeather? {
            guard (-7_200...300).contains(timestamp.timeIntervalSince(now)) else { return nil }
            let condition = textDescription.trimmingCharacters(in: .whitespacesAndNewlines)
            let temperatureCelsius = temperature.unitCode == "wmoUnit:degC" ? temperature.value : nil
            let windKilometersPerHour: Double?
            switch windSpeed.unitCode {
            case "wmoUnit:km_h": windKilometersPerHour = windSpeed.value
            case "wmoUnit:m_s": windKilometersPerHour = windSpeed.value.map { $0 * 3.6 }
            default: windKilometersPerHour = nil
            }
            guard !condition.isEmpty || temperatureCelsius != nil || windKilometersPerHour != nil else { return nil }
            return RoundWeather(observedAt: timestamp, station: station,
                                condition: condition.isEmpty ? nil : condition,
                                temperatureCelsius: temperatureCelsius,
                                windKilometersPerHour: windKilometersPerHour)
        }
    }
}
