import SwiftUI

@main
struct ShottApp: App {
    @State private var store = PurchaseStore()

    init() {
        if ProcessInfo.processInfo.arguments.contains("-uitest") {
            UIView.setAnimationsEnabled(false)
            if let id = Bundle.main.bundleIdentifier {
                UserDefaults.standard.removePersistentDomain(forName: id)
            }
        }
    }

    var body: some Scene {
        WindowGroup {
            HomeView()
                .environment(store)
                .tint(Theme.ink)
        }
    }
}
