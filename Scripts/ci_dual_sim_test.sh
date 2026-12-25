#!/usr/bin/env bash
set -euo pipefail

IPAD_BUNDLE="com.altimaos.infotainment"
IPHONE_BUNDLE="com.altimaos.link"
OUT_DIR="sim-artifacts"
mkdir -p "$OUT_DIR"

IPAD_ID=""
IPHONE_ID=""
IPAD_REC_PID=""
IPHONE_REC_PID=""

cleanup() {
  set +e
  if [ -n "$IPAD_REC_PID" ] && kill -0 "$IPAD_REC_PID" 2>/dev/null; then
    kill -INT "$IPAD_REC_PID" 2>/dev/null || true
    wait "$IPAD_REC_PID" 2>/dev/null || true
  fi
  if [ -n "$IPHONE_REC_PID" ] && kill -0 "$IPHONE_REC_PID" 2>/dev/null; then
    kill -INT "$IPHONE_REC_PID" 2>/dev/null || true
    wait "$IPHONE_REC_PID" 2>/dev/null || true
  fi
  if [ -n "$IPAD_ID" ]; then
    xcrun simctl shutdown "$IPAD_ID" 2>/dev/null || true
  fi
  if [ -n "$IPHONE_ID" ]; then
    xcrun simctl shutdown "$IPHONE_ID" 2>/dev/null || true
  fi
}
trap cleanup EXIT

echo "=== 1. Building Simulator Apps (ALTIMAOS + ALTIMALink) ==="
rm -rf build/sim-altimaos build/sim-altimalink ALTIMAOS-iPad-Simulator.zip ALTIMALink-iPhone-Simulator.zip

xcodebuild build \
  -project ALTIMA-OS.xcodeproj \
  -scheme ALTIMAOS \
  -configuration Debug \
  -destination "generic/platform=iOS Simulator" \
  CODE_SIGNING_ALLOWED=NO \
  CODE_SIGNING_REQUIRED=NO \
  SYMROOT="$(pwd)/build/sim-altimaos"

xcodebuild build \
  -project ALTIMA-OS.xcodeproj \
  -scheme ALTIMALink \
  -configuration Debug \
  -destination "generic/platform=iOS Simulator" \
  CODE_SIGNING_ALLOWED=NO \
  CODE_SIGNING_REQUIRED=NO \
  SYMROOT="$(pwd)/build/sim-altimalink"

IPAD_APP="$(pwd)/build/sim-altimaos/Debug-iphonesimulator/ALTIMAOS.app"
IPHONE_APP="$(pwd)/build/sim-altimalink/Debug-iphonesimulator/ALTIMALink.app"
test -d "$IPAD_APP"
test -d "$IPHONE_APP"

REPO_ROOT="$(pwd)"
echo "=== 2. Packaging Appetize.io Simulator ZIPs ==="
(cd "$(dirname "$IPAD_APP")" && zip -qry "$REPO_ROOT/ALTIMAOS-iPad-Simulator.zip" ALTIMAOS.app)
(cd "$(dirname "$IPHONE_APP")" && zip -qry "$REPO_ROOT/ALTIMALink-iPhone-Simulator.zip" ALTIMALink.app)
ls -lh ALTIMAOS-iPad-Simulator.zip ALTIMALink-iPhone-Simulator.zip

echo "=== 3. Selecting Available iPad & iPhone Simulators ==="
SIM_IDS=$(python3 - <<'PY'
import json, subprocess, sys

raw = subprocess.check_output(["xcrun", "simctl", "list", "devices", "available", "-j"])
data = json.loads(raw)

ipad_id = None
iphone_id = None

# Prefer newest runtime (reverse sort)
for runtime, devices in sorted(data.get("devices", {}).items(), reverse=True):
    if "iOS" not in runtime:
        continue
    for d in devices:
        if not d.get("isAvailable", False):
            continue
        name = d.get("name", "")
        if ipad_id is None and "iPad" in name:
            ipad_id = d["udid"]
        if iphone_id is None and "iPhone" in name:
            iphone_id = d["udid"]

if not ipad_id or not iphone_id:
    print(f"Could not find both iPad ({ipad_id}) and iPhone ({iphone_id}) simulators.", file=sys.stderr)
    sys.exit(1)

print(f"{ipad_id} {iphone_id}")
PY
)
read -r IPAD_ID IPHONE_ID <<< "$SIM_IDS"
echo "Selected iPad UDID:   $IPAD_ID"
echo "Selected iPhone UDID: $IPHONE_ID"

TEST_START_MARKER=$(mktemp)
touch "$TEST_START_MARKER"

