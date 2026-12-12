import Foundation

/// What the keys do to the speakers: the shortcuts recorded in the settings and the keyboard's
/// volume keys. An input to the store, like the views, with the HUD as its feedback.
@MainActor
final class KeyInput {
    enum Direction: Equatable {
        case up
        case down
    }

    private let store: SpeakerStore
    /// Delay before hold-to-repeat; release within this window counts as a single step.
    private let holdThreshold: Duration
    /// Repeat interval while held.
    private let repeatInterval: Duration
    /// Called after every step and every mute, to show the HUD.
    private let showHUD: () -> Void
    private var activeDirection: Direction?
    private var repeatTask: Task<Void, Never>?

    init(
        store: SpeakerStore,
        holdThreshold: Duration = .milliseconds(350),
        repeatInterval: Duration = .milliseconds(90),
        showHUD: @escaping () -> Void
    ) {
        self.store = store
        self.holdThreshold = holdThreshold
        self.repeatInterval = repeatInterval
        self.showHUD = showHUD
    }

    // MARK: - Shortcuts

    /// A volume shortcut going down: one step at once and, while it is held, more on a timer.
    func shortcutDown(_ direction: Direction) {
        if activeDirection == direction {
            return
        }
        stopRepeat()
        activeDirection = direction
        applyStep(direction)
        startRepeatIfStillHeld()
    }

    func shortcutUp(_ direction: Direction) {
        guard activeDirection == direction else { return }
        activeDirection = nil
        stopRepeat()
    }

    /// The HUD shows once the speakers have answered.
    func toggleMute() {
        Task {
            await store.toggleMute()
            showHUD()
        }
    }

    // MARK: - Volume keys

    /// A keyboard volume key acts when it goes down, as it does for the Mac's own volume. The
    /// system sends the key again and again while it is held, and each time is one step, so
    /// nothing is kept running here: a key release that never arrives cannot leave the level
    /// climbing. Mute acts on the first of them only.
    func volumeKey(_ event: VolumeKeyEvent) {
        guard event.isDown else { return }
        switch event.key {
        case .up: applyStep(.up)
        case .down: applyStep(.down)
        case .mute: if !event.isRepeat { toggleMute() }
        }
    }

    // MARK: - Steps

    private func applyStep(_ direction: Direction) {
        let step = store.config.levelStep
        switch direction {
        case .up:
            store.adjustLevel(by: step)
        case .down:
            store.adjustLevel(by: -step)
        }
        showHUD()
    }

    private func startRepeatIfStillHeld() {
        repeatTask?.cancel()
        guard let heldDirection = activeDirection else { return }
        repeatTask = Task { @MainActor [weak self, holdThreshold, repeatInterval] in
            try? await Task.sleep(for: holdThreshold)
            while !Task.isCancelled, self?.activeDirection == heldDirection {
                self?.applyStep(heldDirection)
                try? await Task.sleep(for: repeatInterval)
            }
        }
    }

    private func stopRepeat() {
        repeatTask?.cancel()
        repeatTask = nil
    }
}
