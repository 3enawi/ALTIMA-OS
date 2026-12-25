# BUILD_WINDOWS.md — Windows Development & Cloud Build Workflow

Native iOS/iPadOS compilation requires Apple's macOS SDK and Xcode. Windows cannot compile an `.ipa` directly, so ALTIMA OS uses **GitHub Actions (`macos-15` / `macos-26`)** + **XcodeGen (`project.yml`)**.

## Local Validation on Windows (PowerShell)
```powershell
cd C:\Users\LENOVO\.gemini\antigravity\scratch\ALTIMA-OS
python Scripts\generate_icons.py
powershell -ExecutionPolicy Bypass -File Scripts\validate_repo.ps1
```

## Push to GitHub & Build Both IPAs
1. Create an empty repository on GitHub (e.g., `altima-os`).
2. Run:
   ```powershell
   powershell -ExecutionPolicy Bypass -File Scripts\push-to-github.ps1
   ```
   *(Or run `git remote add origin https://github.com/<USER>/altima-os.git` then `git push -u origin main`.)*
3. GitHub Actions automatically runs `.github/workflows/ci.yml`, generates the Xcode project, executes `ALTIMAOSTests`, builds unsigned ARM64 IPAs, and uploads:
   - `ALTIMAOS-iPad-Unsigned.ipa`
   - `ALTIMALink-iPhone-Unsigned.ipa`
4. Download both artifacts from **GitHub → Actions → Latest Run → Artifacts** and install via `iloader`.
