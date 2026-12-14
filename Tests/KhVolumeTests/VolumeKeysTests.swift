import Foundation
@testable import KhVolume
import Testing

@Suite("VolumeKeys — who gets the keyboard's volume keys")
@MainActor
struct VolumeKeysTests {
    private static let interface = AudioOutputDevice(uid: "usb:port1", name: "Interface")
    private static let builtIn = AudioOutputDevice(uid: "builtin", name: "MacBook Speakers")
    /// The setting "only while the Mac plays through the interface".
    private static let interfaceOnly = VolumeKeysScope.output(device: interface)

    /// The Accessibility permission, as the user can give it while the app runs.
    private final class Permission {
        var isGiven = true
        var askCount = 0
    }

    @MainActor
    private struct Fixture {
        let keys: VolumeKeys
        let outputs = MockAudioOutputMonitor()
        let tap = MockVolumeKeyTap()
        let permission = Permission()
        let defaults = UserDefaults.makeForTesting()

        /// `scope` is the setting, `current` the device the Mac plays through (the interface
        /// unless given).
        init(scope: VolumeKeysScope?, current: AudioOutputDevice? = nil) {
            var config = AppConfig()
            config.volumeKeys = scope.map { VolumeKeysSetting(scope: $0) } ?? VolumeKeysSetting(isOn: false)
            outputs.devices = [VolumeKeysTests.builtIn, VolumeKeysTests.interface]
            outputs.current = [current ?? VolumeKeysTests.interface]
            keys = VolumeKeys(
                store: .makeForTesting(config: config, defaults: defaults),
                outputs: outputs,
                tap: tap,
                isTrusted: { [permission] in permission.isGiven },
                askForTrust: { [permission] in permission.askCount += 1 },
                permissionPollInterval: .milliseconds(10)
            )
        }
    }

    @Test("with the setting off the keys stay the Mac's")
    func off() {
        let fixture = Fixture(scope: nil)
        fixture.permission.isGiven = false

        fixture.keys.start()

        #expect(fixture.keys.status == .off)
        #expect(!fixture.tap.isInstalled)
        #expect(fixture.permission.askCount == 0)
    }

    @Test("the keys are taken while the Mac plays through the chosen device")
    func active() {
        let fixture = Fixture(scope: Self.interfaceOnly)
        var received: [VolumeKeyEvent] = []
        fixture.keys.onKey = { received.append($0) }

        fixture.keys.start()
        let press = VolumeKeyEvent(key: .up, isDown: true, isRepeat: false)
        fixture.tap.simulateKey(press)

        #expect(fixture.keys.status == .active)
        #expect(received == [press])
    }

    @Test("set to any output, the keys are taken whatever the Mac plays through")
    func anyOutput() {
        let fixture = Fixture(scope: .anyOutput, current: Self.builtIn)
        fixture.keys.start()
        #expect(fixture.keys.status == .active)

        fixture.outputs.simulateOutputChange(to: [Self.interface])
        #expect(fixture.keys.status == .active)

        fixture.outputs.simulateOutputChange(to: [])
        #expect(fixture.keys.status == .active)
        #expect(fixture.tap.isInstalled)
    }

    @Test("the keys go back to the Mac when it plays through another device, and return with the device")
    func followsTheOutput() {
        let fixture = Fixture(scope: Self.interfaceOnly)
        fixture.keys.start()

        fixture.outputs.simulateOutputChange(to: [Self.builtIn])
        #expect(fixture.keys.status == .standby)
        #expect(!fixture.tap.isInstalled)

        fixture.outputs.simulateOutputChange(to: [Self.interface])
        #expect(fixture.keys.status == .active)
        #expect(fixture.tap.isInstalled)
    }

    @Test("a device the Mac plays through as part of a multi-output device counts")
    func partOfAnAggregate() {
        let fixture = Fixture(scope: Self.interfaceOnly, current: Self.builtIn)
        fixture.keys.start()

        let multiOutput = AudioOutputDevice(uid: "aggregate", name: "Multi-Output Device")
        fixture.outputs.simulateOutputChange(to: [multiOutput, Self.builtIn, Self.interface])

        #expect(fixture.keys.status == .active)
    }

    /// A USB device without a serial number has the port in its UID.
    @Test("the chosen device is recognised in another USB port")
    func otherPort() {
        let replugged = AudioOutputDevice(uid: "usb:port2", name: Self.interface.name)
        let fixture = Fixture(scope: Self.interfaceOnly, current: replugged)
        fixture.outputs.devices = [Self.builtIn, replugged]

        fixture.keys.start()

        #expect(fixture.keys.status == .active)
        #expect(fixture.keys.scope == .output(device: replugged))
    }

