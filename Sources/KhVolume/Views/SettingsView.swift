import AppKit
import KeyboardShortcuts
import SwiftUI

struct SettingsView: View {
    @Bindable var store: SpeakerStore
    let loginItem: LoginItem
    let volumeKeys: VolumeKeys

    var body: some View {
        Form {
            Section("General") {
                Toggle("Open KH Volume at login", isOn: Binding(
                    get: { loginItem.isEnabled },
                    set: { loginItem.setEnabled($0) }
                ))
                if let message = loginItem.errorMessage {
                    Text(message)
                        .font(.caption)
                        .foregroundStyle(.orange)
                }
            }

            Section("Volume") {
                LabeledContent("Volume limit") {
                    HStack(spacing: 12) {
                        Slider(value: $store.config.levelLimit, in: SpeakerOutput.levelRange)
                        Text("\(Int(store.config.levelLimit.rounded())) dB")
                            .monospacedDigit()
                            .frame(width: 52, alignment: .trailing)
                    }
                }

                Picker("Volume step", selection: $store.config.levelStep) {
                    Text("1 dB").tag(1.0)
                    Text("3 dB").tag(3.0)
                    Text("6 dB").tag(6.0)
                }
            }

            Section("Volume keys") {
                Picker("The volume keys", selection: Binding(
                    get: { volumeKeys.mode },
                    set: { volumeKeys.select($0) }
                )) {
                    Text("Control the speakers").tag(VolumeKeysMode.speakers)
                    Text("Control the speakers while sound output is \(volumeKeys.device?.name ?? "one device")")
                        .tag(VolumeKeysMode.speakersOnDevice)
                    Text("Control the Mac").tag(VolumeKeysMode.mac)
                }
                .pickerStyle(.radioGroup)
                .labelsHidden()
                // Shown in every mode: the device is kept for when its mode is chosen again.
                Picker("Sound output device", selection: Binding(
                    get: { volumeKeys.device },
                    set: { device in device.map(volumeKeys.select) }
                )) {
                    if volumeKeys.device == nil {
                        Text("None").tag(AudioOutputDevice?.none)
                    }
                    ForEach(volumeKeyDevices) { device in
                        Text(volumeKeyDeviceLabel(device)).tag(AudioOutputDevice?.some(device))
                    }
                }
                volumeKeysNote
            }

            Section("Shortcuts") {
                KeyboardShortcuts.Recorder("Volume Up", name: .volumeUp)
                KeyboardShortcuts.Recorder("Volume Down", name: .volumeDown)
                KeyboardShortcuts.Recorder("Mute", name: .muteToggle)
            }

            Section("Advanced") {
                Toggle(
                    "Allow increasing volume when left/right levels differ",
                    isOn: $store.config.allowsIncreaseWhileUnbalanced
                )
            }
        }
        .formStyle(.grouped)
        .scrollDisabled(true)
        .fixedSize(horizontal: false, vertical: true)
        .frame(minWidth: 420)
        .padding()
        .background {
            SettingsWindowLifecycleView()
                .frame(width: 0, height: 0)
        }
        .onAppear {
            loginItem.refresh()
            volumeKeys.update()
        }
    }

    /// The connected output devices and, while it is unplugged, the chosen one.
    private var volumeKeyDevices: [AudioOutputDevice] {
        var devices = volumeKeys.outputDevices
        if let chosen = volumeKeys.device, !devices.contains(chosen) {
            devices.append(chosen)
        }
        return devices
    }

    private func volumeKeyDeviceLabel(_ device: AudioOutputDevice) -> String {
        volumeKeys.outputDevices.contains(device) ? device.name : "\(device.name) (not connected)"
    }

    @ViewBuilder private var volumeKeysNote: some View {
        switch volumeKeys.status {
        case .off:
            Text("The volume keys control the Mac.")
                .font(.caption)
                .foregroundStyle(.secondary)
        case .standby:
            Text("The Mac is playing through another device, so the volume keys control the Mac.")
                .font(.caption)
                .foregroundStyle(.secondary)
        case .active:
            Text("The volume keys control the speakers.")
                .font(.caption)
                .foregroundStyle(.secondary)
        case .needsPermission:
            VStack(alignment: .leading, spacing: 6) {
                Text(
                    "Allow KH Volume under Accessibility so it can take over the volume keys."
                        + " If it is listed there and already on, remove it from the list and add it again."
                )
                .font(.caption)
                .foregroundStyle(.orange)
                Button("Open Accessibility Settings…") {
                    if let url = URL(string: Self.accessibilitySettingsURL) {
                        NSWorkspace.shared.open(url)
                    }
                }
            }
        }
    }

    private static let accessibilitySettingsURL =
        "x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension?Privacy_Accessibility"
}

private struct SettingsWindowLifecycleView: NSViewRepresentable {
    func makeNSView(context _: Context) -> LifecycleView {
        LifecycleView()
    }

    func updateNSView(_: LifecycleView, context _: Context) {
        // The view only watches its window; there is no SwiftUI state to follow.
    }

    final class LifecycleView: NSView {
        private weak var observedWindow: NSWindow?

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            observe(window)
        }

        /// Observes with a selector, so the notification center lets go of the view by itself
        /// when the view goes away, and there is nothing to remove in `deinit`.
        private func observe(_ window: NSWindow?) {
            guard observedWindow !== window else { return }
            let center = NotificationCenter.default
            center.removeObserver(self, name: NSWindow.willCloseNotification, object: observedWindow)
            observedWindow = window

            guard let window else { return }
            center.addObserver(
                self, selector: #selector(windowWillClose), name: NSWindow.willCloseNotification, object: window
            )
        }

        @objc
        private func windowWillClose(_: Notification) {
            Task { @MainActor in
                SettingsWindowPresenter.settingsWindowDidClose()
            }
        }
    }
}
