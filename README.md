# CarDeck

[中文](README.zh-CN.md)


CarDeck is a personal iOS client for a Changan UNI-Z plug-in hybrid. It reads live vehicle data from the official connected-car service, shows it in a layout designed for one-hand use, and sends control commands back to the car. The interface is HTML/CSS/JS rendered in a `WKWebView`; everything else — networking, credentials, polling, extensions — is native.

Built for my own car, not published on the App Store, and not affiliated with Changan.

| | |
|---|---|
| Version | 1.22.0 (64) |
| Bundle ID | `com.dream.carddeck` |
| Main app | iOS 15.0+ |
| Live Activity | iOS 16.1+ |
| Widget | iOS 17.0+ |
| Language | Objective-C, a little Swift, plain HTML/CSS/JS |

## What it does

The app is organized into five tabs: **Overview**, **Status**, **Control**, **Energy & Battery**, and **Me**. A floating pill switches between them; each tab is a self-contained page with its own cards, charts and sheets.

**Overview** puts range first — a large combined figure with a battery/fuel split bar underneath, then SOC, remaining energy, fuel level, a 112-cell battery map, five shortcut commands, tire pressures and fuel consumption. Charging turns the range figure green and swaps the hero into a power/SOC/time-to-full readout.

**Status** covers the car's body and drivetrain: doors, windows, trunk, sunroof, lights, seat heating, climate, 12 V battery, ABS/ESP, service intervals and fault counts. The 241 raw fields returned by the API are mapped to Chinese labels, grouped into ten categories, and searchable — useful when a value looks wrong and I need to see what the car actually reported.

**Control** sends commands: lock/unlock, trunk, four windows, sunroof, climate (power, temperature band, mode, fan, defrost, presets), charge port, horn, lights, find-my-car, plus engine start/stop on supported cars. Each action is optimistic: the key flips immediately, a pending dot breathes, and the UI rolls back if the car rejects the command.

**Energy & Battery** tracks consumption, remaining energy value, charging sessions and the last seven days of trips recorded locally. Since the cloud has no trip history endpoint, trip data is merged on-device from position/SOC/odometer snapshots.

**Me** holds appearance (six themes, light/dark/auto, control and tab bar background opacity, motion switches), Live Activity and widget settings, connection credentials, diagnostics, field mapping and a self-test page.

## Extensions

**Live Activity** (SwiftUI, ActivityKit) appears on the lock screen and in the Dynamic Island while charging. It shows power, SOC, remaining range, time to full, voltage, current and battery temperature. Twelve fields can be toggled individually; six of them also appear on the lock screen. A 30-second preview button renders the layout without waiting for a real charging session.


**Widget** (WidgetKit) comes in three sizes. Small shows range, SOC and three actions; medium adds fuel, energy and cabin temperature with four actions; large exposes twelve actions in a grid. The widget talks to the car directly through the same command layer as the app, and refreshes on a timeline.

**App Intents / Siri** exposes ten shortcuts — lock, unlock, climate on/off, trunk, windows, horn, find car and a status query — so the common actions work from Siri, Spotlight and Shortcuts without opening the app.

## How it works

```
web/index.html            UI: layout, charts, sheets, transitions
        ↕ JS bridge (postMessage / WKScriptMessageHandler)
CarDeckWebVC.m            hosts the web view, injects state, forwards commands
        ↕
UZStore / UZVehicleStatus polling, merge and normalize car/data
CCAPI / CCSession         HTTP client, login, token refresh, Keychain
CCControl                 command dispatch and result callbacks
        ↕
LiveActivity/ Widget/ Shared/   SwiftUI extensions, App Intents, shared config
```

The web layer owns presentation only. Every value it displays arrives as a JSON push from native code; every button it renders sends a message back. That split keeps the native side testable and lets me iterate on the layout without rebuilding the app.

`UZFieldMap` holds the 241-field dictionary: raw key, Chinese label, unit, category and formatting rule. Missing values render as an em dash rather than a zero, so "not reported" never looks like a real reading.

## Requirements

- Xcode 16 or newer to build with `xcodegen`
- `xcodegen` (`brew install xcodegen`)
- For the local script: Alpine clang, `ld64.lld`, `ldid` and an iPhoneOS SDK
- A jailbroken or TrollStore-capable device, or a signing certificate, to install

## Build

### GitHub Actions

`.github/workflows/build.yml` builds on a GitHub-hosted macOS runner. It runs the Swift contract checks in `tests/`, generates the Xcode project, builds the app plus both extensions with code signing disabled, packages `Payload/` into `CarDeck-unsigned.ipa`, and uploads it as the `CarDeck-unsigned` artifact. Pushes to `main` start it automatically; other branches need a manual `workflow_dispatch`.

### Local

```sh
sh build.sh release     # or: sh build.sh, sh build.sh clean-release
```

The script compiles with a precompiled prefix header, per-file object caching and parallel jobs. Debug uses `-O0`, release uses `-O1`. Set `SDK=` to point at your iPhoneOS SDK; the default path is machine-specific. It produces an unsigned `.app` and IPA, and links `UIKit`, `WebKit`, `MapKit`, `CoreLocation`, `Security`, `ActivityKit` and `WidgetKit`.

## Install

The IPA is unsigned. Re-sign it with your own certificate, or install through TrollStore/AltStore. After the first launch, open **Me → Connection & Credentials** and sign in; tokens go to the Keychain and are shared with the extensions through an app group.

## Privacy

- No account, password, token or real VIN is committed to this repository. Demo data uses a synthetic VIN.
- Credentials live in the Keychain and the app group container, never in `NSUserDefaults` or the web layer.
- Requests go straight from the device to the official service. There is no relay server, no analytics SDK, no third-party tracking.
- Logs are local and redact tokens before they are written.

## Repository layout

```
main.m                     entry point, scene setup
CCAPI.m / CCSession.m      vehicle API client and session
CCControl.m                command dispatch
UZStore.m                  polling, caching, freshness
UZVehicleStatus.m          typed model over the 241 raw fields
UZ*ViewController.m        tab containers
CarDeckWebVC.m             web view host, bridge, snapshot injection
web/index.html             the entire UI
UZFieldMap.m               field dictionary and formatting
LiveActivity/              ActivityKit extension (SwiftUI)
Widget/                    WidgetKit extension
Shared/                    actions, intents, telemetry, design tokens
tests/                     Swift contract checks and a JS test
project.yml                XcodeGen project definition
build.sh                   local build and packaging
docs/ preview/             design notes, posters, reference captures
```

## Branches

`main` carries the 1.22.0 source. Development snapshots live on version branches (`v1.8.5` through `v1.22.0`); each one is a standalone build of that milestone. History before 1.8.4 was removed when credentials were stripped from an early bundle, so `main` starts at a sanitized 1.8.4 baseline.

## Known limitations

- A few commands (engine stop, power off) have not been verified on a real car. They are wired to the official command strings but untested end to end.
- Background refresh relies on foreground polling, a `BGProcessingTask` and the widget timeline. Without APNs, a Live Activity cannot appear if the app has never been opened since the car started charging.
- Map snapshots, lock screen layout and Dynamic Island expansion depend on device rendering; the code paths are checked, the visual result is not guaranteed on every device.
- The cloud exposes no trip history, so the seven-day chart only covers trips the app observed.
- The web UI is tuned for one phone size; it is not a general-purpose responsive layout.

## Disclaimer

Personal project, shared as a reference for anyone poking at their own car. Use at your own risk, especially for commands that move the vehicle or change its state. Not affiliated with, endorsed by, or supported by Changan Automobile.