    @Test("an unplugged device stays chosen")
    func unplugged() {
        let fixture = Fixture(scope: Self.interfaceOnly, current: Self.builtIn)
        fixture.outputs.devices = [Self.builtIn]

        fixture.keys.start()

        #expect(fixture.keys.status == .standby)
        #expect(fixture.keys.scope == Self.interfaceOnly)
    }

    @Test("without the permission the app asks once, and takes the keys when it is given")
    func waitsForPermission() async throws {
        let fixture = Fixture(scope: Self.interfaceOnly)
        fixture.permission.isGiven = false

        fixture.keys.start()
        #expect(fixture.keys.status == .needsPermission)
        #expect(!fixture.tap.isInstalled)

        fixture.permission.isGiven = true
        try await Task.sleep(for: .milliseconds(200))

        #expect(fixture.keys.status == .active)
        #expect(fixture.tap.isInstalled)
        #expect(fixture.permission.askCount == 1)
    }

    /// As after an update of an ad-hoc signed build: the permission is the old build's.
    @Test("a tap the system refuses is reported as a missing permission")
    func tapRefused() {
        let fixture = Fixture(scope: Self.interfaceOnly)
        fixture.tap.isAllowed = false

        fixture.keys.start()

        #expect(fixture.keys.status == .needsPermission)
    }

    @Test("turning the setting on saves it and asks for the permission; turning it off gives the keys back")
    func onAndOff() {
        let fixture = Fixture(scope: nil)
        fixture.keys.start()

        fixture.permission.isGiven = false
        fixture.keys.setOn(true)
        #expect(fixture.keys.status == .needsPermission)
        #expect(fixture.permission.askCount == 1)
        #expect(AppDefaults.loadConfig(from: fixture.defaults).volumeKeys.isOn)

        fixture.permission.isGiven = true
        fixture.keys.update()
        #expect(fixture.tap.isInstalled)

        fixture.keys.setOn(false)
        #expect(fixture.keys.status == .off)
        #expect(!fixture.tap.isInstalled)
        #expect(!AppDefaults.loadConfig(from: fixture.defaults).volumeKeys.isOn)
    }

    @Test("turned off and on again, the keys are for the device that was chosen")
    func offKeepsTheChoice() {
        let fixture = Fixture(scope: Self.interfaceOnly)
        fixture.keys.start()

        fixture.keys.setOn(false)

        #expect(!fixture.keys.isOn)
        #expect(fixture.keys.scope == Self.interfaceOnly)
        let stored = AppDefaults.loadConfig(from: fixture.defaults).volumeKeys
        #expect(stored == VolumeKeysSetting(isOn: false, scope: Self.interfaceOnly))

        fixture.keys.setOn(true)

        #expect(fixture.keys.status == .active)
        let again = AppDefaults.loadConfig(from: fixture.defaults).volumeKeys
        #expect(again == VolumeKeysSetting(scope: Self.interfaceOnly))
    }

    @Test("a device chosen while the keys are off is kept for later, and takes nothing now")
    func chosenWhileOff() {
        let fixture = Fixture(scope: nil)
        fixture.keys.start()

        fixture.keys.select(Self.interfaceOnly)

        #expect(fixture.keys.status == .off)
        #expect(!fixture.tap.isInstalled)
        #expect(fixture.permission.askCount == 0)
        #expect(fixture.keys.scope == Self.interfaceOnly)

        fixture.keys.setOn(true)

        #expect(fixture.keys.status == .active)
        let stored = AppDefaults.loadConfig(from: fixture.defaults).volumeKeys
        #expect(stored == VolumeKeysSetting(scope: Self.interfaceOnly))
    }

    @Test("keys that were never on start with any output")
    func firstTimeOn() {
        let fixture = Fixture(scope: nil)
        fixture.keys.start()
        #expect(fixture.keys.scope == .anyOutput)

        fixture.keys.setOn(true)

        #expect(AppDefaults.loadConfig(from: fixture.defaults).volumeKeys == VolumeKeysSetting())
    }

    @Test("narrowing the setting to a device the Mac is not playing through gives the keys back")
    func narrow() {
        let fixture = Fixture(scope: .anyOutput, current: Self.builtIn)
        fixture.keys.start()

        fixture.keys.select(Self.interfaceOnly)

        #expect(fixture.keys.status == .standby)
        #expect(!fixture.tap.isInstalled)
        let stored = AppDefaults.loadConfig(from: fixture.defaults).volumeKeys
        #expect(stored == VolumeKeysSetting(scope: Self.interfaceOnly))
    }
}
