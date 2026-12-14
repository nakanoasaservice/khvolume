import Foundation
@testable import KhVolume
import Testing

@Suite("VolumeKeys — who gets the keyboard's volume keys")
@MainActor
struct VolumeKeysTests {
    private static let interface = AudioOutputDevice(uid: "usb:port1", name: "Interface")
    private static let builtIn = AudioOutputDevice(uid: "builtin", name: "MacBook Speakers")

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

        /// `mode` and `device` are the setting, `current` the device the Mac plays through (the
        /// interface unless given).
        init(_ mode: VolumeKeysMode, device: AudioOutputDevice? = nil, current: AudioOutputDevice? = nil) {
            var config = AppConfig()
            config.volumeKeys = VolumeKeysSetting(mode: mode, device: device)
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

    @Test("given to the Mac, the keys stay the Mac's")
    func off() {
        let fixture = Fixture(.mac)
        fixture.permission.isGiven = false

        fixture.keys.start()

        #expect(fixture.keys.status == .off)
        #expect(!fixture.tap.isInstalled)
        #expect(fixture.permission.askCount == 0)
    }

    @Test("the keys are taken while the Mac plays through the chosen device")
    func active() {
        let fixture = Fixture(.speakersOnDevice, device: Self.interface)
        var received: [VolumeKeyEvent] = []
        fixture.keys.onKey = { received.append($0) }

        fixture.keys.start()
        let press = VolumeKeyEvent(key: .up, isDown: true, isRepeat: false)
        fixture.tap.simulateKey(press)

        #expect(fixture.keys.status == .active)
        #expect(received == [press])
    }

    @Test("given to the speakers, the keys are taken whatever the Mac plays through")
    func whateverTheOutput() {
        let fixture = Fixture(.speakers, current: Self.builtIn)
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
        let fixture = Fixture(.speakersOnDevice, device: Self.interface)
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
        let fixture = Fixture(.speakersOnDevice, device: Self.interface, current: Self.builtIn)
        fixture.keys.start()

        let multiOutput = AudioOutputDevice(uid: "aggregate", name: "Multi-Output Device")
        fixture.outputs.simulateOutputChange(to: [multiOutput, Self.builtIn, Self.interface])

        #expect(fixture.keys.status == .active)
    }

    /// A USB device without a serial number has the port in its UID.
    @Test("the chosen device is recognised in another USB port")
    func otherPort() {
        let replugged = AudioOutputDevice(uid: "usb:port2", name: Self.interface.name)
        let fixture = Fixture(.speakersOnDevice, device: Self.interface, current: replugged)
        fixture.outputs.devices = [Self.builtIn, replugged]

        fixture.keys.start()

        #expect(fixture.keys.status == .active)
        #expect(fixture.keys.device == replugged)
    }

    @Test("an unplugged device stays chosen")
    func unplugged() {
        let fixture = Fixture(.speakersOnDevice, device: Self.interface, current: Self.builtIn)
        fixture.outputs.devices = [Self.builtIn]

        fixture.keys.start()

        #expect(fixture.keys.status == .standby)
        #expect(fixture.keys.device == Self.interface)
    }

    @Test("without the permission the app asks once, and takes the keys when it is given")
    func waitsForPermission() async throws {
        let fixture = Fixture(.speakersOnDevice, device: Self.interface)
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
        let fixture = Fixture(.speakersOnDevice, device: Self.interface)
        fixture.tap.isAllowed = false

        fixture.keys.start()

        #expect(fixture.keys.status == .needsPermission)
    }

    private func stored(_ fixture: Fixture) -> VolumeKeysSetting {
        AppDefaults.loadConfig(from: fixture.defaults).volumeKeys
    }

    @Test("giving the keys to the speakers saves it and asks for the permission; the Mac gets them back")
    func speakersAndMac() {
        let fixture = Fixture(.mac)
        fixture.keys.start()

        fixture.permission.isGiven = false
        fixture.keys.select(.speakers)
        #expect(fixture.keys.status == .needsPermission)
        #expect(fixture.permission.askCount == 1)
        #expect(stored(fixture).mode == .speakers)

        fixture.permission.isGiven = true
        fixture.keys.update()
        #expect(fixture.tap.isInstalled)

        fixture.keys.select(.mac)
        #expect(fixture.keys.status == .off)
        #expect(!fixture.tap.isInstalled)
        #expect(stored(fixture).mode == .mac)
    }

    /// What going from one mode to another and back is for: the device does not have to be
    /// chosen again.
    @Test("the device is kept through the other modes")
    func deviceIsKept() {
        let fixture = Fixture(.speakersOnDevice, device: Self.interface, current: Self.builtIn)
        fixture.keys.start()
        #expect(fixture.keys.status == .standby)

        fixture.keys.select(.speakers)
        #expect(fixture.keys.status == .active)
        #expect(stored(fixture) == VolumeKeysSetting(mode: .speakers, device: Self.interface))

        fixture.keys.select(.mac)
        #expect(fixture.keys.status == .off)
        #expect(stored(fixture) == VolumeKeysSetting(mode: .mac, device: Self.interface))

        fixture.keys.select(.speakersOnDevice)
        #expect(fixture.keys.status == .standby)
        #expect(!fixture.tap.isInstalled)
        #expect(stored(fixture) == VolumeKeysSetting(mode: .speakersOnDevice, device: Self.interface))
    }

    @Test("a device chosen in another mode is kept for later, and takes nothing now")
    func chosenInAnotherMode() {
        let fixture = Fixture(.mac)
        fixture.keys.start()

        fixture.keys.select(Self.interface)

        #expect(fixture.keys.status == .off)
        #expect(!fixture.tap.isInstalled)
        #expect(fixture.permission.askCount == 0)
        #expect(fixture.keys.device == Self.interface)

        fixture.keys.select(.speakersOnDevice)

        #expect(fixture.keys.status == .active)
        #expect(stored(fixture) == VolumeKeysSetting(mode: .speakersOnDevice, device: Self.interface))
    }

    @Test("another device chosen for its mode decides at once who has the keys")
    func otherDevice() {
        let fixture = Fixture(.speakersOnDevice, device: Self.interface, current: Self.builtIn)
        fixture.keys.start()
        #expect(fixture.keys.status == .standby)

        fixture.keys.select(Self.builtIn)

        #expect(fixture.keys.status == .active)
        #expect(stored(fixture).device == Self.builtIn)
    }

    @Test("with no device ever chosen, its mode starts with the one the Mac plays through")
    func firstDevice() {
        let fixture = Fixture(.speakers, current: Self.builtIn)
        fixture.keys.start()
        #expect(fixture.keys.device == nil)

        fixture.keys.select(.speakersOnDevice)

        #expect(fixture.keys.status == .active)
        #expect(stored(fixture) == VolumeKeysSetting(mode: .speakersOnDevice, device: Self.builtIn))
    }

    @Test("with no device at all, its mode leaves the keys to the Mac")
    func noDevice() {
        let fixture = Fixture(.speakers)
        fixture.outputs.current = []
        fixture.keys.start()

        fixture.keys.select(.speakersOnDevice)

        #expect(fixture.keys.status == .standby)
        #expect(!fixture.tap.isInstalled)
        #expect(stored(fixture).device == nil)
    }
}
