# ALTIMA OS — Native iPad Automotive Infotainment & Parked Cinema Ecosystem

Native SwiftUI automotive infotainment (`ALTIMAOS` for iPad) and companion bridge (`ALTIMALink` for iPhone) designed specifically for an **iPad 8th Generation (10.2" 4:3, 2160×1620 px / 1080×810 pt, A12 Bionic, ~3 GB RAM, iPadOS 26.x)** inside a **Nissan Altima 2013 (US spec, AUX audio)**.

> **Disclaimer:** ALTIMA OS is an independent open-source project and is **not** affiliated with, endorsed by, or an official product of Nissan Motor Co., Ltd. or Apple Inc.

## Safety Warnings (Read First)
- **Physical Control Obstruction:** If the tablet mount partially covers the Nissan Altima 2013 **hazard-light button** or **climate controls**, software cannot fix physical obstruction. Reposition or remove the tablet before driving so emergency controls and road visibility remain unobstructed.
- **Parked Entertainment Only:** Never watch movies, TV shows, YouTube, Netflix, Zyryn, or browser video while driving. Entertainment playback is gated behind an explicit Parked Mode confirmation.
- **No Vehicle Sensor Integration:** Unless you later add external OBD-II hardware, ALTIMA OS has **no** access to vehicle speed, gear position, parking brake, ignition, CAN bus, steering-wheel controls, or amplifier controls. Speed readouts come strictly from GPS.

## Key Capabilities
- **Direct Native Wireless CarPlay Status:** Honestly documented as **`BLOCKED / UNSUPPORTED`** on stock iPadOS 26.x without jailbreak, external dongle, or proprietary MFi/BAA certificates. See [`FEASIBILITY.md`](FEASIBILITY.md).
- **`ALTIMA Link` Companion (`_altimalink._tcp`):** Zero-cloud local link between iPhone and iPad providing **Live GPS/Speed/Heading Bridge**, **Cinema Remote Control**, and **Cast/Share Destination & Video Links**.
- **Native 4:3 OEM Dashboard:** Dark obsidian & graphite interface with selectable Nismo Crimson / Porsche Silver / Glacier Blue accents, Day/Night/Scheduled themes, **Arabic RTL & English**, and ≥52pt automotive touch targets.
- **Navigation & Windshield HUD:** Dark `MKMapView` with live routing (`MKDirections`), place search (`MKLocalSearch`), Home/Work favorites, Google Maps/Waze/Apple Maps launch, live speedometer, compass, **2D G-Force meter**, **0–100 km/h GPS timer**, and mirrored **Windshield HUD Mode**.
- **Parked Cinema Engine:** Shortcuts including **Zyryn** (`https://apps.apple.com/app/id6789322932`), YouTube, Netflix, Shahid, Apple TV+, Disney+, Safari; **Wi-Fi Drop** chunked HTTP upload server (Windows PC → iPad, no iTunes); native `AVPlayer` with UTF-8/Windows-1256 **Arabic `.srt`/`.vtt` subtitles in the 4:3 bottom black bar**, ±0.5s sync, series episode grouping, auto-next, gestures, touch lock, ultra-dim filter, and Parked Split Mode.
- **Altima AUX 5-Band EQ:** Real `AVAudioEngine` + `AVAudioUnitEQ` + loudness limiter with presets (`Altima Cinema Bass`, `Night Dialogue`, `Balanced`, `Vocal`) and live AUX/Bluetooth route detection.
- **Voice Commands, Remote Tester & Diagnostics Center:** On-demand AR/EN `Speech` commands, Bluetooth keyboard/remote key tester, live battery/thermal/RAM/network/BT telemetry, and redacted log export.

## Quick Links
- Feasibility & CarPlay Research: [`FEASIBILITY.md`](FEASIBILITY.md) · [`PROTOCOL_RESEARCH.md`](PROTOCOL_RESEARCH.md) · [`OPEN_SOURCE_RESEARCH.md`](OPEN_SOURCE_RESEARCH.md)
- Architecture & Status: [`ARCHITECTURE.md`](ARCHITECTURE.md) · [`API_CAPABILITIES.md`](API_CAPABILITIES.md) · [`IMPLEMENTATION_STATUS.md`](IMPLEMENTATION_STATUS.md)
- Build & Install (Windows + `iloader`): [`BUILD_WINDOWS.md`](BUILD_WINDOWS.md) · [`CI_CD.md`](CI_CD.md) · [`INSTALLATION.md`](INSTALLATION.md)
- Testing & Safety: [`TESTING.md`](TESTING.md) · [`DEVICE_TEST_CHECKLIST.md`](DEVICE_TEST_CHECKLIST.md) · [`PERFORMANCE.md`](PERFORMANCE.md) · [`SECURITY.md`](SECURITY.md) · [`PRIVACY.md`](PRIVACY.md) · [`KNOWN_LIMITATIONS.md`](KNOWN_LIMITATIONS.md) · [`TROUBLESHOOTING.md`](TROUBLESHOOTING.md)
