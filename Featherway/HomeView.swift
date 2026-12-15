import CoreLocation
import MapKit
import PhotosUI
import SwiftUI
import UniformTypeIdentifiers
import WebKit

struct HomeView: View {
    var coursePhoto = HomeCoursePhoto.catalog[0]

    @State private var justSavedPhoto: URL?
    @State private var showingFeedback = false
    @State private var feedback = ""

    @State private var backupDocument: FeatherwayBackupDocument?
    @State private var exportingBackup = false
    @State private var importingBackup = false
    @State private var backupBusy = false
    @State private var backupMessage = ""
    @State private var backupUnreadableRoundCount = 0
    @State private var showingBackupMessage = false

    @AppStorage("favoriteCourseKeys") private var storedFavoriteCourseKeys = ""
    @StateObject private var courseLookup = CourseLookup()
    @State private var showingRound = false
    @State private var confirmingRoundDiscard = false
    @State private var showingSettings = false
    @State private var replayingWhatsNew = false
    @State private var settingsAction: SettingsAction?
    @State private var showingScorecard = false
    @State private var roundNotes = ""
    @State private var roundScore = ""
    @State private var draftRoundLength = RoundLength.eighteen
    @State private var draftBackNine = false
    @State private var draftTeeID: String?
    @State private var roundSaveFailed = false
    @State private var journalLoadFailed = false
    @State private var unreadableRoundCount = 0
    @State private var completedRounds: [CompletedRound] = []
    @State private var roundRecap: FeatherwayShareCard?
    @State private var preparingRoundRecap = false
    @State private var roundRecapFailed = false
    @State private var round = ActiveRound.load()
    @State private var draftCourse = ""
    @State private var selectedRoundCourse: String?
    @State private var selectedCourseLocation: CLLocation?
    @State private var selectedCourseTimeZone: TimeZone?
    @State private var recordRoundWeather = true
    @State private var weatherTask: Task<Void, Never>?
    @State private var weatherUnavailable = false
    @FocusState private var roundCourseFieldFocused: Bool

    @State private var selectedTab = Tab.home

    private enum Tab { case home, myBirds, history, journal }
    private enum SettingsAction { case export, restore, feedback }
    @State private var captureSource: CaptureSource?
    @State private var pickedPhoto: PhotosPickerItem?
    @State private var pickedFreeRoamPhoto: PhotosPickerItem?
    @State private var photoImportFailed = false

    private struct CaptureSource: Identifiable {
        let id = UUID()
        var image: UIImage? = nil
        var freeRoam = false
    }

    private var importingPhoto: Bool { pickedPhoto != nil || pickedFreeRoamPhoto != nil }

    @State private var sightings: [URL] = []
    @State private var selectedBirdID: String?
    @State private var showingBirdDiscovery = false
    @State private var featuredBird: StarterBird?
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var historySearch = ""
    @State private var historyOldestFirst = false
    @State private var historyDay: Date?
    @State private var historyHole: Int?
    @State private var historyCourse: String?
    @State private var birdSort = BirdSort.alphabetical
    @State private var searchText = ""
    @State private var detailsByURL: [URL: SightingDetails] = [:]
    @State private var selectedPhoto: SavedPhoto?
    @State private var loadFailed = false

    private enum BirdSort: String, CaseIterable {
        case alphabetical = "A–Z"
        case recent = "Recently seen"
        case frequent = "Most sightings"

        func ranksBefore(_ lhs: BirdGroup, _ rhs: BirdGroup, latest: [String: Date]) -> Bool {
            if lhs.id.isEmpty || rhs.id.isEmpty { return !lhs.id.isEmpty && rhs.id.isEmpty }
            switch self {
            case .alphabetical: break
            case .recent:
                let left = latest[lhs.id] ?? .distantPast
                let right = latest[rhs.id] ?? .distantPast
                if left != right { return left > right }
            case .frequent:
                if lhs.photos.count != rhs.photos.count { return lhs.photos.count > rhs.photos.count }
            }
            return lhs.id.localizedStandardCompare(rhs.id) == .orderedAscending
        }
    }

    private struct SavedPhoto: Identifiable {
        let id: URL
        let details: SightingDetails
    }

    var body: some View {
        Group {
            if selectedTab == .journal {
                VStack(spacing: 0) {
                    roundJournal
                        .frame(maxHeight: .infinity)
                    bottomBar
                }
            } else {
                ScrollView {
                    VStack(spacing: 16) {
                        if selectedTab == .home {
                            homeHeader
                        } else {
                            wordmark.padding(.vertical, 7)
                        }

                        switch selectedTab {
                        case .home: homeContent
                        case .myBirds:
                            let groups = BirdGroup.groups(for: sightings, details: detailsByURL)
                            if let group = groups.first(where: { $0.id == selectedBirdID }) {
                                birdGallery(group)
                            } else {
                                myBirds(groups)
                            }
                        case .history: history
                        case .journal: EmptyView()
                        }
                    }
                    .padding(.horizontal, 15)
                    .padding(.top, 6)
                    .padding(.bottom, 12)
                }
                .id(selectedTab)
                .id(selectedTab == .myBirds ? selectedBirdID : nil)
                .scrollIndicators(.hidden)
                .safeAreaInset(edge: .bottom, spacing: 0) {
                    bottomBar
                }
            }
        }
        .background(Palette.ivory.ignoresSafeArea())
        .foregroundStyle(Palette.forest)
        .tint(Palette.copper)
        .disabled(backupBusy)
        .fileExporter(isPresented: $exportingBackup, document: backupDocument,
                      contentType: .propertyList, defaultFilename: "Featherway Backup") { result in
            backupDocument = nil
            switch result {
            case .success where backupUnreadableRoundCount > 0:
                reportBackup("Backup saved. It excludes rounds Featherway couldn’t read.")
            case .success:
                break
            case .failure:
                reportBackup("The backup couldn’t be saved. Try exporting again.")
            }
        }
        .fileImporter(isPresented: $importingBackup, allowedContentTypes: [.propertyList]) { result in
            switch result {
            case .success(let url): restoreBackup(url)
            case .failure: reportBackup("The backup couldn’t be opened. Try choosing it again.")
            }
        }
        .alert("Featherway Backup", isPresented: $showingBackupMessage) {
            Button("OK") {}
        } message: {
            Text(backupMessage)
        }
        .task { loadSightings() }
        .task(id: pickedPhoto) {
            await loadLibraryPhoto($pickedPhoto, freeRoam: false)
        }
        .task(id: pickedFreeRoamPhoto) {
            await loadLibraryPhoto($pickedFreeRoamPhoto, freeRoam: true)
        }
        .alert("Couldn’t open that photo", isPresented: $photoImportFailed) {
            Button("OK") {}
        } message: {
            Text("Try choosing the photo again.")
        }
        .fullScreenCover(item: $captureSource) { source in
            BirdCaptureView(round: source.freeRoam ? nil : round, recentCourses: recentCourses,
                            savedBirdNames: savedBirdNames, initialPhoto: source.image, freeRoam: source.freeRoam) { url in
                let details = SightingFiles.details(for: url)
                detailsByURL[url] = details
                if !source.freeRoam, let active = round {
                    let updated = active.recording(details.location)
                    if updated.lastSavedHole != active.lastSavedHole {
                        ActiveRound.store(updated)
                        round = updated
                    }
                }
                sightings.insert(url, at: 0)
                justSavedPhoto = url
                if loadFailed { loadSightings() }
            }
        }
        .sheet(isPresented: $showingBirdDiscovery, onDismiss: { featuredBird = nil }) {
            let groups = loadFailed ? [] : BirdGroup.groups(for: sightings, details: detailsByURL)
            BirdDiscoveryView(groups: groups, featuredBird: featuredBird) { id in
                selectedTab = .myBirds
                selectedBirdID = id
            }
        }
        .sheet(isPresented: $showingFeedback) {
            feedbackSheet
        }
        .sheet(item: $selectedPhoto) { photo in
            SightingDetailView(url: photo.id, initial: photo.details, savedBirdNames: savedBirdNames) { updated in
                detailsByURL[photo.id] = updated
                if let selectedBirdID,
                   !BirdGroup.groups(for: sightings, details: detailsByURL).contains(where: { $0.id == selectedBirdID }) {
                    self.selectedBirdID = nil
                }
            } onDelete: {
                sightings.removeAll { $0 == photo.id }
                detailsByURL.removeValue(forKey: photo.id)
                if let selectedBirdID,
                   !BirdGroup.groups(for: sightings, details: detailsByURL).contains(where: { $0.id == selectedBirdID }) {
                    self.selectedBirdID = nil
                }
                selectedPhoto = nil
            } onOpenLocationHistory: { course, hole in
                historySearch = ""
                historyDay = nil
                historyHole = hole
                historyCourse = course
                selectedTab = .history
                selectedPhoto = nil
            } onOpenDayHistory: { date in
                historySearch = ""
                historyCourse = nil
                historyHole = nil
                historyDay = Calendar.current.startOfDay(for: date)
                selectedTab = .history
                selectedPhoto = nil
            } onOpenBirdGallery: {
                guard let group = BirdGroup.groups(for: sightings, details: detailsByURL)
                    .first(where: { $0.photos.contains(photo.id) }) else { return }
                selectedBirdID = group.id
                selectedTab = .myBirds
                selectedPhoto = nil
            }
        }
        .sheet(isPresented: $showingSettings, onDismiss: performSettingsAction) {
            settings
        }
        .sheet(isPresented: $showingScorecard) {
            if let round {
                NavigationStack {
                    scorecardEditor(for: round)
                        .toolbar {
                            ToolbarItem(placement: .cancellationAction) {
                                Button("Cancel") { showingScorecard = false }
                            }
                        }
                }
                .tint(Palette.forest)
            }
        }
        .sheet(isPresented: $showingRound, onDismiss: { courseLookup.reset() }) {
            roundEditor
        }
    }

    @ViewBuilder
    private var homeContent: some View {
        hero

        VStack(spacing: 2) {
            Button {
                captureSource = CaptureSource()
            } label: {
                Label("Spot a Bird", systemImage: "camera")
                    .font(.system(.title2, design: .serif).weight(.semibold))
                    .foregroundStyle(Palette.ivory)
                    .padding(.vertical, 11)
                    .frame(maxWidth: .infinity, minHeight: 54)
                    .background(Palette.copper, in: .rect(cornerRadius: 17))
                    .contentShape(.rect(cornerRadius: 17))
            }
            .buttonStyle(.plain)
            .disabled(importingPhoto)
            libraryPicker
        }

        roundCard
        collection
    }

