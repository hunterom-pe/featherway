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
func check() {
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
        let report = CommunityFilters.report(post)
        precondition(report.recordType == "SightingReport" && report.allKeys() == ["postID"])
        precondition(report["postID"] as? String == post.id)
        let saved = CommunityFilters.hiding(post.id, in: Data())
        let repeated = CommunityFilters.hiding(post.id, in: saved)
        precondition(CommunityFilters.hiddenIDs(repeated) == [post.id])
        precondition(CommunityFilters.hiddenIDs(CommunityFilters.hiding("other,id", in: saved)) == [post.id, "other,id"])
        let blocked = CommunityFilters.contributors("," + post.contributor.uuidString)
        precondition(blocked == [post.contributor] && samples.allSatisfy { blocked.contains($0.contributor) })
        precondition(CommunityFilters.contributors("").isEmpty)
        let item = CommunityObservation.make(course: course, bird: "  GREAT blue   heron", date: Date())!
        precondition(item == samples[0].observation)
        let record = CommunityStore.submission(item)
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
check()
SWIFT
} > main.swift
swiftc -module-cache-path "${TMPDIR:-/tmp}/featherway-test-modules" -D DEBUG main.swift -o check
./check
