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
            "Shott can only see the photos you selected, and none of them is a screenshot. Allow access to all photos in Settings to open your latest screenshot, or use Photos to pick one."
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

/// What VoiceOver reads after an entry tile's label, so a preview or an empty clipboard is not only visual.
enum EntryTileValue {
    static func latest(hasPreview: Bool, isNew: Bool) -> String {
        [isNew ? "New screenshot" : nil, hasPreview ? "Preview shown" : nil]
            .compactMap { $0 }
            .joined(separator: ", ")
    }

    static func paste(hasImage: Bool) -> String {
        hasImage ? "" : "No image on the clipboard"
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
    /// A small preview of the newest screenshot for the Home tile. Only set while read access is already granted.
    private(set) var thumbnail: UIImage?

    private static let thumbnailSide: CGFloat = 512

    private let defaults: UserDefaults
    private var thumbnailAssetID: String?
    private var thumbnailTask: Task<Void, Never>?

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    private var lastOpened: Date? { defaults.object(forKey: Self.lastOpenedKey) as? Date }

    /// Never prompts. Updates `hasNewScreenshot` and `thumbnail` only when read access was already granted.
    func refresh() {
        guard PhotosAccess(PHPhotoLibrary.authorizationStatus(for: .readWrite)).canRead else {
            hasNewScreenshot = false
            clearThumbnail()
            return
        }
        let asset = Self.newestScreenshot()
        hasNewScreenshot = LatestScreenshotDates.isNew(asset?.creationDate, since: lastOpened)
        guard let asset else {
            clearThumbnail()
            return
        }
        guard asset.localIdentifier != thumbnailAssetID || thumbnail == nil else { return }
        thumbnailTask?.cancel()
        thumbnailAssetID = asset.localIdentifier
        thumbnailTask = Task {
            let image = await Self.thumbnail(for: asset)
            guard !Task.isCancelled, thumbnailAssetID == asset.localIdentifier else { return }
            thumbnail = image
        }
    }

    private func clearThumbnail() {
        thumbnailTask?.cancel()
        thumbnailTask = nil
        thumbnailAssetID = nil
        thumbnail = nil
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

    private struct ImageBox: @unchecked Sendable {
        let image: UIImage?
    }

    /// One callback only: no network, a fast resize, and no degraded first pass.
    private static func thumbnail(for asset: PHAsset) async -> UIImage? {
        let options = PHImageRequestOptions()
        options.deliveryMode = .highQualityFormat
        options.resizeMode = .fast
        options.isNetworkAccessAllowed = false
        let side = thumbnailSide
        let box = await withCheckedContinuation { (continuation: CheckedContinuation<ImageBox, Never>) in
            PHImageManager.default().requestImage(
                for: asset, targetSize: CGSize(width: side, height: side), contentMode: .aspectFill, options: options
            ) { image, _ in
                continuation.resume(returning: ImageBox(image: image))
            }
        }
        return box.image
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
