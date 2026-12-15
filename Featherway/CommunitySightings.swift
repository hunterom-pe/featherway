import SwiftUI
import CloudKit
import CryptoKit

// Only catalog values cross the sharing boundary. Never serialize SightingDetails.
struct CommunityObservation: Hashable {
    let course: String
    let bird: String
    let month: Int // Gregorian YYYYMM

    private static let names: [String: String] = {
        guard let url = Bundle.main.url(forResource: "BirdSpeciesLabels", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let labels = try? JSONDecoder().decode([String?].self, from: data) else { return [:] }
        return Dictionary(labels.compactMap { $0 }.map { (GuideBird.collectionKey($0), $0) }, uniquingKeysWith: { a, _ in a })
    }()

    static func make(course: String, bird: String, date: Date?) -> Self? {
        guard let date, date <= Date(),
              let card = CourseScorecard.matching(course),
              let name = names[GuideBird.collectionKey(bird)] else { return nil }
        let parts = Calendar(identifier: .gregorian).dateComponents([.year, .month], from: date)
        guard let year = parts.year, year >= 1900, let month = parts.month else { return nil }
        return Self(course: card.courseName, bird: name, month: year * 100 + month)
    }

    var title: String {
        let date = Calendar(identifier: .gregorian).date(from: DateComponents(year: month / 100, month: month % 100))
        return bird + " · " + (date?.formatted(.dateTime.month(.wide).year()) ?? String(month))
    }
}

private struct CommunityPost: Identifiable {
    let id: String
    let observation: CommunityObservation
    let contributor: UUID

    init?(record: CKRecord, course: String) {
        guard record["course"] as? String == course,
              let token = record["contributor"] as? String, let uuid = UUID(uuidString: token),
              let bird = record["bird"] as? String, let month = record["month"] as? Int,
              (190001...999912).contains(month), (1...12).contains(month % 100),
              let date = Calendar(identifier: .gregorian).date(from: DateComponents(year: month / 100, month: month % 100)),
              let item = CommunityObservation.make(course: course, bird: bird, date: date) else { return nil }
        id = record.recordID.recordName
        contributor = uuid
        observation = item
    }
}

private enum CommunityStore {
    static var containerID: String? {
        guard let id = Bundle.main.object(forInfoDictionaryKey: "FeatherwayCommunityContainer") as? String,
              id == "iCloud.com.huntermade.featherway" else { return nil }
        return id
    }

    static func failure(_ error: Error, sending: Bool) -> String {
        let fallback = sending ? "Couldn’t send. Please try again." : "Couldn’t load community sightings. Please try again."
        guard let cloudError = error as? CKError else { return fallback }
        switch cloudError.code {
        case .notAuthenticated:
            return "Sign in to iCloud in Settings and try again."
        case .networkUnavailable, .networkFailure:
            return "Community sightings need an internet connection. Your personal guide is still available."
        case .permissionFailure:
            return "CloudKit denied access. Check your iCloud account or contact support."
        case .serviceUnavailable, .requestRateLimited:
            return "Community sightings are temporarily unavailable. Try again later."
        default:
            #if DEBUG
            return fallback + " (CloudKit " + String(cloudError.errorCode) + ")"
            #else
            return fallback
            #endif
        }
    }

    static func fetch(course: String, container: String) async throws -> [CommunityPost] {
        let database = CKContainer(identifier: container).publicCloudDatabase
        let query = CKQuery(recordType: "ApprovedSighting", predicate: NSPredicate(format: "course == %@", course))
        query.sortDescriptors = [NSSortDescriptor(key: "month", ascending: false)]
        var page = try await database.records(matching: query, resultsLimit: 50)
        var posts: [CommunityPost] = []
        while true {
            for (_, result) in page.matchResults {
                if let post = CommunityPost(record: try result.get(), course: course) { posts.append(post) }
            }
            guard let cursor = page.queryCursor, posts.count < 50 else { break }
            try Task.checkCancellation()
            page = try await database.records(continuingMatchFrom: cursor, resultsLimit: 50 - posts.count)
        }
        return posts
    }

