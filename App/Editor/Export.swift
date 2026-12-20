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

/// Share could not keep the edit, so it must not render a file or report an export.
struct ShareKeepError: Error {}

struct ShotPNG: Transferable {
    let save: @MainActor @Sendable () async -> Bool
    let document: @MainActor @Sendable () -> ShotDocument
    let render: @Sendable (ShotDocument) async throws -> Data
    let onExport: @MainActor @Sendable () -> Void
    let onKeepFailed: @MainActor @Sendable () -> Void
    let onRenderFailed: @MainActor @Sendable (Error) -> Void

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .png) { shot in
            // Recent is written before the full-size render. In the share extension that render can end the process.
            guard await shot.save() else {
                await shot.onKeepFailed()
                throw ShareKeepError()
            }
            let document = await shot.document()
            do {
                let png = try await shot.render(document)
                await shot.onExport()
                return png
            } catch {
                // The keep already finished. Leave that Recent, and do not report a share that never left.
                await shot.onRenderFailed(error)
                throw error
            }
        }
        .suggestedFileName("Shott.png")
    }
}
