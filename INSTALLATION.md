# INSTALLATION.md — Installing via `iloader` / `SideStore`

## Prerequisites (Windows PC)
- `iloader` installed along with **iTunes** (for Apple USB `usbmuxd` drivers).
- Lightning USB cable connecting your iPad 8 (and iPhone for `ALTIMALink`).
- Personal Apple ID (free account works). Never share your Apple ID password with any third-party script or repository.

## Free Apple Account Limits
- Up to **3 active sideloaded apps** per device.
- Apps expire after **7 days** and must be refreshed/re-signed (e.g., via `SideStore` or `iloader`).
- **10 App IDs per 7 days**.
- Restricted/private entitlements cannot be preserved. Both `ALTIMAOS` and `ALTIMALink` use **zero** custom entitlements to avoid signing errors.

## Step-by-Step Installation
1. Download and unzip `ALTIMAOS-iPad-Unsigned.ipa` and `ALTIMALink-iPhone-Unsigned.ipa` from GitHub Actions Artifacts.
2. Enable **Developer Mode** on iPad & iPhone: `Settings > Privacy & Security > Developer Mode` (reboot if prompted).
3. Connect iPad to Windows PC, unlock, and tap **Trust This Computer**.
4. Open `iloader`, select `ALTIMAOS-iPad-Unsigned.ipa`, sign with your Apple ID, and install.
5. Repeat for `ALTIMALink-iPhone-Unsigned.ipa` on your iPhone (or keep only `ALTIMAOS` if you don't want the companion app).
6. Do **not** revoke existing SideStore certificates unnecessarily.

## Optional: Auto-Open ALTIMA OS When Plugged Into Car Charger
iPadOS cannot launch apps from vehicle ignition directly, but you can automate charging:
1. Open the Apple **Shortcuts** app on the iPad.
2. Go to **Automation → + → Charger → Is Connected → Run Immediately**.
3. Add action: **Open App → ALTIMA OS**.
4. Note: Screen must be unlocked (or set Auto-Lock appropriately while safely mounted).
