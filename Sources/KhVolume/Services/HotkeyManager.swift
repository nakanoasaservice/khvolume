import AppKit
import Foundation
import KeyboardShortcuts

/// No shortcut is set until the user records one in the settings: the keyboard's volume keys
/// are the default way in, and an app should not take key combinations nobody asked it to.
/// Versions up to 1.2.1 set ⌥=, ⌥- and ⌃⌥M at first launch; whoever has those keeps them.
extension KeyboardShortcuts.Name {
    static let volumeUp = Self("volumeUp")
    static let volumeDown = Self("volumeDown")
    static let muteToggle = Self("muteToggle")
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