    private var homeHeader: some View {
        HStack(spacing: 8) {
            wordmark
            Spacer(minLength: 0)
            Button {
                showingSettings = true
            } label: {
                Image(systemName: "gearshape")
                    .font(.title3)
                    .foregroundStyle(Palette.forest)
                    .frame(width: 44, height: 44)
                    .background(Palette.stone.opacity(0.45), in: .circle)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Settings")
        }
        .padding(.vertical, 7)
    }

    private var roundCard: some View {
        VStack(spacing: 0) {
            Button(action: openRoundEditor) {
                HStack(spacing: 12) {
                    Image(systemName: "flag")
                        .font(.headline)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 3) {
                        if let round {
                            Text("Round in progress")
                                .font(.caption)
                                .foregroundStyle(Palette.sage)
                            Text(verbatim: round.course)
                        } else {
                            Text("Start a Round")
                        }
                    }
                    .font(.system(.title3, design: .serif).weight(.semibold))
                    Spacer(minLength: 6)
                    Image(systemName: "chevron.right")
                        .font(.footnote.weight(.semibold))
                        .accessibilityHidden(true)
                }
                .frame(minHeight: 52)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint(round == nil ? "Opens round setup" : "Opens round controls")

            if round != nil {
                Divider()
                Button {
                    showingScorecard = true
                } label: {
                    Label("Open Scorecard", systemImage: "list.bullet.rectangle")
                        .font(.subheadline.weight(.medium))
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 4)
        .background(Palette.stone.opacity(0.26), in: .rect(cornerRadius: 15))
        .overlay {
            RoundedRectangle(cornerRadius: 15)
                .strokeBorder(Palette.sage.opacity(0.30))
                .allowsHitTesting(false)
        }
    }

    private func openRoundEditor() {
        draftCourse = round?.course ?? ""
        selectedRoundCourse = nil
        selectedCourseLocation = nil
        selectedCourseTimeZone = nil
        recordRoundWeather = true
        roundNotes = ""
        roundScore = ""
        draftRoundLength = round?.scorecard.length ?? .eighteen
        draftBackNine = round?.scorecard.isBackNine ?? false
        draftTeeID = nil
        showingRound = true
    }

    private var settings: some View {
        NavigationStack {
            Form {
                Section("Collection Backup") {
                    Button("Export Backup", systemImage: "square.and.arrow.up") { closeSettings(for: .export) }
                        .disabled((sightings.isEmpty && completedRounds.isEmpty) || loadFailed || journalLoadFailed)
                    Button("Restore Backup", systemImage: "square.and.arrow.down") { closeSettings(for: .restore) }
                }
                Section {
                    Button("What’s New in 2.0", systemImage: "sparkles") { replayingWhatsNew = true }
                    Button("Beta Feedback", systemImage: "bubble.left") { closeSettings(for: .feedback) }
                    NavigationLink("Photo Credits") {
                        HomePhotoCredits()
                    }
                } header: {
                    Text("About Featherway")
                } footer: {
                    Text(verbatim: versionLine)
                }
                Section("Legal") {
                    NavigationLink("Privacy Policy") {
                        LegalPage(title: "Privacy Policy", filename: "index")
                    }
                    NavigationLink("Terms of Use") {
                        LegalPage(title: "Terms of Use", filename: "terms")
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(Palette.ivory)
            .sheet(isPresented: $replayingWhatsNew) {
                WhatsNewView(returningUser: true)
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") { showingSettings = false }
                }
            }
        }
        .tint(Palette.forest)
    }

    private func closeSettings(for action: SettingsAction) {
        settingsAction = action
        showingSettings = false
    }

    private func performSettingsAction() {
        let action = settingsAction
        settingsAction = nil
        switch action {
        case .export: exportBackup()
        case .restore: importingBackup = true
        case .feedback:
            feedback = ""
            showingFeedback = true
        case nil: break
        }
    }

    private var libraryPicker: some View { libraryPicker(selection: $pickedPhoto) }

    private func libraryPicker(selection: Binding<PhotosPickerItem?>) -> some View {
        PhotosPicker(selection: selection, matching: .images, preferredItemEncoding: .compatible) {
            Label(selection.wrappedValue == nil ? "Import photo" : "Opening photo…", systemImage: "photo")
                .font(.subheadline.weight(.medium))
                .frame(maxWidth: .infinity, minHeight: 44)
        }
        .disabled(importingPhoto)
    }

    private var firstSightingActions: some View {
        VStack(spacing: 4) {
            Button("Spot a Bird", systemImage: "camera") { captureSource = CaptureSource() }
                .buttonStyle(.borderedProminent)
                .disabled(importingPhoto)
            libraryPicker
                .buttonStyle(.borderless)
        }
    }

    private func saveConfirmation(_ url: URL) -> some View {
        HStack {
            Label("Sighting saved", systemImage: "checkmark.circle.fill")
                .font(.subheadline.weight(.semibold))
                .accessibilityAddTraits(.updatesFrequently)
            Spacer()
            Button("View") {
                justSavedPhoto = nil
                openPhoto(url)
            }
            .frame(minHeight: 44)
            .accessibilityLabel("View saved sighting")
            Button {
                justSavedPhoto = nil
            } label: {
                Image(systemName: "xmark")
                    .frame(width: 44, height: 44)
            }
            .accessibilityLabel("Dismiss save confirmation")
        }
        .padding(.leading, 15)
        .foregroundStyle(Palette.forest)
        .background(Palette.stone)
        .task(id: url) {
            do {
                try await Task.sleep(for: .seconds(10))
                if justSavedPhoto == url { justSavedPhoto = nil }
            } catch {}
        }
    }

    private var versionLine: String {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "Unknown"
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "Unknown"
        return "Featherway \(version) (build \(build))"
    }

    private var feedbackSheet: some View {
        let message = feedback.trimmingCharacters(in: .whitespacesAndNewlines)
        return NavigationStack {
            Form {
                Section("What happened?") {
                    TextField("Tell us what you tried and what happened", text: $feedback, axis: .vertical)
                        .lineLimit(4...8)
                }
                Section {
                    Text(verbatim: versionLine)
                        .foregroundStyle(Palette.sage)
                    ShareLink(item: "\(versionLine)\n\n\(message)") {
                        Label("Share Feedback", systemImage: "square.and.arrow.up")
                    }
                    .disabled(message.isEmpty)
                }
            }
            .scrollContentBackground(.hidden)
            .background(Palette.ivory)
            .navigationTitle("Beta Feedback")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") { showingFeedback = false }
                }
            }
        }
        .tint(Palette.forest)
    }

    private var roundEditor: some View {
        NavigationStack {
            if let round {
                currentRound(round)
            } else {
                roundSetup
            }
        }
        .tint(Palette.forest)
    }

    private var roundCourseName: String { selectedRoundCourse ?? draftCourse }

    private var availableCourseScorecard: CourseScorecard? {
        CourseScorecard.matching(roundCourseName)
    }

    private var roundSetup: some View {
        Form {
            roundCourseSection
            if let card = availableCourseScorecard {
                Section {
                    Picker("Tees", selection: $draftTeeID) {
                        Text("Manual scoring").tag(nil as String?)
                        ForEach(card.tees) { tee in
                            Text(verbatim: tee.name).tag(Optional(tee.id))
                        }
                    }
                } footer: {
                    Text("Select a tee to show par and yardage on the scorecard.")
                }
            }
            if selectedCourseLocation != nil {
                Section {
                    Toggle("Save starting weather", isOn: $recordRoundWeather)
                } footer: {
                    Text("Uses the selected course’s location for nearby U.S. weather and estimated daylight times.")
                }
            }
            Section("Round length") {
                if availableCourseScorecard?.pars.count == 9 {
                    Text("9 holes")
                } else {
                    Picker("Round length", selection: $draftRoundLength) {
                        Text("9 holes").tag(RoundLength.nine)
                        Text("18 holes").tag(RoundLength.eighteen)
                    }
                    .pickerStyle(.segmented)

                    if draftRoundLength == .nine {
                        Picker("Holes played", selection: $draftBackNine) {
                            Text("Front nine").tag(false)
                            Text("Back nine").tag(true)
                        }
                        .pickerStyle(.segmented)
                    }
                }
            }
        }
        .onChange(of: availableCourseScorecard?.courseName) {
            draftTeeID = nil
        }
        .scrollContentBackground(.hidden)
        .scrollDismissesKeyboard(.interactively)
        .background(Palette.ivory)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            roundActionBar("Start Round", disabled: ActiveRound(course: roundCourseName) == nil) {
                saveRoundCourse(roundCourseName)
            }
        }
        .navigationTitle("Start a Round")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Cancel") { showingRound = false }
            }
        }
    }

