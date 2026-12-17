import Foundation
import Combine

struct Request: Identifiable {
    let id = UUID()
    let action: Decision
    let record: Record
}

@MainActor
final class Desk: ObservableObject {
    @Published private(set) var space = Space.practice
    @Published private(set) var records = [Record]()
    @Published private(set) var register = Register()
    @Published private(set) var updated: Date?
    @Published private(set) var busy = false
    @Published var error: String?
    @Published var notice: String?
    @Published var pending: Request?
    private var cloud: Cloud?
    private var storage: RegisterFile?
    let catalog: Catalog
    var queue: Queue { Queue(records: records, register: register, catalog: catalog) }

    init(catalog: Catalog) {
        self.catalog = catalog
        practice()
    }

    func practice() {
        guard !busy else { return }
        clear()
        space = .practice
        let now = Date()
        let author = "mock-A"
        let token = UUID().uuidString
        register.contributors[digest(author)] = token
        let course = "Palo Verde Golf Course"
        let date = Calendar(identifier: .gregorian).dateComponents([.year, .month], from: now)
        let month = date.year! * 100 + date.month!
        let post = Record(kind: .post, id: UUID().uuidString, tag: "1", created: now.addingTimeInterval(-50000),
                          bird: "Great Blue Heron", course: course, month: month, contributor: token)
        records = [post, Record(kind: .report, id: "practice-report", tag: "1",
                               created: now.addingTimeInterval(-3100), postID: post.id, reason: "sensitive")]
        for (i, pair) in [(author, "Northern Cardinal"), ("mock-B", "Red-tailed Hawk"), ("mock-C", "Gambel's Quail")].enumerated() {
            let sample = Record(kind: .submission, id: "", tag: "1", created: now, creator: pair.0,
                                bird: pair.1, course: i == 1 ? "Prescott Golf Club" : course, month: month)
            records.append(Record(kind: .submission, id: sample.expectedID, tag: "1",
                                  created: now.addingTimeInterval(-Double(3 - i) * 7200), creator: sample.creator,
                                  bird: sample.bird, course: sample.course, month: month))
        }
        updated = now
    }

    private func clear() {
        records = []
        register = Register()
        pending = nil
        cloud = nil
        storage = nil
        updated = nil
        notice = nil
        error = nil
    }

    func connect(_ environment: Space, keyID: String) async {
        guard !busy, environment != .practice else { return }
        do {
            guard let key = try SigningKey.read(environment) else { throw ReviewError.key }
            let root = try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                                   appropriateFor: nil, create: true)
            let file = RegisterFile(space: environment, base: root.appendingPathComponent("Featherway Review"))
            let history = try file.load()
            clear()
            space = environment
            storage = file
            register = history
            cloud = Cloud(space: environment, keyID: keyID, key: key)
            await refresh()
        } catch { self.error = error.localizedDescription }
    }

    private func save(_ next: Register) throws {
        if space != .practice {
            guard let storage else { throw ReviewError.ledger }
            try storage.save(next)
        }
        register = next
    }

    func refresh() async {
        guard let cloud, !busy else { return }
        busy = true
        pending = nil
        notice = nil
        error = nil
        updated = nil
        records = []
        defer { busy = false }
        do {
            let batch = try await cloud.refresh()
            let incoming = Queue(records: batch, register: register, catalog: catalog)
            var next = register
            for item in incoming.pending(.submission) {
                if let copy = incoming.publishedCopy(item) {
                    next.finish(.publish, item, contributor: copy.contributor)
                }
            }
            if next.log.count != register.log.count { try save(next) }
            records = batch
            updated = Date()
        } catch { self.error = (error as? ReviewError ?? .unavailable).localizedDescription }
    }

    func act(_ request: Request) async {
        guard !busy, updated != nil, space == .practice || cloud != nil else { return }
        busy = true
        defer { busy = false }
        let item = request.record
        var next = register
        notice = nil
        do {
            if request.action != .allow && !records.contains(item) { throw ReviewError.invalid }
            switch request.action {
            case .publish:
                guard queue.issue(item) == nil else { throw ReviewError.invalid }
                let reservation = next.reserve(item)
                // Persist before the network request so retries never create a second post.
                try save(next)
                let post: Record
                if let cloud {
                    post = try await cloud.publish(item, in: queue, reservation: reservation)
                } else {
                    post = Record(kind: .post, id: reservation.id, tag: "1", created: Date(), bird: item.bird,
                                  course: item.course, month: item.month, contributor: reservation.contributor)
                }
                next.finish(.publish, item, contributor: post.contributor)
                try save(next)
                records.append(post)
                notice = "Published to the course guide."
            case .decline, .resolve:
                let expected: Kind = request.action == .decline ? .submission : .report
                guard queue.pending(expected).contains(item) else { throw ReviewError.invalid }
                next.finish(request.action, item)
                try save(next)
                notice = expected == .report ? "Report dismissed. The post stays visible." : "Declined. Nothing was published."
            case .remove, .restrictAuthor:
                guard item.kind == .post else { throw ReviewError.invalid }
                if request.action == .restrictAuthor {
                    guard register.contributors.values.contains(item.contributor) else { throw ReviewError.invalid }
                    // Keep the restriction even if the delete response is lost.
                    next.blocked.insert(item.contributor)
                    try save(next)
                }
                if let cloud { try await cloud.remove(item) }
                next.finish(request.action, item, contributor: item.contributor)
                for report in queue.reports where report.postID == item.id { next.finish(.remove, report) }
                try save(next)
                records.removeAll { $0.id == item.id }
                notice = request.action == .remove ? "Post removed." : "Post removed. Future approvals from this contributor are blocked here."
            case .allow:
                guard register.blocked.contains(item.contributor) else { throw ReviewError.invalid }
                next.finish(.allow, item, contributor: item.contributor)
                try save(next)
                notice = "Restriction lifted. Removed sightings stay removed."
            }
        } catch {
            updated = nil
            records = []
            let restricted = request.action == .restrictAuthor && register.blocked.contains(item.contributor)
            self.error = (restricted ? "Restriction saved locally. Removal unconfirmed. " : "") +
                (error as? ReviewError ?? .unavailable).localizedDescription
        }
    }
}