echo "=== 4. Booting Both Simulators ==="
xcrun simctl boot "$IPAD_ID" || true
xcrun simctl boot "$IPHONE_ID" || true
xcrun simctl bootstatus "$IPAD_ID" -b
xcrun simctl bootstatus "$IPHONE_ID" -b

# Clean status bars & location permissions
xcrun simctl status_bar "$IPAD_ID" override --time "09:41" --batteryState charged --batteryLevel 100 --wifiBars 3 || true
xcrun simctl status_bar "$IPHONE_ID" override --time "09:41" --batteryState charged --batteryLevel 100 --wifiBars 3 || true

echo "=== 5. Installing Apps ==="
xcrun simctl install "$IPAD_ID" "$IPAD_APP"
xcrun simctl install "$IPHONE_ID" "$IPHONE_APP"

xcrun simctl privacy "$IPAD_ID" grant location-always "$IPAD_BUNDLE" || true
xcrun simctl privacy "$IPHONE_ID" grant location-always "$IPHONE_BUNDLE" || true

echo "=== 6. Launching Dual-Device Live Drive Session ==="
xcrun simctl launch "$IPAD_ID" "$IPAD_BUNDLE" --ci-fast-boot --ci-nav-3d
sleep 3
xcrun simctl launch "$IPHONE_ID" "$IPHONE_BUNDLE" --ci-autoconnect-localhost --ci-sim-drive

# Record videos (best effort — never fail test if headless encoder unavailable)
xcrun simctl io "$IPAD_ID" recordVideo --codec=h264 --force "$OUT_DIR/ipad-live-drive.mp4" >/dev/null 2>&1 &
IPAD_REC_PID=$!
xcrun simctl io "$IPHONE_ID" recordVideo --codec=h264 --force "$OUT_DIR/iphone-altimalink-drive.mp4" >/dev/null 2>&1 &
IPHONE_REC_PID=$!

sleep 3
xcrun simctl io "$IPAD_ID" screenshot "$OUT_DIR/01-ipad-drive-start.png"
xcrun simctl io "$IPHONE_ID" screenshot "$OUT_DIR/01-iphone-link-connected.png"

sleep 5
xcrun simctl io "$IPAD_ID" screenshot "$OUT_DIR/02-ipad-drive-mid-turn.png"

sleep 5
xcrun simctl io "$IPAD_ID" screenshot "$OUT_DIR/03-ipad-drive-cruising.png"
xcrun simctl io "$IPHONE_ID" screenshot "$OUT_DIR/02-iphone-link-streaming.png"

# Stop video recording cleanly so MP4 headers finalize properly
if [ -n "$IPAD_REC_PID" ] && kill -0 "$IPAD_REC_PID" 2>/dev/null; then
  kill -INT "$IPAD_REC_PID" 2>/dev/null || true
  wait "$IPAD_REC_PID" 2>/dev/null || true
  IPAD_REC_PID=""
fi
if [ -n "$IPHONE_REC_PID" ] && kill -0 "$IPHONE_REC_PID" 2>/dev/null; then
  kill -INT "$IPHONE_REC_PID" 2>/dev/null || true
  wait "$IPHONE_REC_PID" 2>/dev/null || true
  IPHONE_REC_PID=""
fi

echo "=== 7. Capturing Probe JSON & OSLog ==="
IPAD_CONTAINER=$(xcrun simctl get_app_container "$IPAD_ID" "$IPAD_BUNDLE" data)
PROBE_SRC="$IPAD_CONTAINER/Documents/ci_probe.json"
if [ -f "$PROBE_SRC" ]; then
  cp "$PROBE_SRC" "$OUT_DIR/ci_probe.json"
  echo "--- ci_probe.json ---"
  cat "$OUT_DIR/ci_probe.json"
else
  echo "ERROR: ci_probe.json not found at $PROBE_SRC" >&2
fi

xcrun simctl spawn "$IPAD_ID" log show --last 2m --style compact --predicate 'subsystem == "com.altimaos.infotainment"' > "$OUT_DIR/ipad-oslog.txt" 2>&1 || true

echo "=== 8. Capturing Extra iPad Screen Screenshots ==="
for pair in "connections:04-ipad-connections.png" "diagnostics:05-ipad-diagnostics.png" "cinema:06-ipad-cinema.png"; do
  SEC="${pair%%:*}"
  FILE="${pair##*:}"
  xcrun simctl terminate "$IPAD_ID" "$IPAD_BUNDLE" || true
  sleep 1
  xcrun simctl launch "$IPAD_ID" "$IPAD_BUNDLE" --ci-fast-boot "--ci-section=${SEC}"
  sleep 3
  xcrun simctl io "$IPAD_ID" screenshot "$OUT_DIR/$FILE"
