import CoreLocation
import Foundation

struct RoundWeather: Codable {
    let observedAt: Date
    let station: String
    let condition: String?
    let temperatureCelsius: Double?
    let windKilometersPerHour: Double?
    let windDirectionDegrees: Double?

    var windCompassPoint: String? {
        guard let degrees = windDirectionDegrees, (0...360).contains(degrees) else { return nil }
        let points = ["N", "NE", "E", "SE", "S", "SW", "W", "NW"]
        return points[Int((degrees / 45).rounded()) % points.count]
    }
}

struct RoundDaylight: Codable {
    let sunrise: Date?
    let sunset: Date?
    let timeZoneIdentifier: String

    static func estimate(for date: Date, at location: CLLocation, timeZone: TimeZone) -> RoundDaylight? {
        let coordinate = location.coordinate
        guard CLLocationCoordinate2DIsValid(coordinate) else { return nil }
        var local = Calendar(identifier: .gregorian)
        local.timeZone = timeZone
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(secondsFromGMT: 0)!
        let localDate = local.dateComponents([.year, .month, .day], from: date)
        guard let utcAnchor = utc.date(from: localDate) else { return nil }

        var sunrise: Date?
        var sunset: Date?
        // Longitude can put a course's local day on either side of UTC midnight.
        for offset in [0, -1, 1] {
            guard let utcDay = utc.date(byAdding: .day, value: offset, to: utcAnchor),
                  let events = solarEvents(on: utcDay, coordinate: coordinate, calendar: utc) else { continue }
            if sunrise == nil, local.isDate(events.sunrise, inSameDayAs: date) { sunrise = events.sunrise }
            if sunset == nil, local.isDate(events.sunset, inSameDayAs: date) { sunset = events.sunset }
            if sunrise != nil && sunset != nil { break }
        }
        guard sunrise != nil || sunset != nil else { return nil }
        return RoundDaylight(sunrise: sunrise, sunset: sunset, timeZoneIdentifier: timeZone.identifier)
    }

    // NOAA's approximate solar position equations. The times describe an unobstructed horizon.
    private static func solarEvents(on day: Date, coordinate: CLLocationCoordinate2D,
                                    calendar: Calendar) -> (sunrise: Date, sunset: Date)? {
        guard let ordinal = calendar.ordinality(of: .day, in: .year, for: day),
              let daysInYear = calendar.range(of: .day, in: .year, for: day)?.count else { return nil }
        let yearAngle = 2 * Double.pi * Double(ordinal - 1) / Double(daysInYear)
        let sinYear = sin(yearAngle)
        let cosYear = cos(yearAngle)
        let sinTwiceYear = sin(2 * yearAngle)
        let cosTwiceYear = cos(2 * yearAngle)
        let equationOfTime = 229.18 * (0.000075 + 0.001868 * cosYear - 0.032077 * sinYear
                                       - 0.014615 * cosTwiceYear - 0.040849 * sinTwiceYear)
        let declination = 0.006918 - 0.399912 * cosYear + 0.070257 * sinYear
            - 0.006758 * cosTwiceYear + 0.000907 * sinTwiceYear
            - 0.002697 * cos(3 * yearAngle) + 0.00148 * sin(3 * yearAngle)
        let latitude = coordinate.latitude * .pi / 180
        let zenith = 90.833 * Double.pi / 180
        let cosHourAngle = (cos(zenith) - sin(latitude) * sin(declination)) / (cos(latitude) * cos(declination))
        guard (-1...1).contains(cosHourAngle) else { return nil }
        let minutesFromNoon = acos(cosHourAngle) * 720 / .pi
        let solarNoon = 720 - 4 * coordinate.longitude - equationOfTime
        return (day.addingTimeInterval((solarNoon - minutesFromNoon) * 60),
                day.addingTimeInterval((solarNoon + minutesFromNoon) * 60))
    }
}

enum RoundWeatherService {
    private static let session: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 5
        config.timeoutIntervalForResource = 7
        return URLSession(configuration: config)
    }()

    static func snapshot(at course: CLLocation) async throws -> (weather: RoundWeather?, timeZone: TimeZone?) {
        // A course location rounded to roughly a kilometer is enough for station lookup.
        let point = String(format: "%.2f,%.2f", locale: Locale(identifier: "en_US_POSIX"),
                           course.coordinate.latitude, course.coordinate.longitude)
        let properties = try await get(Feature<Point>.self, path: "/points/\(point)").properties
        let timeZone = properties.timeZone.flatMap(TimeZone.init(identifier:))
        let weather = try? await stationWeather(at: course, stationsURL: properties.observationStations)
        return (weather, timeZone)
    }

    private static func stationWeather(at course: CLLocation, stationsURL: String) async throws -> RoundWeather? {
        guard let stationListURL = URL(string: stationsURL),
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
        let timeZone: String?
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
        let windDirection: Quantity?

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
            let degrees = windDirection?.unitCode == "wmoUnit:degree_(angle)" ? windDirection?.value : nil
            return RoundWeather(observedAt: timestamp, station: station,
                                condition: condition.isEmpty ? nil : condition,
                                temperatureCelsius: temperatureCelsius,
                                windKilometersPerHour: windKilometersPerHour, windDirectionDegrees: degrees)
        }
    }
}
