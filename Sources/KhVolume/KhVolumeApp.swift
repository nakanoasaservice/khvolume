import SwiftUI

@main
enum KhVolumeMain {
    static func main() {
        // Unit tests run inside the app as their test host; skip the real app there.
        if ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil {
            TestHostApp.main()
        } else {
            KhVolumeApp.main()
        }
    }
}

struct KhVolumeApp: App {
    @State private var store: SpeakerStore
    @State private var loginItem = LoginItem()
    @State private var volumeKeys: VolumeKeys

    init() {
        let store = SpeakerStore()
        let volumeKeys = VolumeKeys(store: store)
        let volumeHUD = VolumeHUDController(store: store)
        let keyInput = KeyInput(store: store) { volumeHUD.present() }
        _store = State(initialValue: store)
        _volumeKeys = State(initialValue: volumeKeys)
        // Started here, not from a view, so volume and hotkeys work before the popover is opened.
        Task { @MainActor in
            keyInput.registerShortcuts()
            volumeKeys.onKey = { keyInput.volumeKey($0) }
            store.start()
            volumeKeys.start()
        }
    }

    var body: some Scene {
        MenuBarExtra {
            VolumePopoverView(store: store, volumeKeys: volumeKeys)
        } label: {
            MenuBarStatusLabel(store: store)
        }
        .menuBarExtraStyle(.window)

        Settings {
            SettingsView(store: store, loginItem: loginItem, volumeKeys: volumeKeys)
        }
        .windowResizability(.contentSize)
        .defaultSize(width: 420, height: 440)
    }
}

private struct TestHostApp: App {
    var body: some Scene {
        Settings { EmptyView() }
    }
}
