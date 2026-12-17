import Foundation
import CryptoKit

enum ReviewError: String, LocalizedError {
    case invalid = "The record changed or is ineligible. Refresh before deciding."
    case response = "CloudKit returned an incomplete result. Refresh and check the console before retrying."
    case access = "CloudKit denied access. Check the environment, key ID and permissions."
    case unavailable = "The request failed. Refresh to check its outcome before retrying."
    case key = "Couldn’t access the local signing key. Check Keychain access."
    case ledger = "The local decision history is unavailable. Check your Application Support folder."
    var errorDescription: String? { rawValue }
}

enum Space: String, CaseIterable, Codable {
    case practice, development, production
    var title: String { rawValue.capitalized }
}

enum Kind: String, CaseIterable, Codable {
    case submission = "SightingSubmission"
    case report = "SightingReport"
    case post = "ApprovedSighting"
}

func digest(_ value: String) -> String {
    SHA256.hash(data: Data(value.utf8)).map { String(format: "%02x", $0) }.joined()
}

struct Catalog {
    let birds: Set<String>
    let courses: Set<String>

    init(directory: URL) throws {
        struct Course: Decodable { let courseName: String }
        func read<T: Decodable>(_ file: String) throws -> T {
            try JSONDecoder().decode(T.self, from: Data(contentsOf: directory.appendingPathComponent(file)))
        }
        let labels: [String?] = try read("BirdSpeciesLabels.json")
        let cards: [Course] = try read("CourseScorecards.json")
        birds = Set(labels.compactMap { $0 })
        courses = Set(cards.map(\.courseName))
        guard !birds.isEmpty, !courses.isEmpty else { throw ReviewError.invalid }
    }
}

struct Record: Equatable, Identifiable {
    let kind: Kind
    let id: String
    let tag: String
    let created: Date
    var creator = ""
    var bird = ""
    var course = ""
    var month = 0
    var contributor = ""
    var postID = ""
    var reason = ""

    // Match the length-prefixed UTF-8 format in build 77's CommunityStore.
    var expectedID: String {
        let fields = [creator, course, bird, String(month)]
        return "submission-v1-" + digest(fields.map { "\($0.utf8.count):\($0)" }.joined())
    }
    var author: String { digest(creator) }
    var key: String { digest(kind.rawValue + ":" + id) }
    var reasonTitle: String {
        switch reason {
        case "sensitive": "Sensitive location"
        case "incorrect": "Incorrect bird or course"
        case "duplicate": "Duplicate or spam"
        case "other": "Other concern"
        default: "Unclassified report"
        }
    }

    func validObservation(_ catalog: Catalog, now: Date) -> Bool {
        let date = Calendar(identifier: .gregorian).dateComponents([.year, .month], from: now)
        let latest = date.year! * 100 + date.month!
        return catalog.courses.contains(course) && catalog.birds.contains(bird)
            && (190001...latest).contains(month) && (1...12).contains(month % 100)
    }
}

enum Decision: String, Codable {
    case publish = "Publish", decline = "Decline", resolve = "Dismiss report"
    case remove = "Remove sighting", restrictAuthor = "Remove and restrict", allow = "Lift restriction"
}

struct Entry: Codable, Identifiable {
    var id = UUID()
    var date = Date()
    let action: Decision
    let recordKey: String
    let contributor: String?
}

// One moderator Mac per environment. Only hashes and random IDs enter the local register.
struct Register: Codable {
    var contributors: [String: String] = [:]
    var postIDs: [String: String] = [:]
    var blocked: Set<String> = []
    var log: [Entry] = []

    mutating func reserve(_ item: Record) -> (id: String, contributor: String) {
        let id = postIDs[item.key] ?? UUID().uuidString
        let contributor = contributors[item.author] ?? UUID().uuidString
        postIDs[item.key] = id
        contributors[item.author] = contributor
        return (id, contributor)
    }

    mutating func finish(_ decision: Decision, _ item: Record, contributor: String? = nil) {
        if let contributor {
            if decision == .restrictAuthor { blocked.insert(contributor) }
            if decision == .allow { blocked.remove(contributor) }
        }
        log.append(Entry(action: decision, recordKey: item.key, contributor: contributor))
    }
}

struct Queue {
    let records: [Record]
    let register: Register
    let catalog: Catalog

    var posts: [Record] { records.filter { $0.kind == .post } }
    var reports: [Record] {
        pending(.report).sorted { a,b in
            let urgent = a.reason == "sensitive"
            if urgent != (b.reason == "sensitive") { return urgent }
            return a.created < b.created
        }
    }
    func pending(_ kind: Kind) -> [Record] {
        let closed = Set(register.log.map(\.recordKey))
        return records.filter { $0.kind == kind && !closed.contains($0.key) }
            .sorted { $0.created < $1.created }
    }
    func target(_ report: Record) -> Record? {
        posts.first { $0.id == report.postID }
    }
    func issue(_ item: Record, now: Date = Date()) -> String? {
        guard item.kind == .submission, item.validObservation(catalog, now: now),
              !item.creator.isEmpty, item.creator != "_defaultOwner", item.id == item.expectedID else {
            return "Cannot verify creator, catalog entry, month or submission ID."
        }
        if register.log.contains(where: { $0.recordKey == item.key }) { return "Already reviewed." }
        if let contributor = register.contributors[item.author] {
            if register.blocked.contains(contributor) { return "Restricted contributor." }
            if posts.contains(where: { $0.contributor == contributor && $0.bird == item.bird &&
                $0.month == item.month && $0.course == item.course }) { return "Already published." }
        }
        return nil
    }

    // Recover an acknowledged create whose response or subsequent disk write was lost.
    func publishedCopy(_ item: Record) -> Record? {
        guard let id = register.postIDs[item.key], let contributor = register.contributors[item.author] else { return nil }
        return posts.first { $0.id == id && $0.contributor == contributor && $0.bird == item.bird &&
            $0.month == item.month && $0.course == item.course }
    }
}

struct RegisterFile {
    let file: URL
    init(space: Space, base: URL) {
        file = base.appendingPathComponent(space.rawValue + ".json")
    }
    func load() throws -> Register {
        guard FileManager.default.fileExists(atPath: file.path) else { return Register() }
        do { return try JSONDecoder().decode(Register.self, from: Data(contentsOf: file)) }
        catch { throw ReviewError.ledger }
    }
    func save(_ value: Register) throws {
        do {
            let fm = FileManager.default
            let folder = file.deletingLastPathComponent()
            try fm.createDirectory(at: folder, withIntermediateDirectories: true,
                                   attributes: [.posixPermissions: 0o700])
            try fm.setAttributes([.posixPermissions: 0o700], ofItemAtPath: folder.path)
            try JSONEncoder().encode(value).write(to: file, options: .atomic)
            try fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file.path)
        } catch { throw ReviewError.ledger }
    }
}
