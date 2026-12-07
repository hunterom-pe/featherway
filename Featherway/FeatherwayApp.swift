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
            HomeView()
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
