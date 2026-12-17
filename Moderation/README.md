# Featherway Review for Mac

A single-moderator companion for Featherway 2.0 build 77. It runs separately from the iPhone app. It opens in **Practice** every time. The samples stay in memory and never contact Apple. The app does not ask for your Apple password.

## Try it in two minutes

1. In **Submissions**, click **Publish** for the Northern Cardinal. Check the course and month. Cancel once, then confirm. Published should go from one sighting to two.
2. In **Reports**, check the sensitive-location report on the heron. **Remove and restrict** takes that post down and prevents future approvals from that contributor on this Mac. The previous cardinal remains visible.
3. Choose **Reset samples** and remove and restrict the heron again, this time before publishing the cardinal. The two samples share a contributor. Check that Publish is disabled for the cardinal. In **Restrictions**, lift the restriction to make it eligible again.
4. **Decline** closes a submission without publishing. **Dismiss report** closes the report and leaves the public sighting up. **Remove sighting** removes just the approved post. These actions never delete a personal journal entry.

## Connecting a developer account

Live access needs a dedicated Apple server-to-server key. This is a privileged credential for the container. Use one trusted moderator Mac and one local user. Do not share the key, give testers access, register it for another app, or relax client permissions. No live connection is required for practice.

1. Open **Connection settings**. Start with **Development**. Choose **Create or show local public key**. The private key stays in this Mac’s Keychain. Copy only the public key.
2. In [CloudKit Console](https://icloud.developer.apple.com/), select the Featherway team and the container `iCloud.com.huntermade.featherway`. Under server-to-server keys, register that public key for Development. Use a descriptive name such as Featherway Review Development. Verify the environment before saving. See [Apple’s signing guide](https://developer.apple.com/library/archive/documentation/DataManagement/Conceptual/CloudKitWebServicesReference/SettingUpWebServices.html).
3. Enter the resulting Key ID in Featherway Review. Connect to Development. The first connection only reads. The Key ID is remembered locally. The app never registers keys itself.
4. In a Debug build, submit a test sighting. Compare the submission count and details to the console’s public database. Verify a submission from a separate account is visible to the moderator. An empty list alone cannot prove access. In Development, verify publication, refresh on the second phone, report, remove and refresh again. Look for the changed records in the console. If access or results differ, stop and use the console. Never grant testers write access to ApprovedSighting.
5. Only after those checks, use **Production** with a separate key registered for that environment. TestFlight and App Store share this database. Do not publish trial data there. Confirm the environment in the header and each decision prompt. Revoking an Apple key stops its future use. A rebuilt local executable may prompt for Keychain access again.

## Daily review

- Open the app, select your environment and connect. Use **Refresh** for updates. No push or background checks. Check reports daily and respond to abuse within 24 hours. Prioritize sensitive locations. Verify the report’s target before removing anything. For missing targets, check the console before dismissing.
- **Submissions** shows oldest first. The app checks catalog names, date and the build 77 record ID against the CloudKit creator. It cannot tell whether someone saw the bird. Check plausibility, duplicates, nesting risks and abuse manually. Approve only safe entries. Publication includes the catalog bird, course, month and year, and a stable random contributor ID. The public post gets a separate random ID.
- **Published** supports bird and course search. For a removal request at hunterom8@proton.me, verify the correct observation and contributor privately. If multiple entries match, check the console before acting. Removing a post is permanent. A restriction applies to future approvals through this Mac. It does not stop someone from submitting, affect past posts or change CloudKit permissions.
- If a write fails, refresh and verify in the console before retrying. A saved restriction can survive a failed removal. A delayed query may briefly show outdated results. Never approve through two separate tools or Macs at once.

## Storage and limits

Only this Mac tracks decisions, contributor mappings and restrictions in `~/Library/Application Support/Featherway Review/`. Each environment has a separate owner-only JSON file containing hashed record and creator references, random IDs and decision times. Keep it private and backed up securely. Losing it can expose previously processed items for repeat approval and break contributor blocking. Manually created posts from before this register cannot be matched to an author automatically. Use the console for those cases. CloudKit keeps original submissions and reports for moderation and duplicate prevention. Deleting the local history does not remove them.

The app loads all pages on refresh and is intended for a small beta. No server-side bans, automatic approval or multi-moderator sync. If the helper is unavailable, use the public database in CloudKit Console to inspect SightingReport and SightingSubmission directly. Keep submissions private until verified. For urgent removals match the report’s postID to an ApprovedSighting record name before deleting only that post.

## Local build and checks

From the 2.0 checkout on a Mac with Xcode, run `bash Moderation/build.sh` to create the locally signed app and ZIP in `build/`. The build targets the current Mac architecture and macOS 14 or later. Run `bash Tests/moderation.sh` for offline checks with simulated responses. Those checks use an ephemeral test key in memory and never contact CloudKit or access Keychain.
