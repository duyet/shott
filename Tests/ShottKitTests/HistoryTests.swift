import Testing
@testable import Shott

struct HistoryTests {
    private func makeHistory() -> History { History(RenderFixture.document()) }

    @Test func undoAndRedoRestoreEquatableSnapshots() {
        var history = makeHistory()
        let original = history.current
        history.apply { $0.backdrop = Backdrop(padding: 0.1) }
        let withBackdrop = history.current
        history.apply { $0.activeImage.crop = PixelRect(x: 0, y: 0, width: 50, height: 50) }
        let cropped = history.current

        history.undo()
        #expect(history.current == withBackdrop)
        history.undo()
        #expect(history.current == original)
        #expect(!history.canUndo && history.canRedo)

        history.redo()
        history.redo()
        #expect(history.current == cropped)
        #expect(history.canUndo && !history.canRedo)
    }

    @Test func aNewChangeAfterUndoClearsRedo() {
        var history = makeHistory()
        history.apply { $0.backdrop = Backdrop() }
        history.undo()
        history.apply { $0.activeImage.crop = PixelRect(x: 1, y: 1, width: 10, height: 10) }
        #expect(!history.canRedo)
    }

    @Test func aChangeThatChangesNothingAddsNoUndoStep() {
        var history = makeHistory()
        history.apply { $0.backdrop = nil }
        #expect(!history.canUndo)
    }

    @Test func undoAndRedoOnEmptyStacksDoNothing() {
        var history = makeHistory()
        let original = history.current
        history.undo()
        history.redo()
        #expect(history.current == original)
    }

    @Test func snapshotsShareTheSourceImage() {
        var history = makeHistory()
        let source = history.current.activeImage.source
        for i in 1...5 {
            history.apply {
                $0.activeImage.redactions.append(
                    Redaction(rect: PixelRect(x: i, y: i, width: 4, height: 4), style: .erase))
            }
        }
        #expect(history.current.activeImage.source === source)
        while history.canUndo {
            history.undo()
            #expect(history.current.activeImage.source === source)
        }
    }
}
