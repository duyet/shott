import AppIntents

struct ShottShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: EditInShottIntent(),
            phrases: [
                "Edit in \(.applicationName)",
                "Edit a screenshot in \(.applicationName)",
            ],
            shortTitle: "Edit in Shott",
            systemImageName: "wand.and.stars"
        )
    }
}
