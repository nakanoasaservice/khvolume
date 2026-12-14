import Foundation
@testable import KhVolume
import SwiftUI
import Testing

@Suite("AppDefaults — config persistence")
struct AppDefaultsTests {
    @Test("config round-trips through UserDefaults")
    func roundTrip() {
        let defaults = UserDefaults.makeForTesting()
        var config = AppConfig()
        config.networkInterface = "en15"
        config.levelLimit = 75
        config.volumeKeys = .output(device: AudioOutputDevice(uid: "usb:port1", name: "Interface"))
        AppDefaults.saveConfig(config, to: defaults)
        #expect(AppDefaults.loadConfig(from: defaults) == config)
    }

    @Test("config saved with keys that no longer exist still loads")
    func unknownKeysAreIgnored() {
        let defaults = UserDefaults.makeForTesting()
        var config = AppConfig()
        config.networkInterface = "en15"
        AppDefaults.saveConfig(config, to: defaults)
        var stored = defaults.dictionary(forKey: "config") ?? [:]
        stored["hotkeyVolumeUp"] = "option+equal"
        defaults.set(stored, forKey: "config")
        #expect(AppDefaults.loadConfig(from: defaults) == config)
    }

    @Test("a config stored before the properties were renamed still loads")
    func storedUnderEarlierNames() {
        let defaults = UserDefaults.makeForTesting()
        defaults.set(
            [
                "interface": "en15", "maxVolumeLimit": 70.0, "volumeStep": 3.0,
                "allowForceOnMismatch": true, "launchAtLogin": true,
            ],
            forKey: "config"
        )

        let config = AppDefaults.loadConfig(from: defaults)

        #expect(config.networkInterface == "en15")
        #expect(config.levelLimit == 70)
        #expect(config.levelStep == 3)
        #expect(config.allowsIncreaseWhileUnbalanced)
        // Added later: the config above still decodes without it, and the keys stay the Mac's.
        #expect(config.volumeKeys == nil)
    }

    @Test("a config that lacks a setting is replaced with the defaults")
    func undecodableConfigIsReplaced() {
        let defaults = UserDefaults.makeForTesting()
        defaults.set(["interface": "en15", "maxVolumeLimit": 80.0], forKey: "config")

        #expect(AppDefaults.loadConfig(from: defaults) == AppConfig())
        #expect(defaults.dictionary(forKey: "config")?["interface"] == nil)
        #expect(defaults.dictionary(forKey: "config")?["volumeStep"] as? Double == 1)
    }

    @Test("missing config loads defaults")
    func missingConfig() {
        #expect(AppDefaults.loadConfig(from: .makeForTesting()) == AppConfig())
    }

    @Test("a new install starts with the volume keys taken, whatever the Mac plays through")
    func newInstallTakesTheVolumeKeys() {
        let defaults = UserDefaults.makeForTesting()

        #expect(AppDefaults.loadConfig(from: defaults).volumeKeys == .anyOutput)
        // Read back from what the first load stored.
        #expect(AppDefaults.loadConfig(from: defaults).volumeKeys == .anyOutput)
    }

    /// Off is stored as no value at all, which must not bring the default back.
    @Test("volume keys turned off stay off after a restart")
    func volumeKeysOffIsKept() {
        let defaults = UserDefaults.makeForTesting()
        var config = AppDefaults.loadConfig(from: defaults)
        config.volumeKeys = nil
        AppDefaults.saveConfig(config, to: defaults)

        #expect(AppDefaults.loadConfig(from: defaults).volumeKeys == nil)
    }

    @Test("a config stored by 1.4.2, with the volume keys on a device, still loads")
    func storedBeforeTheChoiceWasKept() {
        let defaults = UserDefaults.makeForTesting()
        defaults.set(
            [
                "interface": "en15", "maxVolumeLimit": 70.0, "volumeStep": 1.0, "allowForceOnMismatch": false,
                "volumeKeys": ["output": ["device": ["uid": "usb:port1", "name": "Interface"]]],
            ],
            forKey: "config"
        )

        let config = AppDefaults.loadConfig(from: defaults)

        #expect(config.networkInterface == "en15")
        #expect(config.volumeKeys == .output(device: AudioOutputDevice(uid: "usb:port1", name: "Interface")))
        #expect(config.volumeKeysWhileOff == nil)
    }

    /// Nothing that changes a setting saves it: the store does.
    @Test("a setting changed in the store is stored at once")
    @MainActor
    func storeSavesChanges() {
        let defaults = UserDefaults.makeForTesting()
        let store = SpeakerStore.makeForTesting(defaults: defaults)

        store.config.levelLimit = 80
        #expect(AppDefaults.loadConfig(from: defaults).levelLimit == 80)

        // The way a control in the settings window changes one.
        Bindable(store).config.levelStep.wrappedValue = 3
        #expect(AppDefaults.loadConfig(from: defaults).levelStep == 3)
    }
}
