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

## Option A (Recommended): Zero-Cable OTA Updates in SideStore
Add ALTIMA OS once as a custom source in **SideStore** — after that, every new build updates **in place** without deleting the app, losing local movies/settings, or touching a USB cable:

1. Open **SideStore → Browse → Sources → `+`**.
2. Paste this permanent source URL:
   ```
   https://raw.githubusercontent.com/3enawi/ALTIMA-OS/main/source.json
   ```
3. Install **ALTIMA OS** on your iPad (and **ALTIMA Link** on your iPhone if you want live GPS/heading).
4. Whenever a new build finishes on GitHub Actions, open SideStore and tap **UPDATE** (same Bundle ID `com.altimaos.infotainment` / `com.altimaos.link` updates over the existing app and keeps your data intact).

> [!TIP]
> Direct raw `.ipa` downloads (no `.zip` wrapper) are also published on [GitHub Releases](https://github.com/3enawi/ALTIMA-OS/releases) as a backup for `iloader`.

## Option B: Step-by-Step USB Installation (`iloader`)
1. Download `ALTIMAOS-iPad-Unsigned.ipa` and `ALTIMALink-iPhone-Unsigned.ipa` directly from [GitHub Releases](https://github.com/3enawi/ALTIMA-OS/releases/latest) (or unzip them from GitHub Actions Artifacts).
2. Enable **Developer Mode** on iPad & iPhone: `Settings > Privacy & Security > Developer Mode` (reboot if prompted).
3. Connect iPad to Windows PC, unlock, and tap **Trust This Computer**.
4. Open `iloader`, select `ALTIMAOS-iPad-Unsigned.ipa`, sign with your Apple ID, and install (keep the same Apple ID & Bundle ID to update in place without deleting).
5. Repeat for `ALTIMALink-iPhone-Unsigned.ipa` on your iPhone (or keep only `ALTIMAOS` if you don't want the companion app).
6. Do **not** revoke existing SideStore certificates unnecessarily.

## Optional: Auto-Open ALTIMA OS When Plugged Into Car Charger
iPadOS cannot launch apps from vehicle ignition directly, but you can automate charging:
1. Open the Apple **Shortcuts** app on the iPad.
2. Go to **Automation → + → Charger → Is Connected → Run Immediately**.
3. Add action: **Open App → ALTIMA OS**.
4. Note: Screen must be unlocked (or set Auto-Lock appropriately while safely mounted).
