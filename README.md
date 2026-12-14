# KH Volume

[![Ask DeepWiki](https://deepwiki.com/badge.svg)](https://deepwiki.com/nakanoasaservice/khvolume)

**KH Volume** is a macOS menu bar application designed to control the volume of **Neumann KH DSP** studio monitors. It is especially useful when your speakers are connected via **S/PDIF coaxial digital input** or USB, where the standard macOS volume keys no longer map to your monitors.

Instead of adjusting the system volume slider, KH Volume directly drives the **network DSP level** of your speakers using Sennheiser Sound Control (SSC) over IPv6. This provides a practical and precise way to change the listening level and toggle mute directly from your Mac's menu bar.

**Thanks to [Thorsten Schwinn](https://github.com/schwinn)** and the contributors of [**khtool**](https://github.com/schwinn/khtool) — the open-source Python tool that communicates with Georg Neumann KH speakers over SSC. Earlier versions of KH Volume bundled khtool; the app now speaks SSC natively in Swift, but without that project it would not exist.

![KH Volume menu bar popover showing volume slider and network picker](image/screenshot.png)

## Supported Monitors

If your KH monitors are connected to your local network via Ethernet (built-in port or adapter) and support SSC, KH Volume can seamlessly manage their levels. This includes popular models across the Neumann KH DSP lineup: **KH 80 DSP**, **KH 120 II**, **KH 150**, **KH 150 AES67**, and **KH 750 DSP**.

A **KH 750 DSP** subwoofer on the network gets the same level and mute as the monitors. Where it keeps its own level depends on its firmware; KH Volume follows what [khtool](https://github.com/schwinn/khtool) does for each firmware, but this has **not been tested on a real KH 750 DSP**. Monitors without a network port that are connected through the subwoofer are not controlled.

## How it works

1. Your Mac and the speakers share a network connection (usually Ethernet to the speaker’s RJ45 port).
2. KH Volume finds the speakers via Bonjour (`_ssc._tcp`) and keeps one SSC connection open to each, sending commands over the LAN.
3. A menu bar icon opens a popover, similar to the native macOS Sound interface, with the current DSP level and a slider.
4. The keyboard's own volume and mute keys control the speakers: always, or only while your Mac plays through the audio interface they are wired to (see [Volume keys](#volume-keys)).
5. Optional global shortcuts, which you record in **Settings → Shortcuts**, adjust the level too. None is set until you record one.

**Important:** The control mechanism operates entirely over the network control plane, independent of the audio bitstream. This means your Mac can output pristine audio via a digital S/PDIF connection while the volume level is managed separately over Ethernet via SSC.

## Features

- Menu bar popover with the current level and a slider for quick access
- Mute toggle functionality
- Network interface picker (supports USB Ethernet adapters, built-in LAN, etc.)
- Per-app volume cap (“volume limit”) and customizable step sizes (1 / 3 / 6 dB)
- The keyboard's volume keys, always or only while the Mac plays through a chosen output device, switched on and off from the menu bar
- Global keyboard shortcuts of your own choice (none until you record them in Settings)
- Open at Login support (requires a signed app in `/Applications`)
- Left/right level mismatch warning for stereo pairs

## Volume keys

With **Settings → Volume keys → Control the speakers with the volume keys** on, the keyboard's volume up, volume down and mute keys set the speakers' level, one **volume step** per press, while macOS does not react to them. A new install starts with it on and set to **Any device**; an install updated from 1.2.1 or earlier starts with it off. **While sound output is** says when the keys are the speakers':

- **Any device**: always. Use this when the sound reaches the speakers from somewhere else than the Mac's output, or when you never want the keys to change the Mac's volume.
- **A device** (your audio interface or DAC): only while the Mac plays sound through it. While the Mac plays through anything else (its own speakers, headphones, a display), the keys control the Mac's volume as usual. Switching the output in Control Center is all it takes.

**Use Volume Keys** in the menu bar popover switches the same setting on and off. The device you chose is kept while it is off.

Things to know:

- macOS asks you to allow KH Volume under **System Settings → Privacy & Security → Accessibility**. Taking the volume keys away from the system is not possible without it. KH Volume only looks at media key events, never at what you type.
- The Mac's own volume is left where it is while the keys are the speakers', so set it once (usually to 100% for the device the speakers are wired to) with the slider in Control Center.
- If you use a multi-output or aggregate device, choosing one of the devices inside it works too.
- **Builds without a Developer ID signature lose the permission with every update**, because macOS ties it to the exact build. After updating, remove KH Volume from the Accessibility list with **−**, add it again, and switch it on.

## Requirements

- **macOS 14** or later
- Neumann KH DSP monitors reachable on your LAN via SSC (IPv6 link-local)
- A Mac network interface capable of reaching the speakers (e.g., USB–Ethernet adapter, `en15`, `en0`)
- To **build from source:** Xcode 26+

## Install (release)

Pre-built signed releases may be published separately. To build locally:

```bash
./scripts/build-app-bundle.sh
open "dist/KH Volume.app"

# Or build and copy it to /Applications (a running KH Volume is restarted)
./scripts/build-app-bundle.sh --install
```

For distribution signing and notarization, see `scripts/sign-app.sh`.

## Development

```bash
# Open in Xcode and run the KhVolume scheme (accept "Trust & Enable" for the SwiftLint plugin once)
open KhVolume.xcodeproj

# Run tests
xcodebuild test -project KhVolume.xcodeproj -scheme KhVolume -destination 'platform=macOS' -skipPackagePluginValidation
```

Settings and the scanned speaker list are stored in UserDefaults (`defaults read <bundle id>`).

## Troubleshooting

| Symptom | Things to check |
|--------|------------------|
| Menu bar icon shows a speaker with a minus badge | Speaker off, wrong network interface, or no route to the speaker |
| No speakers in **Network** list | Cable/link down; pick the interface that has link (`ifconfig`) |
| Level does not change | Press the reload button next to **Network** to rescan; allow **Local Network** access for KH Volume in System Settings → Privacy & Security |
| **Open at Login** fails | Install a **Developer ID–signed** `KH Volume.app` in `/Applications` |
| Volume keys still change the Mac's volume | Check **Settings → Volume keys**: it says whether the permission is missing or the Mac is playing through another device. After an update, remove KH Volume from **Accessibility** and add it again |
| Left/right levels differ | Use decrease-only until matched, or enable “allow increase when mismatched” in settings |

## Project layout

```
KhVolume.xcodeproj     Xcode project (app + unit tests)
Sources/KhVolume/      App UI and logic
Tests/KhVolumeTests/   Unit tests (Swift Testing)
scripts/               build-app-bundle.sh, sign-app.sh
```

## Credits

- Speaker control protocol: **SSC** (Sennheiser Sound Control), used by **Georg Neumann GmbH** KH DSP products.
- Protocol reference: [khtool](https://github.com/schwinn/khtool) by **Thorsten Schwinn** et al. and [pyssc](https://github.com/schwinn/pyssc).
- App: native SwiftUI menu bar app with a built-in SSC client.

## License

KH Volume is released under the [MIT License](LICENSE). See [NOTICES](NOTICES) for third-party components and acknowledgements.

This project is **not affiliated with** Georg Neumann GmbH, Sennheiser, or Neumann. Neumann product names are trademarks of their respective owners. Use of SSC to control your hardware is at your own risk.
