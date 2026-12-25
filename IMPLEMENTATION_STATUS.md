# IMPLEMENTATION_STATUS.md — Honest Feature Status

Allowed tags: `NOT_STARTED`, `RESEARCHING`, `IMPLEMENTING`, `COMPILED`, `UNIT_TESTED`, `SIMULATOR_TESTED`, `DEVICE_TEST_REQUIRED`, `DEVICE_VERIFIED`, `EXPERIMENTAL`, `BLOCKED`, `UNSUPPORTED`.

| Feature / Module | Status | Primary Files | Tests | Evidence / Notes | Next Action |
|---|---|---|---|---|---|
| Direct Native Wireless CarPlay Receiver (no JB/dongle/MFi) | `BLOCKED` | `ALTIMAOS/Core/CarPlay/DirectCarPlayResearchEngine.swift`, `FEASIBILITY.md` | Diagnostic Gates A–J | Stock iPadOS 26.x blocks BT Classic SDP/RFCOMM, iAP2, and MFi/BAA entitlements | Preserve honest diagnostics; evaluate `LIVI Link` dongle only if user wants hardware |
| AirPlay Mirroring Guidance (Labeled Honestly) | `IMPLEMENTING` | `ALTIMAOS/Features/Connections/ConnectionsView.swift` | Local script validation | Cannot embed proprietary AirPlay receiver without external stack; documents native/mirror workflow honestly | Device test with iPhone |
| ALTIMA Link Protocol & Framing | `IMPLEMENTING` | `Shared/AltimaLinkProtocol.swift` | `ALTIMAOSTests/AltimaLinkProtocolTests.swift` | Length-prefixed JSON over TCP, 1 MB frame limit | Run macOS CI unit tests |
| 15-State Connection State Machine | `IMPLEMENTING` | `Shared/ConnectionStateMachine.swift` | `ALTIMAOSTests/ConnectionStateMachineTests.swift` | Validated transitions + exponential backoff | Run macOS CI unit tests |
| Touch Coordinate Mapper | `IMPLEMENTING` | `Shared/CoordinateMapper.swift` | `ALTIMAOSTests/CoordinateMapperTests.swift` | Aspect-fit + letterbox compensation | Run macOS CI unit tests |
| Arabic SRT / VTT Subtitle Parser | `IMPLEMENTING` | `Shared/SRTSubtitleParser.swift` | `ALTIMAOSTests/SRTSubtitleParserTests.swift` | UTF-8 + Windows-1256 Arabic fallback | Run macOS CI unit tests |
| Series Episode Grouper | `IMPLEMENTING` | `Shared/EpisodeGrouper.swift` | `ALTIMAOSTests/EpisodeGrouperTests.swift` | SxxExx / Arabic الحلقة detection | Run macOS CI unit tests |
| Log Redactor | `IMPLEMENTING` | `Shared/LogRedactor.swift` | `ALTIMAOSTests/LogRedactorTests.swift` | Redacts tokens, emails, keys, optional IP | Run macOS CI unit tests |
| ALTIMA OS OEM Dashboard (4:3 Landscape) | `IMPLEMENTING` | `ALTIMAOS/Features/Dashboard/HomeDashboardView.swift`, `ALTIMAOS/UI/` | Pending CI | Obsidian + Graphite + selectable Crimson/Silver/Blue; AR RTL & EN | Build on GitHub Actions |
| Live Navigation (`MKMapView` + GPS Bridge) | `IMPLEMENTING` | `ALTIMAOS/Features/Navigation/NavigationDriveView.swift`, `ALTIMAOS/Core/Location/LocationAndMotionEngine.swift` | Pending CI | `MKDirections`, `MKLocalSearch`, external Google Maps / Waze / Apple Maps | Device test with Hotspot GPS |
| Performance & Windshield HUD (G-Force + 0–100) | `IMPLEMENTING` | `ALTIMAOS/Features/Performance/PerformanceHUDView.swift` | Pending CI | `CoreMotion` 30 Hz + GPS acceleration timer + mirrored HUD | Device test while parked/safe |
| Parked Cinema Engine (Zyryn + Apps + Local + Web + Split) | `IMPLEMENTING` | `ALTIMAOS/Features/Entertainment/ParkedCinemaView.swift`, `CinemaPlayerView.swift` | Pending CI | Zyryn (`id6789322932`), YouTube, Netflix, Shahid, Apple TV+, Disney+, Safari, Parked Gate | Device test & Split View test |
| Wi-Fi Drop HTTP Upload Server (Windows → iPad) | `IMPLEMENTING` | `ALTIMAOS/Core/Networking/WiFiDropServer.swift` | Pending CI | Chunked `FileHandle` writes, 6-digit PIN, safe filename validation | Test real MP4/SRT transfer |
| Altima AUX 5-Band Audio EQ Engine | `IMPLEMENTING` | `ALTIMAOS/Core/Audio/AudioEngineService.swift`, `MusicAndAudioView.swift` | Pending CI | `AVAudioEngine` + 5-band `AVAudioUnitEQ` + limiter + live route monitor | Test in Nissan Altima 2013 |
| ALTIMA Link iPhone Companion App | `IMPLEMENTING` | `ALTIMALink/` | Pending CI | Bonjour discovery, GPS bridge, Cinema Remote, Cast/Destination sender | Build & pair on device |
| Voice Commands (`Speech`) | `IMPLEMENTING` | `ALTIMAOS/Core/Input/VoiceCommandService.swift` | Pending CI | AR/EN on-demand local command recognition | Device test mic permissions |
| Diagnostics Center & Bluetooth Diagnostics | `IMPLEMENTING` | `ALTIMAOS/Features/Diagnostics/DiagnosticsCenterView.swift`, `BluetoothDiagnosticsService.swift`, `NetworkDiagnosticsService.swift` | Pending CI | Live battery/thermal/RAM/NWPath/CBCentralManager + redacted export | Verify on iPad 8 |
| GitHub Actions macOS CI/CD | `IMPLEMENTING` | `.github/workflows/ci.yml`, `project.yml` | Pending push | XcodeGen + unit tests + unsigned ARM64 IPAs | Push to GitHub |
| OBD-II / CAN-Bus Live Vehicle Data | `NOT_STARTED` | — | — | Requires external BLE OBD-II adapter (not owned) | Optional future phase |
| MKV / Non-Native Codec Software Decoding | `UNSUPPORTED` | — | — | No external FFmpeg/VLCKit dependency in v1; native MP4/MOV/M4V only | Add only if user requests |
