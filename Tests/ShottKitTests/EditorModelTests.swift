import CoreGraphics
import Foundation
import Testing
@testable import Shott

@MainActor
struct EditorModelTests {
    private func makeSource(width: Int = 40, height: Int = 80) throws -> SourceImage {
        let space = try #require(CGColorSpace(name: CGColorSpace.sRGB))
        let context = try #require(
            CGContext(
                data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.setFillColor(red: 0.2, green: 0.4, blue: 0.8, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        return SourceImage(try #require(context.makeImage()))
    }

    private func makeDefaults() throws -> UserDefaults {
        try #require(UserDefaults(suiteName: "EditorModelTests.\(UUID().uuidString)"))
    }

    @Test func aSliderDragIsOneUndoStep() throws {
        let model = EditorModel(source: try makeSource(), defaults: try makeDefaults())
        model.open(.backdrop)
        let before = try #require(model.document.backdrop).shadow

        model.beginGesture()
        for shadow in [0.2, 0.5, 0.9] {
            model.apply { $0.backdrop?.shadow = shadow }
        }
        #expect(model.document.backdrop?.shadow == 0.9)
        model.endGesture()

        model.undo()
        #expect(model.document.backdrop?.shadow == before)
        model.undo()
        #expect(model.document.backdrop == nil)
        #expect(!model.canUndo)
        model.redo()
        model.redo()
        #expect(model.document.backdrop?.shadow == 0.9)
    }

    @Test func aScreenshotOpensWithoutABackdropUntilOneIsSetAsDefault() throws {
        let defaults = try makeDefaults()
        let first = EditorModel(source: try makeSource(), defaults: defaults)
        #expect(first.document.backdrop == nil)

        first.open(.backdrop)
        first.apply {
            $0.backdrop?.padding = 0.12
            $0.backdrop?.fill = .solid(RGBA(1, 0, 0))
        }
        #expect(first.setBackdropAsDefault())

        let next = EditorModel(source: try makeSource(), defaults: defaults)
        #expect(next.document.backdrop == first.document.backdrop)
        #expect(!next.canUndo)

        next.clearDefaultBackdrop()
        #expect(EditorModel(source: try makeSource(), defaults: defaults).document.backdrop == nil)
    }

    @Test func removingTheBackdropShrinksOutputAndCanBeUndone() throws {
        let model = EditorModel(source: try makeSource(), defaults: try makeDefaults())
        model.open(.backdrop)
        let padded = model.outputSize
        #expect(padded.width > 40)

        model.removeBackdrop()
        #expect(model.outputSize == PixelSize(width: 40, height: 80))
        #expect(model.panel == nil)

        model.undo()
        #expect(model.outputSize == padded)
    }

    @Test func choosingACropAspectCropsTheOutput() throws {
        let model = EditorModel(source: try makeSource(width: 100, height: 200), defaults: try makeDefaults())
        model.open(.crop)
        model.setCropAspect(.square)
        model.panel = nil
        #expect(model.outputSize == PixelSize(width: 100, height: 100))

        model.resetCrop()
        #expect(model.outputSize == PixelSize(width: 100, height: 200))
    }
}