    // Keep the account identifier out of record names and fields. Different
    // devices on the same account must agree on the same create-only record.
    static func submission(_ item: CommunityObservation, account: String) -> CKRecord {
        let components = [account, item.course, item.bird, String(item.month)]
        let key = components.map { "\($0.utf8.count):\($0)" }.joined()
        let digest = SHA256.hash(data: Data(key.utf8)).map { String(format: "%02x", $0) }.joined()
        let id = CKRecord.ID(recordName: "submission-v1-" + digest)
        let record = CKRecord(recordType: "SightingSubmission", recordID: id)
        record["course"] = item.course
        record["bird"] = item.bird
        record["month"] = item.month
        return record
    }

    static func matches(_ stored: CKRecord, _ proposed: CKRecord) -> Bool {
        stored.recordType == proposed.recordType && stored.recordID == proposed.recordID &&
        (stored["course"] as? String) == (proposed["course"] as? String) &&
        (stored["bird"] as? String) == (proposed["bird"] as? String) &&
        (stored["month"] as? Int) == (proposed["month"] as? Int)
    }

    static func submit(_ item: CommunityObservation, container: CKContainer) async throws -> Bool {
        let account = try await container.userRecordID()
        let record = submission(item, account: account.recordName)
        let database = container.publicCloudDatabase
        return try await createOnce(record, fetch: {
            try await database.record(for: record.recordID)
        }, create: {
            let response = try await database.modifyRecords(saving: [record], deleting: [],
                                                           savePolicy: .ifServerRecordUnchanged, atomically: false)
            guard let result = response.saveResults[record.recordID] else { throw CKError(.internalError) }
            _ = try result.get()
        })
    }

    static func createOnce(_ record: CKRecord, fetch: () async throws -> CKRecord,
                           create: () async throws -> Void) async throws -> Bool {
        // A retry may follow a successful save whose response never reached this device.
        do {
            let existing = try await fetch()
            guard matches(existing, record) else { throw CKError(.permissionFailure) }
            return false
        } catch let error as CKError where error.code == .unknownItem {
            // Only a missing record permits a create.
        }
        do {
            try await create()
            return true
        } catch {
            // Another device may have won the race. Never overwrite or assume success.
            if let existing = try? await fetch(), matches(existing, record) {
                return false
            }
            throw error
        }
    }

    #if DEBUG
    static func samples(course: String) -> [CommunityPost] {
        ["Great Blue Heron", "Northern Cardinal"].compactMap { name in
            guard let item = CommunityObservation.make(course: course, bird: name, date: Date()) else { return nil }
            let record = CKRecord(recordType: "ApprovedSighting", recordID: .init(recordName: name))
            record["course"] = course
            record["bird"] = name
            record["month"] = item.month
            record["contributor"] = "11111111-1111-4111-8111-111111111111"
            return CommunityPost(record: record, course: course)
        }
    }
    #endif
}

private enum ReportReason: String, CaseIterable {
    case incorrect, sensitive, duplicate, other

    var title: String {
        switch self {
        case .incorrect: "Incorrect bird or course"
        case .sensitive: "Sensitive wildlife location"
        case .duplicate: "Duplicate or spam"
        case .other: "Other concern"
        }
    }
}

private enum CommunityFilters {
    static func hiddenIDs(_ data: Data) -> Set<String> {
        (try? JSONDecoder().decode(Set<String>.self, from: data)) ?? []
    }

    static func hiding(_ id: String, in data: Data) -> Data {
        (try? JSONEncoder().encode(hiddenIDs(data).union([id]))) ?? data
    }

    static func contributors(_ raw: String) -> [UUID] {
        raw.split(separator: ",").compactMap { UUID(uuidString: String($0)) }
    }

    static func report(_ post: CommunityPost, reason: ReportReason) -> CKRecord {
        let record = CKRecord(recordType: "SightingReport")
        record["postID"] = post.id
        record["reason"] = reason.rawValue
        return record
    }
}

struct CommunitySightings: View {
    let course: String
    let choices: () -> [CommunityObservation]
    @State private var posts: [CommunityPost] = []
    @State private var loaded = false
    @State private var busy = false
    @State private var message: String?
    @State private var pending: CommunityObservation?
    @State private var sent: Set<CommunityObservation> = []
    @State private var accountGeneration = UUID()
    @State private var reportTarget: CommunityPost?
    @State private var previewHidden = Data()
    @State private var previewBlocked = ""
    @AppStorage("communityHiddenReports") private var hidden = Data()
    @AppStorage("communityBlockedContributors") private var blocked = ""

    private var blockedIDs: [UUID] {
        CommunityFilters.contributors(CommunityStore.containerID == nil ? previewBlocked : blocked)
    }

