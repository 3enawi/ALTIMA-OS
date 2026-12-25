# KNOWN_LIMITATIONS.md

1. **Direct Native Wireless CarPlay:** `BLOCKED / UNSUPPORTED` on stock iPadOS 26.x without jailbreak, external hardware dongle, or proprietary MFi/BAA certs.
2. **Remote Touch Control of iPhone Apps:** iPadOS/iOS strictly forbids third-party apps from injecting touch input into other iOS apps.
3. **Reading SMS/WhatsApp:** iOS provides no public API for third-party apps to read or reply to SMS/WhatsApp messages.
4. **Vehicle Telemetry:** No CAN-bus, RPM, coolant temperature, fuel level, gear, parking brake, steering-wheel button, or amplifier control without external hardware (e.g., future BLE OBD-II adapter).
5. **Embedded Video & DRM:** Netflix, Disney+, Shahid, and some YouTube videos restrict embedded playback. ALTIMA OS opens official installed apps (or Split View / PiP) and respects DRM.
6. **MKV / Non-Native Codecs:** v1 uses Apple native `AVPlayer` (`MP4`, `MOV`, `M4V`, `MP3`, `AAC`, `M4A`, `WAV`, `ALAC`). MKV files require remuxing to MP4 or a future VLCKit/FFmpeg integration.
7. **Free Apple Account Expiry:** Apps signed via `iloader` with a free account expire after 7 days.
8. **Physical Mount Obstruction:** Nissan Altima 2013 hazard button and climate controls must remain accessible before driving.
