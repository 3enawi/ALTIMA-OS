# CI_CD.md — GitHub Actions Pipeline

Workflow file: [`.github/workflows/ci.yml`](.github/workflows/ci.yml)

## Pipeline Stages
1. **Runner Selection:** Defaults to `macos-15`; `workflow_dispatch` lets you choose `macos-15` or `macos-26`.
2. **Project Generation:** Installs `xcodegen` via Homebrew and runs `xcodegen generate` from `project.yml`.
3. **Simulator Unit Tests:** Auto-detects an available iPad simulator via `xcrun simctl list devices available` and runs `xcodebuild test` for `ALTIMAOSTests`.
4. **Unsigned ARM64 Release Builds:** Compiles both `ALTIMAOS` and `ALTIMALink` with:
   - `-destination "generic/platform=iOS"`
   - `-configuration Release`
   - `CODE_SIGN_IDENTITY="" CODE_SIGNING_REQUIRED=NO CODE_SIGNING_ALLOWED=NO`
5. **IPA Packaging & Verification:** Wraps each `.app` in `Payload/`, zips into `.ipa`, verifies `Info.plist` exists inside `Payload/*.app`, checks `arm64` slice via `lipo -info`, and uploads artifacts with `actions/upload-artifact@v4`.

## Signing Notice
Artifacts produced by CI are **unsigned** IPAs intended for authorized re-signing via `iloader` or `SideStore`. No Apple ID passwords, certificates, or provisioning secrets are stored in this repository or workflow.
