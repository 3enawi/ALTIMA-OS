# DEVICE_TEST_CHECKLIST.md — Physical iPad 8 & iPhone Checklist

1. Install `ALTIMAOS-iPad-Unsigned.ipa` via `iloader` on iPad 8 (iPadOS 26.x).
2. Launch `ALTIMA OS` and verify crisp 4:3 landscape layout (no clipped dock or controls).
3. Grant permissions when prompted (Local Network, Bluetooth, Location, Microphone/Speech only when used).
4. Open **Diagnostics Center** and record device model, iOS version, free/resident memory, thermal state, battery state.
5. Connect iPhone and iPad to the same Wi-Fi network (or iPhone Personal Hotspot).
6. Enable Bluetooth on both devices.
7. Open **Connections → Direct CarPlay Feasibility** and run the public-API diagnostic probe.
8. Open iPhone `Settings > General > CarPlay`.
9. Verify honestly whether `ALTIMA OS` appears (expected: **No**, documenting stock iPadOS BT Classic/iAP2/MFi blocker).
10. Record actual discovery results in `FEASIBILITY.md`.
11. Install `ALTIMALink-iPhone-Unsigned.ipa` on iPhone via `iloader`.
12. Launch `ALTIMA Link` and verify `_altimalink._tcp` discovers `ALTIMA OS` (or connect via manual IP).
13. Enable **Live GPS Bridge** on `ALTIMA Link` and confirm speed/location updates in `ALTIMA OS` Navigation & Performance HUD.
14. Turn on **Wi-Fi Drop** inside Parked Cinema; upload a sample MP4 + Arabic `.srt` from Windows browser using the 6-digit PIN.
15. Confirm Parked Mode safety gate, play video, verify Arabic subtitles render in bottom black bar, test ±0.5s sync and Touch Lock.
16. Test **ALTIMA Link Cinema Remote** (Play/Pause, ±10s, Dim, Subtitles, HUD toggle) from iPhone.
17. Test **AUX audio output** to Nissan Altima 2013 head unit and compare 5-band EQ presets.
18. Test disconnect/reconnect after toggling Wi-Fi or backgrounding `ALTIMALink`.
19. Export redacted diagnostics report from Diagnostics Center.
