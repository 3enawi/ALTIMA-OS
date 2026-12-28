# CHANGELOG.md

## Cinema daily controls and recovery

- Added live favorites and an iPhone channel remote, resume for add-on titles, bounded live retry, lighter-source recovery, and source diagnostics. Added a relay URL action and Windows HLS preparation for local media.

## Native playback and compatibility build

- Added original HTTP URL playback through AVPlayer and an optional VideoLAN engine for additional local and HTTPS formats. Both route companion playback commands through ALTIMA.

## Separate movies, series and live TV

- Added dedicated cinema tabs for movies and series, live TV and add-on management. Added title search while typing and separate TMDB movie and series filters.

## Original source URLs and VLC fallback

- Preserved original provider stream URLs, added list import, and offered Safari or VLC for compatible playback. Low-bandwidth playback can select an identified lighter source directly.

## Cinema add-ons and live catalogs

- Added encrypted on-device configuration, public manifest parsing, catalogs, title and episode stream lookup, and compatible HTTPS subtitles. Added source quality ordering and adaptive playback targets for slower links.

## Cinema discovery

- Added TMDB discovery, title search, posters, details, and seasons and episodes. Added optional OMDb ratings by IMDb identifier. Service credentials are entered on-device and kept in Keychain.

## Pro remote touchpad

- Added iPhone gestures for play, pause, relative seeking, volume and video fit or fill. Added synchronized video speed controls.

## No-billing navigation and parking

- Removed the large vehicle image from the headers. Added save-and-send parking with walking directions and requested native Google navigation on iPhone via keyless Maps URLs.

## Integrated cockpit redesign

- Rebuilt the drive, audio, cinema, companion, connection, settings and trip flows. Added shared Altima artwork, live iPhone remote seeking and gain, local media resume and bidirectional destinations with a Google Maps handoff.

## Unreleased cockpit redesign

- Added a map and audio layout with a full-map toggle, simplified status and shortcuts, and a top-down sedan marker.
- Added remote volume, local video selection, Zyryn launch and direct HTTPS video playback. Cinema queue uses a menu and full screen hides system controls specific to ALTIMA.
- Marked simulated companion fixes and cleared expired companion speed. Added an external Google Maps directions link on iPhone.

## [0.1.0] - 2026-12-25
### Changed
- Pinned **Zyryn** permanently as #1 Cinema app across Home Dashboard and Parked Cinema with direct `zyryn://` launch, automatic App Store fallback (`id6789322932`), and Apple Shortcuts preset in Settings.
- Added `zyryn` and `shortcuts` to `LSApplicationQueriesSchemes` in `project.yml`.

### Added
- Phase 0 verified research documentation (`FEASIBILITY.md`, `PROTOCOL_RESEARCH.md`, `OPEN_SOURCE_RESEARCH.md`, `ARCHITECTURE.md`, `API_CAPABILITIES.md`).
- Engineering, build, install, testing, security, privacy, and troubleshooting docs.
- Shared Swift protocol and utility layer (`AltimaLinkProtocol`, `ConnectionStateMachine`, `CoordinateMapper`, `SRTSubtitleParser`, `EpisodeGrouper`, `LogRedactor`, `CoreProtocols`).
- Native iPadOS app `ALTIMAOS` (4:3 OEM dashboard, Arabic RTL/English, MapKit navigation + GPS bridge, Performance & Windshield HUD, Parked Cinema with Zyryn/YouTube/Netflix/Shahid/Apple TV+/Disney+/Safari + Wi-Fi Drop + CinemaPlayerView with Arabic SRT/VTT, 5-band Altima AUX EQ, Voice Commands, Remote Tester, Honest Connections/CarPlay Diagnostics).
- Native iOS companion app `ALTIMALink` (Bonjour discovery, GPS telemetry bridge, Cinema Remote, Cast & Destination sender).
- Unit test suite `ALTIMAOSTests`.
- Pure-Python OEM app icon generator (`Scripts/generate_icons.py`).
- XcodeGen specification (`project.yml`) and GitHub Actions macOS CI workflow (`.github/workflows/ci.yml`).
- Windows validation and GitHub push scripts (`Scripts/validate_repo.ps1`, `Scripts/push-to-github.ps1`).
