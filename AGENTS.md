# KH Volume — notes for agents

macOS menu bar app that sets the DSP level of Neumann KH speakers over SSC (Sennheiser Sound Control). Pure Swift; the README covers what it does for users. This file holds only what the code does not show.

## Language

Write issues, pull requests, and commit messages in English.

## Build and test

```bash
# All tests
xcodebuild test -project KhVolume.xcodeproj -scheme KhVolume -destination 'platform=macOS' -skipPackagePluginValidation

# One suite
xcodebuild test -project KhVolume.xcodeproj -scheme KhVolume -destination 'platform=macOS' -skipPackagePluginValidation -only-testing:KhVolumeTests/SSCSpeakerGroupTests

# Against real speakers (skipped unless the interface is given)
TEST_RUNNER_KHVOL_HARDWARE_INTERFACE=en15 xcodebuild test -project KhVolume.xcodeproj -scheme KhVolume -destination 'platform=macOS' -skipPackagePluginValidation -only-testing:KhVolumeTests/SSCHardwareTests

# Distributable app in dist/; --install also replaces /Applications/KH Volume.app and restarts a running copy
./scripts/build-app-bundle.sh
```

- Run all tests after any code change. There is no formatter.
- SwiftLint runs as the `SwiftLintBuildToolPlugin` of the SwiftLintPlugins package on both targets, so a lint error fails the build and the tests. Its rules are in `.swiftlint.yml`; its version is pinned in `Package.resolved`, which Dependabot updates.
- `xcodebuild` refuses to run a package plugin it has not been told to trust, hence `-skipPackagePluginValidation` on every command. In Xcode, accept "Trust & Enable" once.
- The hardware test lowers the level by 1 dB and mutes for a moment, then restores both. Run it when a change touches `Services/SSC/`.
- **Do not add a `Package.swift`.** `swift build` records the deployment target (macOS 14) as the linked SDK version, so macOS 26+ treats the app as built with an old SDK and drops the current system design. The Xcode project records the real SDK.
- **The Xcode project takes its files from the folders.** `Sources/KhVolume` and `Tests/KhVolumeTests` are synchronized folders (the Xcode 16 project format), so a file added, renamed or removed on disk is added to or dropped from its target with no change to `KhVolume.xcodeproj/project.pbxproj`. Anything in the app's folder that is not source goes into the app as a resource. `Info.plist` and `AppIcon-1024.png` are kept out by name, under `membershipExceptions` in `project.pbxproj`; a new file of that kind needs a line there.
- Swift 6 language mode, macOS 14 minimum, Xcode 26+.
- **In Swift 6 mode a callback can stop the app at run time, and the compiler says nothing.** A closure written inside a `@MainActor` type and given to a system API is on the main actor too, unless the API's parameter is `@Sendable`. When the API then calls it on another thread, the app is stopped. So before adding a callback, look at the type of the parameter and at the thread or queue the API calls back on. The block of `AudioObjectAddPropertyListenerBlock` is not `@Sendable`, so its listeners have to stay on the main queue.

## Running the app by hand

- The debug build has the same bundle id as an installed `/Applications/KH Volume.app`, so both would register the same global hotkeys and share settings. Quit the installed one first.
- Settings live in UserDefaults: `defaults read com.khvolume.app` shows `config` (`AppConfig`) and `speakers` (`{mDNS name: IPv6 address}` from the last scan). There is no migration: a stored `config` that does not decode (a setting was added or its type changed) is replaced with the defaults at launch. Renaming a property of `AppConfig` is safe as long as its `CodingKeys` name stays.
- It is a menu bar app (`LSUIElement`): there is no window to look for after launch.
- The app writes to the system log under the subsystem `com.khvolume.app`: `log show --last 5m --predicate 'subsystem == "com.khvolume.app"'` shows who has the volume keys, why a speaker did not answer and why the login item could not be switched. **Log with `Logger` (the loggers are in `Services/Logging.swift`) and mark the values `privacy: .public`.** The system log shows a line from `NSLog` as `<private>`, and likewise any value in a `Logger` line that is not marked.

## Speakers and SSC

