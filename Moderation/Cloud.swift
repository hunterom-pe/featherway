import Foundation
import CryptoKit
import Security

// Never use a client API token, embed an admin secret in the app or change client permissions.
enum SigningKey {
    static func query(_ space: Space) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: "com.huntermade.featherway.review",
         kSecAttrAccount as String: space.rawValue]
    }
    static func read(_ space: Space) throws -> P256.Signing.PrivateKey? {
        var request = query(space)
        request[kSecReturnData as String] = true
        var result: CFTypeRef?
        let status = SecItemCopyMatching(request as CFDictionary, &result)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess, let data = result as? Data else { throw ReviewError.key }
        return try P256.Signing.PrivateKey(rawRepresentation: data)
    }
    static func publicKey(_ space: Space) throws -> String {
        guard space != .practice else { throw ReviewError.key }
        if let key = try read(space) { return key.publicKey.pemRepresentation }
        let key = P256.Signing.PrivateKey()
        var request = query(space)
        request[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        request[kSecValueData as String] = key.rawRepresentation
        guard SecItemAdd(request as CFDictionary, nil) == errSecSuccess else { throw ReviewError.key }
        return key.publicKey.pemRepresentation
    }
}

typealias Fields = [String: Any]

struct Cloud {
    let space: Space
    let keyID: String
    let key: P256.Signing.PrivateKey
    var send: (URLRequest) async throws -> Data = { request in
        let (data, response) = try await URLSession(configuration: .ephemeral).data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode
        if status == 401 || status == 403 { throw ReviewError.access }
        guard status == 200 else { throw ReviewError.unavailable }
        return data
    }

    private func call(_ endpoint: String, body: Fields) async throws -> (records: [Fields], next: String?) {
        guard space != .practice, !keyID.isEmpty, keyID.allSatisfy({ $0.isHexDigit || $0 == "-" || $0.isLetter || $0 == "_" })
        else { throw ReviewError.key }
        let path = "/database/1/iCloud.com.huntermade.featherway/\(space.rawValue)/public/records/" + endpoint
        let data = try JSONSerialization.data(withJSONObject: body)
        let stamp = ISO8601DateFormatter().string(from: Date())
        let hash = Data(SHA256.hash(data: data)).base64EncodedString()
        let signature = try key.signature(for: Data("\(stamp):\(hash):\(path)".utf8))
        var request = URLRequest(url: URL(string: "https://api.apple-cloudkit.com" + path)!, timeoutInterval: 25)
        request.httpMethod = "POST"
        request.httpBody = data
        request.allHTTPHeaderFields = [
            "Content-Type": "text/plain",
            "X-Apple-CloudKit-Request-KeyID": keyID,
            "X-Apple-CloudKit-Request-ISO8601Date": stamp,
            "X-Apple-CloudKit-Request-SignatureV1": signature.derRepresentation.base64EncodedString()
        ]
        let reply = try await send(request)
        guard let json = try JSONSerialization.jsonObject(with: reply) as? Fields,
              let records = json["records"] as? [Fields], json["serverErrorCode"] == nil,
              records.allSatisfy({ $0["serverErrorCode"] == nil }) else { throw ReviewError.response }
        return (records, json["continuationMarker"] as? String)
    }

    static func parse(_ json: Fields, as kind: Kind) throws -> Record {
        guard json["recordType"] as? String == kind.rawValue,
              let id = json["recordName"] as? String, !id.isEmpty,
              let tag = json["recordChangeTag"] as? String, !tag.isEmpty,
              let metadata = json["created"] as? Fields,
              let millis = metadata["timestamp"] as? Double else { throw ReviewError.response }
        let fields = json["fields"] as? [String: Fields] ?? [:]
        func string(_ name: String) -> String { fields[name]?["value"] as? String ?? "" }
        return Record(kind: kind, id: id, tag: tag, created: Date(timeIntervalSince1970: millis / 1000),
                      creator: metadata["userRecordName"] as? String ?? "",
                      bird: string("bird"), course: string("course"), month: fields["month"]?["value"] as? Int ?? 0,
                      contributor: string("contributor"), postID: string("postID"), reason: string("reason"))
    }

    func refresh() async throws -> [Record] {
        var results = [String: Record]()
        for kind in Kind.allCases {
            var params: Fields = ["query": ["recordType": kind.rawValue], "resultsLimit": 200]
            var seen = Set<String>()
            while true {
                try Task.checkCancellation()
                let page = try await call("query", body: params)
                for json in page.records {
                    let item = try Self.parse(json, as: kind)
                    results[item.id] = item
                }
                guard let cursor = page.next, !cursor.isEmpty else { break }
                guard seen.insert(cursor).inserted else { throw ReviewError.response }
                params["continuationMarker"] = cursor
            }
        }
        return Array(results.values)
    }

    private func verify(_ item: Record) async throws {
        let reply = try await call("lookup", body: ["records": [["recordName": item.id]]])
        guard reply.records.count == 1, try Self.parse(reply.records[0], as: item.kind) == item else {
            throw ReviewError.invalid
        }
    }

    func publish(_ item: Record, in queue: Queue, reservation: (id: String, contributor: String)) async throws -> Record {
        guard queue.issue(item) == nil, queue.register.postIDs[item.key] == reservation.id,
              queue.register.contributors[item.author] == reservation.contributor,
              UUID(uuidString: reservation.id) != nil, UUID(uuidString: reservation.contributor) != nil else {
            throw ReviewError.invalid
        }
        try await verify(item)
        let fields: Fields = ["course": ["value": item.course], "bird": ["value": item.bird],
                              "month": ["value": item.month, "type": "INT64"] as Fields,
                              "contributor": ["value": reservation.contributor]]
        let record: Fields = ["recordType": Kind.post.rawValue, "recordName": reservation.id, "fields": fields]
        let result = try await call("modify", body: ["operations": [["operationType": "create", "record": record] as Fields]])
        guard result.records.count == 1 else { throw ReviewError.response }
        let post = try Self.parse(result.records[0], as: .post)
        guard post.id == reservation.id, post.contributor == reservation.contributor, post.bird == item.bird,
              post.course == item.course, post.month == item.month else { throw ReviewError.response }
        return post
    }

    func remove(_ post: Record) async throws {
        guard post.kind == .post, !post.tag.isEmpty else { throw ReviewError.invalid }
        try await verify(post)
        let target = ["recordName": post.id, "recordType": Kind.post.rawValue, "recordChangeTag": post.tag]
        let result = try await call("modify", body: ["operations": [["operationType": "delete", "record": target] as Fields]])
        guard result.records.count == 1, result.records[0]["recordName"] as? String == post.id,
              result.records[0]["deleted"] as? Bool == true else { throw ReviewError.response }
    }
}
