# DECISIONS.md — Architecture Decision Log

## ADR-001: Honest Classification of Direct Wireless CarPlay
- **Decision:** Classify Architecture A (direct native wireless Apple CarPlay receiver on stock iPadOS 26.x without jailbreak, dongle, or proprietary certificates) as `BLOCKED / UNSUPPORTED`.
- **Rationale:** Stock iPadOS exposes no public API for Bluetooth Classic SDP/RFCOMM accessory emulation, iAP2 transport, or MFi/BAA authentication. Sideloading with a free Apple account via `iloader`/`SideStore` cannot preserve restricted/private entitlements.
- **Consequence:** Preserve real public-API feasibility diagnostics (Gates A–J) and deliver full value via `ALTIMA OS` + `ALTIMA Link`.

## ADR-002: Companion Ecosystem (`ALTIMA OS` + `ALTIMA Link`)
- **Decision:** Build a single XcodeGen project containing both `ALTIMAOS` (iPad) and `ALTIMALink` (iPhone), communicating directly over LAN / Personal Hotspot via Bonjour (`_altimalink._tcp`) + length-prefixed JSON over TCP.
- **Rationale:** Solves the Wi-Fi-only iPad GPS gap, enables full couch/reclined Cinema Remote control from the iPhone, and enables Share/Cast-to-Car without any cloud server or TestFlight dependency.

## ADR-003: Zero External Dependencies & Swift 5 Language Mode
- **Decision:** Use only Apple first-party frameworks, `SWIFT_VERSION: "5.0"`, `IPHONEOS_DEPLOYMENT_TARGET: "17.0"`, and `MKMapView` (`UIViewRepresentable`).
- **Rationale:** Maximizes compilation reliability across both Xcode 16 (`macos-15`) and Xcode 26 (`macos-26`) GitHub Actions runners without Swift Package resolution failures or Swift 6 strict-concurrency delegate errors. No GPL code is copied from `tds-car-kit` or `LIVI`.

## ADR-004: Zyryn App Integration via Official App Store / Universal Link
- **Decision:** Default the Zyryn shortcut to `https://apps.apple.com/app/id6789322932` and expose an editable custom URL scheme field in Settings.
- **Rationale:** Zyryn's internal custom URL scheme is not publicly documented; we never invent undocumented schemes.

## ADR-005: Chunked Wi-Fi Drop HTTP Server & A12 Memory Discipline
- **Decision:** Implement `WiFiDropServer` directly with `Network.framework` writing incoming upload chunks straight to `FileHandle` in `Documents/CinemaLibrary/`, protected by an on-demand toggle and a 6-digit session PIN.
- **Rationale:** Allows Windows PC → iPad wireless transfer of large movies and `.srt` subtitles without iTunes, cables, or blowing through 3 GB RAM.

## ADR-006: Free Apple Account Compatibility
- **Decision:** Zero custom `.entitlements` files; keep `UIRequiresFullScreen: false` for iPadOS Split View / Slide Over.
- **Rationale:** Ensures `iloader` and `SideStore` can re-sign and install both unsigned ARM64 IPAs cleanly.
