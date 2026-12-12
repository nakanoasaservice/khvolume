import AppKit
import SwiftUI

/// Captures arrow keys and Return in the MenuBarExtra popover.
struct PopoverKeyboardHandler: NSViewRepresentable {
    let onMoveUp: () -> Void
    let onMoveDown: () -> Void
    let onActivate: () -> Void

    func makeNSView(context _: Context) -> PopoverKeyView {
        let view = PopoverKeyView()
        view.onMoveUp = onMoveUp
        view.onMoveDown = onMoveDown
        view.onActivate = onActivate
        return view
    }

    func updateNSView(_ nsView: PopoverKeyView, context _: Context) {
        nsView.onMoveUp = onMoveUp
        nsView.onMoveDown = onMoveDown
        nsView.onActivate = onActivate
        if nsView.window?.firstResponder !== nsView {
            DispatchQueue.main.async {
                nsView.window?.makeFirstResponder(nsView)
            }
        }
    }
}

final class PopoverKeyView: NSView {
    var onMoveUp: (() -> Void)?
    var onMoveDown: (() -> Void)?
    var onActivate: (() -> Void)?

    override var acceptsFirstResponder: Bool { true }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        guard window != nil else { return }
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            window?.makeFirstResponder(self)
        }
    }

    override func keyDown(with event: NSEvent) {
        switch event.specialKey {
        case .upArrow:
            onMoveUp?()
        case .downArrow:
            onMoveDown?()
        // Return, and Enter on the number pad.
        case .carriageReturn, .enter:
            onActivate?()
        default:
            super.keyDown(with: event)
        }
    }
}
