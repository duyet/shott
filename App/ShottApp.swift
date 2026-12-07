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
        PostHogConfiguration.setup()
        Analytics.shared.start()
        if let googleAnalytics = GoogleAnalytics.configure() { Analytics.shared.attach(googleAnalytics) }
        CrashReporter.shared.start()
        PostHogLog.applicationReady()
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
            Analytics.shared.appDidEnterBackground()
            PostHogLog.applicationEnteredBackground()
            // The request gets a few seconds of background time, so the batch is not lost with the suspend.
            let task = UIApplication.shared.beginBackgroundTask(withName: "analytics-flush")
            Task {
                await Analytics.shared.flush()
                UIApplication.shared.endBackgroundTask(task)
            }
        default:
            break
        }
    }
}
