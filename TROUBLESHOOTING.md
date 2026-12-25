# TROUBLESHOOTING.md

- **`ALTIMA Link` does not auto-discover iPad:** Confirm both devices are on the same Wi-Fi network or iPhone Personal Hotspot (not a guest network with client isolation), grant **Local Network** permission on both devices, or enter the iPad's IP shown in `Connections` manually.
- **Wi-Fi Drop page won't load from Windows:** Ensure Wi-Fi Drop toggle is **ON**, check Windows Firewall isn't blocking LAN traffic, verify same subnet, and enter the exact 6-digit PIN displayed on the iPad.
- **Arabic subtitles show garbled characters:** ALTIMA OS tries UTF-8 first and falls back to Windows-1256 automatically. Ensure the `.srt` filename matches the video filename or select it manually inside the player.
- **No sound through Nissan Altima 2013 AUX:** Verify Lightning-to-3.5mm adapter seating, Altima head unit is set to `AUX`, iPad volume is raised, and check the active route badge in `Music & Audio`.
- **Map does not move on Wi-Fi-only iPad:** Open `ALTIMALink` on iPhone, connect to `ALTIMAOS`, and enable **Live GPS Bridge**.
- **GitHub Actions IPA fails to install in `iloader`:** Verify Developer Mode is ON, iTunes is installed on Windows, fewer than 3 active sideloaded apps exist on the device, and the cable is trusted.
