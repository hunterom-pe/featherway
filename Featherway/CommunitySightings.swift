import SwiftUI
import CloudKit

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
              id.hasPrefix("iCloud.") else { return nil }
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

    static func submission(_ item: CommunityObservation) -> CKRecord {
        let record = CKRecord(recordType: "SightingSubmission")
        record["course"] = item.course
        record["bird"] = item.bird
        record["month"] = item.month
        return record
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

struct CommunitySightings: View {
    let course: String
    let choices: () -> [CommunityObservation]
    @State private var posts: [CommunityPost] = []
    @State private var loaded = false
    @State private var busy = false
    @State private var message: String?
    @State private var pending: CommunityObservation?
    @State private var sent: Set<CommunityObservation> = []
    @State private var hidden: Set<String> = []
    @State private var previewBlocked = false
    @AppStorage("communityBlockedContributors") private var blocked = ""

    private var visible: [CommunityPost] {
        posts.filter { post in
            !hidden.contains(post.id) && !previewBlocked &&
            !blocked.split(separator: ",").contains(Substring(post.contributor.uuidString))
        }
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
                            Button("Report and hide", role: .destructive) { report(post) }
                            Button("Block contributor", role: .destructive) {
                                if CommunityStore.containerID == nil { previewBlocked = true }
                                else { blocked += "," + post.contributor.uuidString }
                                message = "Contributor blocked on this device."
                            }
                        } label: {
                            Image(systemName: "ellipsis.circle").frame(width: 44, height: 44)
                        }
                        .accessibilityLabel("Options for " + post.observation.title)
                    }
                }
                Button("Refresh sightings") { refresh() }
            }
            let items = Set(choices()).subtracting(sent).sorted {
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
                    Text("\(item.title)\n\(course)\nOnly these details may appear publicly after review. Photos, holes and notes stay private.")
                }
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
        save(CommunityStore.submission(item), success: "Submitted for review.") { sent.insert(item) }
    }

    private func report(_ post: CommunityPost) {
        let report = CKRecord(recordType: "SightingReport")
        report["postID"] = post.id
        save(report, success: "Reported for review.") { hidden.insert(post.id) }
    }

    private func save(_ record: CKRecord, success: String, completion: @escaping () -> Void) {
        guard let id = CommunityStore.containerID else {
            #if DEBUG
            completion()
            message = "Preview only. Nothing was sent."
            #endif
            return
        }
        busy = true
        message = nil
        Task {
            defer { busy = false }
            do {
                _ = try await CKContainer(identifier: id).publicCloudDatabase.save(record)
                completion()
                message = success
            } catch {
                message = CommunityStore.failure(error, sending: true)
            }
        }
    }
}
