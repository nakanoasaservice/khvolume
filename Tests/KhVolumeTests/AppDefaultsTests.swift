import Foundation
@testable import KhVolume
import SwiftUI
import Testing

@Suite("AppDefaults — config persistence")
struct AppDefaultsTests {
    private static let interface = AudioOutputDevice(uid: "usb:port1", name: "Interface")

    @Test("config round-trips through UserDefaults")
    func roundTrip() {
        let defaults = UserDefaults.makeForTesting()
        var config = AppConfig()
        config.networkInterface = "en15"
        config.levelLimit = 75
        config.volumeKeys = VolumeKeysSetting(mode: .mac, device: Self.interface)
        AppDefaults.saveConfig(config, to: defaults)
        #expect(AppDefaults.loadConfig(from: defaults) == config)
    }

    @Test("the settings are stored under their own names")
    func storedNames() {
        let defaults = UserDefaults.makeForTesting()
        var config = AppConfig()
        config.networkInterface = "en15"
        config.volumeKeys.device = Self.interface
        AppDefaults.saveConfig(config, to: defaults)

        let stored = defaults.dictionary(forKey: "config") ?? [:]

        #expect(Set(stored.keys) == [
            "networkInterface", "levelLimit", "levelStep", "allowsIncreaseWhileUnbalanced", "volumeKeys",
        ])
        let volumeKeys = stored["volumeKeys"] as? [String: Any] ?? [:]
        #expect(Set(volumeKeys.keys) == ["mode", "device"])
        #expect(volumeKeys["mode"] as? String == "speakers")
    }

    @Test("missing config loads defaults, and stores them")
    func missingConfig() {
        let defaults = UserDefaults.makeForTesting()

        #expect(AppDefaults.loadConfig(from: defaults) == AppConfig())
        #expect(defaults.dictionary(forKey: "config")?["levelStep"] as? Double == 1)
    }

    @Test("a setting that is missing or of another kind takes its default, and the others are kept")
    func oneUnreadableSetting() {
        let defaults = UserDefaults.makeForTesting()
        defaults.set(["networkInterface": "en15", "levelLimit": "loud", "levelStep": 3.0], forKey: "config")

        let config = AppDefaults.loadConfig(from: defaults)

        #expect(config.networkInterface == "en15")
        #expect(config.levelStep == 3)
        #expect(config.levelLimit == AppConfig().levelLimit)
        #expect(!config.allowsIncreaseWhileUnbalanced)
        #expect(config.volumeKeys == VolumeKeysSetting())
    }

    @Test("volume keys stored without one of their parts take the default for it")
    func partOfTheVolumeKeys() {
        let defaults = UserDefaults.makeForTesting()
        defaults.set(["volumeKeys": ["mode": "mac"]], forKey: "config")

        #expect(AppDefaults.loadConfig(from: defaults).volumeKeys == VolumeKeysSetting(mode: .mac, device: nil))
    }

    @Test("a mode this version does not know takes the default, and the device is kept")
    func unknownMode() {
        let defaults = UserDefaults.makeForTesting()
        let device = ["uid": "usb:port1", "name": "Interface"]
        defaults.set(["volumeKeys": ["mode": "elsewhere", "device": device]], forKey: "config")

        let volumeKeys = AppDefaults.loadConfig(from: defaults).volumeKeys

        #expect(volumeKeys == VolumeKeysSetting(mode: .speakers, device: Self.interface))
    }

    /// 1.5.0 stored the volume keys as on or off and a scope. Those are not read.
    @Test("volume keys as 1.5.0 stored them start from the default, and the other settings are kept")
    func volumeKeysStoredBy150() {
        let defaults = UserDefaults.makeForTesting()
        let scope = ["output": ["device": ["uid": "usb:port1", "name": "Interface"]]]
        defaults.set(
            ["networkInterface": "en15", "levelLimit": 70.0, "volumeKeys": ["isOn": false, "scope": scope]],
            forKey: "config"
        )

        let config = AppDefaults.loadConfig(from: defaults)

        #expect(config.networkInterface == "en15")
        #expect(config.levelLimit == 70)
        #expect(config.volumeKeys == VolumeKeysSetting())
        let stored = defaults.dictionary(forKey: "config")?["volumeKeys"] as? [String: Any] ?? [:]
        #expect(Set(stored.keys) == ["mode"])
    }

    @Test("what a later version stored and this one does not know is left out")
    func unknownKeysAreDropped() {
        let defaults = UserDefaults.makeForTesting()
        var config = AppConfig()
        config.networkInterface = "en15"
        AppDefaults.saveConfig(config, to: defaults)
        var stored = defaults.dictionary(forKey: "config") ?? [:]
        stored["balance"] = 0.5
        defaults.set(stored, forKey: "config")

        #expect(AppDefaults.loadConfig(from: defaults) == config)
        #expect(defaults.dictionary(forKey: "config")?["balance"] == nil)
    }

    /// The settings were stored under other names up to 1.4.2, and the volume keys as their scope
    /// alone. Those are not read: the user starts from the defaults.
    @Test("a config stored by 1.4.2 or earlier is not read, and is stored again in today's form")
    func storedByAnEarlierVersion() {
        let defaults = UserDefaults.makeForTesting()
        defaults.set(
            [
                "interface": "en15", "maxVolumeLimit": 70.0, "volumeStep": 3.0, "allowForceOnMismatch": true,
                "volumeKeys": ["output": ["device": ["uid": "usb:port1", "name": "Interface"]]],
            ],
            forKey: "config"
        )

        #expect(AppDefaults.loadConfig(from: defaults) == AppConfig())

        let stored = defaults.dictionary(forKey: "config") ?? [:]
        #expect(stored["interface"] == nil)
        #expect(stored["maxVolumeLimit"] == nil)
        #expect(stored["levelStep"] as? Double == 1)
    }

    @Test("a new install starts with the volume keys taken, whatever the Mac plays through")
    func newInstallTakesTheVolumeKeys() {
        let defaults = UserDefaults.makeForTesting()

        #expect(AppDefaults.loadConfig(from: defaults).volumeKeys == VolumeKeysSetting(mode: .speakers, device: nil))
        // Read back from what the first load stored.
        #expect(AppDefaults.loadConfig(from: defaults).volumeKeys == VolumeKeysSetting(mode: .speakers, device: nil))
    }

    @Test("volume keys given to the Mac stay the Mac's after a restart, with the device chosen for them")
    func volumeKeysOffIsKept() {
        let defaults = UserDefaults.makeForTesting()
        var config = AppDefaults.loadConfig(from: defaults)
        config.volumeKeys = VolumeKeysSetting(mode: .mac, device: Self.interface)
        AppDefaults.saveConfig(config, to: defaults)

        #expect(AppDefaults.loadConfig(from: defaults).volumeKeys == config.volumeKeys)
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
