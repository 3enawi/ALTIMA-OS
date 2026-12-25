# OPEN_SOURCE_RESEARCH.md — Verified Community Project Comparison

All entries below were checked against public search/GitHub metadata on 2026-12-25. No external GPL code was copied into ALTIMA OS.

| Project | URL / Owner | Source Status | License | Platform / Hardware Required | Auth / Jailbreak Requirement | Actual Relevance to ALTIMA OS |
|---|---|---|---|---|---|---|
| `rPlayAI/carcast-public` | https://github.com/rPlayAI/carcast-public | Closed source (docs/issues/releases only) | Proprietary | macOS, Windows, Android, iCarCast (iOS/iPadOS) | Beta/TestFlight builds expire; user confirmed receiver-only lacked native CarPlay without full TestFlight companion | Not reusable; confirms receiver-only limitation without companion |
| `Jaymcnuggets/carcast` | GitHub handle referenced in prompt | **Not publicly found** under exact path | Unknown | N/A | N/A | Cannot verify or rely upon |
| `thomasdye12/tds-car-kit` | https://github.com/thomasdye12/tds-car-kit | Public Swift (~93%) | **GPL-3.0-or-later** | iPad receiver + iPhone companion (or browser port `8765`) | Excludes proprietary `certificate.p7b`, `leaf.cer`, `private.x963` required for CarPlay auth | Reference only; GPL-3.0 incompatible with MIT & missing auth files |
| `f-io/LIVI` | https://github.com/f-io/LIVI | Public Rust + Slint | **GPL-3.0-or-later** (NOTICE attribution) | Linux, Android, macOS, iOS (`arm64` unsigned `.ipa`) | Needs physical MFi chip, imported certs, or **`LIVI Link`** flashed onto a compatible Carlinkit dongle (`livi-link-provision`, Linux/macOS) | **Best future hardware path** (Architecture C) if user buys & flashes a compatible dongle |
| `catplay-labs/catplay` | https://github.com/catplay-labs/catplay | Public Rust | Open source (`catplay` org) | Embedded Linux / Carlinkit dongle firmware | Designed for USB/Wi-Fi/BT hardware dongles, not stock iPadOS sandbox | Strong protocol reference for embedded Linux dongles |
| `amineross/showcase` | https://aminerostane.com/articles/showcase | Public writeup + repo | Open / Jailbreak repo | Jailbroken iOS/iPadOS 12+ | **Requires Jailbreak** + custom entitlements for BAA + `Share` tweak for Wi-Fi-only Hotspot | Proves why stock iPadOS 26.x cannot replicate this without jailbreak |
| `youcci/playport` | https://github.com/youcci/playport | Public Kotlin/TS + macOS Swift `bt-bridge` | Open source | JVM server + macOS `IOBluetooth` + web client | Requires Mac/server running in car + creds | Not standalone on iPadOS |
| `surfine/HomePlay` | https://github.com/surfine/HomePlay | Public Swift/RealityKit | Open source | macOS only | Requires macOS Bluetooth + credentials | macOS only, not iPadOS |

## Third-Party Media App Requested by User
- **Zyryn** (`https://apps.apple.com/app/id6789322932`): App Store media organizer/player (movies, TV shows, local files, media servers, live TV). Integrated in `ALTIMAOS` Parked Cinema Apps via its official App Store / Universal Link, with an editable custom URL scheme field in Settings (no undocumented scheme invented).