    private func currentRound(_ active: ActiveRound) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 10) {
                    Text(verbatim: active.course)
                        .font(.system(.title, design: .serif).weight(.semibold))
                        .accessibilityAddTraits(.isHeader)
                    Text(active.scorecard.roundLabel)
                        .font(.subheadline)
                        .foregroundStyle(Palette.sage)
                    Divider()
                    RoundScoreSummary(scorecard: active.scorecard)
                    if active.weather != nil || active.daylight != nil {
                        Divider()
                    }
                    if let weather = active.weather {
                        RoundWeatherDetails(weather: weather)
                    } else if weatherTask != nil {
                        ProgressView("Checking starting weather…")
                    } else if weatherUnavailable {
                        Text("Starting weather unavailable")
                            .font(.footnote)
                            .foregroundStyle(Palette.sage)
                    }
                    if let daylight = active.daylight {
                        RoundDaylightDetails(daylight: daylight)
                    }
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Palette.stone.opacity(0.42), in: .rect(cornerRadius: 14))

                NavigationLink {
                    scorecardEditor(for: active)
                } label: {
                    Label("Open Scorecard", systemImage: "list.bullet.rectangle")
                        .font(.system(.title3, design: .serif).weight(.semibold))
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(.borderedProminent)
                .buttonBorderShape(.roundedRectangle(radius: 14))

                NavigationLink {
                    Form {
                        Section("Golf course") {
                            TextField("Course name", text: $draftCourse)
                                .textInputAutocapitalization(.words)
                            RecentCourseChoices(courses: recentCourses, selection: $draftCourse)
                        }
                    }
                    .scrollContentBackground(.hidden)
                    .background(Palette.ivory)
                    .navigationTitle("Change Course")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button("Save") { saveRoundCourse(draftCourse) }
                                .disabled(ActiveRound(course: draftCourse) == nil)
                        }
                    }
                } label: {
                    Label("Change Course", systemImage: "flag")
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                        .contentShape(Rectangle())
                }

                Divider()

                NavigationLink {
                    finishRound(active)
                } label: {
                    Label("End Round", systemImage: "flag.checkered")
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                        .contentShape(Rectangle())
                }
                .foregroundStyle(Palette.copper)

                Button(role: .destructive) {
                    confirmingRoundDiscard = true
                } label: {
                    Label("Discard Round", systemImage: "trash")
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                        .contentShape(Rectangle())
                }
            }
            .padding(16)
        }
        .background(Palette.ivory)
        .navigationTitle("Current Round")
        .navigationBarTitleDisplayMode(.inline)
        .alert("Discard this round?", isPresented: $confirmingRoundDiscard) {
            Button("Keep Round", role: .cancel) {}
            Button("Discard Round", role: .destructive) {
                guard round?.id == active.id else { return }
                setRound(nil)
            }
        } message: {
            Text("The round and its scorecard will be discarded. Any bird sightings you saved will stay in your collection.")
        }
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Done") { showingRound = false }
            }
        }
    }

    private func roundActionBar(_ title: String, disabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(.title3, design: .serif).weight(.semibold))
                .frame(maxWidth: .infinity, minHeight: 48)
        }
        .buttonStyle(.borderedProminent)
        .buttonBorderShape(.roundedRectangle(radius: 14))
        .disabled(disabled)
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .background(Palette.ivory.ignoresSafeArea(edges: .bottom))
    }

    private var roundCourseSection: some View {
        Section("Golf course") {
            if let selectedRoundCourse {
                HStack {
                    Label(selectedRoundCourse, systemImage: "flag")
                        .font(.system(.headline, design: .serif))
                    Spacer()
                    Button("Change") {
                        draftCourse = selectedRoundCourse
                        self.selectedRoundCourse = nil
                        selectedCourseLocation = nil
                        selectedCourseTimeZone = nil
                        roundCourseFieldFocused = true
                    }
                    .buttonStyle(.borderless)
                }
            } else {
                HStack(spacing: 8) {
                    TextField("Course name or name and city", text: Binding(
                        get: { draftCourse },
                        set: { value in
                            guard draftCourse != value else { return }
                            courseLookup.reset()
                            draftCourse = value
                        }
                    ))
                        .textInputAutocapitalization(.words)
                        .submitLabel(.search)
                        .focused($roundCourseFieldFocused)
                        .onSubmit(searchRoundCourse)
                    Button(action: searchRoundCourse) {
                        Image(systemName: "magnifyingglass")
                            .frame(minWidth: 44, minHeight: 44)
                    }
                    .buttonStyle(.borderless)
                    .disabled(courseLookup.isSearching || draftCourse.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    .accessibilityLabel("Search by course name")
                }
                Button("Find Nearby", systemImage: "location") {
                    roundCourseFieldFocused = false
                    courseLookup.findNearbyCourses()
                }
                .disabled(courseLookup.isSearching)

                let typedCourse = draftCourse.trimmingCharacters(in: .whitespacesAndNewlines)
                if !typedCourse.isEmpty {
                    Button {
                        chooseRoundCourse(typedCourse)
                    } label: {
                        Label("Use entered course", systemImage: "checkmark")
                    }
                }
                if courseLookup.courses.isEmpty {
                    ForEach(CourseScorecard.layouts(at: typedCourse)) { card in
                        Button(card.courseName) { chooseRoundCourse(card.courseName) }
                    }
                }
                if courseLookup.isSearching {
                    ProgressView("Finding courses…")
                }
                if let message = courseLookup.message {
                    Text(message).font(.footnote).foregroundStyle(Palette.sage)
                }
                if !courseLookup.courses.isEmpty {
                    ForEach(courseLookup.courses) { course in
                        let layouts = CourseScorecard.layouts(at: course.name)
                        if layouts.isEmpty {
                            Button {
                                chooseRoundCourse(course.name, location: course.location, timeZone: course.timeZone)
                            } label: {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(verbatim: course.name)
                                    if !course.area.isEmpty {
                                        Text(verbatim: course.area)
                                            .font(.footnote)
                                            .foregroundStyle(Palette.sage)
                                    }
                                }
                            }
                        } else {
                            ForEach(layouts) { card in
                                Button(card.courseName) {
                                    chooseRoundCourse(card.courseName, location: course.location, timeZone: course.timeZone)
                                }
                            }
                        }
                    }
                } else if !courseLookup.isSearching {
                    ForEach(favoriteCourses, id: \.courseKey) { course in
                        Button {
                            chooseRoundCourse(course.course)
                        } label: {
                            Label(course.course, systemImage: "star.fill")
                        }
                    }
                    let recent = recentCourses.filter {
                        !favoriteCourseKeys.contains(SightingLocation.courseKey(for: $0))
                    }
                    ForEach(recent, id: \.self) { course in
                        Button {
                            chooseRoundCourse(course)
                        } label: {
                            Label(course, systemImage: "clock")
                        }
                    }
                }
            }
        }
    }

    private func searchRoundCourse() {
        guard !draftCourse.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        roundCourseFieldFocused = false
        courseLookup.findCourses(named: draftCourse)
    }

    private func chooseRoundCourse(_ course: String, location: CLLocation? = nil, timeZone: TimeZone? = nil) {
        roundCourseFieldFocused = false
        selectedRoundCourse = course
        selectedCourseLocation = location
        selectedCourseTimeZone = timeZone
        draftCourse = course
        courseLookup.reset()
    }

    private func saveRoundCourse(_ course: String) {
        guard let updated = ActiveRound(course: course) else { return }
        let sameCourse = updated.courseKey == round?.courseKey
        let scorecard: RoundScorecard
        if let previous = round?.scorecard {
            let teeID = CourseScorecard.matching(updated.course)?.tees.first { $0.id == previous.teeID }?.id
            scorecard = RoundScorecard(length: previous.length, isBackNine: previous.isBackNine,
                                       scores: previous.scores, teeID: teeID)
        } else {
            let teeID = availableCourseScorecard?.tees.first { $0.id == draftTeeID }?.id
            let nineOnly = availableCourseScorecard?.pars.count == 9
            scorecard = RoundScorecard(length: nineOnly ? .nine : draftRoundLength,
                                       isBackNine: !nineOnly && draftBackNine, teeID: teeID)
        }
        let isNew = round == nil
        guard var saved = ActiveRound(course: updated.course, lastSavedHole: sameCourse ? round?.lastSavedHole : nil,
                                      id: round?.id ?? updated.id, startedAt: round?.startedAt ?? updated.startedAt,
                                      scorecard: scorecard, weather: sameCourse ? round?.weather : nil,
                                      daylight: sameCourse ? round?.daylight : nil) else { return }
        let weatherLocation = isNew && recordRoundWeather ? selectedCourseLocation : nil
        if let weatherLocation, let selectedCourseTimeZone {
            saved.daylight = RoundDaylight.estimate(for: saved.startedAt, at: weatherLocation, timeZone: selectedCourseTimeZone)
        }
        setRound(saved)
        if let weatherLocation {
            fetchRoundWeather(for: saved, at: weatherLocation)
        }
    }

    private func scorecardEditor(for active: ActiveRound) -> some View {
        RoundScorecardEditor(scorecard: active.scorecard) { scorecard in
            guard var current = round, current.id == active.id else { return }
            current.scorecard = scorecard
            ActiveRound.store(current)
            round = current
        }
    }

    private func fetchRoundWeather(for active: ActiveRound, at location: CLLocation) {
        weatherTask = Task {
            let snapshot = try? await RoundWeatherService.snapshot(at: location)
            guard !Task.isCancelled, var current = round,
                  current.id == active.id, current.courseKey == active.courseKey else { return }
            weatherTask = nil
            weatherUnavailable = snapshot?.weather == nil
            if current.daylight == nil, let timeZone = snapshot?.timeZone {
                current.daylight = RoundDaylight.estimate(for: current.startedAt, at: location, timeZone: timeZone)
            }
            current.weather = snapshot?.weather
            ActiveRound.store(current)
            round = current
        }
    }

    private func setRound(_ updated: ActiveRound?) {
        if updated?.id != round?.id || updated?.courseKey != round?.courseKey {
            weatherTask?.cancel()
            weatherTask = nil
            weatherUnavailable = false
        }
        ActiveRound.store(updated)
        round = updated
        showingRound = false
    }

    private func finishRound(_ active: ActiveRound) -> some View {
        let linkedSightings = sightings.filter { detailsByURL[$0]?.roundID == active.id }.count
        let invalidTotal = active.scorecard.total == nil && !roundScore.isEmpty && (Int(roundScore) ?? 0) < 1
        return Form {
            Section {
                VStack(alignment: .leading, spacing: 4) {
                    Text(verbatim: active.course)
                        .font(.system(.title2, design: .serif).weight(.semibold))
                        .accessibilityAddTraits(.isHeader)
                    Text(active.scorecard.roundLabel)
                        .font(.subheadline)
                        .foregroundStyle(Palette.sage)
                }
                if loadFailed {
                    Text("Sightings unavailable").foregroundStyle(.secondary)
                } else {
                    LabeledContent("Bird sightings", value: linkedSightings.formatted())
                }
                RoundScoreSummary(scorecard: active.scorecard)
            }

            if active.scorecard.total == nil {
                Section("Optional score") {
                    TextField("Enter total score", text: $roundScore)
                        .keyboardType(.numberPad)
                }
            }

            Section("Round notes") {
                TextField("Add a note (optional)", text: $roundNotes, axis: .vertical)
                    .lineLimit(3...6)
            }
        }
        .scrollContentBackground(.hidden)
        .scrollDismissesKeyboard(.interactively)
        .background(Palette.ivory)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            roundActionBar("Save Round", disabled: invalidTotal) {
                guard let current = round, current.id == active.id else { return }
                let entry = CompletedRound(current, notes: roundNotes, totalScore: Int(roundScore))
                do {
                    try SightingFiles.local.saveRound(entry)
                    loadRounds()
                    setRound(nil)
                } catch {
                    roundSaveFailed = true
                }
            }
        }
        .navigationTitle("Finish Round")
        .navigationBarTitleDisplayMode(.inline)
        .alert("Couldn’t save the round", isPresented: $roundSaveFailed) {
            Button("OK") {}
        } message: {
            Text("Your round is still active. Try saving again.")
        }
    }

    private var roundJournal: some View {
        let photosByRound = Dictionary(grouping: sightings) { detailsByURL[$0]?.roundID }
        return NavigationStack {
            List {
                Section("Completed rounds") {
                    if journalLoadFailed {
                        Button("Couldn’t load rounds. Try again") { loadRounds() }
                    } else if unreadableRoundCount > 0 {
                        Button("Some rounds couldn’t be read. Try again") { loadRounds() }
                    } else if completedRounds.isEmpty {
                        Text("Finish a round to see it here.")
                            .foregroundStyle(.secondary)
                    }
                    ForEach(completedRounds.prefix(3)) { entry in
                        roundLink(entry, photos: photosByRound[entry.id] ?? [])
                    }
                }

                Section {
                    NavigationLink {
                        freeRoamJournal
                    } label: {
                        Label("Free Roam", systemImage: "binoculars")
                    }
                    NavigationLink {
                        passportIndex
                    } label: {
                        Label("Course Passport", systemImage: "map")
                    }
                    if !journalLoadFailed && !completedRounds.isEmpty {
                        NavigationLink {
                            roundStats
                        } label: {
                            Label("Personal Stats", systemImage: "chart.bar")
                        }
                    }
                }
                if completedRounds.count > 3 {
                    Section("Earlier rounds") {
                        ForEach(completedRounds.dropFirst(3)) { entry in
                            roundLink(entry, photos: photosByRound[entry.id] ?? [])
                        }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(Palette.ivory)
            .navigationTitle("Round Journal")
        }
        .tint(Palette.forest)
    }

    private var freeRoamJournal: some View {
        let photos = sightings.filter { details(for: $0).isFreeRoam }
        let days = SightingDay.groups(for: photos, calendar: .current, observedAt: sightingDate)
        return List {
            Section {
                Button("Spot a Bird", systemImage: "camera") {
                    captureSource = CaptureSource(freeRoam: true)
                }
                .disabled(importingPhoto)
                libraryPicker(selection: $pickedFreeRoamPhoto)
                    .buttonStyle(.borderless)
            } footer: {
                Text("Save sightings away from the course, even during an active round.")
            }

            if loadFailed {
                Button("Couldn’t load sightings. Try again") { loadSightings() }
            } else if photos.isEmpty {
                Text("No Free Roam sightings yet.")
                    .foregroundStyle(.secondary)
            }

            ForEach(days) { day in
                Section(day.id?.formatted(date: .long, time: .omitted) ?? "Date unavailable") {
                    journalSightings(day.photos)
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(Palette.ivory)
        .navigationTitle("Free Roam")
    }

    private var passportIndex: some View {
        let courses = passportCourses
        let favorites = favoriteCourseKeys
        let ordered = courses.filter { favorites.contains($0.courseKey) }
            + courses.filter { !favorites.contains($0.courseKey) }
        let roundsByCourse = Dictionary(grouping: completedRounds) {
            SightingLocation.courseKey(for: $0.course)
        }
        let photosByCourse = Dictionary(grouping: sightings) { detailsByURL[$0]?.location?.courseKey }
        let photosByRound = Dictionary(grouping: sightings) { detailsByURL[$0]?.roundID }

        return List {
            if courses.isEmpty {
                ContentUnavailableView("No courses yet", systemImage: "map",
                                       description: Text("Finish a round or add a course to a sighting."))
            }
            ForEach(ordered, id: \.courseKey) { course in
                let rounds = roundsByCourse[course.courseKey] ?? []
                let photos = photosByCourse[course.courseKey] ?? []
                NavigationLink {
                    coursePassport(course.course, rounds: rounds, photos: photos, photosByRound: photosByRound)
                } label: {
                    LabeledContent {
                        if rounds.isEmpty {
                            Text(photos.count == 1 ? "1 sighting" : "\(photos.count) sightings")
                        } else {
                            Text(rounds.count == 1 ? "1 round" : "\(rounds.count) rounds")
                        }
                    } label: {
                        if favorites.contains(course.courseKey) {
                            Label(course.course, systemImage: "star.fill")
                        } else {
                            Text(verbatim: course.course)
                        }
                    }
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(Palette.ivory)
        .navigationTitle("Course Passport")
    }

    private var roundStats: some View {
        let completedIDs = Set(completedRounds.map(\.id))
        let playedCourses = Set(completedRounds.map { SightingLocation.courseKey(for: $0.course) })
        let scoredRounds = completedRounds.filter { $0.totalScore != nil }.count
        let linkedPhotos = sightings.filter { photo in
            guard let roundID = detailsByURL[photo]?.roundID else { return false }
            return completedIDs.contains(roundID)
        }
        let namedBirds = BirdGroup.groups(for: linkedPhotos, details: detailsByURL)
            .filter { !$0.id.isEmpty }.count

        return List {
            Section("Golf") {
                LabeledContent("Completed rounds", value: completedRounds.count.formatted())
                LabeledContent("Courses played", value: playedCourses.count.formatted())
                LabeledContent("Rounds with scores", value: scoredRounds.formatted())
            }
            Section {
                if loadFailed {
                    Button("Couldn’t load sightings. Try again") { loadSightings() }
                } else {
                    LabeledContent("Sightings", value: linkedPhotos.count.formatted())
                    LabeledContent("Named birds", value: namedBirds.formatted())
                }
            } header: {
                Text("Birds during completed rounds")
            } footer: {
                Text("These totals use sightings linked to a completed round.")
            }
        }
        .scrollContentBackground(.hidden)
        .background(Palette.ivory)
        .navigationTitle("Personal Stats")
    }

    private var passportCourses: [SightingLocation] {
        var seen = Set<String>()
        let roundCourses = completedRounds.compactMap { SightingLocation(course: $0.course, hole: nil) }
        return (roundCourses + savedCourses)
            .filter { !$0.courseKey.isEmpty && seen.insert($0.courseKey).inserted }
            .sorted { $0.course.localizedStandardCompare($1.course) == .orderedAscending }
    }

    private var favoriteCourseKeys: Set<String> {
        Set(storedFavoriteCourseKeys.split(separator: "\n").map(String.init))
    }

    private var favoriteCourses: [SightingLocation] {
        let keys = favoriteCourseKeys
        return passportCourses.filter { keys.contains($0.courseKey) }
    }

    private func coursePassport(_ course: String, rounds: [CompletedRound], photos: [URL],
                                photosByRound: [UUID?: [URL]]) -> some View {
        let photosByHole = Dictionary(grouping: photos) { detailsByURL[$0]?.location?.hole }
        let holes = photosByHole.keys.compactMap { $0 }.sorted()
        let namedCount = BirdGroup.groups(for: photos, details: detailsByURL).filter { !$0.id.isEmpty }.count
        let courseKey = SightingLocation.courseKey(for: course)
        let isFavorite = favoriteCourseKeys.contains(courseKey)
        return List {
            Section {
                LabeledContent("Rounds", value: rounds.count.formatted())
                LabeledContent("Sightings", value: photos.count.formatted())
                LabeledContent("Named birds", value: namedCount.formatted())
                if let best = rounds.filter({ $0.scorecard?.length == .eighteen }).compactMap(\.totalScore).min() {
                    LabeledContent("Best score (18 holes)", value: best.formatted())
                }
                if let best = rounds.filter({ $0.scorecard?.length == .nine && $0.scorecard?.isBackNine == false }).compactMap(\.totalScore).min() {
                    LabeledContent("Best score (front nine)", value: best.formatted())
                }
                if let best = rounds.filter({ $0.scorecard?.isBackNine == true }).compactMap(\.totalScore).min() {
                    LabeledContent("Best score (back nine)", value: best.formatted())
                }
                if let best = rounds.filter({ $0.scorecard == nil }).compactMap(\.totalScore).min() {
                    LabeledContent("Best score (length unknown)", value: best.formatted())
                }
            }
            Section {
                NavigationLink {
                    courseWildlifeGuide(course)
                } label: {
                    Label("Wildlife Guide", systemImage: "binoculars")
                }
                Button {
                    var keys = favoriteCourseKeys
                    if isFavorite {
                        keys.remove(courseKey)
                    } else {
                        keys.insert(courseKey)
                    }
                    storedFavoriteCourseKeys = keys.sorted().joined(separator: "\n")
                } label: {
                    Label(isFavorite ? "Remove from Favorites" : "Add to Favorites",
                          systemImage: isFavorite ? "star.fill" : "star")
                }
            }
            if !rounds.isEmpty {
                Section("Past rounds") {
                    ForEach(rounds) { entry in
                        roundLink(entry, photos: photosByRound[entry.id] ?? [])
                    }
                }
            }
            ForEach(holes, id: \.self) { hole in
                Section("Hole \(hole)") {
                    journalSightings(photosByHole[hole] ?? [])
                }
            }
            if let unassigned = photosByHole[nil] {
                Section("Sightings without a hole") {
                    journalSightings(unassigned)
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(Palette.ivory)
        .navigationTitle(course)
    }

    private func courseWildlifeGuide(_ course: String) -> some View {
        let birds = BirdGroup.namedGroups(at: course, sightings: sightings, details: detailsByURL)
        return List {
            Section {
                if loadFailed {
                    Button("Couldn’t load sightings. Try again") { loadSightings() }
                }
                if birds.isEmpty && !loadFailed {
                    Text("No named birds saved at this course yet.")
                        .foregroundStyle(.secondary)
                }
                ForEach(birds) { bird in
                    NavigationLink {
                        courseBirdSightings(bird, at: course)
                    } label: {
                        HStack(spacing: 12) {
                            thumbnail(bird.cover).frame(width: 60)
                            VStack(alignment: .leading, spacing: 4) {
                                Text(verbatim: bird.name)
                                    .font(.headline)
                                Text(bird.photos.count == 1 ? "1 sighting" : "\(bird.photos.count) sightings")
                                    .font(.subheadline)
                                    .foregroundStyle(Palette.sage)
                            }
                        }
                    }
                }
            } header: {
                Text(verbatim: course)
            } footer: {
                Text("Based on named sightings you’ve saved at this course.")
            }
            #if DEBUG
            if let card = CourseScorecard.matching(course) {
                CommunitySightings(course: card.courseName) {
                    birds.flatMap { bird in
                        bird.photos.compactMap { photo in
                            CommunityObservation.make(course: card.courseName, bird: bird.name, date: sightingDate(photo))
                        }
                    }
                }
                .id(card.id)
            }
            #endif
        }
        .scrollContentBackground(.hidden)
        .background(Palette.ivory)
        .navigationTitle("Wildlife Guide")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func courseBirdSightings(_ bird: BirdGroup, at course: String) -> some View {
        let photos = BirdGroup.namedGroups(at: course, sightings: sightings, details: detailsByURL)
            .first { $0.id == bird.id }?.photos ?? []
        let days = SightingDay.groups(for: photos, observedAt: sightingDate)

        return List {
            if days.isEmpty {
                Text("No sightings of this bird at this course.")
                    .foregroundStyle(.secondary)
            }
            ForEach(days) { day in
                Section(day.id?.formatted(date: .long, time: .omitted) ?? "Date unavailable") {
                    ForEach(day.photos, id: \.self) { photo in
                        Button {
                            openPhoto(photo)
                        } label: {
                            HStack(spacing: 12) {
                                thumbnail(photo).frame(width: 60)
                                VStack(alignment: .leading, spacing: 4) {
                                    if let hole = detailsByURL[photo]?.location?.hole {
                                        Text("Hole \(hole)")
                                    } else {
                                        Text("View sighting")
                                    }
                                    if let date = sightingDate(photo) {
                                        Text(date.formatted(date: .omitted, time: .shortened))
                                            .font(.subheadline)
                                            .foregroundStyle(Palette.sage)
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(Palette.ivory)
        .navigationTitle(bird.name)
        .navigationBarTitleDisplayMode(.inline)
    }

    private func journalSightings(_ photos: [URL]) -> some View {
        ForEach(photos, id: \.self) { photo in
            Button {
                openPhoto(photo)
            } label: {
                HStack {
                    thumbnail(photo).frame(width: 60)
                        .accessibilityHidden(true)
                    Text(verbatim: details(for: photo).name ?? "Unnamed sighting")
                }
            }
        }
    }

    private func roundLink(_ entry: CompletedRound, photos: [URL]) -> some View {
        NavigationLink {
            roundDetails(entry)
        } label: {
            HStack(spacing: 12) {
                if let cover = photos.first {
                    thumbnail(cover).frame(width: 58)
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text(verbatim: entry.course)
                        .font(.system(.headline, design: .serif))
                    Text(entry.startedAt.formatted(date: .abbreviated, time: .omitted))
                    if !loadFailed {
                        Text(photos.count == 1 ? "1 bird sighting" : "\(photos.count) bird sightings")
                    }
                    if let score = entry.totalScore {
                        Text("Score \(score)")
                    }
                }
                .font(.subheadline)
                .foregroundStyle(Palette.forest)
            }
            .padding(.vertical, 3)
        }
    }

    private func roundDetails(_ entry: CompletedRound) -> some View {
        let photos = sightings.filter { detailsByURL[$0]?.roundID == entry.id }
        return List {
            Section {
                VStack(alignment: .leading, spacing: 4) {
                    Text(verbatim: entry.course)
                        .font(.system(.title2, design: .serif).weight(.semibold))
                        .accessibilityAddTraits(.isHeader)
                    Text(entry.startedAt.formatted(date: .long, time: .omitted))
                        .font(.subheadline)
                        .foregroundStyle(Palette.sage)
                }
                if let score = entry.totalScore {
                    LabeledContent("Total score", value: score.formatted())
                }
                if !loadFailed {
                    LabeledContent("Bird sightings", value: photos.count.formatted())
                }
                Button {
                    preparingRoundRecap = true
                    Task { await prepareRoundRecap(entry, photos: photos) }
                } label: {
                    Label(preparingRoundRecap ? "Preparing Recap…" : "Share Round Recap",
                          systemImage: "square.and.arrow.up")
                }
                .disabled(preparingRoundRecap)
            }
            if let weather = entry.weather {
                Section("Starting Weather") {
                    RoundWeatherDetails(weather: weather)
                }
            }
            if let daylight = entry.daylight {
                Section("Daylight") {
                    RoundDaylightDetails(daylight: daylight)
                }
            }
            Section("Sightings") {
                if loadFailed {
                    Button("Couldn’t load sightings. Try again") { loadSightings() }
                } else if photos.isEmpty {
                    Text("No sightings saved during this round.")
                        .foregroundStyle(.secondary)
                }
                journalSightings(photos)
            }
            if let scorecard = entry.scorecard, scorecard.tee != nil || !scorecard.scores.isEmpty {
                Section {
                    if let tee = scorecard.tee {
                        LabeledContent("Tees", value: tee.name)
                    }
                    ForEach(scorecard.scores.keys.sorted(), id: \.self) { hole in
                        if let strokes = scorecard.scores[hole] {
                            LabeledContent {
                                Text(strokes.formatted())
                            } label: {
                                ScorecardHoleLabel(hole: hole, scorecard: scorecard)
                            }
                        }
                    }
                } header: {
                    Text("Scorecard")
                } footer: {
                    Text(scorecard.roundLabel)
                    if let courseScorecard = scorecard.courseScorecard {
                        ScorecardDataCredit(card: courseScorecard)
                    }
                }
            }
            if let notes = entry.notes {
                Section("Round notes") {
                    Text(verbatim: notes)
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(Palette.ivory)
        .navigationTitle("Round Details")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $roundRecap) { card in
            NavigationStack {
                ScrollView {
                    VStack(spacing: 16) {
                        Image(uiImage: card.image)
                            .resizable()
                            .scaledToFit()
                            .accessibilityLabel("Featherway round recap card")
                        ShareLink(item: card, preview: SharePreview("Featherway round recap", image: Image(uiImage: card.image))) {
                            Label("Share Card", systemImage: "square.and.arrow.up")
                        }
                        .buttonStyle(.borderedProminent)
                    }
                    .padding()
                    .frame(maxWidth: 520)
                    .frame(maxWidth: .infinity)
                }
                .background(Palette.ivory)
                .navigationTitle("Round Recap")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Done") { roundRecap = nil }
                    }
                }
            }
            .tint(Palette.forest)
        }
        .alert("Couldn’t prepare the round recap", isPresented: $roundRecapFailed) {
            Button("OK") {}
        }
    }

    @MainActor
    private func prepareRoundRecap(_ entry: CompletedRound, photos: [URL]) async {
        defer { preparingRoundRecap = false }

        let coverURL = photos.max { lhs, rhs in
            (sightingDate(lhs) ?? .distantPast) < (sightingDate(rhs) ?? .distantPast)
        }
        let coverName = coverURL.flatMap { details(for: $0).name }
        let cover: UIImage?
        if let coverURL {
            cover = await SightingPhoto.load(coverURL, maximumSize: 1200)
        } else {
            cover = nil
        }
        let count = photos.count
        let renderer = ImageRenderer(content:
            VStack(alignment: .leading, spacing: 12) {
                Label("Featherway Round Recap", systemImage: "bird")
                    .font(.system(.headline, design: .serif))
                    .foregroundStyle(Palette.copper)
                Text(verbatim: entry.course)
                    .font(.system(size: 32, weight: .semibold, design: .serif))
                Text(entry.startedAt.formatted(date: .long, time: .omitted))
                if let cover {
                    Image(uiImage: cover)
                        .resizable()
                        .scaledToFit()
                        .frame(maxWidth: .infinity, maxHeight: 380)
                        .clipShape(.rect(cornerRadius: 12))
                    if let coverName {
                        Text(verbatim: coverName)
                            .font(.system(.headline, design: .serif))
                    }
                }
                Text(count == 1 ? "1 bird sighting" : "\(count) bird sightings")
                if let score = entry.totalScore {
                    Text("Total score: \(score)")
                }
            }
            .foregroundStyle(Palette.forest)
            .padding(24)
            .frame(width: 480, alignment: .leading)
            .background(Palette.ivory)
            .environment(\.colorScheme, .light)
            .environment(\.dynamicTypeSize, .large)
        )
        renderer.scale = 2
        guard let image = renderer.uiImage, let jpeg = image.jpegData(compressionQuality: 0.9) else {
            roundRecapFailed = true
            return
        }
        roundRecap = FeatherwayShareCard(image: image, jpeg: jpeg, filename: "Featherway Round Recap")
    }

    private func myBirds(_ groups: [BirdGroup]) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("My Birds")
                .font(.system(.largeTitle, design: .serif))
                .accessibilityAddTraits(.isHeader)
            Button {
                showingBirdDiscovery = true
            } label: {
                HStack {
                    Label("Discover Birds", systemImage: "binoculars")
                        .font(.system(.headline, design: .serif))
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.footnote.weight(.semibold))
                        .accessibilityHidden(true)
                }
                .padding(.horizontal, 12)
                .frame(minHeight: 48)
                .contentShape(Rectangle())
                .background(Palette.stone.opacity(0.48), in: .rect(cornerRadius: 12))
            }
            .buttonStyle(.plain)
            if loadFailed {
                Button("Couldn’t load sightings. Try again") { loadSightings() }
            } else if sightings.isEmpty {
                ContentUnavailableView {
                    Label("No saved sightings yet", systemImage: "bird")
                } description: {
                    Text("Save a bird photo to start your collection.")
                } actions: {
                    firstSightingActions
                }
            } else {
                let count = groups.filter { !$0.id.isEmpty }.count
                Text(count == 1 ? "1 named bird in your life list" : "\(count) named birds in your life list")
                    .font(.subheadline)
                    .foregroundStyle(Palette.sage)
                HStack {
                    Image(systemName: "magnifyingglass")
                        .accessibilityHidden(true)
                    TextField("Bird name or golf course", text: $searchText)
                        .accessibilityLabel("Search by bird name or golf course")
                        .autocorrectionDisabled()
                        .submitLabel(.search)
                    if !searchText.isEmpty {
                        Button { searchText = "" } label: {
                            Image(systemName: "xmark.circle.fill")
                                .frame(width: 44, height: 44)
                        }
                        .accessibilityLabel("Clear search")
                    }
                }
                .padding(.horizontal, 12)
                .frame(minHeight: 46)
                .background(Palette.stone.opacity(0.48), in: .rect(cornerRadius: 12))

                Menu {
                    Picker("Sort My Birds", selection: $birdSort) {
                        ForEach(BirdSort.allCases, id: \.self) { sort in
                            Text(sort.rawValue).tag(sort)
                        }
                    }
                    .pickerStyle(.inline)
                } label: {
                    Label(birdSort.rawValue, systemImage: "arrow.up.arrow.down")
                        .frame(minHeight: 44)
                }
                let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
                let results = query.isEmpty ? groups : groups.filter { group in
                    group.photos.contains { details(for: $0).matches(query) }
                }
                if results.isEmpty {
                    ContentUnavailableView("No matching sightings", systemImage: "magnifyingglass",
                        description: Text("Try another bird name or course."))
                } else {
                    if !query.isEmpty {
                        Text(results.count == 1 ? "1 result" : "\(results.count) results")
                            .font(.subheadline)
                            .foregroundStyle(Palette.sage)
                    }
                    let latest = birdSort == .recent ? Dictionary(uniqueKeysWithValues: results.compactMap { group in
                        group.photos.compactMap(sightingDate).max().map { (group.id, $0) }
                    }) : [:]
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 140), spacing: 12)], spacing: 16) {
                        ForEach(results.sorted { birdSort.ranksBefore($0, $1, latest: latest) }) { group in
                            Button {
                                selectedBirdID = group.id
                            } label: {
                                VStack(alignment: .leading, spacing: 6) {
                                    thumbnail(group.cover)
                                    Text(verbatim: group.name)
                                        .font(.system(.headline, design: .serif))
                                        .multilineTextAlignment(.leading)
                                    Text(group.photos.count == 1 ? "1 sighting" : "\(group.photos.count) sightings")
                                        .font(.caption)
                                        .foregroundStyle(Palette.sage)
                                }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func birdGallery(_ group: BirdGroup) -> some View {
        let datedPhotos = group.photos.map { (url: $0, date: sightingDate($0)) }
            .sorted { ($0.date ?? .distantPast) > ($1.date ?? .distantPast) }
        let dates = datedPhotos.compactMap(\.date)
        return VStack(alignment: .leading, spacing: 16) {
            Button {
                selectedBirdID = nil
            } label: {
                Label("My Birds", systemImage: "chevron.left")
                    .frame(minHeight: 44)
            }
            Text(verbatim: group.name)
                .font(.system(.largeTitle, design: .serif))
                .accessibilityAddTraits(.isHeader)
            if !group.id.isEmpty, let first = dates.last, let latest = dates.first {
                VStack(alignment: .leading, spacing: 4) {
                    LabeledContent("First seen", value: first.formatted(date: .abbreviated, time: .omitted))
                    LabeledContent("Latest sighting", value: latest.formatted(date: .abbreviated, time: .omitted))
                }
                .font(.subheadline)
                .foregroundStyle(Palette.sage)
            }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 140), spacing: 12)], spacing: 16) {
                ForEach(datedPhotos, id: \.url) { photo in
                    let url = photo.url
                    Button {
                        openPhoto(url)
                    } label: {
                        VStack(alignment: .leading, spacing: 6) {
                            thumbnail(url)
                            if let date = sightingDate(url) {
                                Text(date.formatted(date: .abbreviated, time: .shortened))
                                    .font(.caption)
                            } else {
                                Text("View sighting").font(.caption)
                            }
                            if let location = details(for: url).location, !location.displayText.isEmpty {
                                Text(verbatim: location.displayText)
                                    .font(.caption)
                                    .foregroundStyle(Palette.sage)
                                    .multilineTextAlignment(.leading)
                            }
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private struct HistoryRowID: Hashable {
        let photo: URL
        let date: Date?
    }

    private var history: some View {
        LazyVStack(alignment: .leading, spacing: 12) {
            Text("History")
                .font(.system(.largeTitle, design: .serif))
                .accessibilityAddTraits(.isHeader)
            if loadFailed {
                Button("Couldn’t load sightings. Try again") { loadSightings() }
            } else if sightings.isEmpty {
                ContentUnavailableView {
                    Label("No sightings yet", systemImage: "clock")
                } description: {
                    Text("Saved sightings will appear here in date order.")
                } actions: {
                    firstSightingActions
                }
            } else {
                let courses = Dictionary(uniqueKeysWithValues: savedCourses.map { ($0.courseKey, $0.course) })
                let selected = historyCourse.flatMap { courses[$0] == nil ? nil : $0 }
                let calendar = Calendar.current
                let days = SightingDay.groups(for: sightings, calendar: calendar, observedAt: sightingDate).compactMap(\.id)
                let selectedDay = historyDay.flatMap { days.contains($0) ? $0 : nil }
                let filterLabels = [
                    selected.flatMap { courses[$0] },
                    historyHole.map { "Hole \($0)" },
                    selectedDay?.formatted(date: .abbreviated, time: .omitted)
                ].compactMap { $0 }
                Menu {
                    if !courses.isEmpty {
                        Picker("Course", selection: $historyCourse) {
                            Text("All courses").tag(nil as String?)
                            ForEach(courses.keys.sorted { $0.localizedStandardCompare($1) == .orderedAscending }, id: \.self) { key in
                                Text(verbatim: courses[key] ?? key).tag(Optional(key))
                            }
                        }
                        .pickerStyle(.menu)
                    }
                    Picker("Hole", selection: $historyHole) {
                        Text("All holes").tag(nil as Int?)
                        ForEach(1...18, id: \.self) { hole in
                            Text("Hole \(hole)").tag(Optional(hole))
                        }
                    }
                    .pickerStyle(.menu)
                    if !days.isEmpty {
                        Picker("Date", selection: $historyDay) {
                            Text("All dates").tag(nil as Date?)
                            ForEach(days, id: \.self) { day in
                                Text(day.formatted(date: .abbreviated, time: .omitted)).tag(Optional(day))
                            }
                        }
                        .pickerStyle(.menu)
                    }
                } label: {
                    Label("Filters", systemImage: "line.3.horizontal.decrease")
                        .frame(minHeight: 44)
                }
                .onChange(of: selected, initial: true) { _, validCourse in
                    historyCourse = validCourse
                }
                .onChange(of: selectedDay, initial: true) { _, validDay in
                    historyDay = validDay
                }
                if !filterLabels.isEmpty {
                    Text(verbatim: filterLabels.joined(separator: " · "))
                        .font(.subheadline)
                        .foregroundStyle(Palette.sage)
                }
                TextField("Search bird names or notes", text: $historySearch)
                    .textFieldStyle(.roundedBorder)
                    .autocorrectionDisabled()
                    .submitLabel(.search)
                    .accessibilityLabel("Search History by bird name or field notes")
                Menu {
                    Picker("Sort History", selection: $historyOldestFirst) {
                        Text("Newest first").tag(false)
                        Text("Oldest first").tag(true)
                    }
                    .pickerStyle(.inline)
                } label: {
                    Label(historyOldestFirst ? "Oldest first" : "Newest first", systemImage: "arrow.up.arrow.down")
                        .frame(minHeight: 44)
                }
                let query = historySearch.trimmingCharacters(in: .whitespacesAndNewlines)
                let visible = sightings.filter { url in
                    let detail = details(for: url)
                    let matchesCourse = selected == nil || detail.location?.courseKey == selected
                    let matchesHole = historyHole == nil || detail.location?.hole == historyHole
                    let matchesDay = selectedDay.map { day in
                        sightingDate(url).map { calendar.isDate($0, inSameDayAs: day) } ?? false
                    } ?? true
                    return matchesCourse && matchesHole && matchesDay && (query.isEmpty ||
                        (detail.name ?? "Unnamed sighting").localizedStandardContains(query) ||
                        detail.notes?.localizedStandardContains(query) == true)
                }
                if selected != nil || historyHole != nil || selectedDay != nil || !historySearch.isEmpty {
                    Text(visible.count == 1 ? "1 matching sighting" : "\(visible.count) matching sightings")
                        .font(.subheadline)
                        .foregroundStyle(Palette.sage)
                    Button("Clear filters") {
                        historySearch = ""
                        historyCourse = nil
                        historyHole = nil
                        historyDay = nil
                    }
                    .frame(minHeight: 44)
                }
                if visible.isEmpty {
                    ContentUnavailableView("No matching sightings", systemImage: "magnifyingglass")
                }
                let groups = SightingDay.groups(for: visible, calendar: calendar, observedAt: sightingDate)
                let dated = groups.filter { $0.id != nil }
                let orderedDays = (historyOldestFirst ? Array(dated.reversed()) : dated)
                    + groups.filter { $0.id == nil }
                ForEach(orderedDays) { day in
                    Text(day.id?.formatted(date: .long, time: .omitted) ?? "Date unavailable")
                        .font(.system(.title3, design: .serif).weight(.medium))
                        .accessibilityAddTraits(.isHeader)
                        .padding(.top, 4)
                    ForEach(historyOldestFirst && day.id != nil ? Array(day.photos.reversed()) : day.photos, id: \.self) { url in
                        let detail = details(for: url)
                        let date = detail.observedAt ?? SightingFiles.savedAt(for: url)
                        Button {
                            openPhoto(url)
                        } label: {
                            HStack(spacing: 14) {
                                thumbnail(url)
                                    .frame(width: 70)
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(verbatim: detail.name ?? "Unnamed sighting")
                                        .font(.system(.headline, design: .serif))
                                    if !query.isEmpty, let notes = detail.notes,
                                       let match = notes.range(of: query, options: [.caseInsensitive, .diacriticInsensitive], locale: .current) {
                                        let start = notes.index(match.lowerBound, offsetBy: -24, limitedBy: notes.startIndex) ?? notes.startIndex
                                        Text(verbatim: (start == notes.startIndex ? "" : "…") + String(notes[start...]))
                                            .font(.caption)
                                            .foregroundStyle(Palette.sage)
                                            .lineLimit(2)
                                    }
                                    if let location = detail.location {
                                        Text(verbatim: location.displayText)
                                            .font(.subheadline)
                                    }
                                    if let date {
                                        Text(verbatim: date.formatted(date: .omitted, time: .shortened))
                                            .font(.subheadline)
                                            .foregroundStyle(Palette.sage)
                                    }
                                }
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .foregroundStyle(Palette.sage)
                                    .accessibilityHidden(true)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .id(HistoryRowID(photo: url, date: date))
                        Divider()
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var savedCourses: [SightingLocation] {
        SightingLocation.distinctCourses(in: sightings, details: detailsByURL)
    }

    private var savedBirdNames: [String] {
        BirdGroup.groups(for: sightings, details: detailsByURL)
            .filter { !$0.id.isEmpty }
            .map(\.name)
    }

    private var recentCourses: [String] {
        savedCourses.prefix(3).map(\.course)
    }

    private func openPhoto(_ url: URL) {
        selectedPhoto = SavedPhoto(id: url, details: details(for: url))
    }

    private func sightingDate(_ url: URL) -> Date? {
        details(for: url).observedAt ?? SightingFiles.savedAt(for: url)
    }

    private func details(for url: URL) -> SightingDetails {
        detailsByURL[url] ?? SightingFiles.details(for: url)
    }

    private var wordmark: some View {
        HStack(spacing: 13) {
            Image(.heronMark)
                .resizable()
                .scaledToFit()
                .frame(width: 37, height: 46)

            Rectangle()
                .fill(Palette.sage.opacity(0.7))
                .frame(width: 1, height: 49)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 2) {
                    Text("Featherway")
                        .font(.system(size: 33, weight: .medium, design: .serif))
                    Circle()
                        .fill(Palette.copper)
                        .frame(width: 6, height: 6)
                        .padding(.top, 16)
                }

                Text("BIRDWATCHING FOR GOLFERS")
                    .font(.system(size: 10, weight: .semibold))
                    .tracking(2.3)
                    .foregroundStyle(Palette.sage)
            }
            .lineLimit(1)
            .minimumScaleFactor(0.65)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Featherway, birdwatching for golfers")
    }

    private var hero: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("YOUR COMPANION ON THE COURSE")
                .font(.caption.weight(.medium))
                .tracking(2)

            Rectangle()
                .fill(Palette.copper)
                .frame(width: 41, height: 2)
                .accessibilityHidden(true)

            Text("A little more to discover out here.")
                .font(.system(.title2, design: .serif).weight(.medium))
                .accessibilityAddTraits(.isHeader)
        }
        .foregroundStyle(Palette.ivory)
        .padding(.horizontal, 27)
        .padding(.top, 24)
        .padding(.bottom, 100)
        .frame(maxWidth: .infinity, minHeight: 248, alignment: .topLeading)
        .background(alignment: .bottom) {
            GeometryReader { geometry in
                ZStack(alignment: .bottom) {
                    Palette.heroGreen
                    Image(coursePhoto.id)
                        .resizable()
                        .scaledToFill()
                        .frame(width: geometry.size.width, height: 175)
                        .clipped()
                        .mask(alignment: .top) {
                            LinearGradient(
                                stops: [
                                    .init(color: .clear, location: 0),
                                    .init(color: .black.opacity(0.35), location: 0.12),
                                    .init(color: .black, location: 0.25)
                                ],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        }
                }
            }
            .accessibilityHidden(true)
        }
        .overlay(alignment: .bottomLeading) {
            Text(verbatim: coursePhoto.title)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(Palette.ivory)
                .padding(.horizontal, 9)
                .padding(.vertical, 5)
                .background(.black.opacity(0.68), in: .rect(cornerRadius: 5))
                .padding(12)
        }
        .clipShape(.rect(cornerRadius: 17))
    }

    private var collection: some View {
        VStack(alignment: .leading, spacing: 24) {
            if loadFailed || !sightings.isEmpty {
                recentSightings
            }
            regionalBirdExamples
        }
    }

    private var recentSightings: some View {
        VStack(alignment: .leading, spacing: 11) {
            HStack {
                Text("Recent Sightings")
                    .font(.system(.title2, design: .serif).weight(.medium))
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 8)
                if sightings.count > 3 && !loadFailed {
                    Button("View all") {
                        historySearch = ""
                        historyDay = nil
                        historyHole = nil
                        historyCourse = nil
                        selectedTab = .history
                    }
                    .font(.subheadline.weight(.medium))
                    .frame(minHeight: 44)
                    .accessibilityLabel("View all sightings in History")
                }
            }

            if loadFailed {
                Button("Couldn’t load sightings. Try again") { loadSightings() }
            } else {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 3), spacing: 6) {
                    ForEach(sightings.prefix(3), id: \.self) { url in
                        Button {
                            openPhoto(url)
                        } label: {
                            thumbnail(url)
                        }
                        .accessibilityLabel(details(for: url).name ?? "View unnamed sighting")
                    }
                }
            }
        }
        .accessibilityElement(children: .contain)
    }

    private var regionalBirdExamples: some View {
        let columns = dynamicTypeSize.isAccessibilitySize ? 1 : 3
        return VStack(alignment: .leading, spacing: 11) {
            HStack {
                Text("Birds to Look For")
                    .font(.system(.title2, design: .serif).weight(.medium))
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 8)
                Text("Arizona")
                    .font(.subheadline)
                    .foregroundStyle(Palette.sage)
            }

            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8, alignment: .topLeading),
                                     count: columns), spacing: 12) {
                ForEach(StarterBird.catalog, content: starterBirdTile)
            }
        }
        .accessibilityElement(children: .contain)
    }

    private func thumbnail(_ url: URL) -> some View {
        Color.clear
            .aspectRatio(1.1, contentMode: .fit)
            .overlay { SightingPhoto(url: url, isThumbnail: true) }
            .clipShape(.rect(cornerRadius: 11))
            .accessibilityHidden(true)
    }

    private func loadLibraryPhoto(_ selection: Binding<PhotosPickerItem?>, freeRoam: Bool) async {
        guard let item = selection.wrappedValue else { return }
        defer { if selection.wrappedValue == item { selection.wrappedValue = nil } }
        do {
            let data = try await item.loadTransferable(type: Data.self)
            guard !Task.isCancelled else { return }
            guard let data, let image = UIImage(data: data) else {
                photoImportFailed = true
                return
            }
            captureSource = CaptureSource(image: image, freeRoam: freeRoam)
        } catch {
            if !Task.isCancelled { photoImportFailed = true }
        }
    }

    private func exportBackup() {
        backupBusy = true
        Task {
            defer { backupBusy = false }
            do {
                let backup = try await SightingFiles.local.makeBackup()
                backupDocument = FeatherwayBackupDocument(data: backup.data)
                backupUnreadableRoundCount = backup.unreadableRoundCount
                exportingBackup = true
            } catch {
                reportBackup("The backup couldn’t be prepared. Try again.")
            }
        }
    }

    private func restoreBackup(_ url: URL) {
        backupBusy = true
        Task {
            defer {
                loadSightings()
                backupBusy = false
            }
            do {
                let restored = try await SightingFiles.local.restoreBackup(from: url)
                if restored.sightings == 0 && restored.rounds == 0 {
                    reportBackup("This backup added no new sightings or rounds.")
                } else {
                    let photos = restored.sightings == 1 ? "1 sighting" : "\(restored.sightings) sightings"
                    let rounds = restored.rounds == 1 ? "1 round" : "\(restored.rounds) rounds"
                    reportBackup("Restored \(photos) and \(rounds).")
                }
            } catch {
                reportBackup("Restore couldn’t finish. Check the backup and available storage, then try again. Sightings already restored will be skipped.")
            }
        }
    }

    private func reportBackup(_ message: String) {
        backupMessage = message
        showingBackupMessage = true
    }

    private func loadRounds() {
        do {
            let completed = try SightingFiles.local.completedRounds()
            completedRounds = completed.rounds
            unreadableRoundCount = completed.unreadableCount
            journalLoadFailed = false
            if let round, completedRounds.contains(where: { $0.id == round.id }) {
                setRound(nil)
            }
        } catch {
            journalLoadFailed = true
        }
    }

    private func loadSightings() {
        loadRounds()
        do {
            let photos = try SightingFiles.local.list()
            detailsByURL = Dictionary(uniqueKeysWithValues: photos.map { ($0, SightingFiles.details(for: $0)) })
            sightings = photos
            loadFailed = false
        } catch {
            loadFailed = true
        }
    }

    private func starterBirdTile(_ bird: StarterBird) -> some View {
        Button {
            featuredBird = bird
            showingBirdDiscovery = true
        } label: {
            VStack(alignment: .leading, spacing: 4) {
                Color.clear
                    .aspectRatio(dynamicTypeSize.isAccessibilitySize ? 1.6 : 1.32, contentMode: .fit)
                    .overlay {
                        GeometryReader { geometry in
                            Image(bird.photo.id)
                                .resizable()
                                .scaledToFill()
                                .frame(width: geometry.size.width, height: geometry.size.height)
                        }
                    }
                    .clipShape(.rect(cornerRadius: 11))
                    .accessibilityHidden(true)
                Text(verbatim: bird.photo.title)
                    .font(.system(.subheadline, design: .serif).weight(.semibold))
                Text(bird.habitat)
                    .font(.caption)
                    .foregroundStyle(Palette.sage)
            }
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityHint("Opens an identification tip and the regional guide")
    }

    private var bottomBar: some View {
        VStack(spacing: 0) {
            if let url = justSavedPhoto {
                saveConfirmation(url)
            }
            tabBar
        }
    }

    private var tabBar: some View {
        HStack(spacing: 0) {
            tabItem("Home", icon: "house", selected: selectedTab == .home) { selectedTab = .home }
            tabItem("My Birds", icon: "bird", selected: selectedTab == .myBirds) { selectedBirdID = nil; selectedTab = .myBirds }
            tabItem("History", icon: "clock", selected: selectedTab == .history) { selectedTab = .history }
            tabItem("Journal", icon: "book.closed", selected: selectedTab == .journal) { selectedTab = .journal }
        }
        .padding(.horizontal, 10)
        .padding(.top, 5)
        .background(alignment: .top) {
            Palette.ivory
                .overlay(alignment: .top) {
                    Rectangle()
                        .fill(Palette.sage.opacity(0.25))
                        .frame(height: 1)
                }
                .ignoresSafeArea(edges: .bottom)
        }
    }

    private func tabItem(
        _ title: String,
        icon: String,
        selected: Bool = false,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            VStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.system(size: 21))
                    .accessibilityHidden(true)
                Text(title.uppercased())
                    .font(.caption2.weight(.semibold))
                    .tracking(1.1)
                    .multilineTextAlignment(.center)
            }
            .foregroundStyle(selected ? Palette.copper : Palette.sage)
            .frame(maxWidth: .infinity, minHeight: 46)
            .padding(.vertical, 2)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    enum Palette {
        static let forest = Color(red: 24 / 255, green: 55 / 255, blue: 39 / 255)
        static let heroGreen = Color(red: 40 / 255, green: 59 / 255, blue: 40 / 255)
        static let ivory = Color(red: 243 / 255, green: 238 / 255, blue: 227 / 255)
        static let copper = Color(red: 172 / 255, green: 84 / 255, blue: 31 / 255)
        static let stone = Color(red: 228 / 255, green: 222 / 255, blue: 206 / 255)
        static let sage = Color(red: 83 / 255, green: 104 / 255, blue: 88 / 255)
    }

}

private extension RoundScorecard {
    var roundLabel: LocalizedStringKey {
        switch length {
        case .eighteen: "18 holes"
        case .nine: isBackNine ? "Back nine · Holes 10–18" : "Front nine · Holes 1–9"
        }
    }
}

private struct RoundWeatherDetails: View {
    let weather: RoundWeather

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let condition = weather.condition {
                Label(condition, systemImage: "cloud.sun")
            }
            if let temperature = weather.temperatureCelsius {
                LabeledContent("Temperature", value: Measurement(value: temperature, unit: UnitTemperature.celsius)
                    .formatted(.measurement(width: .abbreviated, usage: .weather, numberFormatStyle: .number.precision(.fractionLength(0)))))
            }
            if let wind = weather.windKilometersPerHour {
                if wind == 0 {
                    LabeledContent("Wind", value: "Calm")
                } else {
                    let speed = Measurement(value: wind, unit: UnitSpeed.kilometersPerHour)
                        .formatted(.measurement(width: .abbreviated, usage: .general, numberFormatStyle: .number.precision(.fractionLength(0))))
                    if let direction = weather.windCompassPoint {
                        LabeledContent("Wind", value: "\(direction) · \(speed)")
                    } else {
                        LabeledContent("Wind", value: speed)
                    }
                }
            }
            Text("Observed \(weather.observedAt.formatted(date: .abbreviated, time: .shortened)) · NWS \(weather.station)")
                .font(.footnote)
                .foregroundStyle(HomeView.Palette.sage)
        }
        .font(.subheadline)
    }
}

private struct RoundDaylightDetails: View {
    let daylight: RoundDaylight

    var body: some View {
        if let timeZone = TimeZone(identifier: daylight.timeZoneIdentifier) {
            let time = Date.FormatStyle(date: .omitted, time: .shortened, timeZone: timeZone)
            VStack(alignment: .leading, spacing: 6) {
                if let sunrise = daylight.sunrise {
                    LabeledContent("Sunrise", value: sunrise.formatted(time))
                }
                if let sunset = daylight.sunset {
                    LabeledContent("Sunset", value: sunset.formatted(time))
                }
                Text("Estimated · Course local time")
                    .font(.footnote)
                    .foregroundStyle(HomeView.Palette.sage)
            }
            .font(.subheadline)
        }
    }
}

private struct RoundScoreSummary: View {
    let scorecard: RoundScorecard

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            LabeledContent("Holes scored", value: "\(scorecard.scores.count) of \(scorecard.holes.count)")
            if let total = scorecard.total {
                LabeledContent("Total score", value: total.formatted())
            } else if !scorecard.scores.isEmpty {
                LabeledContent("Strokes entered", value: scorecard.scores.values.reduce(0, +).formatted())
            }
        }
        .font(.subheadline)
        .monospacedDigit()
    }
}

private struct ScorecardHoleLabel: View {
    let hole: Int
    let scorecard: RoundScorecard

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text("Hole \(hole)")
            if let details = scorecard.holeDetails(hole) {
                Text("Par \(details.par) · \(details.yards) yd")
                    .font(.footnote)
                    .foregroundStyle(HomeView.Palette.sage)
            }
        }
    }
}

private struct ScorecardDataCredit: View {
    let card: CourseScorecard

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Link(card.attribution, destination: card.source)
            if let license = card.license {
                Link("Open Database License", destination: license)
                if let data = CourseScorecard.resourceURL {
                    ShareLink(item: data) { Text("Share scorecard source data") }
                }
            }
        }
    }
}

private struct RoundScorecardEditor: View {
    @Environment(\.dismiss) private var dismiss
    @State private var entries: [Int: String]
    private let original: RoundScorecard
    private let onSave: (RoundScorecard) -> Void

    init(scorecard: RoundScorecard, onSave: @escaping (RoundScorecard) -> Void) {
        original = scorecard
        _entries = State(initialValue: scorecard.scores.mapValues { String($0) })
        self.onSave = onSave
    }

    var body: some View {
        let scores = entries.compactMapValues { Int($0) }
        let scorecard = RoundScorecard(length: original.length, isBackNine: original.isBackNine,
                                       scores: scores, teeID: original.teeID)
        let hasInvalidScore = scorecard.scores.count != entries.values.filter { !$0.isEmpty }.count
        Form {
            Section {
                ForEach(scorecard.holes, id: \.self) { hole in
                    LabeledContent {
                        TextField("—", text: Binding(
                            get: { entries[hole] ?? "" },
                            set: { entries[hole] = $0 }
                        ))
                        .keyboardType(.numberPad)
                        .multilineTextAlignment(.center)
                        .font(.system(.title3, design: .monospaced).weight(.medium))
                        .frame(minWidth: 64, idealWidth: 72, maxWidth: 100, minHeight: 44)
                        .background(HomeView.Palette.stone.opacity(0.45), in: .rect(cornerRadius: 8))
                        .accessibilityLabel("Strokes on hole \(hole)")
                    } label: {
                        ScorecardHoleLabel(hole: hole, scorecard: scorecard)
                    }
                }
            } footer: {
                Text("Leave any hole blank to skip it.")
                if let courseScorecard = scorecard.courseScorecard {
                    ScorecardDataCredit(card: courseScorecard)
                }
            }
        }
        .scrollContentBackground(.hidden)
        .scrollDismissesKeyboard(.interactively)
        .background(HomeView.Palette.ivory)
        .safeAreaInset(edge: .top, spacing: 0) {
            VStack(alignment: .leading, spacing: 8) {
                Text(scorecard.roundLabel)
                    .font(.system(.headline, design: .serif))
                if let tee = scorecard.tee {
                    LabeledContent("Tees", value: tee.name)
                        .font(.subheadline)
                }
                RoundScoreSummary(scorecard: scorecard)
                if hasInvalidScore {
                    Text("Enter 1–99 strokes or leave the hole blank.")
                        .font(.footnote)
                        .foregroundStyle(HomeView.Palette.copper)
                }
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(HomeView.Palette.stone, in: .rect(cornerRadius: 14))
            .padding(.horizontal, 16)
            .padding(.vertical, 4)
            .background(HomeView.Palette.ivory, ignoresSafeAreaEdges: [])
        }
        .navigationTitle("Scorecard")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Save Scores") {
                    onSave(scorecard)
                    dismiss()
                }
                .disabled(hasInvalidScore)
            }
        }
    }
}

#Preview {
    HomeView()
}

private struct LegalPage: View {
    let title: String
    let filename: String

    var body: some View {
        Group {
            if let file = Bundle.main.url(forResource: filename, withExtension: "html", subdirectory: "Legal") {
                LegalWebView(file: file)
            } else {
                ContentUnavailableView("Document unavailable", systemImage: "doc")
            }
        }
        .background(HomeView.Palette.ivory)
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
    }
}

private struct LegalWebView: UIViewRepresentable {
    let file: URL

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
        let webView = WKWebView(frame: .zero, configuration: configuration)
        webView.navigationDelegate = context.coordinator
        webView.loadFileURL(file, allowingReadAccessTo: file.deletingLastPathComponent())
        return webView
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {}

    final class Coordinator: NSObject, WKNavigationDelegate {
        func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction,
                     decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
            guard let url = action.request.url else {
                decisionHandler(.cancel)
                return
            }
            if url.isFileURL {
                decisionHandler(.allow)
            } else {
                decisionHandler(.cancel)
                if action.navigationType == .linkActivated,
                   url.scheme == "https" || url.absoluteString == "mailto:hunterom8@proton.me" {
                    UIApplication.shared.open(url)
                }
            }
        }
    }
}

private struct FeatherwayBackupDocument: FileDocument {
    static let readableContentTypes: [UTType] = [.propertyList]
    let data: Data

    init(data: Data) { self.data = data }

    init(configuration: ReadConfiguration) throws {
        guard let contents = configuration.file.regularFileContents else {
            throw CocoaError(.fileReadCorruptFile)
        }
        data = contents
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}

@MainActor
private final class CourseLookup: NSObject, ObservableObject, @preconcurrency CLLocationManagerDelegate {
    struct Result: Identifiable {
        let id = UUID()
        let name: String
        let area: String
        let location: CLLocation?
        let timeZone: TimeZone?
    }

    @Published private(set) var courses: [Result] = []
    @Published private(set) var isSearching = false
    @Published private(set) var message: String?

    private var manager: CLLocationManager?
    private var search: MKLocalSearch?
    private var searchTask: Task<Void, Never>?
    private var timeout: Task<Void, Never>?
    private let radius: CLLocationDistance = 25_000

    func findCourses(named name: String) {
        let query = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty, !isSearching else { return }
        beginLookup()
        startTimeout()
        let request = MKLocalSearch.Request()
        request.resultTypes = .pointOfInterest
        if #available(iOS 18.0, *) {
            request.naturalLanguageQuery = query
            request.pointOfInterestFilter = MKPointOfInterestFilter(including: [.golf])
        } else {
            request.naturalLanguageQuery = "\(query) golf course"
        }
        startSearch(MKLocalSearch(request: request))
    }

    func findNearbyCourses() {
        guard !isSearching else { return }
        beginLookup()
        let manager = CLLocationManager()
        self.manager = manager
        manager.desiredAccuracy = kCLLocationAccuracyKilometer
        manager.delegate = self
        if manager.authorizationStatus == .notDetermined {
            manager.requestWhenInUseAuthorization()
        } else {
            handleAuthorization(manager)
        }
    }

    private func beginLookup() {
        courses = []
        message = nil
        isSearching = true
    }

    private func startTimeout() {
        timeout = Task { [weak self] in
            do {
                try await Task.sleep(for: .seconds(20))
            } catch {
                return
            }
            guard !Task.isCancelled else { return }
            self?.finish(message: "Course search timed out. Try again or enter the course name.")
        }
    }

    func reset() {
        cancel()
        courses = []
        message = nil
    }

    private func cancel() {
        timeout?.cancel()
        timeout = nil
        manager?.delegate = nil
        manager?.stopUpdatingLocation()
        manager = nil
        searchTask?.cancel()
        searchTask = nil
        search?.cancel()
        search = nil
        isSearching = false
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        handleAuthorization(manager)
    }

    private func handleAuthorization(_ manager: CLLocationManager) {
        guard manager === self.manager else { return }
        switch manager.authorizationStatus {
        case .notDetermined:
            break
        case .authorizedAlways, .authorizedWhenInUse:
            guard timeout == nil else { return }
            startTimeout()
            manager.requestLocation()
        case .denied, .restricted:
            finish(message: "Location access is unavailable. Enter the course name or choose a saved course.")
        @unknown default:
            finish(message: "Couldn’t use your location. Enter the course name or choose a saved course.")
        }
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        guard manager === self.manager else { return }
        finish(message: "Couldn’t get your location. Try again or enter the course name.")
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard manager === self.manager, search == nil else { return }
        guard let location = locations.last, location.horizontalAccuracy >= 0 else {
            finish(message: "Couldn’t get your location. Try again or enter the course name.")
            return
        }
        // MapKit caps nearby point-of-interest requests below our course radius.
        let request = MKLocalSearch.Request()
        request.naturalLanguageQuery = "Golf course"
        request.resultTypes = .pointOfInterest
        request.region = MKCoordinateRegion(center: location.coordinate,
                                            latitudinalMeters: radius * 2, longitudinalMeters: radius * 2)
        startSearch(MKLocalSearch(request: request), near: location)
    }

    private func startSearch(_ search: MKLocalSearch, near location: CLLocation? = nil) {
        self.search = search
        searchTask = Task { [weak self] in
            do {
                let response = try await search.start()
                guard !Task.isCancelled else { return }
                self?.accept(response, near: location)
            } catch {
                guard !Task.isCancelled else { return }
                let empty = (error as? MKError)?.code == .placemarkNotFound
                if empty {
                    self?.showResults([])
                } else {
                    self?.finish(message: "Couldn’t search for courses. Check your connection or enter the course name.")
                }
            }
        }
    }

    private func accept(_ response: MKLocalSearch.Response, near location: CLLocation?) {
        let items: [MKMapItem]
        if let location {
            items = response.mapItems.compactMap { item -> (item: MKMapItem, distance: CLLocationDistance)? in
                guard let courseLocation = item.placemark.location else { return nil }
                let distance = location.distance(from: courseLocation)
                return distance <= radius ? (item, distance) : nil
            }.sorted { $0.distance < $1.distance }.map(\.item)
        } else {
            items = response.mapItems
        }
        var seen = Set<String>()
        let results = items.compactMap { item -> Result? in
            guard let name = item.name?.trimmingCharacters(in: .whitespacesAndNewlines), !name.isEmpty else { return nil }
            let place = item.placemark
            let area = [place.locality, place.administrativeArea].compactMap { $0 }.joined(separator: ", ")
            let key = SightingLocation.courseKey(for: name + "|" + area)
            guard seen.insert(key).inserted else { return nil }
            return Result(name: name, area: area, location: place.location, timeZone: place.timeZone)
        }
        showResults(Array(results.prefix(8)))
    }

    private func showResults(_ results: [Result]) {
        courses = results
        finish(message: courses.isEmpty ? "No courses found. Try another search or enter the course name." : nil)
    }

    private func finish(message: String?) {
        cancel()
        self.message = message
    }
}
