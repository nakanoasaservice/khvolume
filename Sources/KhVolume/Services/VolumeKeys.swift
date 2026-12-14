// `kAXTrustedCheckOptionPrompt` is a C global, which Swift 6 takes for shared mutable state.
@preconcurrency import ApplicationServices
import Observation
import OSLog

/// Gives the keyboard's volume keys to the speakers when the settings say so: always, or only
/// while the Mac plays sound through a chosen output device. The rest of the time the keys are
/// left to the Mac.
@Observable
@MainActor
final class VolumeKeys {
    enum Status: Equatable {
        /// The setting is off, so the keys are always the Mac's.
        case off
        /// The system lets the app take the keys only once the user allows it under Accessibility.
        case needsPermission
        /// The Mac plays through another device than the chosen one, so the keys are the Mac's for now.
        case standby
        /// The keys set the speakers' level.
        case active
    }

    private(set) var status: Status = .off
    /// The devices to choose from in the settings.
    private(set) var outputDevices: [AudioOutputDevice] = []
    /// Called for every volume key event while `status` is `.active`.
    @ObservationIgnored var onKey: (@MainActor (VolumeKeyEvent) -> Void)?

    private let store: SpeakerStore
    private let outputs: any AudioOutputMonitor
    private let tap: any VolumeKeyTap
    private let isTrusted: () -> Bool
    private let askForTrust: () -> Void
    private let permissionPollInterval: Duration
    private var permissionPoll: Task<Void, Never>?

    /// The default arguments are the real app's; tests pass their own.
    init(
        store: SpeakerStore,
        outputs: (any AudioOutputMonitor)? = nil,
        tap: (any VolumeKeyTap)? = nil,
        isTrusted: @escaping () -> Bool = { AXIsProcessTrusted() },
        askForTrust: @escaping () -> Void = VolumeKeys.showSystemPrompt,
        permissionPollInterval: Duration = .seconds(2)
    ) {
        self.store = store
        self.outputs = outputs ?? SystemAudioOutputMonitor()
        self.tap = tap ?? SystemVolumeKeyTap()
        self.isTrusted = isTrusted
        self.askForTrust = askForTrust
        self.permissionPollInterval = permissionPollInterval
    }

    /// Whether the setting is on. Off leaves the keys to the Mac.
    var isOn: Bool {
        store.config.volumeKeys != nil
    }

    /// What the Mac has to play through, as chosen in the settings; the choice is kept while the
    /// keys are off. A chosen device is given as it is connected now or, while it is unplugged, as
    /// it was when chosen.
    var scope: VolumeKeysScope {
        let chosen = store.config.volumeKeys ?? store.config.volumeKeysWhileOff ?? .anyOutput
        guard case .output(let device) = chosen else { return chosen }
        return .output(device: outputDevices.first(where: device.isSameDevice) ?? device)
    }

    /// The app calls this once at launch.
    func start() {
        tap.onKey = { [weak self] in self?.onKey?($0) }
        outputs.onChange = { [weak self] in self?.update() }
        outputs.start()
        update()
        askForTrustIfNeeded()
    }

    /// Turns the setting on or off. Off keeps what was chosen, and on goes back to it.
    func setOn(_ isOn: Bool) {
        guard isOn != self.isOn else { return }
        var config = store.config
        if isOn {
            config.volumeKeys = config.volumeKeysWhileOff ?? .anyOutput
            config.volumeKeysWhileOff = nil
        } else {
            config.volumeKeysWhileOff = config.volumeKeys
            config.volumeKeys = nil
        }
        store.config = config
        update()
        askForTrustIfNeeded()
    }

    /// Chooses what the Mac has to play through. While the keys are off, that is only what they
    /// go back to.
    func select(_ scope: VolumeKeysScope) {
        if isOn {
            store.config.volumeKeys = scope
        } else {
            store.config.volumeKeysWhileOff = scope
        }
        update()
        askForTrustIfNeeded()
    }

    /// Works out again who gets the keys; called when anything that decides it may have changed.
    func update() {
        outputDevices = outputs.outputDevices()
        let previous = status
        status = takeOrReleaseKeys()
        // The status in the log is how to tell from outside the app why the keys are or are not taken.
        if status != previous { Logger.volumeKeys.notice("\(String(describing: self.status), privacy: .public)") }
        if status == .needsPermission {
            waitForPermission()
        } else {
            permissionPoll?.cancel()
            permissionPoll = nil
        }
    }

    private func takeOrReleaseKeys() -> Status {
        guard let status = statusWithoutKeys() else {
            // The system can still refuse, for example when the permission was given to another build.
            return tap.install() ? .active : .needsPermission
        }
        tap.remove()
        return status
    }

    /// Why the keys are the Mac's, or nil when they are to be taken.
    private func statusWithoutKeys() -> Status? {
        guard let scope = store.config.volumeKeys else { return .off }
        guard isTrusted() else { return .needsPermission }
        if case .output(let device) = scope, !outputs.currentOutputs().contains(where: device.isSameDevice) {
            return .standby
        }
        return nil
    }

    /// Only when the user turns the feature on or the app starts with it on, never from the poll.
    private func askForTrustIfNeeded() {
        if status == .needsPermission { askForTrust() }
    }

    /// The system does not say when the permission is given, so look again every so often.
    private func waitForPermission() {
        guard permissionPoll == nil else { return }
        permissionPoll = Task { [weak self, permissionPollInterval] in
            while !Task.isCancelled {
                try? await Task.sleep(for: permissionPollInterval)
                guard !Task.isCancelled, let self else { return }
                if isTrusted() { update() }
            }
        }
    }

    /// The system's own request to allow the app under Accessibility, with a button to the settings.
    nonisolated private static func showSystemPrompt() {
        let prompt = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        _ = AXIsProcessTrustedWithOptions([prompt: true] as CFDictionary)
    }
}
