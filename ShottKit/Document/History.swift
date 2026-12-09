import Foundation

struct History {
    private(set) var current: ShotDocument
    private var undoStack: [ShotDocument] = []
    private var redoStack: [ShotDocument] = []

    init(_ doc: ShotDocument) { current = doc }

    var canUndo: Bool { !undoStack.isEmpty }
    var canRedo: Bool { !redoStack.isEmpty }

    /// A change that leaves the document equal to before is dropped, so a slider released on its start value adds no undo step.
    mutating func apply(_ change: (inout ShotDocument) -> Void) {
        var next = current
        change(&next)
        guard next != current else { return }
        undoStack.append(current)
        current = next
        redoStack.removeAll()
    }

    /// Changes the current document without a new undo step, for a result that belongs to the step just made.
    mutating func amend(_ change: (inout ShotDocument) -> Void) {
        change(&current)
    }

    /// Makes another screenshot the active one. Not an edit, so it adds no undo step. Undo goes back to the
    /// screenshot that was active when the step was made.
    mutating func activate(_ imageID: UUID) {
        current.activate(imageID)
    }

    mutating func undo() {
        guard let previous = undoStack.popLast() else { return }
        redoStack.append(current)
        current = previous
    }

    mutating func redo() {
        guard let next = redoStack.popLast() else { return }
        undoStack.append(current)
        current = next
    }
}
