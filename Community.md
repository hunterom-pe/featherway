# Community sightings · 2.0 build 77

The production schema was deployed and checked against Development on December 15, 2026. The schema deployment included no development records. Build 77 replaces the held build 76. See [Release.md](Release.md) for distribution checks.

Open Journal → Course Passport → a course with a bundled scorecard → Wildlife Guide. Personal birds work offline. Manual courses without a catalog match remain personal. Viewing or refreshing the feed sends the selected course. Submissions require confirmation. Reporting sends the approved record identifier and a selected reason. Blocking stays on this device. A submission combines sightings of the same species in the same calendar month. New submissions use a deterministic record name derived from the container user ID, catalog course, bird and Gregorian year/month. The app checks the existing record and only attempts a create after a missing-record response. This protects retries across launches and devices for the same account while the record exists. It does not merge pre-74 random IDs, enforce quotas against modified clients, or prevent a repeat after the queue record is removed. Moderators still check duplicates.

## Moderator on Mac

Use [Featherway Review](Moderation/README.md) for practice and setup. Verify access with known records in Development before using Production. The helper is separate from build 77. Use a single private register. Avoid approving the same queue through both the helper and the console.

## TestFlight with two people · pending

1. Use build 77 on two iPhones with separate iCloud accounts. Keep credentials on each device. TestFlight writes to Production. Use a genuine observation at a supported course and get the submitter’s consent before publishing. Keep fictional fixtures in Development.
2. Both testers open the same course in Course Passport, for example Palo Verde Golf Course. If the remote tester has no entry there, they can tag a temporary local photo with that course by typing its name, leave the bird unnamed and delete that local test entry afterwards. Never submit the placeholder.
3. A selects Share a sighting, checks the preview, cancels, then submits. Verify one pending SightingSubmission in Production. Relaunch and retry to check duplicate handling. B should see no new entry on refresh.
4. A moderator follows the procedure below. Only after approval should B see the new bird and month on refresh. Verify B can block, relaunch and unblock, then cancel a report. For a coordinated report test, choose Other and verify receipt in SightingReport. Confirm that the post stays hidden for B while A's view remains unchanged. Check moderator removal on a refresh from A with the submitter’s agreement.
5. Verify offline reading of the personal guide and online retry. Record the results without account IDs. The user interface check does not test direct access to private queue records. Run the separate access test below for that.

## Development regression

1. Save Northern Cardinal at Palo Verde Golf Course and submit it from the guide. Reopen the guide or relaunch and submit the same month again. Expect “Already submitted” and one new SightingSubmission in Development. The menu can show earlier submissions again because the account check runs after confirmation. A different month should be eligible.
2. Approve a new test entry using the moderator procedure. Previously reported entries stay hidden. Choose Report and hide, cancel, then choose a reason. Check that SightingReport contains only postID and reason plus CloudKit metadata. Reasons are incorrect, sensitive, duplicate or other. Treat missing or unfamiliar reasons as unclassified. Prioritize sensitive locations.
3. In airplane mode verify private birds remain available and a failed submission can be retried online.

## Direct access with a second development account · pending

Use two development-signed iPhones on different iCloud accounts. Keep credentials on the owners’ devices. TestFlight uses production CloudKit and is separate from this development exercise.

- Have A submit a test bird and report a reviewed test sighting. Confirm an approved record, A's queue submission and A's report all still exist in Development. Keep their record names out of source control.
- On B run Debug from Xcode. Under Scheme → Edit Scheme → Run → Arguments → Environment Variables temporarily set FEATHERWAY_PRIVACY_CHECK to 1 and set ApprovedSighting, SightingSubmission and SightingReport to the corresponding test record names. Use an unshared local scheme. The diagnostic reads system metadata only. Remove the variables after checking. For a dedicated booted simulator run `bash Tests/privacy.sh SIMULATOR_UDID APPROVED_ID SUBMISSION_ID REPORT_ID` instead.
- Expect Signed in on B, the approved record readable and both queue records hidden or denied. Signed out is a separate result. Treat missing fixtures, account errors and timeouts as inconclusive. Confirm B can independently submit the same bird, course and month once. Verify the moderator receives two entries with different system creators. Check that reporting and blocking on B do not change A’s feed. Test removal and verify client creation and editing of approved records remain disallowed before public release.
- Build 74 passed the signed-out simulator check against the existing development heron, submission and report. Second-account reads and authenticated duplicate handling still need device QA.

## Development QA

Debug points to the live development public database. The Development footer identifies this build. Sign into iCloud, then save a Great Blue Heron at Palo Verde Golf Course. Open the guide, load the feed and confirm it does not include the private sighting. Submit from Share a sighting. Check SightingSubmission in the development console for the three expected fields plus system metadata. It must stay out of the approved feed until reviewed. Use the moderator procedure below and refresh. Block a contributor, reopen the guide and unblock them using Blocked contributors. Cancel a report and confirm the post remains visible. Send a report, verify SightingReport in Development and confirm the post stays hidden after relaunch. A failed report leaves the post available to retry. Test airplane mode with the personal guide.

## Local QA

Run `bash Tests/community.sh` on macOS. In an unconfigured Debug build, preview two fictional records from one contributor. Report one, block the other and refresh. Reopening the guide resets preview state. Save Great Blue Heron at that course, review the three shared fields, cancel, then simulate submission. Check the private photo and notes remain unchanged. An unconfigured Release build omits the section.

## CloudKit and moderation

1. Debug uses automatic signing with the Featherway team's container `iCloud.com.huntermade.featherway` and `Featherway/Community.entitlements`. Both configurations set `FEATHERWAY_COMMUNITY_CONTAINER`. Only clear it for a local Debug preview. The signed distribution IPA must have the Production environment.
2. Use [CloudKit Console](https://icloud.developer.apple.com/) → CloudKit Database → the Featherway container → Development. Development already contains [the community types](CloudKit/Community.ckdb). Export and inspect the existing schema before merging any updates. Preserve Users, system fields and unrelated types. Validate the merged schema before saving. Inspect the resulting public database indexes and security roles against this table. No client gets general write permission. Keep tokens out of the project.

| Type | Fields | Client access |
| --- | --- | --- |
| SightingSubmission | course String, bird String, month Int64 YYYYMM | authenticated create, creator read only |
| ApprovedSighting | same fields plus contributor String UUID | everyone read only, course queryable and month sortable |
| SightingReport | postID String, optional reason String | authenticated create, creator read only |

3. Check the queues daily and respond to abuse within 24 hours. Verify catalog fields, month and the system creator ID. Reject duplicates, invalid entries, sensitive nesting locations and blocked creators. Publish only approved fields under a fresh record ID. Assign a stable random UUID per creator in a restricted moderator register. Never copy the iCloud creator ID into public fields. Keep a private mapping for removals. Investigate reports by postID, remove abusive records and exclude abusive creators from future publication. Handle removal requests through hunterom8@proton.me.
4. Test two separate iCloud accounts and signed-out reading. Verify account B cannot read account A’s queue records, forge approvals or edit published posts. Verify report delivery, blocking across courses, removal, offline errors and recovery. No automated moderation or notifications are included.
5. Before beta distribution, publish the updated privacy page, review App Privacy disclosures and confirm moderation coverage. Use the Production database for TestFlight moderation. Keep the Development database for diagnostic tests.
