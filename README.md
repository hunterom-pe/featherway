# Featherway 2.0 Development

Build 77 replaces the held build 76 and includes optional community sharing for TestFlight. See [release checks](Release.md), [tester notes](TestFlight.md) and the [community testing and moderation guide](Community.md).

Featherway is a native SwiftUI birdwatching app for golfers. On an iPhone running iOS 17 or later, Spot a Bird opens the native still camera. Use Photo opens a preview with optional bird name, golf course and hole number. Save Sighting keeps the photo in Featherway’s private collection on the iPhone. Discard Photo returns home.

## Open and run

1. Open `Featherway.xcodeproj` in Xcode.
2. Select the shared **Featherway** scheme and an iPhone simulator. For a connected iPhone, choose your signing team under **Signing & Capabilities**.
3. Press **Run** (⌘R).

The approved design references are in `references/`. The home mockup drives the layout, and the Great Blue Heron sighting mockup informs the visual style. The app bundles cropped artwork and a heron mark derived from the home mockup. **Spot a Bird** and **Import photo** sit above the round card. Home shows an Arizona starter guide with three field photos until the first save, then previews up to three recent sightings. Round records live in **Journal**, and backup and beta feedback are in **Settings**.

## 2.0 course wildlife guide QA

In build 70, open **Journal → Course Passport**, choose a course, then tap **Wildlife Guide**.

1. Save two named photos of the same species at one course. Save a different named bird there and another at a second course. Check that each course shows its own birds alphabetically, with a single row and the correct count for repeated species.
2. In airplane mode, open a species and check its photos, dates, and saved holes. Open a photo to view its original sighting. Rename a bird, change its course, or delete it and verify the guide reflects the edit.
3. Open a course with only unnamed sightings or a completed round and check the empty state. Free Roam sightings and unnamed photos stay available in their existing collection views.

The guide uses sightings saved on the device. Community reports are a separate part of the course wildlife milestone.

## 2.0 What’s New QA

Run build 75 over an existing install that has opened Featherway before. The first launch should show the splash followed by **What’s New in 2.0**, with the Arizona guides, scorecards, Course Wildlife Guide, and Free Roam. Dismiss with **Continue**, then close and relaunch to confirm it stays dismissed. In Settings → About Featherway, verify the installed version matches Beta Feedback and open What’s New in 2.0 twice. Continue should return to Settings without changing the launch preference. Use a fresh simulator install to check the first-time greeting and swipe-to-dismiss behavior.

## 2.0 Free Roam QA

Run build 68 on an iPhone. Turn on airplane mode for the sighting flow.

1. Open **Journal → Free Roam**. Existing sightings without a course, hole, or linked round appear by sighting date.
2. Start a manual round, then return to **Journal → Free Roam**. Take a photo and import a second one. Confirm each review offers bird ID and field notes, saves to Free Roam, and also appears in History and My Birds.
3. Return to the regular **Home → Spot a Bird** flow during the round. Check that the course still prefills. Save a course-tagged sighting and finish the round. Confirm the golf sighting appears in that round and the Free Roam sightings stay in their own journal.
4. Edit a Free Roam sighting to add a course or hole. Verify it leaves Free Roam and remains in History. Clear the course and hole and verify it returns.

## 2.0 Arizona expansion QA

Run build 67 on an iPhone, then turn on airplane mode.

1. In **My Birds → Discover Birds**, switch through **Northern Arizona (Flagstaff)**, **Prescott Area**, and **Southern Arizona (Tucson)**. For each region, switch between **Winter** and **Spring & summer**, and check that the seasonal birds and field marks change. Close and reopen the guide to check that it remembers the chosen region.
2. In **Home → Start a Round**, type one of the course names below and tap **Use entered course**. Pick the listed tee and open the scorecard. Try the other two courses, including a back-nine round. The scorecard footer credits the published course card.
3. Enter a score and finish one round. Reopen it in **Journal** and verify the tee, hole par, and yardage. Start a round at an unlisted course and confirm you can still enter strokes manually.

