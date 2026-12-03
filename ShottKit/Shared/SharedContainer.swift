import Foundation

/// The App Group the app and the "Edit in Shott" share extension both belong to. Settings, Recent edits and picked
/// backdrop photos live here, so the extension sees and changes the same things as the app.
///
/// Where the group is unavailable (unit tests, a simulator build with no signing) everything falls back to the
/// process's own `.standard` defaults and Application Support, so nothing crashes and nothing is shared.
enum SharedContainer {
    static let groupID = "group.oneni.shott.app"

    /// The group's folder, or nil without the entitlement.
    private static let groupURL = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: groupID)

    /// The group's preferences. Read the same settings from here in both targets. UserDefaults is thread-safe.
    nonisolated(unsafe) static let defaults: UserDefaults = {
        guard groupURL != nil, let suite = UserDefaults(suiteName: groupID) else { return .standard }
        return suite
    }()

    /// The root for the files both targets share.
    static let directory: URL = groupURL ?? URL.applicationSupportDirectory

    /// True in the "Edit in Shott" share extension. An extension cannot open a link or the Settings app, so the
    /// editor leaves those buttons out there.
    static let isExtension = isExtensionBundle(Bundle.main.bundleURL)

    static func isExtensionBundle(_ url: URL) -> Bool { url.pathExtension == "appex" }

    /// Clears the shared settings, for `-uitest` launches. Without the group, the app's own defaults are the shared ones.
    static func resetDefaults() {
        if groupURL != nil {
            defaults.removePersistentDomain(forName: groupID)
        } else if let id = Bundle.main.bundleIdentifier {
            defaults.removePersistentDomain(forName: id)
        }
    }
}

extension URL {
    /// Keeps a folder out of iCloud and computer backups. Recent edits hold each screenshot as it was before anything
    /// was hidden, so those copies stay on this iPhone.
    func excludeFromBackup() throws {
        var url = self
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try url.setResourceValues(values)
    }
}
