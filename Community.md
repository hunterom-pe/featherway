# Community sightings · 2.0 build 73

Open Journal → Course Passport → a course with a bundled scorecard → Wildlife Guide. Personal birds work offline. Manual courses without a catalog match remain personal. Viewing or refreshing the feed sends the selected course. Submissions require confirmation. Reporting sends the approved record identifier. Blocking stays on this device. A submission combines sightings of the same species in the same calendar month. The app suppresses duplicates during this visit. Moderators must check repeat submissions.

## Development QA

Debug points to the live development public database. The Development footer identifies this build. Sign into iCloud, then save a Great Blue Heron at Palo Verde Golf Course. Open the guide, load the feed and confirm it does not include the private sighting. Submit from Share a sighting. Check SightingSubmission in the development console for the three expected fields plus system metadata. It must stay out of the approved feed until reviewed. Use the moderator procedure below and refresh. Block a contributor, reopen the guide and unblock them using Blocked contributors. Cancel a report and confirm the post remains visible. Send a report, verify SightingReport in Development and confirm the post stays hidden after relaunch. A failed report leaves the post available to retry. Test airplane mode with the personal guide.

## Local QA

Run `bash Tests/community.sh` on macOS. In an unconfigured Debug build, preview two fictional records from one contributor. Report one, block the other and refresh. Reopening the guide resets preview state. Save Great Blue Heron at that course, review the three shared fields, cancel, then simulate submission. Check the private photo and notes remain unchanged. An unconfigured Release build omits the section.

## CloudKit and moderation

1. Debug uses automatic signing with the Featherway team's container `iCloud.com.huntermade.featherway` and `Featherway/Community.entitlements`. Release has no CloudKit entitlement. Only Debug sets `FEATHERWAY_COMMUNITY_CONTAINER`. Clear it to return to the local preview.
2. Use [CloudKit Console](https://icloud.developer.apple.com/) → CloudKit Database → the Featherway container → Development. Development already contains [the community types](CloudKit/Community.ckdb). Export and inspect the existing schema before merging any updates. Preserve Users, system fields and unrelated types. Validate the merged schema before saving. Inspect the resulting public database indexes and security roles against this table. No client gets general write permission. Keep tokens out of the project.

| Type | Fields | Client access |
| --- | --- | --- |
| SightingSubmission | course String, bird String, month Int64 YYYYMM | authenticated create, creator read only |
| ApprovedSighting | same fields plus contributor String UUID | everyone read only, course queryable and month sortable |
| SightingReport | postID String | authenticated create, creator read only |

3. Check the queues daily and respond to abuse within 24 hours. Verify catalog fields, month and the system creator ID. Reject duplicates, invalid entries, sensitive nesting locations and blocked creators. Publish only approved fields under a fresh record ID. Assign a stable random UUID per creator in a restricted moderator register. Never copy the iCloud creator ID into public fields. Keep a private mapping for removals. Investigate reports by postID, remove abusive records and exclude abusive creators from future publication. Handle removal requests through hunterom8@proton.me.
4. Test two separate iCloud accounts and signed-out reading. Verify account B cannot read account A’s queue records, forge approvals or edit published posts. Verify report delivery, blocking across courses, removal, offline errors and recovery. No automated moderation or notifications are included.
5. Before distribution, publish the updated privacy page, review App Privacy disclosures and moderation readiness, deploy the schema to production, verify permissions again and only then configure Release and test via TestFlight.
