import AppKit
import Foundation
import KeyboardShortcuts

extension KeyboardShortcuts.Name {
    static let volumeUp = Self("volumeUp", initial: .init(.equal, modifiers: [.option]))
    static let volumeDown = Self("volumeDown", initial: .init(.minus, modifiers: [.option]))
    static let muteToggle = Self("muteToggle", initial: .init(.m, modifiers: [.control, .option]))
}

/// The global hotkeys and the keyboard's volume keys: an input to the store, like the views,
/// with the HUD as their feedback.
@MainActor
final class HotkeyManager {
    private let store: SpeakerStore
    private let volumeKeys: VolumeKeys
    private let volumeInteraction: HotkeyVolumeInteraction
    private let volumeHUD: VolumeHUDController

    init(store: SpeakerStore, volumeKeys: VolumeKeys) {
        let volumeHUD = VolumeHUDController(store: store)
        self.store = store
        self.volumeKeys = volumeKeys
        self.volumeHUD = volumeHUD
        volumeInteraction = HotkeyVolumeInteraction(store: store) { volumeHUD.present() }
    }

    func register() {
        KeyboardShortcuts.onKeyDown(for: .volumeUp) { [weak self] in
            self?.volumeInteraction.keyDown(.up)
        }
        KeyboardShortcuts.onKeyUp(for: .volumeUp) { [weak self] in
            self?.volumeInteraction.keyUp(.up)
        }

        KeyboardShortcuts.onKeyDown(for: .volumeDown) { [weak self] in
            self?.volumeInteraction.keyDown(.down)
        }
        KeyboardShortcuts.onKeyUp(for: .volumeDown) { [weak self] in
            self?.volumeInteraction.keyUp(.down)
        }

        KeyboardShortcuts.onKeyUp(for: .muteToggle) { [weak self] in
            self?.toggleMute()
        }

        volumeKeys.onKey = { [weak self] in self?.handle($0) }
    }

    /// A keyboard volume key acts when it goes down, as it does for the Mac's own volume.
    private func handle(_ event: VolumeKeyEvent) {
        guard event.isDown else { return }
        switch event.key {
        case .up: volumeInteraction.step(.up)
        case .down: volumeInteraction.step(.down)
        case .mute: if !event.isRepeat { toggleMute() }
        }
    }

    private func toggleMute() {
        Task {
            await store.toggleMute()
            volumeHUD.present()
        }
    }
}
