import CoreTransferable
import Photos
import SwiftUI
import UIKit
import UniformTypeIdentifiers

enum ExportResult {
    case copied, saved, photosDenied, saveFailed
}

/// Copy is the primary action: it renders full resolution, so it shows progress and ignores repeat taps.
struct ExportBar: View {
    let model: EditorModel
    let onResult: (ExportResult) -> Void

    @Environment(PurchaseStore.self) private var store
    @State private var isCopying = false
    @State private var isSaving = false

    private var isLocked: Bool { !store.isPro && !requiresPro(model.document).isEmpty }

    var body: some View {
        HStack(spacing: 12) {
            Button {
                save()
            } label: {
                Group {
                    if isSaving {
                        ProgressView()
                    } else {
                        Image(systemName: "square.and.arrow.down")
                    }
                }
                .font(.title3.weight(.medium))
                .frame(width: 52, height: 52)
            }
            .buttonStyle(.glass)
            .buttonBorderShape(.circle)
            .disabled(isSaving)
            .accessibilityLabel("Save to Photos")
            .accessibilityIdentifier("export.save")

            Button {
                copy()
            } label: {
                HStack(spacing: 8) {
                    if isCopying {
                        ProgressView()
                            .tint(.white)
                    } else {
                        Image(systemName: isLocked ? "lock.fill" : "doc.on.doc.fill")
                    }
                    Text("Copy")
                }
                .font(.headline)
                .frame(maxWidth: .infinity, minHeight: 52)
            }
            .buttonStyle(.glassProminent)
            .buttonBorderShape(.capsule)
            .disabled(isCopying)
            .accessibilityIdentifier("export.copy")

            share
                .buttonStyle(.glass)
                .buttonBorderShape(.circle)
                .accessibilityLabel("Share")
                .accessibilityIdentifier("export.share")
        }
    }

    @ViewBuilder private var share: some View {
        if isLocked {
            Button {
                store.authorize(model.document)
            } label: {
                shareLabel
            }
        } else {
            ShareLink(item: ShotPNG(document: model.document), preview: sharePreview) { shareLabel }
        }
    }

    private var shareLabel: some View {
        Image(systemName: "square.and.arrow.up")
            .font(.title3.weight(.medium))
            .frame(width: 52, height: 52)
    }

    private var sharePreview: SharePreview<Image, Never> {
        if let preview = model.preview {
            SharePreview("Screenshot", image: Image(decorative: preview, scale: 1))
        } else {
            SharePreview("Screenshot", image: Image(systemName: "photo"))
        }
    }

    private func copy() {
        guard !isCopying, store.authorize(model.document) else { return }
        isCopying = true
        Task {
            let png = await model.exportPNG()
            UIPasteboard.general.setData(png, forPasteboardType: UTType.png.identifier)
            isCopying = false
            onResult(.copied)
        }
    }

    private func save() {
        guard !isSaving, store.authorize(model.document) else { return }
        isSaving = true
        Task {
            let png = await model.exportPNG()
            let result = await PhotoLibrary.add(png)
            isSaving = false
            onResult(result)
        }
    }
}

enum PhotoLibrary {
    /// Add-only access: Shott never reads the library to save.
    static func add(_ png: Data) async -> ExportResult {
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

/// Renders only when the share sheet asks for the data, at full resolution.
struct ShotPNG: Transferable {
    let document: ShotDocument

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .png) { shot in
            Exporter.pngData(Renderer.render(shot.document))
        }
        .suggestedFileName("Shott.png")
    }
}
