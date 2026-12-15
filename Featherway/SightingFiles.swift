import Foundation
import ImageIO

struct SightingLocation: Codable {
    let course: String
    let hole: Int?

    var courseKey: String {
        Self.courseKey(for: course)
    }

    static func courseKey(for course: String) -> String {
        course.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ").lowercased()
    }

    static func distinctCourses(in photos: [URL], details: [URL: SightingDetails]) -> [SightingLocation] {
        var seen = Set<String>()
        return photos.compactMap { url in
            guard let location = details[url]?.location, !location.courseKey.isEmpty,
                  seen.insert(location.courseKey).inserted else { return nil }
            return location
        }
    }

    var displayText: String {
        [course.isEmpty ? nil : course, hole.map { "Hole \($0)" }]
            .compactMap { $0 }.joined(separator: " · ")
    }

    init?(course: String, hole: Int?) {
        self.course = course.trimmingCharacters(in: .whitespacesAndNewlines)
        self.hole = hole.flatMap { (1...18).contains($0) ? $0 : nil }
        if self.course.isEmpty && self.hole == nil { return nil }
    }
}

enum RoundLength: Int, CaseIterable, Codable {
    case nine = 9
    case eighteen = 18
}

struct CourseScorecard: Decodable, Identifiable {
    struct Tee: Decodable, Identifiable {
        let id: String
        let name: String
        let yards: [Int]
    }

    let courseName: String
    let attribution: String
    let source: URL
    let license: URL?
    let aliases: [String]
    let pars: [Int]
    let tees: [Tee]

    var id: String { courseName }

    static var resourceURL: URL? {
        Bundle.main.url(forResource: "CourseScorecards", withExtension: "json")
    }

    static let catalog: [CourseScorecard] = {
        guard let resourceURL, let data = try? Data(contentsOf: resourceURL),
              let cards = try? JSONDecoder().decode([Self].self, from: data) else { return [] }
        return cards.filter { card in
            [9, 18].contains(card.pars.count) && card.tees.allSatisfy { $0.yards.count == card.pars.count }
        }
    }()

    static func layouts(at course: String) -> [CourseScorecard] {
        let prefix: String
        switch matchKey(course) {
        case "tpc scottsdale": prefix = "TPC Scottsdale "
        case "arizona biltmore golf club", "arizona biltmore country club", "arizona biltmore":
            prefix = "Arizona Biltmore Golf Club "
        default: return []
        }
        return catalog.filter { $0.courseName.hasPrefix(prefix) }
    }

    static func matching(_ course: String) -> CourseScorecard? {
        catalog.first { $0.matches(course) }
    }

    private func matches(_ course: String) -> Bool {
        let key = Self.matchKey(course)
        return ([courseName] + aliases).contains { Self.matchKey($0) == key }
    }

    static func matchKey(_ course: String) -> String {
        course.lowercased().split { !$0.isLetter && !$0.isNumber }.joined(separator: " ")
    }
}

struct RoundScorecard: Codable {
    let length: RoundLength
    let scores: [Int: Int]
    private let backNine: Bool?
    let teeID: String?

    init(length: RoundLength = .eighteen, isBackNine: Bool = false, scores: [Int: Int] = [:],
         teeID: String? = nil) {
        self.length = length
        self.teeID = teeID
        backNine = length == .nine && isBackNine ? true : nil
        let holes = backNine == true ? 10...18 : 1...length.rawValue
        self.scores = scores.filter { holes.contains($0.key) && Self.validStrokes.contains($0.value) }
    }

    var isBackNine: Bool { length == .nine && backNine == true }

    var holes: ClosedRange<Int> {
        isBackNine ? 10...18 : 1...length.rawValue
    }

    private var sourceTee: (card: CourseScorecard, tee: CourseScorecard.Tee)? {
        guard let teeID else { return nil }
        for card in CourseScorecard.catalog {
            if let tee = card.tees.first(where: { $0.id == teeID }) { return (card, tee) }
        }
        return nil
    }

