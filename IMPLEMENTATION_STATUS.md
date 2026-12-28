# IMPLEMENTATION_STATUS.md — Honest Feature Status

## Cinema favorites, history and recovery

See [playback and recovery](CINEMA_PLAYBACK.md) for the iPad and iPhone workflows and the optional Windows conversion path. Favorites and resume data store title identifiers and times, with fresh source URLs requested when reopening an entry.

## Native HTTP and optional VideoLAN

Play in ALTIMA passes the original HTTP or HTTPS stream URL to AVPlayer. ATS defaults apply. The optional compatibility build uses VideoLAN’s pinned Swift package for supported local and HTTPS formats and exposes playback, seek, volume and supported video controls to ALTIMA Link. No unsigned compatibility variant is automatically published.

On macOS, use XcodeGen with project.vlc.yml or select compatibility_player in the manual CI workflow, then test MKV and playback commands on iPad. Check the upstream license before public binary distribution. Windows verification used silent H.264 HLS and MKV test patterns served over local HTTP, and the configured Pengu manifest returned HTTP 403 from the workstation. Neither establishes iPad playback support.

## Cinema browsing tabs

Movies & series includes TMDB title search, movie and series filters, and compatible on-demand catalogs from installed add-ons. Live TV shows advertised channel catalogs and supports searching the loaded channel list. Use Add-ons to manage manifest links.

## Playback using original links

Add-ons & live accepts a plain-text HTTPS manifest list from Files. Registration saves each link before checking its manifest. The source list passes HTTPS URLs to ALTIMA and opens HTTP URLs unchanged in a Safari viewer. VLC handoff embeds the original URL as an encoded argument and leaves its scheme, port, path and query intact. Third-party playback uses that player's controls. Low-bandwidth mode excludes flagged heavy streams from its suggested play action and continues to request an adaptive limit inside ALTIMA.

## Cinema add-ons

Use Cinema → Add-ons & live → Add manifest URL. The configured URL remains in device Keychain, and the list displays the provider name and host. Edit or delete an entry from its menu. Open a catalog to browse its entries, or use Show sources on a movie or episode in Discover.

Playback uses HTTPS. HTTP sources offer an explicit HTTPS attempt and an external-link option. A host with only HTTP needs a provider-supplied HTTPS endpoint or a trusted relay. Torrent-only results and streams with custom headers are identified in the UI. Low-bandwidth mode prefers 480p or below and requests up to about 1.5 Mbps for adaptive playback. Fixed-rate streams require a lighter source. For example, 10 MB/s equals 80 Mbps.

Only unconfigured public manifests were checked from the workstation. Workspace responses were returned for HdHub and SubDL. Other public endpoints returned 403. Configured links and live video playback still need to be verified on the iPad.

## Cinema metadata APIs

Open Cinema → Discover → API keys on the iPad. Use a TMDB API Read Access Token and, optionally, one OMDb API key. OMDb is queried only after opening a title with an IMDb identifier. No credentials are bundled with the source. The metadata catalog runs independently of local playback and the existing web theater.

## iPhone touchpad

The Remote tab controls active ALTIMA playback. Video fit and speed require updated builds on both devices. Zyryn remains an external launch. Its App Store listing describes account export and Sign in with Apple, and does not document third-party library, account or playback APIs.

## Integrated cockpit

See [the redesign overview](COCKPIT_REDESIGN.md) for screen and file mappings, platform behavior, and device acceptance steps.

## Cockpit redesign (unreleased)

The built-in map uses MapKit. ALTIMA Link can open a selected result in Google Maps on iPhone. Cinema plays supported direct HTTPS MP4, M4V, MOV and HLS links internally and launches Zyryn as a separate app. A recent detected movement ends the in-app parked session. Test both targets on physical hardware before publishing.

Allowed tags: `NOT_STARTED`, `RESEARCHING`, `IMPLEMENTING`, `COMPILED`, `UNIT_TESTED`, `SIMULATOR_TESTED`, `DEVICE_TEST_REQUIRED`, `DEVICE_VERIFIED`, `EXPERIMENTAL`, `BLOCKED`, `UNSUPPORTED`.

