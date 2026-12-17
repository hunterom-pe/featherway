import Foundation
import CryptoKit

private func expectFailure(_ perform: () async throws -> Void) async {
    do { try await perform(); fatalError("Unexpected success") } catch {}
}

private func json(_ item: Record) -> Fields {
    let fields: Fields = ["course": ["value": item.course], "bird": ["value": item.bird],
                          "month": ["value": item.month], "contributor": ["value": item.contributor]]
    return ["recordType": item.kind.rawValue, "recordName": item.id, "recordChangeTag": item.tag,
            "created": ["timestamp": item.created.timeIntervalSince1970 * 1000, "userRecordName": item.creator] as Fields,
            "fields": fields]
}

@main struct Checks {
    @MainActor static func main() async throws {
        let catalog = try Catalog(directory: URL(fileURLWithPath: "Featherway"))
        let desk = Desk(catalog: catalog)
        let queue = desk.queue
        let item = queue.pending(.submission)[0]
        let post = queue.posts[0]
        let report = queue.reports[0]
        precondition(desk.space == .practice && queue.issue(item) == nil)
        var bad = item
        bad.creator = "changed"
        precondition(queue.issue(bad) != nil)
        bad = item
        bad.bird = "private notes"
        precondition(!bad.validObservation(catalog, now: Date()))
        bad = item
        bad.month = 202613
        precondition(!bad.validObservation(catalog, now: Date()))
        bad.month = 999901
        precondition(!bad.validObservation(catalog, now: Date()))
        var wrong = report
        wrong.postID = item.id
        wrong.reason = "unknown"
        precondition(queue.target(wrong) == nil && wrong.reasonTitle == "Unclassified report")
        let older = Record(kind: .report, id: "earlier", tag: "1", created: .distantPast, reason: "other")
        precondition(Queue(records: [older, report], register: Register(), catalog: catalog).reports.first == report)

        await desk.act(Request(action: .restrictAuthor, record: post))
        precondition(desk.queue.reports.isEmpty && desk.queue.posts.isEmpty && desk.queue.issue(item) != nil)
        await desk.act(Request(action: .allow, record: post))
        precondition(desk.queue.issue(item) == nil)
        await desk.act(Request(action: .publish, record: item))
        precondition(desk.queue.posts.count == 1 && desk.queue.posts[0].contributor == post.contributor)
        let declined = desk.queue.pending(.submission)[0]
        await desk.act(Request(action: .decline, record: declined))
        precondition(desk.queue.pending(.submission).count == 1 && desk.queue.posts.count == 1)
        desk.practice()
        await desk.act(Request(action: .resolve, record: desk.queue.reports[0]))
        precondition(desk.queue.reports.isEmpty && desk.queue.posts.count == 1)
        print("Passed practice decisions, content checks, priority and report targeting")

        var register = queue.register
        let reserved = register.reserve(item)
        let base = URL(fileURLWithPath: CommandLine.arguments[1]).appendingPathComponent("history")
        let file = RegisterFile(space: .development, base: base)
        try file.save(register)
        var restored = try file.load()
        let retry = restored.reserve(item)
        precondition(retry == reserved)
        let other = try RegisterFile(space: .production, base: base).load()
        precondition(other.postIDs.isEmpty)
        let stored = try String(contentsOf: file.file, encoding: .utf8)
        precondition(!stored.contains(item.creator) && !stored.contains(item.id) && !stored.contains(item.bird))
        try Data("bad ledger".utf8).write(to: file.file)
        await expectFailure { _ = try file.load() }
        print("Passed private register restart, separation and corruption checks")

        let key = P256.Signing.PrivateKey()
        let source = Record(kind: .submission, id: item.id, tag: "1", created: Date(timeIntervalSince1970: 1700000000),
                            creator: item.creator, bird: item.bird, course: item.course, month: item.month)
        let result = Record(kind: .post, id: reserved.id, tag: "p1", created: source.created, bird: source.bird,
                            course: source.course, month: source.month, contributor: reserved.contributor)
        var cloud = Cloud(space: .development, keyID: "test-key", key: key)
        var seen = [String]()
        var stale = false
        var deny = false
        var lost = false
        cloud.send = { request in
            let path = request.url!.path
            precondition(request.url!.host == "api.apple-cloudkit.com")
            precondition(path.hasPrefix("/database/1/iCloud.com.huntermade.featherway/development/public/records/"))
            let data = request.httpBody!
            let stamp = request.value(forHTTPHeaderField: "X-Apple-CloudKit-Request-ISO8601Date")!
            let signature = try P256.Signing.ECDSASignature(derRepresentation:
                Data(base64Encoded: request.value(forHTTPHeaderField: "X-Apple-CloudKit-Request-SignatureV1")!)!)
            let hash = Data(SHA256.hash(data: data)).base64EncodedString()
            precondition(key.publicKey.isValidSignature(signature, for: Data("\(stamp):\(hash):\(path)".utf8)))
            let requestBody = try JSONSerialization.jsonObject(with: data) as! Fields
            let endpoint = request.url!.lastPathComponent
            seen.append(endpoint)
            var reply: Fields = [:]
            switch endpoint {
            case "query":
                let type = (requestBody["query"] as! Fields)["recordType"] as! String
                if type == Kind.submission.rawValue && requestBody["continuationMarker"] == nil {
                    reply["continuationMarker"] = "next"
                    reply["records"] = [json(source)]
                } else { reply["records"] = [Fields]() }
            case "lookup":
                let name = (requestBody["records"] as! [Fields])[0]["recordName"] as! String
                var original = json(name == source.id ? source : result)
                if stale { original["recordChangeTag"] = "changed" }
                reply["records"] = [original]
            case "modify":
                let op = (requestBody["operations"] as! [Fields])[0]
                let record = op["record"] as! Fields
                precondition(record["recordType"] as? String == Kind.post.rawValue)
                precondition(record["recordName"] as? String == reserved.id)
                if op["operationType"] as? String == "create" {
                    let fields = record["fields"] as! Fields
                    precondition(Set(fields.keys) == ["contributor", "month", "course", "bird"])
                    let body = String(decoding: data, as: UTF8.self)
                    precondition(!body.contains(item.id) && !body.contains(item.creator))
                    if lost { throw URLError(.timedOut) }
                    reply["records"] = [json(result)]
                } else {
                    precondition(op["operationType"] as? String == "delete" && record["recordChangeTag"] as? String == "p1")
                    reply["records"] = [["recordName": result.id, "deleted": true] as Fields]
                }
            default: fatalError("Unrecognized operation")
            }
            if deny { reply["records"] = [["serverErrorCode": "ACCESS_DENIED"]] }
            return try JSONSerialization.data(withJSONObject: reply)
        }
        let loaded = try await cloud.refresh()
        precondition(loaded == [source] && seen.count == 4)
        let pending = Queue(records: loaded, register: register, catalog: catalog)
        lost = true
        await expectFailure { _ = try await cloud.publish(source, in: pending, reservation: reserved) }
        let recovered = Queue(records: loaded + [result], register: restored, catalog: catalog)
        precondition(recovered.publishedCopy(source) == result && recovered.issue(source) != nil)
        lost = false
        let saved = try await cloud.publish(source, in: pending, reservation: reserved)
        precondition(saved == result)
        try await cloud.remove(result)
        seen = []
        await expectFailure { try await cloud.remove(source) }
        precondition(seen.isEmpty)
        stale = true
        await expectFailure { try await cloud.remove(result) }
        await expectFailure { _ = try await cloud.publish(source, in: pending, reservation: reserved) }
        precondition(seen == ["lookup", "lookup"])
        deny = true
        await expectFailure { _ = try await cloud.refresh() }
        print("Passed simulated signed requests, paging, public fields, retry recovery, stale records and denied access")
    }
}