    var courseScorecard: CourseScorecard? { sourceTee?.card }
    var tee: CourseScorecard.Tee? { sourceTee?.tee }

    func holeDetails(_ hole: Int) -> (par: Int, yards: Int)? {
        guard holes.contains(hole), let (card, tee) = sourceTee,
              card.pars.indices.contains(hole - 1) else { return nil }
        return (card.pars[hole - 1], tee.yards[hole - 1])
    }

    static let validStrokes = 1...99

    var total: Int? {
        guard scores.count == length.rawValue else { return nil }
        return scores.values.reduce(0, +)
    }
}

struct ActiveRound {
    let id: UUID
    let startedAt: Date
    let course: String
    let lastSavedHole: Int?
    var scorecard: RoundScorecard
    var weather: RoundWeather?
    var daylight: RoundDaylight?

    init?(course: String, lastSavedHole: Int? = nil, id: UUID = UUID(), startedAt: Date = .now,
          scorecard: RoundScorecard = RoundScorecard(), weather: RoundWeather? = nil, daylight: RoundDaylight? = nil) {
        let trimmed = course.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        self.id = id
        self.startedAt = startedAt
        self.course = trimmed
        self.scorecard = scorecard
        self.weather = weather
        self.daylight = daylight
        self.lastSavedHole = lastSavedHole.flatMap { (1...18).contains($0) ? $0 : nil }
    }

    var courseKey: String {
        SightingLocation.courseKey(for: course)
    }

    func recording(_ location: SightingLocation?) -> ActiveRound {
        guard let location, location.courseKey == courseKey, let hole = location.hole else { return self }
        return ActiveRound(course: course, lastSavedHole: hole, id: id, startedAt: startedAt,
                           scorecard: scorecard, weather: weather, daylight: daylight) ?? self
    }

    static func load(from defaults: UserDefaults = .standard) -> ActiveRound? {
        guard let values = defaults.dictionary(forKey: "activeRound"),
              let course = values["course"] as? String else { return nil }
        let id = (values["id"] as? String).flatMap(UUID.init(uuidString:))
        let length = (values["roundLength"] as? Int).flatMap(RoundLength.init(rawValue:)) ?? .eighteen
        let savedScores = values["holeScores"] as? [String: Int] ?? [:]
        let scores = savedScores.reduce(into: [Int: Int]()) { result, entry in
            if let hole = Int(entry.key) {
                result[hole] = entry.value
            }
        }
        let weather = (values["weather"] as? Data).flatMap { try? PropertyListDecoder().decode(RoundWeather.self, from: $0) }
        let daylight = (values["daylight"] as? Data).flatMap { try? PropertyListDecoder().decode(RoundDaylight.self, from: $0) }
        let round = ActiveRound(course: course, lastSavedHole: values["lastSavedHole"] as? Int,
                                id: id ?? UUID(), startedAt: values["startedAt"] as? Date ?? .now,
                                scorecard: RoundScorecard(length: length,
                                                          isBackNine: values["backNine"] as? Bool ?? false,
                                                          scores: scores, teeID: values["teeID"] as? String),
                                weather: weather, daylight: daylight)
        if id == nil { store(round, in: defaults) }
        return round
    }

    static func store(_ round: ActiveRound?, in defaults: UserDefaults = .standard) {
        if let round {
            var values: [String: Any] = ["course": round.course, "id": round.id.uuidString, "startedAt": round.startedAt]
            values["lastSavedHole"] = round.lastSavedHole
            values["roundLength"] = round.scorecard.length.rawValue
            values["backNine"] = round.scorecard.isBackNine
            values["teeID"] = round.scorecard.teeID
            if let weather = round.weather {
                values["weather"] = try? PropertyListEncoder().encode(weather)
            }
            if let daylight = round.daylight {
                values["daylight"] = try? PropertyListEncoder().encode(daylight)
            }
            values["holeScores"] = Dictionary(uniqueKeysWithValues: round.scorecard.scores.map { (String($0.key), $0.value) })
            defaults.set(values, forKey: "activeRound")
        } else {
            defaults.removeObject(forKey: "activeRound")
        }
    }
}

