# Sleepless

A tiny macOS menu bar app that keeps your Mac awake. No Electron, no dependencies — just a single Swift file.

<p align="center">
  <img width="128" alt="Sleepless icon" src="AppIcon.png">
</p>

## Features

- **Menu bar icon** — outlined crescent (inactive) / filled crescent with a star (active)
- **One click** — pick 30min, 1hr, 2hr, 4hr, 8hr, or forever and it starts
- **Countdown in menu bar** — see remaining time at a glance
- **Native API** — uses `IOPMAssertion` (same API as `caffeinate`)
- **App Store compatible** — no subprocess spawning, fully sandboxed
- **Launch at login** — toggle it from the menu
- **~120 KB** — single Swift file, compiles in seconds

## Install

Download it from [slooops.com/sleepless](https://slooops.com/sleepless/), or build it from source:

```bash
git clone https://github.com/slooops/Sleepless.git
cd Sleepless
./build.sh
cp -R build.noindex/Sleepless.app /Applications/
```

## How it works

Sleepless uses macOS's `IOPMAssertionCreateWithName` API to create a power assertion that prevents display and system idle sleep. This is the same underlying API that the built-in `caffeinate` command uses, but called directly — no subprocess needed.

When you stop keeping awake (or the timer runs out), the assertion is released and your Mac resumes its normal sleep behavior.

## Requirements

- macOS 13+ (Ventura or later)
- Apple Silicon or Intel

## Building

Just run `./build.sh`. It compiles a single Swift file with `swiftc` — no Xcode project needed. The app icon is an Icon Composer file (`Sleepless.icon`) and is only built in when full Xcode is installed.

If you want to open it in Xcode, just open `Sleepless.swift` directly.

## License

MIT
