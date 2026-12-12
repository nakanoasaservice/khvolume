import AppKit
import SwiftUI

@MainActor
final class VolumeHUDController {
    private let store: SpeakerStore
    private var panel: NSPanel?
    private var hideTask: Task<Void, Never>?
    private var isVisible = false

    private let hideDelay: Duration = .milliseconds(1_500)
    private let slideOffset: CGFloat = 10
    /// From the capsule to the menu bar and to the edge of the screen. The panel is larger than the
    /// capsule by `VolumeHUDView.margin` on every side.
    private let menuBarGap: CGFloat = 8
    private let screenEdgeMargin: CGFloat = 8

    init(store: SpeakerStore) {
        self.store = store
    }

    /// Shows or refreshes the HUD. Content updates reactively from `SpeakerStore`.
    func present() {
        guard NSApp.keyWindow == nil else { return }
        hideTask?.cancel()

        let panel = ensurePanel()
        panel.layoutIfNeeded()
        positionPanel(panel)

        if isVisible {
            panel.orderFrontRegardless()
            scheduleHide()
            return
        }

        isVisible = true
        panel.alphaValue = 0
        panel.orderFrontRegardless()

        let finalFrame = panel.frame
        panel.setFrame(
            NSRect(
                x: finalFrame.origin.x,
                y: finalFrame.origin.y + slideOffset,
                width: finalFrame.width,
                height: finalFrame.height
            ),
            display: false
        )

        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.22
            context.timingFunction = CAMediaTimingFunction(name: .easeOut)
            panel.animator().alphaValue = 1
            panel.animator().setFrame(finalFrame, display: true)
        }

        scheduleHide()
    }

    private func ensurePanel() -> NSPanel {
        if let panel {
            return panel
        }

        let hostingView = NSHostingView(rootView: VolumeHUDView(store: store))
        hostingView.translatesAutoresizingMaskIntoConstraints = false

        // As large as the view asks for: the capsule and the clear space around it.
        let panel = NSPanel(
            contentRect: NSRect(origin: .zero, size: hostingView.fittingSize),
            styleMask: [.nonactivatingPanel, .borderless, .fullSizeContentView],
            backing: .buffered,
            defer: true
        )
        panel.isFloatingPanel = true
        panel.level = .popUpMenu
        panel.isOpaque = false
        panel.backgroundColor = .clear
        // Liquid Glass comes with its own shadow. The material used before macOS 26 has none.
        if #available(macOS 26, *) {
            panel.hasShadow = false
        } else {
            panel.hasShadow = true
        }
        panel.hidesOnDeactivate = false
        panel.isMovableByWindowBackground = false
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]

        panel.contentView = hostingView
        self.panel = panel
        return panel
    }

    private func positionPanel(_ panel: NSPanel) {
        guard let screen = targetScreen() else { return }

        panel.layoutIfNeeded()
        let size = panel.frame.size
        let visible = screen.visibleFrame
        let x = visible.maxX - screenEdgeMargin + VolumeHUDView.margin - size.width
        let y = visible.maxY - menuBarGap + VolumeHUDView.margin - size.height

        panel.setFrame(
            NSRect(x: x, y: y, width: size.width, height: size.height),
            display: false
        )
    }

    /// Prefer the screen under the cursor; fall back to the menu bar screen.
    private func targetScreen() -> NSScreen? {
        let mouse = NSEvent.mouseLocation
        if let screen = NSScreen.screens.first(where: { $0.frame.contains(mouse) }) {
            return screen
        }
        return NSScreen.main ?? NSScreen.screens.first
    }

    private func scheduleHide() {
        hideTask = Task { @MainActor [weak self, hideDelay] in
            try? await Task.sleep(for: hideDelay)
            guard !Task.isCancelled else { return }
            self?.hideAnimated()
        }
    }

    private func hideAnimated() {
        guard let panel, isVisible else { return }
        // Cleared before the fade, so a key press during it shows the panel again.
        isVisible = false

        let startFrame = panel.frame
        let endFrame = NSRect(
            x: startFrame.origin.x,
            y: startFrame.origin.y + slideOffset,
            width: startFrame.width,
            height: startFrame.height
        )

        NSAnimationContext.runAnimationGroup({ context in
            context.duration = 0.18
            context.timingFunction = CAMediaTimingFunction(name: .easeIn)
            panel.animator().alphaValue = 0
            panel.animator().setFrame(endFrame, display: true)
        }, completionHandler: { [weak self] in
            Task { @MainActor in
                guard self?.isVisible == false else { return }
                panel.orderOut(nil)
            }
        })
    }
}
