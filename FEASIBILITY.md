# FEASIBILITY.md — Direct Wireless Apple CarPlay Feasibility Matrix

Target platform: **iPad 8th Generation (A12 Bionic, iPadOS 26.x, stock / non-jailbroken, sideloaded via `iloader` with a free Apple account, no external dongle, no iPhone companion app).**

## Verdict
**Direct Native Wireless Apple CarPlay Receiver (Architecture A) is `BLOCKED / UNSUPPORTED` on stock iPadOS 26.x.**

The three hard platform blockers are:
1. **No Bluetooth Classic accessory API (SDP / RFCOMM):** Public `CoreBluetooth` exposes BLE only. Wireless CarPlay bootstrap requires Bluetooth Classic pairing, SDP advertisement, and RFCOMM transport for iAP2.
2. **No iAP2 / MFi / Apple BAA authentication access:** iOS rejects CarPlay session setup unless the receiver proves identity via a physical MFi coprocessor or Apple's internal BAA path (used by Xcode's CarPlay Simulator). Free sideloading strips restricted/private entitlements.
3. **No unrestricted Hotspot/Wi-Fi P2P handover API:** Wi-Fi-only iPads cannot programmatically host a Personal Hotspot without jailbreak tweaks (e.g., Showcase's `Share` tweak).

## 20-Item Technical Feasibility Matrix

| # | Capability | Classification | Public API? | Entitlement / Blocker | Stock iPadOS? | Evidence / Reference |
|---|---|---|---|---|---|---|
| 1 | Bluetooth Classic accessory advertisement | Requires private API / external hardware | No | Private stack / MFi | Not demonstrated | Apple CoreBluetooth docs (BLE only) |
| 2 | BLE advertisement | Supported with ordinary permissions | Yes (`CBPeripheralManager`) | `NSBluetoothAlwaysUsageDescription` | Demonstrated | CoreBluetooth docs (cannot trigger CarPlay) |
| 3 | Bluetooth service discovery (SDP) | Requires private API / external hardware | No | Private BT Classic stack | Not demonstrated | CoreBluetooth docs |
| 4 | Bluetooth accessory pairing | Requires restricted entitlement / external HW | No | System-managed / ExternalAccessory MFi | Not demonstrated | Apple ExternalAccessory docs |
| 5 | RFCOMM communication | Requires private API / external hardware | No | No public RFCOMM API on iPadOS | Not demonstrated | CoreBluetooth vs IOBluetooth (macOS only) |
| 6 | L2CAP communication (BLE CoC only) | Supported with ordinary permissions (BLE only) | Yes (`CBL2CAPChannel`) | BLE only; not Classic CarPlay | Demonstrated (BLE) | CoreBluetooth docs |
| 7 | Wi-Fi network discovery | Supported with ordinary permissions (limited) | Partial (`NWPathMonitor`) | `NEHotspotHelper` restricted | Partial | Network.framework docs |
| 8 | Wi-Fi connection negotiation (AP/P2P) | Requires restricted entitlement / jailbreak | No | Personal Hotspot creation blocked on Wi-Fi iPad | Not demonstrated | Showcase required `Share` tweak |
| 9 | Bonjour advertisement (`_altimalink._tcp`) | Supported with ordinary permissions | Yes (`NWListener`) | `NSLocalNetworkUsageDescription` + `NSBonjourServices` | Demonstrated | Network.framework docs |
| 10 | TCP listeners | Supported with ordinary permissions | Yes (`NWListener`) | Local Network permission | Demonstrated | Network.framework docs |
| 11 | UDP listeners | Supported with ordinary permissions | Yes (`NWListener`) | Local Network permission | Demonstrated | Network.framework docs |
| 12 | iAP2 transport | Requires restricted entitlement / external HW | No | MFi accessory protocol | Not demonstrated | `catplay`, `tds-car-kit`, `LIVI` docs |
| 13 | Accessory authentication (MFi / BAA) | Requires external HW / proprietary certs / jailbreak | No | MFi chip or BAA internal entitlement | Not demonstrated | `amineross/showcase`, `tds-car-kit` |
| 14 | CarPlay service discovery (iPhone recognizes iPad) | Requires private API / external HW / certs | No | Fails without #1, #12, #13 | Not demonstrated | Apple CarPlay protocol stack |
| 15 | CarPlay session negotiation (RTSP/AirPlay-CarPlay) | Requires valid auth (#13) | No | Blocked by auth & entitlement gate | Not demonstrated | `f-io/LIVI`, `tds-car-kit` |
| 16 | H.264/HEVC video reception & decoding | Supported with ordinary permissions | Yes (`VideoToolbox` / `AVFoundation`) | Public API exists; no CarPlay feed without #15 | Demonstrated (standalone) | VideoToolbox docs |
| 17 | Real-time audio reception & playback | Supported with ordinary permissions | Yes (`AVAudioEngine` / `AVAudioSession`) | Public API exists; no CarPlay feed without #15 | Demonstrated (standalone) | AVFoundation docs |
| 18 | Touch forwarding (to iPhone) | Supported locally; blocked into iOS apps | Local only | No public API injects touches into iOS | Not demonstrated | iOS sandbox security |
| 19 | Background execution | Supported with limitations | Partial (`audio`, `location`) | Receiver servers suspend in background | Partial | UIBackgroundModes docs |
| 20 | Automatic reconnection | Supported for custom `_altimalink._tcp` | Yes | Not possible for blocked native CarPlay | Demonstrated (custom) | `NWBrowser` / retry policy |

## Feasibility Gates (A–J)

| Gate | Criterion | Status | Evidence |
|---|---|---|---|
| A | Native iPad application compiles | `PASS` | Xcode 16.4 (`macos-15`) green build: https://github.com/3enawi/ALTIMA-OS/actions/runs/51801183972 |
| B | App installs and launches on physical iPad 8 | `DEVICE_TEST_REQUIRED` | Install unsigned IPA via `iloader` |
| C | Local Network permission granted | `DEVICE_TEST_REQUIRED` | Verify in Diagnostics Center |
| D | Supported discovery (`_altimalink._tcp`) works | `DEVICE_TEST_REQUIRED` | Test with `ALTIMALink` on iPhone |
| E | iPhone `Settings > General > CarPlay` recognizes iPad | `BLOCKED` | Blocked by BT Classic SDP/RFCOMM, iAP2, and MFi/BAA auth |
| F | Genuine CarPlay session established | `BLOCKED` | Blocked upstream by Gate E |
| G | Real CarPlay video displayed | `BLOCKED` | Blocked upstream by Gate F |
| H | Real CarPlay audio received | `BLOCKED` | Blocked upstream by Gate F |
| I | Touch input forwarded to CarPlay | `BLOCKED` | Blocked upstream by Gate F |
| J | CarPlay reconnection demonstrated | `BLOCKED` | Blocked upstream by Gate F |