    private func setBlocked(_ ids: [UUID]) {
        let raw = ids.map(\.uuidString).joined(separator: ",")
        if CommunityStore.containerID == nil { previewBlocked = raw }
        else { blocked = raw }
    }

    private var visible: [CommunityPost] {
        let excluded = CommunityFilters.hiddenIDs(CommunityStore.containerID == nil ? previewHidden : hidden)
        let muted = Set(blockedIDs)
        return posts.filter { !excluded.contains($0.id) && !muted.contains($0.contributor) }
    }

    var body: some View {
        #if DEBUG
        section
        #else
        if CommunityStore.containerID != nil { section }
        #endif
    }

    private var section: some View {
        Section {
            if !loaded {
                Button(CommunityStore.containerID == nil ? "Preview sample sightings" : "View community sightings") {
                    refresh()
                }
            } else {
                if visible.isEmpty { Text("No community sightings to show.").foregroundStyle(.secondary) }
                ForEach(visible) { post in
                    HStack {
                        Text(post.observation.title)
                        Spacer()
                        Menu {
                            Button("Report and hide", role: .destructive) { reportTarget = post }
                            Button("Block contributor", role: .destructive) {
                                setBlocked(blockedIDs + [post.contributor])
                                message = "Blocked contributor " + String(post.contributor.uuidString.prefix(8)) + " across all courses on this device."
                            }
                        } label: {
                            Image(systemName: "ellipsis.circle").frame(width: 44, height: 44)
                        }
                        .accessibilityLabel("Options for " + post.observation.title)
                    }
                }
                Button("Refresh sightings") { refresh() }
            }
            if !blockedIDs.isEmpty {
                Menu("Blocked contributors (\(blockedIDs.count))") {
                    ForEach(blockedIDs, id: \.self) { id in
                        Button("Unblock contributor " + String(id.uuidString.prefix(8))) {
                            setBlocked(blockedIDs.filter { $0 != id })
                            message = "Contributor unblocked. Reported sightings stay hidden."
                        }
                    }
                }
            }
            let available = Set(choices())
            let items = available.subtracting(sent).sorted {
                $0.month == $1.month ? $0.bird < $1.bird : $0.month > $1.month
            }
            if !items.isEmpty {
                Menu {
                    ForEach(items, id: \.self) { item in
                        Button(item.title) { pending = item }
                    }
                } label: {
                    Label("Share a sighting", systemImage: "square.and.arrow.up")
                }
                .confirmationDialog("Share for community review?", isPresented: Binding(
                    get: { pending != nil }, set: { if !$0 { pending = nil } }
                ), titleVisibility: .visible, presenting: pending) { item in
                    Button(CommunityStore.containerID == nil ? "Simulate submission" : "Submit for review") {
                        submit(item)
                    }
                    Button("Cancel", role: .cancel) {}
                } message: { item in
                    Text("\(item.title)\n\(course)\nOne submission per bird, course and month per iCloud account. After review, these details may be public with a contributor ID for blocking. Your photo, hole and notes stay private.")
                }
            } else if !available.isEmpty {
                Text("All eligible sightings here have been submitted.").font(.footnote).foregroundStyle(.secondary)
            } else {
                Text("No more sightings to share. Choose a recognized bird name and date when saving at this course.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            if busy { ProgressView() }
            if let message { Text(message).font(.footnote) }
        } header: {
            Text(CommunityStore.containerID == nil ? "Community · Local preview" : "Community sightings")
        } footer: {
            if CommunityStore.containerID == nil {
                Text("Sample data only. Nothing is sent or published.")
            } else {
                #if DEBUG
                Text("Development database · Submissions go to the review queue.")
                #endif
                Text("Up to 50 recent reviewed sightings. Sharing and reporting use iCloud. [Contact support for help or removal](mailto:hunterom8@proton.me).")
            }
        }
        .disabled(busy)
        .onReceive(NotificationCenter.default.publisher(for: .CKAccountChanged)) { _ in
            accountGeneration = UUID()
            sent.removeAll()
            pending = nil
            reportTarget = nil
            message = nil
        }
        .confirmationDialog("Why are you reporting this sighting?", isPresented: Binding(
            get: { reportTarget != nil }, set: { if !$0 { reportTarget = nil } }
        ), titleVisibility: .visible, presenting: reportTarget) { post in
            ForEach(ReportReason.allCases, id: \.self) { reason in
                Button(reason.title, role: .destructive) { report(post, reason: reason) }
            }
            Button("Cancel", role: .cancel) {}
        } message: { post in
            Text(post.observation.title + "\n" + course + "\n" +
                 (CommunityStore.containerID == nil ? "Preview only. Nothing will be sent." :
                    "Choosing a reason sends it with the post ID for review and hides this sighting on this device. Your journal stays unchanged."))
        }
    }

    private func refresh() {
        guard let id = CommunityStore.containerID else {
            #if DEBUG
            posts = CommunityStore.samples(course: course)
            loaded = true
            #endif
            return
        }
        busy = true
        message = nil
        Task {
            defer { busy = false }
            do {
                posts = try await CommunityStore.fetch(course: course, container: id)
                loaded = true
            } catch {
                message = CommunityStore.failure(error, sending: false)
            }
        }
    }

    private func submit(_ item: CommunityObservation) {
        guard !busy, choices().contains(item), !sent.contains(item) else { return }
        save { container in
            let created = try await CommunityStore.submit(item, container: container)
            return created ? "Submitted for review." : "Already submitted for this bird, course and month."
        } completion: {
            sent.insert(item)
        }
    }

    private func report(_ post: CommunityPost, reason: ReportReason) {
        guard !busy else { return }
        save { container in
            _ = try await container.publicCloudDatabase.save(CommunityFilters.report(post, reason: reason))
            return "Reported for review and hidden on this device."
        } completion: {
            if CommunityStore.containerID == nil {
                previewHidden = CommunityFilters.hiding(post.id, in: previewHidden)
            } else {
                hidden = CommunityFilters.hiding(post.id, in: hidden)
            }
        }
    }

    private func save(_ operation: @escaping (CKContainer) async throws -> String, completion: @escaping () -> Void) {
        guard let id = CommunityStore.containerID else {
            #if DEBUG
            completion()
            message = "Preview only. Nothing was sent."
            #endif
            return
        }
        let generation = accountGeneration
        busy = true
        message = nil
        Task {
            defer { busy = false }
            do {
                let success = try await operation(CKContainer(identifier: id))
                guard generation == accountGeneration else { return }
                completion()
                message = success
            } catch {
                guard generation == accountGeneration else { return }
                message = CommunityStore.failure(error, sending: true)
            }
        }
    }
}

#if DEBUG
// Explicit QA launches only. Read system metadata without displaying account or record IDs.
struct CommunityPrivacyCheck: View {
    @State private var summary = "Checking CloudKit access…"

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Development privacy check").font(.title2.bold())
            Text(summary).font(.body.monospaced())
        }
        .padding()
        .task {
            summary = await Self.check()
            #if targetEnvironment(simulator)
            if let run = ProcessInfo.processInfo.environment["PrivacyRun"], UUID(uuidString: run) != nil {
                try? summary.write(to: URL.cachesDirectory.appending(path: run), atomically: true, encoding: .utf8)
            }
            #endif
        }
    }

