# Featherway 2.0 release preparation

Build 76 is an iPhone-only personal journal beta for iOS 17 or later. The existing 1.5 checkout stays separate. Use [TestFlight.md](TestFlight.md) for the tester and reviewer copy. TestFlight distribution, a public App Store submission and enabling community sharing are separate decisions.

## Verify the candidate

1. Run `bash Tests/offline.sh` and `bash Tests/community.sh`. The second suite checks development logic with local fixtures.
2. Archive the shared Featherway scheme in Release, using the Featherway team. Export locally for App Store Connect with the build number preserved. Run `bash Tests/release.sh /path/to/Featherway.ipa 76`. This checks the distribution signature and profile, app identity, device family, bundled resources, legal links, local privacy manifest and absence of the development feed.
3. Before a wider beta, test on a real iPhone using the distributed build. Cover 1.5 upgrade, airplane mode, save and edit, round separation, backup and restore on a spare install, and denied camera/location access. Do not delete the only copy of a journal. Debug includes development features and is unsuitable for verifying their absence.
4. For a website update, deploy the four files at the root of Legal together. Confirm the root, /support.html and /terms.html from the public host. Verify existing support links still work. The hosted site and bundled HTML change independently.
5. After upload, check processing and any export compliance questions in App Store Connect. Review existing tester group distribution settings before assigning a build. Check the build number and tester notes before requesting external beta review. For a later public review, provide an up-to-date physical iPhone recording and written answers if Apple requests them again.

## Privacy review

Use Apple’s [App Privacy definitions](https://developer.apple.com/app-store/app-privacy-details/) to review the developer and partner practices for the actual distributed build. The manifest covers the app’s preference access. It does not answer the App Store questionnaire.

| Flow | Behavior and disclosure check |
| --- | --- |
| Personal photos, notes, dates, scores, Free Roam and identification | Local storage and inference. No upload for bird identification. User-selected sharing and Files exports can create copies at destinations the user chooses. |
| Find Nearby and name search | MapKit uses a search region centered on the device for nearby lookup or a user-entered query. Check location and search information against any retention beyond fulfilling the request. |
| Starting weather | A course coordinate rounded to two decimals goes to api.weather.gov for optional U.S. station lookup. Evaluate any retained location or request logs separately from device location. |
| Feedback and support | The user chooses whether and where to send feedback. Review retained contact information and support content against the optional disclosure criteria. |
| Community pilot | Excluded from build 76 Release. Before enabling it, review user identifiers, bird/course/month submissions, moderation reports, location implications, linkability and retention. Treat the creator relationship as identifiable to moderators. Do not assume that a pseudonymous public token removes that link. |

No advertising or cross-app tracking integration was identified. Verify actual provider practices and contact handling before changing public disclosures. Keep the hosted policy, terms, in-app pages, age rating and review answers aligned with the features enabled in each build.

## Community release decision

Keep the development schema separate. TestFlight uses [production CloudKit](https://developer.apple.com/library/archive/documentation/DataManagement/Conceptual/CloudKitQuickStart/TestingYourApp/TestingYourApp.html). TestFlight 76 cannot run the second-account test. Use [the development test procedure](Community.md) with a second development-signed iPhone and a separate iCloud account.

Before a community-enabled candidate, confirm account separation, moderation access, duplicate handling on signed-in devices, removal, reporting and blocking. Establish who will handle reports and removal requests. Confirm [Apple’s user-generated content requirements](https://developer.apple.com/app-store/review/guidelines/#user-generated-content) and update the disclosures above. Review the production schema diff before [deploying the CloudKit schema](https://developer.apple.com/documentation/cloudkit/deploying-an-icloud-container-s-schema). Verify permissions independently of the development database.

Only in a separate community-enabled build, remove the Release source exclusion and matching Debug-only guide guard, configure signing and the container for Release, and update the release tests to verify the intended entitlement. Keep the diagnostic launch path Debug-only. Test with separate accounts in TestFlight before public distribution. Do not copy development test data into production.