struct CompletedRound: Codable, Identifiable {
    let id: UUID
    let course: String
    let startedAt: Date
    let endedAt: Date
    let notes: String?
    let totalScore: Int?
    let scorecard: RoundScorecard?
    let weather: RoundWeather?
    let daylight: RoundDaylight?

    init(_ active: ActiveRound, notes: String, totalScore: Int?, endedAt: Date = .now) {
        id = active.id
        course = active.course
        startedAt = active.startedAt
        self.endedAt = endedAt
        let text = notes.trimmingCharacters(in: .whitespacesAndNewlines)
        self.notes = text.isEmpty ? nil : text
        self.totalScore = active.scorecard.total ?? totalScore
        self.scorecard = active.scorecard
        self.weather = active.weather
        self.daylight = active.daylight
    }
}

struct SightingDetails: Codable {
    let name: String?
    let notes: String?
    let observedAt: Date?
    let roundID: UUID?
    let location: SightingLocation?

    var isFreeRoam: Bool { location == nil && roundID == nil }

    func matches(_ query: String) -> Bool {
        let fields = [name ?? "Unnamed sighting", location?.course ?? ""]
        return fields.contains { field in
            field.range(of: query, options: [.caseInsensitive, .diacriticInsensitive],
                        locale: .current) != nil
        }
    }

    init(name: String?, location: SightingLocation?, notes: String? = nil, observedAt: Date? = nil, roundID: UUID? = nil) {
        let trimmed = name?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        self.name = trimmed.isEmpty ? nil : trimmed
        let observation = notes?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        self.notes = observation.isEmpty ? nil : observation
        self.location = location
        self.observedAt = observedAt
        self.roundID = roundID
    }
}

struct BirdGroup: Identifiable {
    let id: String
    let name: String
    let cover: URL
    let photos: [URL]

    static func namedGroups(at course: String, sightings: [URL], details: [URL: SightingDetails]) -> [BirdGroup] {
        let courseKey = SightingLocation.courseKey(for: course)
        guard !courseKey.isEmpty else { return [] }
        let photos = sightings.filter { details[$0]?.location?.courseKey == courseKey }
        return groups(for: photos, details: details).filter { !$0.id.isEmpty }
    }

    static func groups(for sightings: [URL], details: [URL: SightingDetails]) -> [BirdGroup] {
        func key(for url: URL) -> String {
            let name = details[url]?.name ?? ""
            return name.split(whereSeparator: { $0.isWhitespace })
                .joined(separator: " ").lowercased()
        }

        let photosByName = Dictionary(grouping: sightings, by: key)
        let orderedNames = photosByName.keys.sorted { lhs, rhs in
            if lhs.isEmpty || rhs.isEmpty { return !lhs.isEmpty && rhs.isEmpty }
            return lhs.localizedStandardCompare(rhs) == .orderedAscending
        }
        return orderedNames.compactMap { id in
            guard let photos = photosByName[id], let cover = photos.first else { return nil }
            return BirdGroup(id: id, name: details[cover]?.name ?? "Unnamed sightings",
                             cover: cover, photos: photos)
        }
    }
}

struct SightingDay: Identifiable {
    let id: Date?
    let photos: [URL]

    static func groups(for photos: [URL], calendar: Calendar = .current,
                       observedAt: (URL) -> Date? = SightingFiles.savedAt(for:)) -> [SightingDay] {
        let dated = photos.map { (photo: $0, date: observedAt($0)) }
        let byDay = Dictionary(grouping: dated) { entry in
            entry.date.map { calendar.startOfDay(for: $0) }
        }
        return byDay.map { day, entries in
            let ordered = entries.sorted { ($0.date ?? .distantPast) > ($1.date ?? .distantPast) }
            return SightingDay(id: day, photos: ordered.map(\.photo))
        }.sorted { ($0.id ?? .distantPast) > ($1.id ?? .distantPast) }
    }
}

struct SightingFiles {
    let directory: URL

