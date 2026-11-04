import UIKit

/// A two-finger tap undoes and a three-finger tap redoes, and the session hears of every change to the history.
final class UndoGestures: NSObject {
    private let session: EditorSession

    init(session: EditorSession) {
        self.session = session
        super.init()
        // PencilKit closes an undo group after the stroke's change reaches the delegate, so the history is read
        // from the undo manager's own notifications rather than from drawing changes.
        let undoHistoryChanges: [Notification.Name] = [
            .NSUndoManagerCheckpoint,
            .NSUndoManagerDidCloseUndoGroup,
            .NSUndoManagerDidUndoChange,
            .NSUndoManagerDidRedoChange,
        ]
        for name in undoHistoryChanges {
            NotificationCenter.default.addObserver(
                self,
                selector: #selector(undoHistoryDidChange),
                name: name,
                object: session.undoManager
            )
        }
    }

    func install(on view: UIView) {
        addFingerTap(to: view, touches: 2, action: #selector(undoTapped))
        addFingerTap(to: view, touches: 3, action: #selector(redoTapped))
    }

    private func addFingerTap(to view: UIView, touches: Int, action: Selector) {
        let tap = UITapGestureRecognizer(target: self, action: action)
        tap.numberOfTouchesRequired = touches
        tap.allowedTouchTypes = PageStackView.directTouchTypes
        view.addGestureRecognizer(tap)
    }

    @objc private func undoHistoryDidChange() {
        session.undoHistoryDidChange()
    }

    @objc private func undoTapped() {
        if session.undoManager.canUndo {
            session.undoManager.undo()
        }
    }

    @objc private func redoTapped() {
        if session.undoManager.canRedo {
            session.undoManager.redo()
        }
    }
}
