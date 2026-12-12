import AppKit

/// Takes the keyboard's volume keys before the system acts on them. Abstracted so tests need
/// neither the keys nor the Accessibility permission.
@MainActor
protocol VolumeKeyTap: AnyObject {
    /// Called for every volume key event while installed; the system never sees these events.
    var onKey: (@MainActor (VolumeKeyEvent) -> Void)? { get set }

    /// Starts taking the keys. False when the system refuses, as it does without the
    /// Accessibility permission.
    func install() -> Bool

    /// Gives the keys back to the system.
    func remove()
}

/// An event tap on system-defined events, the kind media keys arrive as. A Carbon hotkey, which
/// the app's other shortcuts use, cannot be registered for them.
///
/// The tap sees nothing but that kind of event, so the app can hold up neither typing nor the
/// mouse. It lives as long as the app, so it is not removed on deinit.
final class SystemVolumeKeyTap: VolumeKeyTap {
    var onKey: (@MainActor (VolumeKeyEvent) -> Void)?

    private var port: CFMachPort?

    func install() -> Bool {
        guard port == nil else { return true }
        guard let port = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: CGEventMask(1) << NX_SYSDEFINED,
            callback: volumeKeyTapCallback,
            userInfo: Unmanaged.passUnretained(self).toOpaque()
        ) else { return false }
        // On the main run loop, so the callback runs on the main thread.
        CFRunLoopAddSource(CFRunLoopGetMain(), CFMachPortCreateRunLoopSource(nil, port, 0), .commonModes)
        CGEvent.tapEnable(tap: port, enable: true)
        self.port = port
        return true
    }

    func remove() {
        guard let port else { return }
        CGEvent.tapEnable(tap: port, enable: false)
        // Also takes the port's source off the run loop.
        CFMachPortInvalidate(port)
        self.port = nil
    }

    /// Whether `event` was a volume key, which is then kept from the system.
    fileprivate func take(_ event: CGEvent, type: CGEventType) -> Bool {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            // The system switched the tap off, and nothing else switches it back on.
            if let port { CGEvent.tapEnable(tap: port, enable: true) }
            return false
        }
        guard let key = NSEvent(cgEvent: event).flatMap(VolumeKeyEvent.init) else { return false }
        onKey?(key)
        return true
    }
}

/// A C function, as the event tap requires; `userInfo` is the tap it was installed by.
private func volumeKeyTapCallback(
    _: CGEventTapProxy,
    type: CGEventType,
    event: CGEvent,
    userInfo: UnsafeMutableRawPointer?
) -> Unmanaged<CGEvent>? {
    guard let userInfo else { return Unmanaged.passUnretained(event) }
    let tap = Unmanaged<SystemVolumeKeyTap>.fromOpaque(userInfo).takeUnretainedValue()
    // The tap's source is on the main run loop, so this is the main thread already and the event
    // goes to no other.
    nonisolated(unsafe) let event = event
    let isTaken = MainActor.assumeIsolated { tap.take(event, type: type) }
    // Returning nil is what keeps the event from the system.
    return isTaken ? nil : Unmanaged.passUnretained(event)
}
