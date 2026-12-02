import Foundation
import Testing
@testable import Shott

struct SharedContainerTests {
    /// Unit tests run unsigned, so the group is missing. The fallback must still give working defaults and a folder,
    /// because the stores and the editor read them at launch.
    @Test func fallsBackWhenTheGroupIsUnavailable() {
        let key = "SharedContainerTests.\(UUID().uuidString)"
        SharedContainer.defaults.set("kept", forKey: key)
        defer { SharedContainer.defaults.removeObject(forKey: key) }
        #expect(SharedContainer.defaults.string(forKey: key) == "kept")
        #expect(!SharedContainer.directory.path.isEmpty)
    }

    @Test func theStoresLiveUnderTheSharedFolder() {
        #expect(PhotoBackdropStore.shared.fileURL(UUID().uuidString).path.hasPrefix(SharedContainer.directory.path))
        #expect(RecentStore.shared.thumbnailURL(UUID()).path.hasPrefix(SharedContainer.directory.path))
    }
}
