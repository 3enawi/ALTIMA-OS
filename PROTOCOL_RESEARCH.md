# PROTOCOL_RESEARCH.md — Apple CarPlay vs. AirPlay Protocol Breakdown

## Relationship Between CarPlay and AirPlay
Wireless Apple CarPlay is **not** simply an AirPlay screen-mirroring receiver. While the post-authentication media transport uses AirPlay-derived streaming (RTSP setup, H.264/HEVC video, audio channels, encrypted via ChaCha20-Poly1305) plus a back-channel for HID/touch input, an iPhone **will not** expose CarPlay or list a device in `Settings > General > CarPlay` unless the full bootstrap and cryptographic authentication succeed first.

## Required Wireless CarPlay Stack
1. **Bluetooth Classic Pairing & SDP:** Advertises the accessory's CarPlay/iAP2 service records. *(Blocked on stock iPadOS — `CoreBluetooth` exposes BLE only.)*
2. **RFCOMM / iAP2 Control Link:** Identifies device capabilities, audio/display specs, and initiates Wi-Fi handoff. *(No public RFCOMM API on iPadOS.)*
3. **Accessory Authentication (MFi Coprocessor or BAA):**
   - Certified head units use a hardware **Apple MFi Authentication Coprocessor** signing an iAP2 cryptographic challenge.
   - Apple's macOS **CarPlay Simulator** lacks an MFi chip and instead relies on Apple's internal **BAA** certificate/attestation path.
   - Jailbreak project **Showcase** (`amineross/showcase`) leveraged BAA using jailbreak-granted entitlements. Stock iPadOS + free sideloading (`iloader` / `SideStore`) cannot grant those entitlements.
4. **Wi-Fi Handover:** Receiver shares Wi-Fi AP SSID/passphrase over iAP2; iPhone joins the link for high-bandwidth video/audio. *(Wi-Fi-only iPads cannot programmatically create Personal Hotspot without a jailbreak tweak.)*
5. **Encrypted Media Session & HID Input:** H.264/HEVC video, PCM/AAC audio, and normalized touch coordinate back-channel.

## Why AirPlay Screen Mirroring Differs
- Standard AirPlay mirroring is **one-way** (video/audio from iPhone to receiver) with **no touch-back control**.
- It is strictly for screen mirroring; Apple DRM blocks protected playback (e.g., Netflix) over mirrored paths.
- ALTIMA OS never labels AirPlay mirroring as native CarPlay.

## How ALTIMA Link Works (Our Legal, Public-API Companion Protocol)
- Service type: `_altimalink._tcp` via `Network.framework` (`NWListener` / `NWBrowser`).
- Framing: 4-byte big-endian `UInt32` length prefix + UTF-8 JSON (`maxFrameBytes = 1_048_576`).
- Payloads: `hello`, `telemetry` (GPS lat/lon/speed/course/altitude/accuracy), `destination`, `castURL`, `remoteCommand`, `playbackStatus`.
- Zero cloud servers, zero private APIs, zero restricted entitlements.