| Course | Tee | Hole 1 | Hole 10 |
| --- | --- | --- | --- |
| [Flagstaff Ranch Golf Club](https://www.flagstaffranch.com/files/FSR-SC%202024.pdf#page=2) | Blue | Par 4 · 433 yd | Par 4 · 420 yd |
| [Prescott Golf Club](https://www.prescottgolfclub.com/wp-content/uploads/sites/8834/2023/04/prescott-scorecard.pdf#page=2) | White | Par 4 · 336 yd | Par 4 · 338 yd |
| [Tucson Country Club](https://www.tucsoncountryclub.com/files/Scorecard%202024.pdf#page=2) | Red | Par 5 · 442 yd | Par 5 · 402 yd |

The starter guides and scorecard numbers are bundled for offline use. Opening the external references requires a connection.

## 1.5 Home bird guide QA

- In a fresh install, open Home offline and find **Birds to Look For**. Check all three photographs and open each tile to verify the matching field tip and regional guide.
- Save your first sighting. Home should switch to **Recent Sightings**, while **My Birds → Discover Birds** still opens the general guide.
- Check **Settings → Photo Credits** for the course and bird photo sources and licenses.

## 1.5 Home photography QA

- Open Home in airplane mode. Background Featherway and reopen it from the app switcher. The same image should remain. Fully close and relaunch to advance to the next of five real courses.
- Check that the caption matches the photo and the headline is readable. Photo source, artist, and license are listed under **Settings → Photo Credits**.
- The five photos are McCormick Ranch Golf Club, Chambers Bay, Banff Springs Golf Course, St Andrews, and Pebble Beach Golf Links.

## 1.5 scorecard and bird guide QA

- In airplane mode, type **TPC Scottsdale** in Start a Round. Select **Champions Course** and verify Black, Blue, White and Red are offered. Start with Black and confirm hole 1 is **Par 4 · 371 yd**. Save and reopen the round, then finish and check its tee and scored holes in Journal.
- Try Stadium in a separate round and confirm the four existing tee sets still appear. Change an active round from a supported course to another layout and verify the previous tee is cleared and the strokes you already entered are kept.
- Open **My Birds → Discover Birds** in airplane mode. Switch between **Winter** and **Spring & summer**, then change regions. Check that both seasonal birds update and that saved birds still link to their galleries.

Champions uses the standard Black, Blue, White and Red yardages from the published card. [Champions scorecard](https://tpc.com/scottsdale/champions-course-scorecard/)

## 1.5 weather and daylight QA

- With location permission on, tap **Find Nearby** from a spot where the nearest golf course is more than 2 km away. Check that courses within 25 km appear nearest first and that searching by name still works.

- Search for a course by name and choose an Apple Maps result. Leave **Save starting weather** on and start the round. In Current Round, verify sunrise and sunset in the course’s local time. Wind direction appears when the NWS station reports it. Calm or a reading with no direction should still display correctly.
- Finish the round, switch on airplane mode, and reopen it in Journal. Compare the weather and daylight to what you saw in Current Round. Open an older Journal entry to check that its original weather still appears.
- Start a manual round, or start a round after turning off **Save starting weather**, and check that scoring, sightings, and saving still work. Switching the course during an active round clears the original course’s weather and daylight.
- Daylight estimates use the course’s coordinates and time zone. They work without a station observation when Apple Maps supplied the time zone. The National Weather Service lookup can supply the time zone as a fallback.

## 1.0 release candidate QA

- Install build 60 over the previous build on an iPhone with saved sightings and rounds. Confirm the collection, active round if present, Journal, and preferences open normally.
- Scroll to the oldest entry in a Journal with more than three rounds. Confirm the entire last row is visible and opens above the tab bar. Repeat in a Course Passport with a long list of entries.
- On a clean iPhone or iPhone simulator, check first launch and permission denial. In airplane mode, score a Stadium round, save a bird sighting, and reopen the round and the discovery guides.
- While online, select a course from Apple Maps and save its starting weather. Finish the round, reopen the entry offline, and compare it with a restored copy from Collection Backup.
- Publish the weather disclosure in the hosted privacy page. Confirm the production privacy and support links, App Store metadata, screenshots, and review notes before submitting.
- Build 60 includes the privacy manifest for local preferences and active-round storage. The compatible legacy/current collection backup round-trip passed, including duplicate imports, linked photos, tee selection, and saved weather.

## Previous milestone QA

- In airplane mode, open **My Birds → Discover Birds**. Central Arizona is the initial guide. Check the field marks and the American Wigeon winter entry. Switch to Puget Sound and Central Florida and check that the list and winter entry change. Reopen the app to verify that the last region is remembered.
- If you already have a Great Blue Heron sighting, open the Central Arizona or Puget Sound guide and tap **View in My Birds** under that bird. Confirm it opens your existing gallery. The guide is available with an empty collection.
- The three starter guides use bundled text and do not ask for location. Field-reference links open the corresponding online resources.

- With internet access, open Start a Round, search for TPC Scottsdale Stadium by name, and select the Apple Maps result with its city shown. Leave **Save starting weather** on and start. Open Current Round and check the conditions, temperature, wind, station and observation time when available. Finish the round, turn on airplane mode, and open it in Journal. The original reading should still be there. Export and restore a collection containing a completed round to verify its snapshot on a device where that round is missing.
- Start another round with weather switched off, then try a manually entered course in airplane mode. Both rounds should start, score and save normally. A failed or unavailable station lookup leaves weather blank. If the course changes during a round, the previous course's reading is cleared.
- Weather uses eligible nearby U.S. National Weather Service observations. The source reading may predate the start of the round and is shown with its observation time. A local SDK check verified Scottsdale's live station response, stale-reading rejection, unit handling, and round persistence. Update the hosted privacy page with the revised `Legal/index.html` before distributing this build.

- In airplane mode, start a round and type **TPC Scottsdale**. Tap **TPC Scottsdale Stadium Course**, choose **Championship**, and start a back-nine round. Open Scorecard and confirm hole 10 shows **Par 4 · 428 yd** and hole 18 shows **Par 4 · 442 yd**. Save a score and reopen the app to check the tee and score are retained. End the round and verify them in Journal.
- Try **Manual scoring** on Stadium and enter **TPC Scottsdale Champions Course** as a separate round. Scoring should work with plain hole numbers in both cases. Changing an active round to another course should clear the Stadium tee and keep strokes already entered.
- The course catalog is bundled as `Featherway/CourseScorecards.json`. Scorecards with tee details link to their data source. Cards sourced from OpenGolfAPI also link to the Open Database License and offer a data export. Keep shipped tee IDs resolvable for saved rounds when updating the catalog.

- Fully close Featherway and reopen it. Check the green launch screen and centered ivory logo and name, then open Spot a Bird. Switch away and back and confirm the intro does not replay.

- In Journal, open a completed round with linked photos, then find that round again through Course Passport. Check the date, score and sighting count, Share Round Recap, and course totals. Open Settings → Privacy Policy and Terms of Use while offline.

To publish the policy, deploy only the `Legal/` folder to a static host. Its root is the Privacy Policy and `/terms.html` is Terms of Use. The app bundles the same files. Add the public privacy URL to App Store Connect before distributing the new beta.

- Start a back-nine round and open Current Round from the course card. Check the course, hole range, and Open Scorecard action. Enter strokes out of order and verify the running strokes and holes scored. Save, log a bird, and confirm Finish Round shows the linked sighting and score progress. Save with optional notes and check the result in Journal. Also try finishing a blank or partial scorecard without a total.

- In Start a Round, try name search, Find Nearby, a saved favorite, and manual entry. Choose a course, change it, select 9 holes and Back nine, and confirm the active card starts on hole 10.
- Open a saved sighting and tap the photo to zoom. Verify Edit and Share, the links to My Birds and filtered History, and the Identify Bird action on an unnamed sighting.

- Take or import a bird photo, check the photo-first review, try Suggest Bird Name and Choose Photo Area, and save with or without a name. During a round, expand Course & Hole to change or clear the remembered hole. Expand Sighting Details to edit the timestamp and notes. Check Save Sighting and Discard Photo on a small iPhone.

- Check Home for the copper Spot a Bird button, Import photo, the round card, and up to three recent sightings. Start a round, open its scorecard directly from Home, and use the course name to reopen round controls. Check that Journal opens Passport, Personal Stats, and completed rounds. Check backup and Beta Feedback from the Settings gear.

- Start a 9-hole round, choose Back nine, and check that the scorecard lists holes 10–18. Score hole 17, relaunch, verify the score, and finish the round. Compare the journal card and the separate front-nine and back-nine best scores in Course Passport. Older 9-hole cards continue to use holes 1–9.

- With location access off, type a known course name and city in Start a Round, tap Search by Course Name, and check that selecting a result fills in the course without starting the round. Repeat in airplane mode and confirm the typed course can still be used. Check that Find Nearby Courses still works with permission granted.

- Open Start a Round and confirm there is no location prompt until you tap Find Nearby Courses. Allow access, select a result, and confirm the course fills in without starting the round. Then deny access in iPhone Settings and verify that you can still type a course or choose a saved course and start. Repeat with airplane mode to check manual entry when Apple Maps is unavailable.

- Start a 9-hole round, score holes out of order, and tap Save Scores. Spot a Bird, then reopen the scorecard and confirm the scores survived. Finish with a partial card and an optional manual total, or fill all holes and verify the calculated total. In Round Journal, check the saved hole scores. Start an 18-hole round and verify it begins with a blank scorecard.

- Open Round Journal → Personal Stats. Complete two rounds at the same course and enter a score on one. Save two sightings of the same bird across the rounds. Verify the totals increase by two rounds, one scored round, one course if it is new, two sightings, and one named bird if it is new to the round journal. A sighting saved outside a round should leave these totals unchanged.

- In Course Passport, open a course and tap Add to Favorites. Check that it moves to the top with a star. Relaunch, open Start a Round, and tap the favorite to fill the course name. Cancel, unfavorite the course, and verify the shortcut disappears. Favorites are stored on this device.

- Open a scored round with linked photos in Round Journal and tap Share Round Recap. Verify the course, date, score, sighting count and latest photo, then use Share Card to save the JPEG to Files. Check that a round with no photos or score still produces a recap. Round notes stay in the journal.

- Save a sighting with a course and hole without starting a round. Open Round Journal → Course Passport and verify the course, totals, hole section, and photo. Save one without a hole and check its separate section. Finish rounds at the same course with two different scores and one blank score, then verify the lowest recorded total and that each journal entry still shows only its own sightings.

- Start a round, save a sighting at its course, and end the round with an optional note and total score. Open Round Journal and verify the entry and its photo. Complete another round at the same course and check Course Passport totals. Export and restore to verify rounds and sightings stay linked. Sightings saved before this update are not automatically assigned to rounds.

- Start a round and save a sighting on hole 7. Check that the next review starts on 7 and lets you change or clear it. Save another hole to update the default. End the round and restart at the same course to verify a blank hole. End the round again and save a sighting with a manually entered course and hole.

- On an empty collection, check the example label on Home and both capture actions in My Birds and History. Save an unnamed sighting, tap View on Sighting saved, and verify it opens. From Home, use Beta Feedback to draft a note, then check its version and build in the share sheet.

- Before external beta, the signed release archive and bundled offline model passed local checks. A 150-photo, 30 MB backup recovered from a simulated interrupted restore, preserved photos and details, and added no duplicates on repeat restore. The Files picker and restore after reinstall still need physical-device QA.

- With three sightings of one named bird, one of another, and an unnamed photo, check that My Birds counts two named birds. Open a gallery and check First seen and Latest sighting. Edit a date and check the gallery and Recently seen order.

- Import an older photo, check its suggested date, and save. Edit the sighting date and verify that History moves the same photo to the new day. Export and restore to check that the corrected date is preserved.

- Import a wide photo with an off-center bird. Tap Choose Photo Area, position the box and adjust its size, then tap Check Area. Accept a suggestion if shown, save, and reopen the full photo. Also try Choose Photo Area from a saved sighting’s editor.

- In a new or saved sighting, type part of a previously saved bird name. Tap the matching choice and save. Verify both photos appear in the same My Birds group.

- Open an unnamed saved photo and tap Identify Bird. Check that the editor starts a suggestion automatically. Choose a name and save, or cancel to keep the sighting unnamed.

- Open a saved sighting in History or My Birds. Tap Edit, then Suggest Bird Name. Choose a match and tap Save. Check the new name in My Birds. Repeat with Cancel to verify the saved name is preserved.

- Try a photo with a small, centered bird. If the full photo yields no match, tap Try Center Crop. Save the sighting and check that the saved photo still shows the whole frame.

- Tap Suggest Bird Name. Choose a displayed match to fill the editable name field. On another photo, tap Skip and verify the name stays as entered. Strong matches may yield one result.

- Try Suggest Bird Name on a clear Great Blue Heron photo, a Northern Cardinal photo, and a photo without a bird. Try both camera and Photos. Check that suggestions are editable and that manual saving works.

- On iPhone, cancel Choose from Photos once. Open it again, select a photo, select a hole, and save it. Check History for the imported sighting and take a second photo using Spot a Bird to verify the camera path. Imported sightings prefer the photo capture date when available.

- On Home, open Collection Backup and export to Files. Restore the same backup and verify it adds no duplicates. Use a disposable sighting to verify recovery: export it, delete it, restore the backup, and check its photo and details in History.

- Open a disposable test sighting. In More sighting actions, choose Delete Sighting, then cancel and verify it remains. Repeat and confirm. Verify Home, My Birds and History reflect the deletion after relaunch.

- In My Birds, switch between A–Z, Recently seen and Most sightings. Search by bird or course and check the result count and ordering.

- Open a sighting and tap its timestamp to see that day in History. Clear filters, then switch between newest and oldest first. Check both day headings and sightings within each day.

- Save a field note with a distinctive phrase. Search History for that phrase, check the note preview on the matching row, then add a course or date filter.

- In History, open Filters and choose a course, hole, or date. Check that the selections appear under Filters. Search for a bird, then tap Clear filters to reset the selections and search.

- In History, pick a saved date and combine it with a course or hole. Check the count and rows, then tap Clear filters to restore every date.

- Open a photo with a course and hole. Tap the hole to see that course and hole in History. Tap the course on the same photo to see every hole at that course. On a hole-only sighting, check that the hole shortcut works across courses.

- In History, pick a course and hole, then search for a bird. Verify the count and matching rows, then use Clear filters. A course shortcut from a photo should open a course-only filter.

- Search History by part of a bird name, pick a course, and verify both filters apply. Clear filters to restore every sighting.

- Open a named sighting from History and tap its bird name. Check that My Birds opens the matching gallery and that its cards show course and hole when saved. Open a photo, tap Share and verify the card shows the bird name, course and hole. Tap Share Card to open the iPhone share sheet, then dismiss it.

- Open a saved photo with a course from My Birds. Tap its course to open History filtered to that course. Try All courses to restore the list.

- Save a sighting with a course. In Start a Round, tap that course and start the round. Capture another bird, choose a recent course or type a new one, then save and check its location in History.

- In History, choose a saved course. Check the dates, course and hole on the matching rows, open one photo to confirm its location, then select All courses to restore the full list.

- In History, find a date heading, open one of its sightings, and check that the date and time match the heading and row. Tap Done to return.

- Open a saved sighting from My Birds or History. Pinch to enlarge, drag to inspect details, and double-tap to return to the whole photo. Check portrait and landscape photos.

- From Home, take a photo without starting a round. Select any hole on the review screen and save. Without a round, verify the next photo starts with a blank hole. Starting a round prefills the course, and the last hole explicitly saved at that course carries forward during the round.

- Save three photos under the same bird name. My Birds should show one card with three sightings. Open it to see all three photos, then check that History lists three individual sightings. Editing a name should move that photo to its current group.

- Save a multiline field note with a new sighting. Reopen it, edit the note, and verify it after relaunch. Clear the note and check that the photo and other details remain.

- In My Birds, search by part of a bird name and then by course. Open a result, edit its name, and check that the results update. Clear the search to show the whole collection.

- Open an older sighting from My Birds or History. Edit its name, course or hole and save. Check the updated details after relaunch, the same photo and count, and the original History position. Try Cancel and clearing optional fields.


- Save a sighting with a course and hole, then reopen it from History. Check both values after relaunch. Tap a selected hole again to clear it. Check that a sighting can also be saved with either field blank.

- Open History. Check the newest sighting appears first with the local save date and time. Tap a row, then Done to return to History. Check an older photo as well.

- Open My Birds. Check that saved photos appear newest first with their names. Tap a photo, tap Done, and switch back to Home. With an empty collection, use Spot a Bird from the My Birds tab.

- Enter a bird name, save, relaunch, and tap the sighting to see its name. Save another with the field empty. Earlier sightings should still open.

- On iPhone, take a photo and choose **Use Photo → Save Sighting**. Check the collection count and tap the new thumbnail to review the photo.
- Save a second photo. Close and relaunch Featherway and verify both photos reopen in the expected order and orientation.
- Discard a third photo and cancel a capture. Verify the count stays at two. Camera, Settings recovery, and placeholders follow the previous milestone.
- The local store writes each JPEG atomically to Application Support. A failed save leaves the captured photo available for retry. Sightings count individual photos.
- V0.0.3 unsigned device and simulator builds passed. A local storage check verified empty state, unique saves, newest-first ordering, exact JPEG recovery after reopening, and write-failure isolation.
- V0.0.2 camera QA was approved on iPhone. V0.0.3 local sighting QA was approved. V0.0.4 naming QA was approved. V0.0.5 My Birds QA was approved. History QA was approved. Course and hole entry and the compact footer were approved. Active rounds were approved. Sighting editing was approved. My Birds search was approved. Field notes and alphabetical My Birds groups were approved. The photo-first flow was approved. Saved photo zoom was approved. History day grouping and detail timestamps were approved. History course filtering was approved. Recent course choices were approved. The course shortcut was approved. The saved-photo bundle was approved. History search was approved. Hole filters and result counts were approved. Saved-hole shortcuts were approved. The date filter was approved. The Filters menu was approved. Field-note search was approved. History date navigation and sorting were approved. My Birds sorting awaits on-device QA.

## Shared Git workflow

Open this same folder in Codex or Claude Code and use one editor at a time. Start with `git status --short --branch`. Finish a handoff by recording the current branch and commit, build and QA results, and any open issues. Read `AGENTS.md` for shared scope and handoff details.

The GitHub remote is configured as `origin`. The approved V0.0.39 checkpoint is on GitHub. Push each milestone after user approval and before starting the next phase. The existing planning documents in `Docs/` are kept out of Git. Wait for user QA before starting the next milestone.

## Bird identification model

Google AIY Vision Birds V1 © Google LLC, Apache-2.0. Featherway bundles the Core ML conversion from [Camstack](https://huggingface.co/camstack/camstack-models/tree/main/animalClassification/bird-classifier) and matches its labels to the [Google Coral common names](https://github.com/google-coral/test_data/blob/master/inat_bird_labels.txt). The model license is bundled as BirdSpeciesLicense.txt. Suggestions are processed on-device and require confirmation.

## Path to 1.0

The field beta is complete and the V0.0.56 splash passed iPhone QA.

1. **Evaluate free course data.** OpenGolfAPI returned separate 9- and 18-hole layouts and per-tee yardages for all four Arizona samples without a key. Stadium's Championship, Players, Resort, and Forward sets matched the published club card on every hole's par and yardage. Papago Black differed on four holes. Champions pars matched, but the API returns a single yardage for each tee and hole where the club card shows alternate tee placements. Encanto White's per-hole yardages matched a secondary scorecard, but its API tee total says 1,730 yards while the nine holes add up to 1,710. The city confirms the standalone nine. GolfCore's free plan is another option with 500 monthly requests, but its public Papago Black total also differs from the club's published total. [OpenGolfAPI](https://www.opengolfapi.org/docs/) · [License](https://courses.opengolfapi.org/legal/terms) · [GolfCore](https://www.golfcore.org/developers/) · [Stadium](https://tpc.com/scottsdale/stadium-course-scorecard/) · [Champions](https://tpc.com/scottsdale/champions-course-scorecard/) · [Papago](https://papagogolfcourse.com/scorecard/) · [Encanto 9](https://www.cityofphoenix.org/administration/departments/parks/activities-facilities/phoenix-golf-courses/encanto-9-golf-course.html)
2. **Add optional course scorecards.** Start with a small offline catalog of verified OpenGolfAPI tee sets and the required open-data attribution and source access. Begin with the verified Stadium tees. Use the selected course to narrow matches and let a typed name work independently. Let the golfer confirm the layout and tee. Keep manual scoring available at every course and leave yardage out when the card is unverified. Existing rounds and backups must still load.
3. **Add weather and a journal weather snapshot.** When a course location and weather are available, show conditions, temperature, and wind and save the observation time with the round. Reopening a journal entry should show the original snapshot. Weather lookup is optional, including when starting offline or with location access denied.
4. **Add regional bird discovery.** V0.0.59 adds offline starter guides for Central Arizona, Puget Sound, and Central Florida with identification tips, winter visitors, region-specific references, and links to existing galleries. Ready for iPhone QA.
5. **Prepare the release candidate.** Check upgrades from the external beta, backup and restore, offline use, and the combined round, sighting, and journal flow before submitting 1.0.

Recommend GPT-6.2 Astra with High effort for provider selection and GPT-6.2 Sol with Medium effort for the implementation milestones. Revisit the recommendation before starting each milestone.

## 2.0 community sightings

See [Community.md](Community.md) for the two-account test and manual review process. Debug and TestFlight use separate databases. Submitting a sighting requires confirmation and an iCloud account. The public feed shows only approved entries at courses with bundled scorecards.
