# Volume Mixer for Mac

A native macOS menu bar application built with **Swift 6**, **SwiftUI**, **AppKit**, and **CoreAudio Process Tap** that lets you control and mute the volume of individual applications independently—without cluttering the Dock (`LSUIElement = true`).

---

## Features

- **Per-App Volume & Mute Control:** Adjust volume per application with perceptual gain curves and smooth, click-free real-time DSP gain ramping.
- **Real-Time CoreAudio Process Tap Engine:** Captures and attenuates per-app audio streams using macOS `CATapDescription`, virtual aggregate devices, and non-blocking `OSAllocatedUnfairLock` gain synchronization on the real-time audio thread.
- **Smart Process Discovery & Grouping:** Automatically detects active audio applications via CoreAudio, pulls native app icons, and groups helper/renderer processes under their parent user application.
- **Output Device Hot-Swapping:** Detects default output device switches (e.g., speakers ↔ AirPods) and seamlessly updates active taps.
- **Persistent Preferences:** Saves per-app volume and mute settings by `bundleIdentifier` in `UserDefaults`, restoring them automatically when an app relaunches with a new PID.
- **Native Menu Bar UI:** Lives in the macOS menu bar (`NSStatusItem` + `NSPopover`) with a dark popover panel, custom volume sliders, and inline settings view.

---

## Architecture

The codebase follows **MVVM + Protocol-Oriented Dependency Injection** so the audio engine, process discovery, tap lifecycle, and persistence layers are decoupled and unit-testable:

```text
Sources/VolumeMixer/
├── App/            # NSApplication entry point, AppDelegate (NSStatusItem + NSPopover)
├── Models/         # Value-type models (AudioApp, AppVolumeState)
├── Protocols/      # AudioEngineProtocol & dependency abstractions
├── Services/       # CoreAudioEngine, CoreAudioProcessProvider, CoreAudioTapController,
│                   # AudioTapSession, AudioDSP, VolumePreferencesStore, MockAudioEngine
├── ViewModels/     # @Observable MixerViewModel
└── Views/          # MixerPopoverView, AppVolumeRowView, VolumeSlider, SettingsPanelView

Tests/VolumeMixerTests/
├── AudioDSPTests.swift
├── CoreAudioEngineTests.swift
├── MixerViewModelTests.swift
└── VolumePreferencesStoreTests.swift
```

---

## Tech Stack

- **Language:** Swift 6.0
- **UI:** SwiftUI, AppKit (`NSStatusItem`, `NSPopover`, `NSHostingController`)
- **Audio / Systems:** CoreAudio (`CATapDescription`, Aggregate Device, IOProc), Real-time DSP, `OSAllocatedUnfairLock`
- **Build & Testing:** Swift Package Manager, XCTest (`24` unit tests), Shell (`scripts/build_app.sh`)

---

## Requirements

- **macOS 14.2+** (Apple Silicon or Intel)
- **Xcode / Swift 6.0+**
- **System Audio Recording permission** (prompted on first tap; configurable in *System Settings → Privacy & Security → System Audio Recording Only*)

---

## Build & Run

### 1. Clone the repository

```bash
git clone https://github.com/emirbsl/Volume-Mixer-for-Mac.git
cd Volume-Mixer-for-Mac
```

### 2. Build and launch the `.app` bundle

```bash
./scripts/build_app.sh        # debug build (or pass 'release')
open "build/Volume Mixer.app"
```

### 3. Run unit tests

```bash
swift test
```

---

## Roadmap

- [x] **Phase 0:** Project scaffold, SwiftPM configuration, and `.app` bundle script (`build_app.sh`)
- [x] **Phase 1:** Menu bar UI (`NSStatusItem` + `NSPopover`), custom slider, settings panel, and `MockAudioEngine`
- [x] **Phase 2:** Live CoreAudio active audio app discovery, helper-process grouping, and app icons
- [x] **Phase 3:** Real-time CoreAudio Process Tap audio engine (`CATapDescription`) and lock-free DSP gain ramping
- [x] **Phase 4:** Output device hot-swapping and `UserDefaults` per-app volume persistence
- [ ] **Phase 5:** Launch at login via `SMAppService` and custom application icon