| Feature / Module | Status | Primary Files | Tests | Evidence / Notes | Next Action |
|---|---|---|---|---|---|
| Direct Native Wireless CarPlay Receiver (no JB/dongle/MFi) | `BLOCKED` | `ALTIMAOS/Core/CarPlay/DirectCarPlayResearchEngine.swift`, `FEASIBILITY.md` | Diagnostic Gates A–J | Stock iPadOS 26.x blocks BT Classic SDP/RFCOMM, iAP2, and MFi/BAA entitlements | Preserve honest diagnostics; evaluate `LIVI Link` dongle only if user wants hardware |
| AirPlay Mirroring Guidance (Labeled Honestly) | `IMPLEMENTING` | `ALTIMAOS/Features/Connections/ConnectionsView.swift` | Local script validation | Cannot embed proprietary AirPlay receiver without external stack; documents native/mirror workflow honestly | Device test with iPhone |
| ALTIMA Link Protocol & Framing | `UNIT_TESTED` | `Shared/AltimaLinkProtocol.swift` | `ALTIMAOSTests/AltimaLinkProtocolTests.swift` | Passed in CI run `51801183972` (Xcode 16.4) | Pair on physical devices |
| 15-State Connection State Machine | `UNIT_TESTED` | `Shared/ConnectionStateMachine.swift` | `ALTIMAOSTests/ConnectionStateMachineTests.swift` | Passed in CI run `51801183972` (Xcode 16.4) | Pair on physical devices |
| Touch Coordinate Mapper | `UNIT_TESTED` | `Shared/CoordinateMapper.swift` | `ALTIMAOSTests/CoordinateMapperTests.swift` | Passed in CI run `51801183972` (Xcode 16.4) | Reuse when remote touch supported |
| Arabic SRT / VTT Subtitle Parser | `UNIT_TESTED` | `Shared/SRTSubtitleParser.swift` | `ALTIMAOSTests/SRTSubtitleParserTests.swift` | Passed in CI run `51801183972` (Xcode 16.4) | Test Arabic Windows-1256 file on iPad |
| Series Episode Grouper | `UNIT_TESTED` | `Shared/EpisodeGrouper.swift` | `ALTIMAOSTests/EpisodeGrouperTests.swift` | Passed in CI run `51801183972` (Xcode 16.4) | Test with real series folder |
| Log Redactor | `UNIT_TESTED` | `Shared/LogRedactor.swift` | `ALTIMAOSTests/LogRedactorTests.swift` | Passed in CI run `51801183972` (Xcode 16.4) | Verify exported report on device |
| ALTIMA OS OEM Dashboard (4:3 Landscape) | `DEVICE_TEST_REQUIRED` | `ALTIMAOS/Features/Dashboard/HomeDashboardView.swift`, `ALTIMAOS/UI/` | Compiled Release ARM64 | Built cleanly in CI run `51801183972` | Install `ALTIMAOS-iPad-Unsigned.ipa` via `iloader` |
| Live Navigation (`MKMapView` + GPS Bridge) | `DEVICE_TEST_REQUIRED` | `ALTIMAOS/Features/Navigation/NavigationDriveView.swift`, `ALTIMAOS/Core/Location/LocationAndMotionEngine.swift` | Compiled Release ARM64 | Built cleanly in CI run `51801183972` | Device test with Hotspot GPS |
| Performance & Windshield HUD (G-Force + 0–100) | `DEVICE_TEST_REQUIRED` | `ALTIMAOS/Features/Performance/PerformanceHUDView.swift` | Compiled Release ARM64 | Built cleanly in CI run `51801183972` | Device test while parked/safe |
| Parked Cinema Engine (Zyryn + Apps + Local + Web + Split) | `DEVICE_TEST_REQUIRED` | `ALTIMAOS/Features/Entertainment/ParkedCinemaView.swift`, `CinemaPlayerView.swift` | Compiled Release ARM64 | Zyryn pinned #1 (`zyryn://` + App Store fallback); built in `51801183972` | Device test & Split View test |
| Wi-Fi Drop HTTP Upload Server (Windows → iPad) | `DEVICE_TEST_REQUIRED` | `ALTIMAOS/Core/Networking/WiFiDropServer.swift` | Compiled Release ARM64 | Chunked `FileHandle` writes, 6-digit PIN; built in `51801183972` | Test real MP4/SRT transfer |
| Altima AUX 5-Band Audio EQ Engine | `DEVICE_TEST_REQUIRED` | `ALTIMAOS/Core/Audio/AudioEngineService.swift`, `MusicAndAudioView.swift` | Compiled Release ARM64 | `AVAudioEngine` + 5-band EQ + Apple Peak Limiter; built in `51801183972` | Test in Nissan Altima 2013 |
| ALTIMA Link iPhone Companion App | `DEVICE_TEST_REQUIRED` | `ALTIMALink/` | Compiled Release ARM64 | Built cleanly in CI run `51801183972` | Install `ALTIMALink-iPhone-Unsigned.ipa` via `iloader` |
| Voice Commands (`Speech`) | `DEVICE_TEST_REQUIRED` | `ALTIMAOS/Core/Input/VoiceCommandService.swift` | Compiled Release ARM64 | Built cleanly in CI run `51801183972` | Device test mic permissions |
| Diagnostics Center & Bluetooth Diagnostics | `DEVICE_TEST_REQUIRED` | `ALTIMAOS/Features/Diagnostics/DiagnosticsCenterView.swift`, `BluetoothDiagnosticsService.swift`, `NetworkDiagnosticsService.swift` | Compiled Release ARM64 | Built cleanly in CI run `51801183972` | Verify on iPad 8 |
| GitHub Actions macOS CI/CD | `COMPILED` | `.github/workflows/ci.yml`, `project.yml` | Run `51801183972` PASS | Both unsigned ARM64 IPAs uploaded | Ready for future PRs/pushes |
| OBD-II / CAN-Bus Live Vehicle Data | `NOT_STARTED` | — | — | Requires external BLE OBD-II adapter (not owned) | Optional future phase |
| MKV / Non-Native Codec Software Decoding | `UNSUPPORTED` | — | — | No external FFmpeg/VLCKit dependency in v1; native MP4/MOV/M4V only | Add only if user requests |
