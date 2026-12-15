import SwiftUI

@main
struct FeatherwayApp: App {
    var body: some Scene {
        WindowGroup {
            #if DEBUG
            if ProcessInfo.processInfo.environment["FEATHERWAY_PRIVACY_CHECK"] == "1" {
                CommunityPrivacyCheck()
            } else {
                FeatherwayRootView().preferredColorScheme(.light)
            }
            #else
            FeatherwayRootView().preferredColorScheme(.light)
            #endif
        }
    }
}

private struct FeatherwayRootView: View {
    @State private var showingIntro = true
    @State private var showingWhatsNew = false
    @AppStorage("hasSeenWhatsNew20") private var hasSeenWhatsNew = false
    private let returningUser = HomeCoursePhoto.hasLaunchedBefore
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            HomeView(coursePhoto: HomeCoursePhoto.currentLaunch)
                .allowsHitTesting(!showingIntro)
                .accessibilityHidden(showingIntro)

            if showingIntro {
                VStack(spacing: 14) {
                    Image(.heronMark)
                        .resizable()
                        .scaledToFit()
                        .frame(width: 55, height: 78)
                    Text("Featherway")
                        .font(.system(.largeTitle, design: .serif).weight(.medium))
                }
                .foregroundStyle(HomeView.Palette.ivory)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color(.launchForest).ignoresSafeArea())
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Featherway")
                .transition(.opacity)
                .zIndex(1)
                .task {
                    do {
                        try await Task.sleep(for: .milliseconds(500))
                    } catch {
                        return
                    }
                    withAnimation(reduceMotion ? nil : .easeOut(duration: 0.2)) {
                        showingIntro = false
                    }
                }
            }
        }
        .statusBarHidden(showingIntro)
        .onChange(of: showingIntro) { _, showingIntro in
            if !showingIntro, !hasSeenWhatsNew,
               Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String == "2.0" {
                showingWhatsNew = true
            }
        }
        .sheet(isPresented: $showingWhatsNew, onDismiss: { hasSeenWhatsNew = true }) {
            WhatsNewView(returningUser: returningUser)
        }
    }
}

struct WhatsNewView: View {
    @Environment(\.dismiss) private var dismiss
    let returningUser: Bool

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                Text("What’s New in 2.0")
                    .font(.system(.largeTitle, design: .serif).weight(.semibold))
                    .accessibilityAddTraits(.isHeader)
                Text(returningUser ? "Thanks for updating Featherway!" : "Welcome to Featherway!")
                    .font(.headline)
                feature("More Arizona bird guides", icon: "bird",
                        detail: "Explore seasonal field guides for Flagstaff, Prescott, and Tucson in My Birds.")
                feature("New Arizona scorecards", icon: "flag",
                        detail: "See par and tee yardage offline at Flagstaff Ranch, Prescott Golf Club, and Tucson Country Club.")
                feature("Course Wildlife Guide", icon: "leaf",
                        detail: "See your birds offline in Journal → Course Passport. At supported courses, you can also view community sightings and choose which birds to share.")
                feature("Free Roam", icon: "binoculars",
                        detail: "Save birds you spot away from the course in Journal → Free Roam.")
                Button {
                    dismiss()
                } label: {
                    Text("Continue")
                        .font(.headline)
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(.borderedProminent)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(24)
        }
        .foregroundStyle(HomeView.Palette.forest)
        .background(HomeView.Palette.ivory.ignoresSafeArea())
        .tint(HomeView.Palette.forest)
    }

    private func feature(_ title: LocalizedStringKey, icon: String, detail: LocalizedStringKey) -> some View {
        Label {
            VStack(alignment: .leading, spacing: 5) {
                Text(title).font(.headline)
                Text(detail).foregroundStyle(HomeView.Palette.sage)
            }
        } icon: {
            Image(systemName: icon)
                .accessibilityHidden(true)
        }
        .labelStyle(.titleAndIcon)
    }
}

