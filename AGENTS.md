# AGENTS.md — ALTIMA OS Engineering Rules

## Project Identity
- **Repository:** `ALTIMA-OS`
- **Primary App (`ALTIMAOS`):** Native iPadOS automotive infotainment & Parked Cinema system (`com.altimaos.infotainment`). Target: iPad 8th Generation (10.2" 4:3, 2160×1620 px / 1080×810 pt, A12 Bionic, ~3 GB RAM, iPadOS 26.x).
- **Companion App (`ALTIMALink`):** Native iOS companion (`com.altimaos.link`) providing live GPS telemetry bridge, Cinema Remote Control, and Share/Cast-to-iPad links over local network (`_altimalink._tcp`).
- **Vehicle:** Nissan Altima 2013 (US specification, standard trim, AUX audio input).

## Non-Negotiable Rules
1. **Honesty First:** Never fabricate CarPlay connectivity, MFi certificates, test results, benchmarks, CAN-bus/OBD-II telemetry, or DRM bypasses.
2. **Direct CarPlay Status:** On stock iPadOS 26.x (no jailbreak, no external dongle, no proprietary certificates), direct native wireless Apple CarPlay receiver operation is **`BLOCKED` / `UNSUPPORTED`**. AirPlay mirroring must always be labeled `AirPlay Receiver / Screen Mirroring — Not Native CarPlay`.
3. **No Restricted Entitlements:** Do not add private or restricted Apple entitlements. Both apps must compile cleanly and sign with a free personal Apple account via `iloader` or `SideStore`.
4. **Zero External Dependencies:** Stick to Apple first-party frameworks (`SwiftUI`, `UIKit`, `Network`, `CoreBluetooth`, `CoreLocation`, `MapKit`, `CoreMotion`, `AVFoundation`, `AVKit`, `MediaPlayer`, `Speech`, `Security`, `UniformTypeIdentifiers`, `OSLog`, `WebKit`). Never copy GPL code from `tds-car-kit` or `LIVI`.
5. **Compiler Compatibility:** Maintain `SWIFT_VERSION: "5.0"` and `IPHONEOS_DEPLOYMENT_TARGET: "17.0"` in `project.yml`. Use `MKMapView` (`UIViewRepresentable`) for maps and two-parameter `.onChange(of:) { _, newValue in }`.
6. **Hardware Hygiene (A12 / 3 GB RAM):** Stream HTTP uploads to disk (`FileHandle`), cap diagnostic log buffers (500 entries), stop `CMMotionManager` when inactive or under thermal pressure, release inactive players.
7. **Safety:** Document the Nissan Altima 2013 hazard-light/climate control obstruction risk. Gate video playback behind explicit Parked Mode confirmation.
8. **No Secrets:** Never commit Apple IDs, `.p12`, `.mobileprovision`, `.cer`, `.p7b`, `.x963`, `.pk8`, or API keys.

## Workflow
1. Edit modular files cleanly (avoid unnecessary duplication).
2. Run `powershell -ExecutionPolicy Bypass -File Scripts/validate_repo.ps1` after changes.
3. Update `IMPLEMENTATION_STATUS.md`, `TASKS.md`, and `CHANGELOG.md` whenever feature state changes.
4. Use GitHub Actions (`.github/workflows/ci.yml`) on macOS runners to compile, run `ALTIMAOSTests`, and export unsigned IPAs for `iloader`.
