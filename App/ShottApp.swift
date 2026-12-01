import SwiftUI

@main
struct ShottApp: App {
    @State private var store = PurchaseStore()

    var body: some Scene {
        WindowGroup {
            HomeView()
                .environment(store)
        }
    }
}
