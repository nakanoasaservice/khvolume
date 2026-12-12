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
                .onChange(of: store.config.levelLimit) { _, _ in store.saveConfig() }

                Picker("Volume step", selection: $store.config.levelStep) {
                    Text("1 dB").tag(1.0)
                    Text("3 dB").tag(3.0)
                    Text("6 dB").tag(6.0)
                }
                .onChange(of: store.config.levelStep) { _, _ in store.saveConfig() }
            }

            Section("Shortcuts") {
                KeyboardShortcuts.Recorder("Volume Up", name: .volumeUp)
                KeyboardShortcuts.Recorder("Volume Down", name: .volumeDown)
                KeyboardShortcuts.Recorder("Mute", name: .muteToggle)
            }

            Section("Volume keys") {
                Toggle("Control the speakers with the volume keys", isOn: Binding(
                    get: { volumeKeys.scope != nil },
                    set: { volumeKeys.select($0 ? .anyOutput : nil) }
                ))
                if let scope = volumeKeys.scope {
                    Picker("While sound output is", selection: Binding(
                        get: { scope },
                        set: { volumeKeys.select($0) }
                    )) {
                        Text("Any device").tag(VolumeKeysScope.anyOutput)
                        Divider()
                        ForEach(volumeKeyDevices) { device in
                            Text(volumeKeyDeviceLabel(device)).tag(VolumeKeysScope.output(device: device))
                        }
                    }
                }
                volumeKeysNote
            }

            Section("Advanced") {
                Toggle(
                    "Allow increasing volume when left/right levels differ",
                    isOn: $store.config.allowsIncreaseWhileUnbalanced
                )
                    .onChange(of: store.config.allowsIncreaseWhileUnbalanced) { _, _ in store.saveConfig() }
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
        if case .output(let chosen) = volumeKeys.scope, !devices.contains(chosen) {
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
            Text(
                "When on, the keyboard's volume and mute keys set the speakers' level instead of the Mac's volume:"
                    + " always, or only while the Mac plays sound through the device the speakers are wired to."
            )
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
        private var closeObserver: NSObjectProtocol?

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            observe(window)
        }

        deinit {
            removeCloseObserver()
        }

        private func observe(_ window: NSWindow?) {
            guard observedWindow !== window else { return }
            removeCloseObserver()
            observedWindow = window

            guard let window else { return }
            closeObserver = NotificationCenter.default.addObserver(
                forName: NSWindow.willCloseNotification,
                object: window,
                queue: .main
            ) { _ in
                Task { @MainActor in
                    SettingsWindowPresenter.settingsWindowDidClose()
                }
            }
        }

        private func removeCloseObserver() {
            if let closeObserver {
                NotificationCenter.default.removeObserver(closeObserver)
                self.closeObserver = nil
            }
        }
    }
}
