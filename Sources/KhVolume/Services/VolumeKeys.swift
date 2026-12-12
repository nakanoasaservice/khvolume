// `kAXTrustedCheckOptionPrompt` is a C global, which Swift 6 takes for shared mutable state.
@preconcurrency import ApplicationServices
import Observation
import OSLog

/// Public, unlike `NSLog`, whose text the system log hides: the status is how to tell from
/// outside the app why the keys are or are not taken.
private let logger = Logger(subsystem: "com.khvolume.app", category: "VolumeKeys")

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

    /// The setting; nil when the keys are left to the Mac. A chosen device is given as it is
    /// connected now or, while it is unplugged, as it was when chosen.
    var scope: VolumeKeysScope? {
        guard case .output(let chosen) = store.config.volumeKeys else { return store.config.volumeKeys }
        return .output(device: outputDevices.first(where: chosen.isSameDevice) ?? chosen)
    }

    /// The app calls this once at launch.
    func start() {
        tap.onKey = { [weak self] in self?.onKey?($0) }
        outputs.onChange = { [weak self] in self?.update() }
        outputs.start()
        update()
        askForTrustIfNeeded()
    }

    func select(_ scope: VolumeKeysScope?) {
        store.config.volumeKeys = scope
        update()
        askForTrustIfNeeded()
    }

    /// Works out again who gets the keys; called when anything that decides it may have changed.
    func update() {
        outputDevices = outputs.outputDevices()
        let previous = status
        status = takeOrReleaseKeys()
        if status != previous { logger.notice("\(String(describing: self.status), privacy: .public)") }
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
