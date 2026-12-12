import CoreTransferable
import Photos
import SwiftUI
import UniformTypeIdentifiers

enum SaveResult {
    case saved, photosDenied, saveFailed
}

enum PhotoLibrary {
    /// Add-only access: Shott never reads the library to save.
    static func add(_ png: Data) async -> SaveResult {
        let status = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
        guard status == .authorized || status == .limited else { return .photosDenied }
        do {
            try await PHPhotoLibrary.shared().performChanges {
                PHAssetCreationRequest.forAsset().addResource(with: .photo, data: png, options: nil)
            }
            return .saved
        } catch {
            return .saveFailed
        }
    }
}

struct ShotPNG: Transferable {
    let settledDocument: @MainActor @Sendable () async -> ShotDocument
    let render: @Sendable (ShotDocument) async throws -> Data
    let onExport: @MainActor @Sendable () -> Void

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .png) { shot in
            let document = await shot.settledDocument()
            let png = try await shot.render(document)
            await shot.onExport()
            return png
        }
        .suggestedFileName("Shott.png")
    }
}