done

echo "=== 9. Verifying Assertions & Crash Reports ==="
CRASH_COUNT=0
if [ -d "$HOME/Library/Logs/DiagnosticReports" ]; then
  CRASHES=$(find "$HOME/Library/Logs/DiagnosticReports" -type f -newer "$TEST_START_MARKER" \( -name "ALTIMAOS*.ips" -o -name "ALTIMALink*.ips" \) 2>/dev/null || true)
  if [ -n "$CRASHES" ]; then
    echo "CRASH REPORTS FOUND:"
    echo "$CRASHES"
    CRASH_COUNT=$(echo "$CRASHES" | wc -l | tr -d ' ')
  fi
fi
rm -f "$TEST_START_MARKER"

ls -lh "$OUT_DIR"

OUT_DIR="$OUT_DIR" CRASH_COUNT="$CRASH_COUNT" python3 - <<'PY'
import json, os, sys
from pathlib import Path

out = Path(os.environ["OUT_DIR"])
crash_count = int(os.environ["CRASH_COUNT"])
errors = []

required_pngs = [
    "01-ipad-drive-start.png",
    "02-ipad-drive-mid-turn.png",
    "03-ipad-drive-cruising.png",
    "01-iphone-link-connected.png",
    "02-iphone-link-streaming.png",
]
for name in required_pngs:
    p = out / name
    if not p.exists() or p.stat().st_size <= 10_000:
        errors.append(f"Screenshot missing or too small: {name} ({p.stat().st_size if p.exists() else 0} bytes)")

probe_path = out / "ci_probe.json"
probe = {}
if not probe_path.exists():
    errors.append("ci_probe.json is missing — ALTIMA OS did not write dual-simulator probe data.")
else:
    probe = json.loads(probe_path.read_text(encoding="utf-8"))
    if int(probe.get("receivedPackets", 0)) < 10:
        errors.append(f"Expected >= 10 receivedPackets from ALTIMALink, got {probe.get('receivedPackets')}")
    if float(probe.get("lastSpeedKMH", 0)) <= 5.0:
        errors.append(f"Expected lastSpeedKMH > 5.0, got {probe.get('lastSpeedKMH')}")
    if not str(probe.get("connectedPeer", "")).strip():
        errors.append("Expected non-empty connectedPeer in ci_probe.json")

if crash_count > 0:
    errors.append(f"Detected {crash_count} crash report(s) for ALTIMAOS/ALTIMALink.")

summary_file = os.environ.get("GITHUB_STEP_SUMMARY")
if summary_file:
    videos = sorted([p.name for p in out.glob("*.mp4") if p.stat().st_size > 10_000])
    lines = [
        "## Dual-Simulator Live Drive Preview (`ALTIMA OS` + `ALTIMA Link`)",
        "",
        f"- **Status:** {'PASS' if not errors else 'FAIL'}",
        f"- **Connected Peer:** `{probe.get('connectedPeer', 'N/A')}`",
        f"- **Active Transport:** `{probe.get('transport', 'N/A')}`",
        f"- **Received Telemetry Packets:** `{probe.get('receivedPackets', 0)}`",
        f"- **Live Simulated Speed:** `{probe.get('lastSpeedKMH', 0):.1f} km/h`",
        f"- **Heading:** `{probe.get('lastHeading', 0):.1f}°`",
        f"- **Coordinates (Sharjah Al Khan):** `{probe.get('latitude', 0):.5f}, {probe.get('longitude', 0):.5f}`",
        f"- **Crash Reports:** `{crash_count}`",
        f"- **Recorded Videos:** `{', '.join(videos) if videos else 'none'}`",
        "",
        "### Artifacts",
        "- **`Dual-Simulator-Drive-Preview`**: MP4 videos + PNG screenshots of both iPad & iPhone + `ci_probe.json` + `ipad-oslog.txt`",
        "- **`Appetize-Simulator-Builds`**: `ALTIMAOS-iPad-Simulator.zip` & `ALTIMALink-iPhone-Simulator.zip` (upload to Appetize.io to interact in browser)",
    ]
    if errors:
        lines += ["", "### Failures", *[f"- {e}" for e in errors]]
    with open(summary_file, "a", encoding="utf-8") as fh:
        fh.write("\n".join(lines) + "\n")

if errors:
    for e in errors:
        print(f"ASSERTION FAILED: {e}", file=sys.stderr)
    sys.exit(1)

print("DUAL-SIMULATOR LIVE DRIVE VERIFICATION PASSED!")
PY
