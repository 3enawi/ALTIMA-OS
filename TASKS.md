# TASKS.md — ALTIMA OS Roadmap & Checklist

## Cinema daily controls verification

- [x] Add favorite channel remote, live recovery, add-on resume and playback diagnostics.
- [x] Add optional compatibility and prepared HLS entry points.
- [ ] Build on macOS and verify source recovery, live favorites and the remote against real streams.

## Playback compatibility verification

- [x] Route original HTTP URLs to the native player and implement the optional internal VideoLAN variant.
- [ ] Build and sign both variants on macOS, and verify HTTP, local MKV and the companion remote on iPad.
- [ ] Verify configured Pengu access on the iPad. Its manifest returned 403 from the workstation.

## Cinema navigation and search

- [x] Separate live catalogs and on-demand browsing, with filtered title search.
- [ ] Verify provider search and channel lists on the iPad.

## Original URL playback follow-up

- [x] Implement private list import, unchanged playback URLs, and a low-bandwidth play action.
- [ ] Verify native ALTIMA, Safari HLS and VLC playback against the user's origins on iPad.

## Cinema add-on follow-up

- [x] Implement add, edit, delete, catalog browsing, source selection and HTTPS subtitle loading.
- [ ] Validate configured manifests and live playback on iPad, including switching HLS variants at slow speeds.
- [ ] Evaluate a trusted relay for sources that only offer HTTP or torrent results.

## Cinema discovery follow-up

- [x] Implement TMDB metadata and optional OMDb title ratings.
- [ ] Run iPad simulator tests and verify configured live requests on-device.
- [ ] Add manifest discovery and stream selection in the add-on phase.

## Touchpad follow-up

- [x] Connect touchpad gestures and video settings to the ALTIMA playback engine.
- [ ] Verify iPhone gesture priority and video settings with both native builds connected.
- [ ] Confirm whether Zyryn provides authorized library and playback integration for third-party apps.

## Integrated redesign follow-up

- [x] Implement coordinated iPad and iPhone flows and the native remote features.
- [ ] Run the macOS build and dual-simulator tests, then validate AUX and GPS on the actual hardware.

## Cockpit redesign verification

- [x] Implement the map/audio layout, parked cinema controls and iPhone remote changes.
- [ ] Build both targets on macOS and test on the physical iPad and iPhone.
- [ ] Verify remote playback, AUX gain, parked gating and stale GPS recovery on the deployed pair.
- [ ] Confirm whether Zyryn supports public episode links or a shared media server in the installed configuration.

## Phase 0 — Research & Feasibility
- [x] Verify CarPlay / iAP2 / MFi / BAA protocol constraints
- [x] Inspect public repositories (`carcast-public`, `tds-car-kit`, `LIVI`, `catplay`, `showcase`, `playport`, `HomePlay`)
- [x] Identify Zyryn App Store reference (`https://apps.apple.com/app/id6789322932`)
- [x] Document 20-row Direct CarPlay Feasibility Matrix in `FEASIBILITY.md`
- [x] Document open-source comparison & licenses in `OPEN_SOURCE_RESEARCH.md`

## Phase 1 — Repository, Governance & Build Pipeline
- [x] Bootstrap `ALTIMA-OS` repository & Git history
- [x] Generate OEM 1024×1024 app icons (`ALTIMAOS` + `ALTIMALink`)
- [x] Author all required engineering, security, privacy, and Windows build docs
- [x] Push repository to user's GitHub account (`https://github.com/3enawi/ALTIMA-OS`)
- [x] Confirm first green GitHub Actions macOS CI run (`51801183972` — Xcode 16.4, Unit Tests PASS, both ARM64 IPAs uploaded)

## Phase 2 — Physical Device Verification (Pending First IPA)
- [ ] Install `ALTIMAOS-iPad-Unsigned.ipa` on iPad 8 via `iloader`
- [ ] Install `ALTIMALink-iPhone-Unsigned.ipa` on iPhone via `iloader`
- [ ] Execute `DEVICE_TEST_CHECKLIST.md` (Steps 1–19)
- [ ] Record real memory, thermal, and frame-pacing results in `PERFORMANCE.md`

## Phase 3 — Core Infotainment & Cinema Refinements (Post-Device Test)
- [ ] Verify Wi-Fi Drop upload speed with real MP4 + Arabic SRT files on Windows → iPad 8
- [ ] Verify ALTIMA Link GPS Bridge latency over iPhone Personal Hotspot
- [ ] Verify 5-band Altima AUX EQ presets in Nissan Altima 2013 cabin
- [ ] Tune Night Mode & Ultra-Dim opacity for real nighttime glare
- [ ] (Optional Future) Evaluate `LIVI` + `LIVI Link` hardware dongle or BLE OBD-II module
