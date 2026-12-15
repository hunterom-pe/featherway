#!/bin/bash
# Exercise the actual catalog and CloudKit record conversions without a signed container.
set -eu
root="$(cd "$(dirname "$0")/.." && pwd)"
set -- "$root"
scratch="$(mktemp -d)"
trap 'rm -rf "$scratch"' EXIT
cp "$root"/Featherway/{BirdSpeciesLabels,CourseScorecards}.json "$scratch/"
cd "$scratch"
{
echo 'import Foundation'
sed -n '/^struct GuideBird:/,/^}/p' "$1/Featherway/BirdDiscoveryView.swift"
sed -n '/^struct CourseScorecard:/,/^}/p' "$1/Featherway/SightingFiles.swift"
sed '/^struct CommunitySightings:/,$d' "$1/Featherway/CommunitySightings.swift"
cat <<'SWIFT'
func check() async throws {
    precondition(CommunityStore.failure(CKError(.notAuthenticated), sending: true).contains("Sign in"))
    precondition(CommunityStore.failure(CKError(.networkFailure), sending: false).contains("personal guide"))
    precondition(CommunityStore.failure(CKError(.permissionFailure), sending: true).contains("denied"))
    let cards = CourseScorecard.catalog
    precondition(cards.count >= 13)
    for card in cards {
        let course = card.courseName
        let samples = CommunityStore.samples(course: course)
        precondition(samples.count == 2)
        let post = samples[0]
        for reason in ReportReason.allCases {
            let report = CommunityFilters.report(post, reason: reason)
            precondition(report.recordType == "SightingReport" && Set(report.allKeys()) == ["postID", "reason"])
            precondition(report["postID"] as? String == post.id)
            precondition(report["reason"] as? String == reason.rawValue)
        }
        let saved = CommunityFilters.hiding(post.id, in: Data())
        let repeated = CommunityFilters.hiding(post.id, in: saved)
        precondition(CommunityFilters.hiddenIDs(repeated) == [post.id])
        precondition(CommunityFilters.hiddenIDs(CommunityFilters.hiding("other,id", in: saved)) == [post.id, "other,id"])
        let blocked = CommunityFilters.contributors("," + post.contributor.uuidString)
        precondition(blocked == [post.contributor] && samples.allSatisfy { blocked.contains($0.contributor) })
        precondition(CommunityFilters.contributors("").isEmpty)
        let item = CommunityObservation.make(course: course, bird: "  GREAT blue   heron", date: Date())!
        precondition(item == samples[0].observation)
        let record = CommunityStore.submission(item, account: "account-A")
        let retry = CommunityStore.submission(samples[0].observation, account: "account-A")
        precondition(CommunityStore.matches(record, retry))
        precondition(!record.recordID.recordName.contains("account-A"))
        precondition(CommunityStore.submission(item, account: "account-B").recordID != record.recordID)
        for variant in [samples[1].observation,
                        CommunityObservation(course: course, bird: item.bird, month: 202001),
                        CommunityObservation(course: course + " Other", bird: item.bird, month: item.month)] {
            precondition(CommunityStore.submission(variant, account: "account-A").recordID != record.recordID)
        }
        var stored: CKRecord?
        var writes = 0
        func lookup() throws -> CKRecord {
            guard let stored else { throw CKError(.unknownItem) }
            return stored
        }
        let first = try await CommunityStore.createOnce(record, fetch: { try lookup() }, create: {
            stored = record
            writes += 1
        })
        let again = try await CommunityStore.createOnce(retry, fetch: { try lookup() }, create: { writes += 1 })
        precondition(first && !again && writes == 1)
        stored = nil
        let race = try await CommunityStore.createOnce(retry, fetch: { try lookup() }, create: {
            stored = record
            throw CKError(.serverRecordChanged)
        })
        precondition(!race)
        for code in [CKError.Code.permissionFailure, .networkFailure, .notAuthenticated] {
            do {
                _ = try await CommunityStore.createOnce(record, fetch: { throw CKError(code) }, create: { writes += 1 })
                preconditionFailure("Unexpected success")
            } catch let error as CKError {
                precondition(error.code == code && writes == 1)
            }
        }
        retry["bird"] = "Northern Cardinal"
        precondition(!CommunityStore.matches(record, retry))
        precondition(record.recordType == "SightingSubmission")
        precondition(Set(record.allKeys()) == ["course", "bird", "month"])
        record["contributor"] = UUID().uuidString
        precondition(CommunityPost(record: record, course: course)?.observation == item)
        precondition(CommunityPost(record: record, course: "other") == nil)
        record["month"] = 202513
        precondition(CommunityPost(record: record, course: course) == nil)
        precondition(CommunityObservation.make(course: course, bird: "private text", date: Date()) == nil)
        precondition(CommunityObservation.make(course: "home", bird: item.bird, date: Date()) == nil)
        precondition(CommunityObservation.make(course: course, bird: item.bird, date: nil) == nil)
        precondition(CommunityObservation.make(course: course, bird: item.bird, date: .distantFuture) == nil)
    }
    print("Passed community checks for", cards.count, "courses")
}
try await check()
SWIFT
} > main.swift
swiftc -module-cache-path "${TMPDIR:-/tmp}/featherway-test-modules" -D DEBUG main.swift -o check
./check