    private static func check() async -> String {
        let env = ProcessInfo.processInfo.environment
        guard let name = Bundle.main.object(forInfoDictionaryKey: "FeatherwayCommunityContainer") as? String,
              name == "iCloud.com.huntermade.featherway" else { return "Missing development container" }
        let container = CKContainer(identifier: name)
        let database = container.publicCloudDatabase
        var results: [String] = []
        do {
            switch try await container.accountStatus() {
            case .available: results.append("Signed in")
            case .noAccount: results.append("Signed out")
            default: return "Account status unavailable"
            }
            for type in ["ApprovedSighting", "SightingSubmission", "SightingReport"] {
                guard let key = env[type], !key.isEmpty else { return "Missing fixture for " + type }
                let id = CKRecord.ID(recordName: key)
                do {
                    let response = try await database.records(for: [id], desiredKeys: [])
                    guard let result = response[id] else { return "No response for " + type }
                    let record = try result.get()
                    results.append(type + (record.recordType == type ? " readable" : " wrong fixture"))
                } catch let error as CKError {
                    switch error.code {
                    case .permissionFailure: results.append(type + " denied")
                    case .unknownItem: results.append(type + " not visible")
                    case .notAuthenticated: results.append(type + " authentication required")
                    default: results.append(type + " inconclusive (CK \(error.errorCode))")
                    }
                }
            }
        } catch { return "Account check failed" }
        return results.joined(separator: "\n")
    }
}
#endif