    static let local = SightingFiles(directory: URL.applicationSupportDirectory
        .appending(path: "Sightings", directoryHint: .isDirectory))

    func list() throws -> [URL] {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return try FileManager.default.contentsOfDirectory(
            at: directory, includingPropertiesForKeys: nil, options: .skipsHiddenFiles
        )
        .compactMap { entry -> URL? in
            let photo: URL
            switch entry.pathExtension {
            case "jpg": photo = entry
            case "sighting":
                photo = entry.appending(path: entry.deletingPathExtension().lastPathComponent + ".jpg")
            default: return nil
            }
            guard (try? photo.resourceValues(forKeys: [.isRegularFileKey]))?.isRegularFile == true else {
                return nil
            }
            return photo
        }
        .sorted { $0.lastPathComponent > $1.lastPathComponent }
    }

    func save(_ jpeg: Data, name: String = "", location: SightingLocation? = nil, notes: String? = nil, observedAt: Date? = nil, roundID: UUID? = nil, at date: Date = .now) throws -> URL {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let milliseconds = Int64(date.timeIntervalSince1970 * 1000)
        let id = "\(milliseconds)-\(UUID().uuidString)"
        let filename = id + ".jpg"
        let details = SightingDetails(name: name, location: location, notes: notes, observedAt: observedAt, roundID: roundID)
        if details.name == nil && location == nil && details.notes == nil && observedAt == nil && roundID == nil {
            let url = directory.appending(path: filename)
            try jpeg.write(to: url, options: .atomic)
            return url
        }

        return try savePackage(jpeg, id: id, details: details)
    }

    private func savePackage(_ jpeg: Data, id: String, details: SightingDetails) throws -> URL {
        let filename = id + ".jpg"
        // Publish the photo and its details together. Incomplete folders stay out of the collection.
        let staging = directory.appending(path: ".staging-" + UUID().uuidString, directoryHint: .isDirectory)
        let destination = directory.appending(path: id + ".sighting", directoryHint: .isDirectory)
        let files = FileManager.default
        try files.createDirectory(at: staging, withIntermediateDirectories: false)
        defer { try? files.removeItem(at: staging) }
        let stagedPhoto = staging.appending(path: filename)
        try jpeg.write(to: stagedPhoto)
        try Self.update(details, for: stagedPhoto)
        try files.moveItem(at: staging, to: destination)
        return destination.appending(path: filename)
    }

    func completedRounds() throws -> (rounds: [CompletedRound], unreadableCount: Int) {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let files = try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
            .filter { $0.lastPathComponent.hasPrefix("round-") && $0.pathExtension == "json" }
        let decoder = JSONDecoder()
        let rounds = files.compactMap { file in
            try? decoder.decode(CompletedRound.self, from: Data(contentsOf: file))
        }
        return (rounds.sorted { $0.endedAt > $1.endedAt }, files.count - rounds.count)
    }

