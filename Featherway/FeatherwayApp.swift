import SwiftUI

@main
struct FeatherwayApp: App {
    var body: some Scene {
        WindowGroup {
            FeatherwayRootView()
                .preferredColorScheme(.light)
        }
    }
}

private struct FeatherwayRootView: View {
    @State private var showingIntro = true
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

    // Lazy process-wide selection keeps relaunch behavior independent of SwiftUI view updates.
    static let currentLaunch = advance(in: .standard)

    static func advance(in defaults: UserDefaults) -> HomePhoto {
        let key = "lastHomeCoursePhoto"
        let lastIndex = catalog.firstIndex { $0.id == defaults.string(forKey: key) }
        let photo = catalog[((lastIndex ?? -1) + 1) % catalog.count]
        defaults.set(photo.id, forKey: key)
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
