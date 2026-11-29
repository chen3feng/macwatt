# MacWatt

[English](README.md) · [简体中文](README.zh-CN.md)

[![CI](https://github.com/chen3feng/macwatt/actions/workflows/ci.yml/badge.svg)](https://github.com/chen3feng/macwatt/actions/workflows/ci.yml)
[![Release](https://img.shields.io/github/v/release/chen3feng/macwatt)](https://github.com/chen3feng/macwatt/releases)
[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)

A lightweight macOS menu bar app that shows **live battery charge / discharge power** and expands into a Control-Center-style panel with power flow, battery health, and energy statistics.

Built from scratch with SwiftUI, Swift Charts, and IOKit.

![MacWatt panel](docs/screenshot.png)

## Features

- **Menu bar readout** of instantaneous battery power, e.g. `↓ 12.3W` / `↑ 45.6W`
  - Battery icon: none, plain battery, or battery with the percentage drawn inside
  - Power display: none, battery charge/discharge with arrows, battery watts, or system draw
  - The icon and the wattage are independent, so you can combine them freely
- **Hover to open** the panel (or click to pin it open)
- **Power flow**: charger rating, adapter input, battery flow, and system draw
- **Energy mode**: switch between Automatic, Low Power, and High Power from the panel
- **Keep Awake**: prevent idle sleep for 15 minutes to 5 hours or indefinitely, optionally keeping the display awake
- **Battery details**: charge %, cycles, temperature, health, voltage, current, time remaining
- **Statistics**: live power chart (last hour), battery rate (%/min), energy today / lifetime, cost estimate
- **Settings**: refresh interval, price per kWh, currency (`¥`, `$`, `€`, `£`, and more), language, launch at login, reset statistics
- **English & 简体中文 UI**, selectable in Settings; follows the system language by default
- **Private by design**: no network access, no telemetry — reads only local IOKit battery data

## Requirements

- macOS 13 Ventura or later
- Swift 5.9+ toolchain (Xcode 15+ or the Command Line Tools) to build from source

## Install

### Download

Grab the latest universal build (`arm64` + `x86_64`) from
[Releases](https://github.com/chen3feng/macwatt/releases), unzip it, and move
`MacWatt.app` to `/Applications`.

The app is ad-hoc signed but **not notarized**, so macOS may block the first
launch. Either right-click the app and choose **Open**, or remove the quarantine
attribute:

```bash
xattr -dr com.apple.quarantine /Applications/MacWatt.app
open /Applications/MacWatt.app
```

### Build from source

```bash
./Scripts/build_app.sh
open build/MacWatt.app
```

The app is an accessory (`LSUIElement`), so it lives only in the menu bar — no
Dock icon.

## Usage

- The menu bar shows live power. Hover over it to open the panel, or click to
  pin it open.
- Use the gear button in the panel to open **Settings**: choose the battery icon
  and power display independently, toggle hover, set the refresh interval, choose
  the language and currency, and set your electricity price per kWh.
- **Language**: Settings → General → Language. Choose **Follow System**,
  English, or 简体中文. The UI switches immediately, without a restart.
- **Energy Mode**: use the buttons in the panel to switch between Automatic,
  Low Power, and High Power. macOS asks for an administrator password the first
  time, because changing the mode requires root privileges.
- **Battery Settings…** in the battery card opens System Settings directly
  on the Battery pane.
- **Keep Awake**: pick 15m, 30m, 1h, 2h, 5h, or Forever in the Keep Awake card.
  **Allow display to sleep** is on by default, so only the system stays awake;
  turn it off to keep the screen on as well. Press **Stop** to end it early.
  The assertion is released automatically when the timer expires, when you stop
  it, or when MacWatt quits. Closing the lid still puts the Mac to sleep.
  No administrator rights or system settings are changed.
- **The system battery icon cannot be taken over.** Apple exposes no public API
  to attach a hover/click handler to Control Center's battery item, so MacWatt
  adds its *own* status item. Choose a battery icon (with or without the
  percentage) and set **Power display** to **None** to visually replace it, and hide the system battery in
  System Settings → Control Center if you want a single readout.
- Hover-open uses a non-activating panel, so it does not steal focus from the
  app you are using.

## How the numbers are obtained

| Value | Source |
| --- | --- |
| Battery power | `PowerTelemetryData.BatteryPower` on Apple Silicon (keeps wall + battery = system consistent); fallback `Voltage` × `InstantAmperage` |
| Wall input / system load | `AppleSmartBattery` → `PowerTelemetryData` (`SystemPowerIn`, `SystemLoad`, mW) on Apple Silicon |
| Charge % | `StateOfCharge` (fallback: `CurrentCapacity` / `MaxCapacity`) |
| Health | `BatteryData.FullChargeCapacity` / `BatteryData.DesignCapacity` |
| Cycles | `CycleCount` |
| Temperature | `AppleSmartBattery.Temperature` when present, otherwise SMC `TB0T` (recent Apple Silicon Macs only expose it through SMC) |
| Charger rating | `AdapterDetails.Watts` |

Recent macOS versions nest the capacity keys inside `BatteryData`, and the
battery driver can report a negative `InstantAmperage` as an unsigned 64-bit
value; both cases are handled.

On Intel Macs `PowerTelemetryData` is absent; system draw is then approximated
from battery discharge and the panel shows `—` for wall input.

Energy totals are integrated from samples every few seconds and stored in:

```text
~/Library/Application Support/MacWatt/stats.json
```

Statistics integration ignores gaps longer than 2 minutes (sleep, app restart),
so totals are approximate.

## Development

```bash
swift build                        # debug build
swift test                         # unit tests
./Scripts/build_app.sh             # release .app bundle
ARCHS="arm64 x86_64" ./Scripts/build_app.sh   # universal bundle

.build/debug/MacWatt --demo        # open the panel immediately
.build/debug/MacWatt --render      # write /tmp/macwatt-panel.png offscreen
.build/debug/MacWatt --render --lang zh-Hans   # render in a specific language
swift Scripts/make_icon.swift      # regenerate Resources/AppIcon.icns
```

Code style is enforced with `swift-format`:

```bash
xcrun swift-format lint --strict --recursive Sources Tests
xcrun swift-format format --in-place --recursive Sources Tests
```

CI runs the formatter, a warnings-as-errors build, and the unit tests on every
push and pull request. Pushing a `v*` tag builds a universal app bundle and
attaches it to a GitHub Release.

## Limitations

- `Launch at login` uses `SMAppService`, which expects a signed app bundle;
  ad-hoc builds may need to be moved to `/Applications`.
- The release is not notarized (no Apple Developer account is used), so
  Gatekeeper requires a manual confirmation on first launch.
- Per-app energy attribution is not available (it would require
  `powermetrics`/root).

## License

[MIT](LICENSE) © CHEN Feng
