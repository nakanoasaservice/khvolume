import AppKit
import SwiftUI

private enum PopoverNavItem: Hashable {
    case mute
    case reload
    case interface(String)
    case volumeKeys(VolumeKeysMode)
    case settings
    case quit
}

struct VolumePopoverView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openSettings) private var openSettings
    let store: SpeakerStore
    let volumeKeys: VolumeKeys
    @State private var focusedItem: PopoverNavItem?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            volumeSection
            Divider()
            networkSection
            Divider()
            volumeKeysSection
            Divider()
            actionsSection
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 10)
        .frame(width: 310)
        .background {
            PopoverKeyboardHandler(
                onMoveUp: { moveFocus(by: -1) },
                onMoveDown: { moveFocus(by: 1) },
                onActivate: { activateFocusedItem() }
            )
        }
        .onAppear {
            focusedItem = nil
            store.preparePopover()
        }
    }

    // MARK: - Keyboard navigation

    private var navigableItems: [PopoverNavItem] {
        var items: [PopoverNavItem] = [.mute, .reload]
        items += activeInterfaces.map { .interface($0.name) }
        items += volumeKeysModes.map { .volumeKeys($0) }
        items += [.settings, .quit]
        return items
    }

    private func isKeyboardFocused(_ item: PopoverNavItem) -> Bool {
        focusedItem == item
    }

    private func isNavItemEnabled(_ item: PopoverNavItem) -> Bool {
        switch item {
        case .mute, .reload, .interface:
            return !store.isSearching
        case .volumeKeys, .settings, .quit:
            return true
        }
    }

    /// To the next row that can be used, going round at either end.
    private func moveFocus(by delta: Int) {
        focusedItem = navigableItems.filter(isNavItemEnabled).cycled(from: focusedItem, by: delta)
    }

    private func activateFocusedItem() {
        // The row can have gone since it was focused, with the interface it was for.
        guard let focusedItem, navigableItems.contains(focusedItem), isNavItemEnabled(focusedItem) else { return }
        activate(focusedItem)
    }

    /// The action behind each row, shared by clicks and the keyboard.
    private func activate(_ item: PopoverNavItem) {
        switch item {
        case .mute:
            Task { await store.toggleMute() }
        case .reload:
            Task { await store.reload() }
        case .interface(let name):
            Task { await store.selectInterface(name) }
        case .volumeKeys(let mode):
            volumeKeys.select(mode)
        case .settings:
            dismiss()
            SettingsWindowPresenter.present(openSettings: openSettings)
        case .quit:
            NSApplication.shared.terminate(nil)
        }
    }

    // MARK: - Sections

    private var volumeSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            // The popover's title, as "Sound" is in the system's Sound menu: the one heading that
            // is not grey.
            Text("Speakers")
                .font(.headline)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.leading, 8)

            HStack(spacing: 10) {
                muteButton
                sliderControl
                Text(store.levelText)
                    .monospacedDigit()
                    .frame(width: 28, alignment: .trailing)
            }
            .padding(.horizontal, 8)

            if !store.isBalanced {
                unbalancedLevelDetails
            } else if !store.outputs.isEmpty {
                Text(store.speakerNamesText)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 8)
            }

            if let err = store.errorMessage {
                Text(err)
                    .font(.caption)
                    .foregroundStyle(.orange)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 8)
            }
        }
    }

    private var muteButton: some View {
        Button {
            activate(.mute)
        } label: {
            Image(systemName: store.isMuted ? "speaker.slash.fill" : "speaker.wave.2.fill")
                .accessibilityLabel(store.isMuted ? "Unmute" : "Mute")
                .font(.title3)
                .padding(4)
                .contentShape(PopoverHighlight.shape)
        }
        .buttonStyle(.plain)
        .disabled(store.isSearching)
        .background { focusHighlight(.mute) }
    }

    /// Keyboard-focus highlight for the icon buttons; the rows draw their own.
    private func focusHighlight(_ item: PopoverNavItem) -> some View {
        PopoverHighlight.shape.fill(PopoverHighlight.color(isOn: !store.isSearching && isKeyboardFocused(item)))
    }

    private var sliderControl: some View {
        Slider(
            value: Binding(
                get: { store.level },
                set: { store.setLevel($0) }
            ),
            in: 0...store.config.maxLevel
        )
        .disabled(store.isVolumeSliderDisabled)
    }

    private var unbalancedLevelDetails: some View {
        VStack(alignment: .leading, spacing: 6) {
            VStack(alignment: .leading, spacing: 4) {
                ForEach(store.outputs.sorted { ($0.name, $0.id) < ($1.name, $1.id) }) { output in
                    Text("\(output.name)  \(Int(output.level.rounded())) dB")
                        .font(.caption)
                        .foregroundStyle(.orange)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .padding(.horizontal, 8)

            Text("Left and right levels do not match. You can only decrease volume.")
                .font(.caption)
                .foregroundStyle(.orange)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 8)
        }
    }

    private var networkSection: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 8) {
                Text("Network")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                reloadButton
            }
            .padding(.leading, 8)
            // With the button's own padding, the icon lines up with the rows' checkmark.
            .padding(.trailing, 5)

            ForEach(activeInterfaces) { interface in
                PopoverMenuRow(
                    title: interfaceRowTitle(interface),
                    isSelected: store.config.networkInterface == interface.name,
                    isKeyboardFocused: isKeyboardFocused(.interface(interface.name)),
                    isEnabled: !store.isSearching
                ) {
                    activate(.interface(interface.name))
                }
            }
        }
    }

    private var reloadButton: some View {
        Button {
            activate(.reload)
        } label: {
            Image(systemName: "arrow.clockwise")
                .font(.subheadline.weight(.semibold))
                .padding(3)
                .contentShape(PopoverHighlight.shape)
        }
        .buttonStyle(.plain)
        .disabled(store.isSearching)
        .background { focusHighlight(.reload) }
        .help("Search for speakers again")
        .accessibilityLabel("Reload")
    }

    private var activeInterfaces: [NetworkInterface] {
        store.interfaces.filter(\.isActive)
    }

    private func interfaceRowTitle(_ interface: NetworkInterface) -> String {
        if interface.label.isEmpty {
            return interface.name
        }
        return interface.label
    }

    private var volumeKeysSection: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("Volume Keys Control")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.leading, 8)
                .padding(.bottom, 4)

            ForEach(volumeKeysModes, id: \.self) { mode in
                PopoverMenuRow(
                    title: volumeKeysRowTitle(mode),
                    isSelected: volumeKeys.mode == mode,
                    isKeyboardFocused: isKeyboardFocused(.volumeKeys(mode))
                ) {
                    activate(.volumeKeys(mode))
                }
            }
        }
    }

    /// The row for a device is there once one was chosen, which the settings are for.
    private var volumeKeysModes: [VolumeKeysMode] {
        volumeKeys.device == nil ? [.speakers, .mac] : [.speakers, .speakersOnDevice, .mac]
    }

    private func volumeKeysRowTitle(_ mode: VolumeKeysMode) -> String {
        switch mode {
        case .speakers: "Speakers"
        case .speakersOnDevice: "Speakers While Output Is \(volumeKeys.device?.name ?? "")"
        case .mac: "Mac"
        }
    }

    private var actionsSection: some View {
        VStack(alignment: .leading, spacing: 2) {
            PopoverMenuRow(
                title: "Settings…",
                isKeyboardFocused: isKeyboardFocused(.settings)
            ) {
                activate(.settings)
            }

            PopoverMenuRow(
                title: "Quit KH Volume",
                isKeyboardFocused: isKeyboardFocused(.quit)
            ) {
                activate(.quit)
            }
        }
    }
}
