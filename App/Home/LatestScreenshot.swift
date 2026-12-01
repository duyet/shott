import Foundation
import Observation
import Photos
import SwiftUI

enum PhotosAccess: Equatable {
    case undetermined, full, limited, denied

    init(_ status: PHAuthorizationStatus) {
        switch status {
        case .notDetermined: self = .undetermined
        case .authorized: self = .full
        case .limited: self = .limited
        case .denied, .restricted: self = .denied
        @unknown default: self = .denied
        }
    }

    var canRead: Bool { self == .full || self == .limited }
}

enum LatestScreenshotIssue: Equatable {
    case denied
    case limitedEmpty
    case noScreenshot
    case loadFailed

    var message: String {
        switch self {
        case .denied:
            "Shott needs access to your photos to open your latest screenshot. Allow it in Settings, or paste or pick a screenshot instead."
        case .limitedEmpty:
            "Shott can only see the photos you selected, and none of them is a screenshot. Allow access to all photos in Settings to open your latest screenshot."
        case .noScreenshot:
            "No screenshots found in your photo library."
        case .loadFailed:
            "Could not load your latest screenshot. Try again, or pick it from Photos."
        }
    }

    var offersSettings: Bool { self == .denied || self == .limitedEmpty }

    static func issue(access: PhotosAccess, foundScreenshot: Bool) -> LatestScreenshotIssue? {
        switch access {
        case .undetermined: nil
        case .denied: .denied
        case .full: foundScreenshot ? nil : .noScreenshot
        case .limited: foundScreenshot ? nil : .limitedEmpty
        }
    }
}

enum LatestScreenshotDates {
    static func isNew(_ screenshot: Date?, since lastOpened: Date?) -> Bool {
        guard let screenshot else { return false }
        guard let lastOpened else { return true }
        return screenshot > lastOpened
    }
}

/// The newest screenshot in the photo library. Asks for read access only inside `open()`, which the Home hero calls on tap.
@MainActor
@Observable
final class LatestScreenshot {
    private static let lastOpenedKey = "latestScreenshot.lastOpened"

    private(set) var issue: LatestScreenshotIssue?
    private(set) var isLoading = false
    private(set) var hasNewScreenshot = false

    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    private var lastOpened: Date? { defaults.object(forKey: Self.lastOpenedKey) as? Date }

    /// Never prompts. Updates `hasNewScreenshot` only when read access was already granted.
    func refresh() {
        guard PhotosAccess(PHPhotoLibrary.authorizationStatus(for: .readWrite)).canRead else {
            hasNewScreenshot = false
            return
        }
        hasNewScreenshot = LatestScreenshotDates.isNew(Self.newestScreenshot()?.creationDate, since: lastOpened)
    }

    func open() async -> SourceImage? {
        isLoading = true
        defer { isLoading = false }

        var access = PhotosAccess(PHPhotoLibrary.authorizationStatus(for: .readWrite))
        if access == .undetermined {
            access = PhotosAccess(await PHPhotoLibrary.requestAuthorization(for: .readWrite))
        }
        guard access.canRead else {
            issue = LatestScreenshotIssue.issue(access: access, foundScreenshot: false)
            return nil
        }
        guard let asset = Self.newestScreenshot() else {
            issue = LatestScreenshotIssue.issue(access: access, foundScreenshot: false)
            return nil
        }
        guard let data = await Self.imageData(for: asset),
            let image = try? await Task.detached(operation: { try ImageLoader.decode(data) }).value
        else {
            issue = .loadFailed
            return nil
        }
        issue = nil
        hasNewScreenshot = false
        defaults.set(asset.creationDate ?? Date(), forKey: Self.lastOpenedKey)
        return SourceImage(image)
    }

    private static func newestScreenshot() -> PHAsset? {
        let options = PHFetchOptions()
        options.predicate = NSPredicate(
            format: "(mediaSubtypes & %d) != 0", PHAssetMediaSubtype.photoScreenshot.rawValue)
        options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]
        options.fetchLimit = 1
        return PHAsset.fetchAssets(with: .image, options: options).firstObject
    }

    private static func imageData(for asset: PHAsset) async -> Data? {
        let options = PHImageRequestOptions()
        options.version = .current
        options.deliveryMode = .highQualityFormat
        options.isNetworkAccessAllowed = true
        return await withCheckedContinuation { continuation in
            PHImageManager.default().requestImageDataAndOrientation(for: asset, options: options) { data, _, _, _ in
                continuation.resume(returning: data)
            }
        }
    }
}

/// The message and Settings link for a failed `LatestScreenshot.open()`. Home shows it under the hero.
struct LatestScreenshotNotice: View {
    let issue: LatestScreenshotIssue

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(issue.message)
                .font(.footnote)
                .foregroundStyle(.secondary)
            if issue.offersSettings, let url = URL(string: UIApplication.openSettingsURLString) {
                Link("Open Settings", destination: url)
                    .font(.footnote.weight(.semibold))
            }
        }
    }
}
