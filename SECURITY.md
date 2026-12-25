# SECURITY.md — Security Posture

- **Local-First & Zero Cloud:** No analytics, telemetry, user accounts, or external backend servers.
- **No Credential Collection:** Never asks for Apple ID passwords, signing certificates, or streaming credentials.
- **Wi-Fi Drop Protection:** Disabled by default; enabled only by explicit user toggle, protected by a fresh random **6-digit PIN** per session, rejects path traversal (`..`, `/`, `\`), and enforces allowed media/subtitle extensions.
- **Protocol Bounds Checking:** `AltimaLinkFrameBuffer` enforces a strict 1 MB maximum TCP frame size to prevent memory exhaustion.
- **Log Redaction:** `LogRedactor` strips bearer tokens, emails, passwords, API keys, and optional IPv4 addresses before export.
- **No Platform Bypass:** Zero private APIs, zero restricted entitlements, zero DRM bypasses, zero MFi spoofing.