    func saveRound(_ round: CompletedRound) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let file = directory.appending(path: "round-" + round.id.uuidString + ".json")
        try JSONEncoder().encode(round).write(to: file, options: .atomic)
    }

    private struct Backup: Codable {
        let version: Int
        let sightings: [Entry]
        let rounds: [CompletedRound]?

        struct Entry: Codable {
            let id: String
            let jpeg: Data
            let details: SightingDetails
        }
    }

    func makeBackup() async throws -> (data: Data, unreadableRoundCount: Int) {
        let entries = try list().map { photo in
            try Backup.Entry(id: photo.deletingPathExtension().lastPathComponent,
                             jpeg: Data(contentsOf: photo), details: Self.details(for: photo))
        }
        let encoder = PropertyListEncoder()
        encoder.outputFormat = .binary
        let completed = try completedRounds()
        let data = try encoder.encode(Backup(version: 1, sightings: entries, rounds: completed.rounds))
        return (data, completed.unreadableCount)
    }

    func restoreBackup(from file: URL) async throws -> (sightings: Int, rounds: Int) {
        let hasAccess = file.startAccessingSecurityScopedResource()
        defer { if hasAccess { file.stopAccessingSecurityScopedResource() } }
        let data = try Data(contentsOf: file, options: .mappedIfSafe)
        let backup = try PropertyListDecoder().decode(Backup.self, from: data)
        guard backup.version == 1, backup.sightings.allSatisfy({ entry in
            let parts = entry.id.split(separator: "-", maxSplits: 1)
            guard parts.count == 2, Int64(parts[0]) != nil,
                  UUID(uuidString: String(parts[1])) != nil,
                  let source = CGImageSourceCreateWithData(entry.jpeg as CFData, nil) else { return false }
            return CGImageSourceGetType(source) as String? == "public.jpeg" &&
                CGImageSourceGetStatusAtIndex(source, 0) == .statusComplete
        }) else { throw CocoaError(.fileReadCorruptFile) }

        var existing = Set(try list().map { $0.deletingPathExtension().lastPathComponent.lowercased() })
        var restored = 0
        for entry in backup.sightings where existing.insert(entry.id.lowercased()).inserted {
            _ = try savePackage(entry.jpeg, id: entry.id, details: entry.details)
            restored += 1
        }
        var existingRounds = Set(try completedRounds().rounds.map(\.id))
        var restoredRounds = 0
        for round in backup.rounds ?? [] where existingRounds.insert(round.id).inserted {
            try saveRound(round)
            restoredRounds += 1
        }
        return (restored, restoredRounds)
    }

    static func sightingTimestamp(day: Date, time: Date, calendar: Calendar = .current) -> Date {
        let clock = calendar.dateComponents([.hour, .minute, .second], from: time)
        return calendar.date(bySettingHour: clock.hour ?? 0, minute: clock.minute ?? 0,
                             second: clock.second ?? 0, of: day) ?? day
    }

    static func savedAt(for photo: URL) -> Date? {
        let filename = photo.deletingPathExtension().lastPathComponent
        guard let separator = filename.firstIndex(of: "-"),
              let milliseconds = Int64(filename[..<separator]) else { return nil }
        return Date(timeIntervalSince1970: Double(milliseconds) / 1000)
    }

    static func delete(_ photo: URL) throws {
        let files = FileManager.default
        let folder = photo.deletingLastPathComponent()
        let packaged = folder.pathExtension == "sighting"
        let source = packaged ? folder : photo
        let removed = source.deletingLastPathComponent().appending(path: ".removed-" + UUID().uuidString)
        // Move the entry out of the visible collection before cleaning up its files.
        try files.moveItem(at: source, to: removed)
        if !packaged {
            try? files.removeItem(at: detailsURL(for: photo))
        }
        try? files.removeItem(at: removed)
    }

    static func update(_ details: SightingDetails, for photo: URL) throws {
        guard FileManager.default.fileExists(atPath: photo.path) else {
            throw CocoaError(.fileNoSuchFile)
        }
        let data = try JSONEncoder().encode(details)
        try data.write(to: detailsURL(for: photo), options: .atomic)
    }

    private static func detailsURL(for photo: URL) -> URL {
        photo.deletingPathExtension().appendingPathExtension("details.json")
    }

    static func details(for photo: URL) -> SightingDetails {
        let url = detailsURL(for: photo)
        if let data = try? Data(contentsOf: url),
           let edited = try? JSONDecoder().decode(SightingDetails.self, from: data) {
            return edited
        }
        return SightingDetails(name: originalName(for: photo), location: originalLocation(for: photo))
    }

    private static func originalLocation(for photo: URL) -> SightingLocation? {
        let folder = photo.deletingLastPathComponent()
        guard folder.pathExtension == "sighting",
              let data = try? Data(contentsOf: folder.appending(path: "location.json")) else { return nil }
        return try? JSONDecoder().decode(SightingLocation.self, from: data)
    }

    private static func originalName(for photo: URL) -> String? {
        let folder = photo.deletingLastPathComponent()
        guard folder.pathExtension == "sighting" else { return nil }
        return try? String(contentsOf: folder.appending(path: "name.txt"), encoding: .utf8)
    }
}