- SSC is one JSON line out, one back, over TCP port 45 on IPv6 link-local (the address needs `%<interface>`). Speakers advertise `_ssc._tcp` over Bonjour.
- **A speaker accepts 4 TCP connections; a 5th is ignored without an error.** Hence one long-lived connection per speaker, closed before sleep.
- Connections use BSD sockets, not `NWConnection`, on purpose: the kernel closes BSD sockets when the process dies, while `NWConnection` flows that are never cancelled stay half-open and use up the slots.
- The Bonjour scan resolves addresses with a UDP `NWConnection`, which sends nothing and takes no slot.
- **KH 750 support is untested on hardware.** Its output node (`audio.out` or `audio.out5`, by firmware) is copied from khtool's `handle_device`; nobody has run this app against a KH 750. On the `out5` firmware `out1`…`out4` are the monitors connected to the subwoofer, which the app does not touch.
- A speaker answers a set with the value it applied, so a volume change is one round trip (about 20 ms). `SSCHardwareTests` checks this.

## Rules the store relies on

- Every speaker operation in `SpeakerStore` goes through `enqueue`, so one finishes and applies its result before the next starts. Do not call `speakers` from anywhere else, except `disconnect`.
- A volume change only sets `targetLevel`; one loop sends the latest target. There is no timer or throttle: the round trip is the backpressure.
- The group's level is the quietest speaker's, not the average, so a level at or below it never makes a speaker louder. "Decrease only while left and right differ" depends on this.
- While not connected, volume and mute input reads the speakers instead of sending anything, because no level is known.
- A scan (a 3 s Bonjour browse) runs only when the user picks an interface, presses the reload button, or no speakers are stored.

## Volume keys

- The keyboard's volume keys are not ordinary keys: they arrive as system-defined events (`NX_SYSDEFINED`, subtype 8), which a Carbon hotkey (KeyboardShortcuts) cannot register. Hence the event tap, and the Accessibility permission it needs.
- The tap asks for system-defined events only, on purpose: a tap holds up every event it asks for when the app hangs or loses the permission, and this way that is never typing or the mouse.
- **The level never repeats on a timer for these keys.** The system sends the key again while it is held, and each event is one step, so a key release that never arrives cannot leave the level climbing. (`KeyInput` does run a timer for the shortcuts, which are Carbon hotkeys and deliver the release reliably.)
- macOS ties the Accessibility permission to the code signature, and an ad-hoc signature is different for every build. So **each rebuild of the app needs the permission again**: System Settings still shows KH Volume as allowed, but the entry has to be removed and added (or `tccutil reset Accessibility com.khvolume.app`, then allow it once more). Check volume key behaviour on a real keyboard before changing the code again.
- A USB audio device without a serial number has the USB port in its UID (`AppleUSBAudioEngine:SMSL:SMSL UAC1:1100000:1`), so the chosen device is also recognised by name.
- `AppConfig.volumeKeys` being nil means two things that must stay one: the user turned the setting off, and the config was stored by a version before the setting (1.2.1 or earlier). Nil is stored as no value, so both read back as off, while a config made from scratch starts with `.anyOutput`. Giving "off" a stored value of its own would turn the keys on for everyone who updates.
- The shortcut names have no initial shortcut, on purpose: a new install has none until the user records one. Versions up to 1.2.1 wrote ⌥=, ⌥- and ⌃⌥M to UserDefaults at first launch (`KeyboardShortcuts_volumeUp` and so on), and those stay for whoever has them.
- Nothing in the tests presses a key: `SystemVolumeKeyTap` is only checked by hand. Without a person at the keyboard, `CGGetEventTapList` shows whether the tap is installed (the app's pid, mask `0x4000`), and `log show --last 5m --predicate 'subsystem == "com.khvolume.app"'` shows the status changes.

## Volume HUD

- The HUD copies the system's volume HUD: a capsule of Liquid Glass (the HUD material before macOS 26). The glass an app gets has no light along its upper and lower edge, which the system's HUD has, so `VolumeHUDRim` draws it. Its amounts were measured from a screenshot of the system's HUD on macOS 27; measure again before changing them.
- No test looks at the HUD. It was checked on screen: a temporary test called `VolumeHUDController.present()` over a window of one colour, and `screencapture -R` took that part of the screen (the terminal needs the Screen Recording permission). The path for macOS 14 and 15 was only run on macOS 27, by changing the availability checks for the capture.

## Tests

- Tests run inside the app as their host; `KhVolumeMain` starts an empty app when `XCTestConfigurationFilePath` is set. So **`UserDefaults.standard` in a test is the real app's settings**: use `UserDefaults.makeForTesting()` and `SpeakerStore.makeForTesting`.
- The mocks used with `SpeakerStore` are `@MainActor`, so `await store.settle()` and `SuspendingSpeakerGroup.waitForPending()` order a test without sleeps.
- `FakeSSCServer` is a loopback SSC device for `SSCSpeakerGroup` tests.
