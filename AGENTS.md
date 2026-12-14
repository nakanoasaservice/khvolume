# KH Volume — notes for agents

macOS menu bar app that sets the DSP level of Neumann KH speakers over SSC (Sennheiser Sound Control). The README covers what it does for users.

This file holds only what neither the code nor a comment in it says. Before adding a note, check that; what belongs to one place in the code goes into a comment there.

Write issues, pull requests and commit messages in English.

## Build and test

```bash
# All tests
xcodebuild test -project KhVolume.xcodeproj -scheme KhVolume -destination 'platform=macOS' -skipPackagePluginValidation

# Against real speakers (skipped unless the interface is given)
TEST_RUNNER_KHVOL_HARDWARE_INTERFACE=en15 xcodebuild test -project KhVolume.xcodeproj -scheme KhVolume -destination 'platform=macOS' -skipPackagePluginValidation -only-testing:KhVolumeTests/SSCHardwareTests

# Distributable app in dist/; --install also replaces /Applications/KH Volume.app and restarts a running copy
./scripts/build-app-bundle.sh
```

- Run all tests after any code change. SwiftLint runs as a build plugin, so a lint error fails the build; `-skipPackagePluginValidation` lets `xcodebuild` run it.
- Run the hardware test when a change touches `Services/SSC/`. It lowers the level by 1 dB and mutes for a moment, then restores both.
- **Do not add a `Package.swift`.** `swift build` records the deployment target (macOS 14) as the linked SDK version, so macOS 26+ takes the app for one built with an old SDK and drops the current system design.
- The Xcode project takes its files from the folders: adding, renaming or removing a file needs no change to `project.pbxproj`. A file in `Sources/KhVolume` that is not source becomes a resource, unless it is listed there under `membershipExceptions`, as `Info.plist` is.
- Swift 6 mode, macOS 14 minimum, Xcode 26+. **A callback can stop the app at run time, and the compiler says nothing:** a closure written in a `@MainActor` type is on the main actor unless the API's parameter is `@Sendable`, and the app is stopped when the API calls it on another thread. Check the parameter's type and the queue it is called on. The block of `AudioObjectAddPropertyListenerBlock` is not `@Sendable`, so its listeners stay on the main queue.

## Running the app

- The debug build has the installed app's bundle id, so both would register the same hotkeys and share settings. Quit the installed one first.
- Settings are in UserDefaults: `defaults read com.khvolume.app`.
- Logs: `log show --last 5m --predicate 'subsystem == "com.khvolume.app"'`. Log through the loggers in `Services/Logging.swift`.
- A speaker accepts 4 TCP connections and ignores a 5th without an error.
- KH 750 support is untested on hardware.

## Checked by hand only

- **Volume keys.** macOS ties the Accessibility permission to the code signature, and an ad-hoc signature differs for every build. So each rebuild needs the permission again: remove KH Volume in System Settings and add it (or `tccutil reset Accessibility com.khvolume.app`, then allow it once more). No test presses a key. Without a person at the keyboard, `CGGetEventTapList` shows whether the tap is installed (the app's pid, mask `0x4000`), and the log shows the status.
- **The speakers' port.** No test unplugs anything. It was checked with a USB network adapter taken out and put back: the log shows each change (category `Network`), and the app reconnected without being touched. Pulling the cable alone, with the port staying, was not tried.
- **Volume HUD.** No test looks at it. It was checked on screen: a temporary test called `VolumeHUDController.present()` over a window of one colour, and `screencapture -R` took that part of the screen (the terminal needs the Screen Recording permission). The path for macOS 14 and 15 was only run on macOS 27, by changing the availability checks.

## Tests

- Tests run inside the app as their host, so **`UserDefaults.standard` in a test is the real app's settings**. Use `UserDefaults.makeForTesting()` and `SpeakerStore.makeForTesting`.
