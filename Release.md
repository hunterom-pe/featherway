# Featherway 2.0 release preparation

Build 77 is an iPhone-only community sightings beta for iOS 17 or later. The existing 1.5 checkout stays separate. Use [TestFlight.md](TestFlight.md) for the tester and reviewer copy. Keep build 76 on hold. A local export does not distribute the app.

## Verify the candidate

1. Run `bash Tests/offline.sh` and `bash Tests/community.sh`. The second suite checks development logic with local fixtures.
2. Archive the shared Featherway scheme in Release, using the Featherway team. Export locally for App Store Connect with destination export, iCloudContainerEnvironment Production and manageAppVersionAndBuildNumber false. Run `bash Tests/release.sh /path/to/Featherway.ipa 77`. This checks the distribution signature and profile, app identity, device family, bundled resources, legal links, local privacy manifest and production CloudKit entitlement, sharing controls and absence of the Debug diagnostic.
3. Before a wider beta, test on a real iPhone using the distributed build. Cover 1.5 upgrade, airplane mode, save and edit, round separation, backup and restore on a spare install, and denied camera/location access. Do not delete the only copy of a journal. Debug connects to Development and cannot verify TestFlight data.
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
| Community sightings | Enabled in build 77. Review user identifiers, bird/course/month submissions, moderation reports, location implications, linkability and retention. Treat the creator relationship as identifiable to moderators. Do not assume that a pseudonymous public token removes that link. |

No advertising or cross-app tracking integration was identified. Verify actual provider practices and contact handling before changing public disclosures. Keep the hosted policy, terms, in-app pages, age rating and review answers aligned with the features enabled in each build.

## Community release checks

The CloudKit production schema and permissions were verified against [the community types](CloudKit/Community.ckdb). The distribution profile was refreshed and the local export verified for Production. Keep the diagnostic launch path Debug-only.

- Before beta distribution, publish and verify the bundled site, review App Privacy and age rating answers and assign daily moderation and support coverage. Check [Apple’s user-generated content requirements](https://developer.apple.com/app-store/review/guidelines/#user-generated-content).
- [TestFlight uses production CloudKit](https://developer.apple.com/library/archive/documentation/DataManagement/Conceptual/CloudKitQuickStart/TestingYourApp/TestingYourApp.html). Never import development fixtures into production.
- Before public release, complete [the separate account and moderation checks](Community.md). Verify submission, duplicate handling, approval, reporting, blocking, removal and direct queue access restrictions. Record results separately from the local automated tests.
