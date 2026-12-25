# HANDOFF.md — Engineering Resume State

## Current State (2026-12-25)
- Repository created at `C:\Users\LENOVO\.gemini\antigravity\scratch\ALTIMA-OS`.
- Phase 0 documentation, shared core, `ALTIMAOS` iPad app, `ALTIMALink` iPhone companion, `ALTIMAOSTests`, `project.yml`, and `.github/workflows/ci.yml` authored.
- Local compilation is **not possible on Windows** (no Xcode / macOS SDK). First compilation happens on GitHub Actions (`macos-15` or `macos-26`).

## Next Immediate Actions
1. User creates an empty GitHub repository (e.g., `altima-os`) on their signed-in GitHub account.
2. Push `main` using `Scripts/push-to-github.ps1` (or `git remote add origin <URL> && git push -u origin main`).
3. Open **Actions** tab on GitHub → verify `ALTIMA OS CI` succeeds.
4. Download `ALTIMAOS-iPad-Unsigned.ipa` and `ALTIMALink-iPhone-Unsigned.ipa` artifacts.
5. Install both IPAs via `iloader` following `INSTALLATION.md` and run `DEVICE_TEST_CHECKLIST.md`.
