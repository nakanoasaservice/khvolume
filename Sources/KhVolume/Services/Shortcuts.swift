import KeyboardShortcuts

/// No shortcut is set until the user records one in the settings: the keyboard's volume keys
/// are the default way in, and an app should not take key combinations nobody asked it to.
/// Versions up to 1.2.1 set ⌥=, ⌥- and ⌃⌥M at first launch; whoever has those keeps them.
extension KeyboardShortcuts.Name {
    static let volumeUp = Self("volumeUp")
    static let volumeDown = Self("volumeDown")
    static let muteToggle = Self("muteToggle")
}

extension KeyInput {
    /// Gives the recorded shortcuts to this input. Their handlers keep it for the life of the app.
    func registerShortcuts() {
        KeyboardShortcuts.onKeyDown(for: .volumeUp) { self.shortcutDown(.up) }
        KeyboardShortcuts.onKeyUp(for: .volumeUp) { self.shortcutUp(.up) }
        KeyboardShortcuts.onKeyDown(for: .volumeDown) { self.shortcutDown(.down) }
        KeyboardShortcuts.onKeyUp(for: .volumeDown) { self.shortcutUp(.down) }
        KeyboardShortcuts.onKeyUp(for: .muteToggle) { self.toggleMute() }
    }
}