struct HomePhoto: Identifiable {
    let id: String
    let title: String
    let credit: String
    let sourceFile: String
    let licenseName: String
    let licenseURL: URL

    var sourceURL: URL {
        URL(string: "https://commons.wikimedia.org/wiki/")!.appending(path: "File:" + sourceFile)
    }

}

enum HomeCoursePhoto {
    static let catalog = [
        HomePhoto(id: "HomeMcCormickRanch", title: "McCormick Ranch Golf Club",
                        credit: "Hunter Trick (TrickHunter)",
                        sourceFile: "231203-5_McCormick_Ranch_Golf_Club_course_and_lake.jpg",
                        licenseName: "CC BY-SA 4.0", licenseURL: URL(string: "https://creativecommons.org/licenses/by-sa/4.0/")!),
        HomePhoto(id: "HomeChambersBay", title: "Chambers Bay",
                        credit: "Atomic Taco",
                        sourceFile: "Chambers_Bay_Golf_Course_(17998751820).jpg",
                        licenseName: "CC BY-SA 2.0", licenseURL: URL(string: "https://creativecommons.org/licenses/by-sa/2.0/")!),
        HomePhoto(id: "HomeBanffSprings", title: "Banff Springs Golf Course",
                        credit: "Thank you for visiting my page (Flickr)",
                        sourceFile: "View_down_Banff_springs_golf_course_Alberta_(9531666433).jpg",
                        licenseName: "CC BY 2.0", licenseURL: URL(string: "https://creativecommons.org/licenses/by/2.0/")!),
        HomePhoto(id: "HomeStAndrews", title: "St Andrews",
                        credit: "Mike Norton",
                        sourceFile: "St._Andrews_Golf_Course.jpg",
                        licenseName: "CC BY 2.0", licenseURL: URL(string: "https://creativecommons.org/licenses/by/2.0/")!),
        HomePhoto(id: "HomePebbleBeach", title: "Pebble Beach Golf Links",
                        credit: "Dudesleeper at English Wikipedia",
                        sourceFile: "18th_hole_at_Pebble_Beach,_Dudesleeper.jpg",
                        licenseName: "CC BY 2.5", licenseURL: URL(string: "https://creativecommons.org/licenses/by/2.5/")!)
    ]

    private static let lastPhotoKey = "lastHomeCoursePhoto"
    static let hasLaunchedBefore = UserDefaults.standard.string(forKey: lastPhotoKey) != nil

    // Read the previous-launch marker before recording this launch’s photo.
    static let currentLaunch: HomePhoto = {
        _ = hasLaunchedBefore
        return advance(in: .standard)
    }()

    static func advance(in defaults: UserDefaults) -> HomePhoto {
        let lastIndex = catalog.firstIndex { $0.id == defaults.string(forKey: lastPhotoKey) }
        let photo = catalog[((lastIndex ?? -1) + 1) % catalog.count]
        defaults.set(photo.id, forKey: lastPhotoKey)
        return photo
    }
}

struct HomePhotoCredits: View {
    var body: some View {
        List {
            ForEach(HomeCoursePhoto.catalog + StarterBird.catalog.map(\.photo)) { photo in
                Section {
                    Text(verbatim: photo.credit)
                    Link((photo.sourceFile as NSString).deletingPathExtension.replacingOccurrences(of: "_", with: " "),
                         destination: photo.sourceURL)
                    Link(photo.licenseName, destination: photo.licenseURL)
                } header: {
                    Text(verbatim: photo.title)
                }
            }
            Text("The photos are resized as needed and cropped to fit the Home banner and bird tiles.")
                .font(.footnote)
                .foregroundStyle(HomeView.Palette.sage)
        }
        .scrollContentBackground(.hidden)
        .background(HomeView.Palette.ivory)
        .navigationTitle("Photo Credits")
        .navigationBarTitleDisplayMode(.inline)
    }
}
