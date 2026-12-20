import SwiftUI

@main
struct ShottApp: App {
    @Environment(\.scenePhase) private var scenePhase

    init() {
        if ProcessInfo.processInfo.arguments.contains("-uitest") {
            UIView.setAnimationsEnabled(false)
            if let id = Bundle.main.bundleIdentifier {
                UserDefaults.standard.removePersistentDomain(forName: id)
            }
            SharedContainer.resetDefaults()
        }
        if let postHog = PostHogAnalytics.make() { Analytics.shared.attach(postHog) }
        if let googleAnalytics = GoogleAnalytics.configure() { Analytics.shared.attach(googleAnalytics) }
        CrashReporter.shared.start()
        RecentStore.startWatchingOtherProcesses()
        Task.detached(priority: .utility) { Raster.warmUp() }
    }

    var body: some Scene {
        WindowGroup {
            HomeView()
                .tint(Theme.ink)
                .onChange(of: scenePhase, initial: true) { _, phase in handle(phase) }
        }
    }

    private func handle(_ phase: ScenePhase) {
        switch phase {
        case .active:
            Analytics.shared.reloadAnswer()
            Analytics.shared.appDidBecomeActive()
        case .background:
            // Both SDKs send what they hold when the app goes to the background.
            Analytics.shared.appDidEnterBackground()
        default:
            break
        }
    }
}
