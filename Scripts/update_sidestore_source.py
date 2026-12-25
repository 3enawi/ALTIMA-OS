#!/usr/bin/env python3
"""Update SideStore / AltStore compatible source.json with newly built IPA metadata.

Pure Python standard library implementation.
"""

from __future__ import annotations

import argparse
import datetime as dt
import json
import os
import re
from pathlib import Path
from typing import Any, Dict, List

VERSION_RE = re.compile(r"^\d+\.\d+(?:\.\d+)?$")
BUILD_RE = re.compile(r"^\d+$")
DATE_RE = re.compile(r"^\d{4}-\d{2}-\d{2}$")

DEFAULT_REPO = "3enawi/ALTIMA-OS"
DEFAULT_BRANCH = "main"
MAX_VERSIONS_PER_APP = 10

SCHEMA_URL = "https://github.com/SideStore/sidestore-source-types/raw/main/schema.json"

APP_DEFAULTS: Dict[str, Dict[str, Any]] = {
    "com.altimaos.infotainment": {
        "name": "ALTIMA OS",
        "bundleIdentifier": "com.altimaos.infotainment",
        "developerName": "ALTIMA OS",
        "subtitle": "Native iPad Automotive Infotainment & Parked Cinema",
        "localizedDescription": (
            "Native iPadOS automotive dashboard and Parked Cinema built for iPad 8th Gen. "
            "Includes a 60 FPS decoupled MapKit navigation engine, MultipeerConnectivity + "
            "Hotspot auto-link, weather overlay, in-app theater WebView, and local media player. "
            "Note: Direct wireless Apple CarPlay is NOT supported on stock iPadOS without "
            "restricted Apple entitlements."
        ),
        "iconURL": (
            f"https://raw.githubusercontent.com/{DEFAULT_REPO}/{DEFAULT_BRANCH}/"
            "ALTIMAOS/Resources/Assets.xcassets/AppIcon.appiconset/AppIcon.png"
        ),
        "tintColor": "#E03A2E",
        "category": "utilities",
        "appPermissions": {
            "entitlements": [],
            "privacy": {
                "NSLocalNetworkUsageDescription": "ALTIMA OS uses the local network to pair with ALTIMA Link on your iPhone and enable optional PIN-protected Wi-Fi Drop movie transfers.",
                "NSBluetoothAlwaysUsageDescription": "ALTIMA OS inspects Bluetooth BLE availability for diagnostics and remote accessory awareness.",
                "NSLocationWhenInUseUsageDescription": "ALTIMA OS uses location for live maps, speedometer, and trip metrics when local GPS is available.",
                "NSMicrophoneUsageDescription": "ALTIMA OS uses the microphone only when you tap the Voice Command button.",
                "NSSpeechRecognitionUsageDescription": "ALTIMA OS transcribes short voice commands locally on demand.",
            },
        },
    },
    "com.altimaos.link": {
        "name": "ALTIMA Link",
        "bundleIdentifier": "com.altimaos.link",
        "developerName": "ALTIMA OS",
        "subtitle": "iPhone GPS, Heading & Telemetry Companion",
        "localizedDescription": (
            "Companion app for iPhone that streams live GPS coordinates, speed, and compass "
            "heading to ALTIMA OS on your iPad over MultipeerConnectivity (AWDL/Bluetooth), "
            "Personal Hotspot gateway (172.20.10.1), or local Wi-Fi."
        ),
        "iconURL": (
            f"https://raw.githubusercontent.com/{DEFAULT_REPO}/{DEFAULT_BRANCH}/"
            "ALTIMALink/Resources/Assets.xcassets/AppIcon.appiconset/AppIcon.png"
        ),
        "tintColor": "#E03A2E",
        "category": "utilities",
        "appPermissions": {
            "entitlements": [],
            "privacy": {
                "NSLocalNetworkUsageDescription": "ALTIMA Link discovers and connects to ALTIMA OS on your iPad over local Wi-Fi or Personal Hotspot.",
                "NSLocationWhenInUseUsageDescription": "ALTIMA Link sends live GPS coordinates, speed, and heading to your iPad running ALTIMA OS.",
            },
        },
    },
}


def build_base_manifest(repo: str, branch: str) -> Dict[str, Any]:
    raw_base = f"https://raw.githubusercontent.com/{repo}/{branch}"
    apps: List[Dict[str, Any]] = []
    for bundle_id in ("com.altimaos.infotainment", "com.altimaos.link"):
        meta = dict(APP_DEFAULTS[bundle_id])
        icon_suffix = (
            "ALTIMAOS/Resources/Assets.xcassets/AppIcon.appiconset/AppIcon.png"
            if bundle_id == "com.altimaos.infotainment"
            else "ALTIMALink/Resources/Assets.xcassets/AppIcon.appiconset/AppIcon.png"
        )
        meta["iconURL"] = f"{raw_base}/{icon_suffix}"
        meta["versions"] = []
        apps.append(meta)

    return {
        "$schema": SCHEMA_URL,
        "name": "ALTIMA OS",
        "subtitle": "Direct OTA updates for ALTIMA OS & ALTIMA Link",
        "identifier": "com.altimaos.source",
        "sourceURL": f"{raw_base}/source.json",
        "apps": apps,
        "news": [],
    }


def upsert_app_version(
    manifest: Dict[str, Any],
    bundle_id: str,
    version_entry: Dict[str, Any],
    repo: str,
    branch: str,
) -> None:
    apps = manifest.setdefault("apps", [])
    target = next((a for a in apps if a.get("bundleIdentifier") == bundle_id), None)
    if target is None:
        raw_base = f"https://raw.githubusercontent.com/{repo}/{branch}"
        target = dict(APP_DEFAULTS[bundle_id])
        icon_suffix = (
            "ALTIMAOS/Resources/Assets.xcassets/AppIcon.appiconset/AppIcon.png"
            if bundle_id == "com.altimaos.infotainment"
            else "ALTIMALink/Resources/Assets.xcassets/AppIcon.appiconset/AppIcon.png"
        )
        target["iconURL"] = f"{raw_base}/{icon_suffix}"
        target["versions"] = []
        apps.append(target)

    target["appPermissions"] = APP_DEFAULTS[bundle_id]["appPermissions"]

    existing: List[Dict[str, Any]] = target.get("versions", [])
    # Deduplicate same version + buildVersion or same downloadURL
    filtered = [
        v
        for v in existing
        if not (
            (
                v.get("version") == version_entry["version"]
                and v.get("buildVersion") == version_entry["buildVersion"]
            )
            or v.get("downloadURL") == version_entry["downloadURL"]
        )
    ]
    target["versions"] = [version_entry, *filtered][:MAX_VERSIONS_PER_APP]


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(
        description="Update SideStore/AltStore source.json with newly released IPA builds."
    )
    parser.add_argument(
        "--source",
        default="source.json",
        help="Path to source.json (default: source.json)",
    )
    parser.add_argument(
        "--repo",
        default=DEFAULT_REPO,
        help=f"GitHub owner/repo (default: {DEFAULT_REPO})",
    )
    parser.add_argument(
        "--branch",
        default=DEFAULT_BRANCH,
        help=f"GitHub branch for raw URLs (default: {DEFAULT_BRANCH})",
    )
    parser.add_argument(
        "--version",
        required=True,
        help="Marketing version string (CFBundleShortVersionString), e.g. 0.3.0",
    )
    parser.add_argument(
        "--build-version",
        required=True,
        help="Build version string (CFBundleVersion), e.g. 12",
    )
    parser.add_argument(
        "--date",
        default=dt.date.today().isoformat(),
        help="Release date in YYYY-MM-DD format (default: today)",
    )
    parser.add_argument(
        "--min-os",
        default="17.0",
        help="Minimum supported iOS/iPadOS version (default: 17.0)",
    )
    parser.add_argument(
        "--notes",
        default="Automated GitHub Actions release build for SideStore & iloader.",
        help="Localized release description shown inside SideStore.",
    )
    parser.add_argument("--ios-ipa", help="Path to ALTIMAOS iPad .ipa file")
    parser.add_argument("--ios-url", help="Direct HTTPS downloadURL for ALTIMAOS iPad .ipa")
    parser.add_argument("--link-ipa", help="Path to ALTIMALink iPhone .ipa file")
    parser.add_argument("--link-url", help="Direct HTTPS downloadURL for ALTIMALink iPhone .ipa")
    parser.add_argument(
        "--dry-run",
        action="store_true",
        help="Print updated JSON to stdout without modifying --source.",
    )
    return parser.parse_args()


def validate_inputs(args: argparse.Namespace) -> None:
    if not VERSION_RE.match(args.version):
        raise SystemExit(
            f"Invalid --version '{args.version}': expected semantic version like 0.3.1"
        )
    if not BUILD_RE.match(str(args.build_version)):
        raise SystemExit(
            f"Invalid --build-version '{args.build_version}': expected digits only"
        )
    if not DATE_RE.match(args.date):
        raise SystemExit(
            f"Invalid --date '{args.date}': expected YYYY-MM-DD"
        )
    for flag, url in (("--ios-url", args.ios_url), ("--link-url", args.link_url)):
        if url is None:
            continue
        if (
            not url.startswith("https://")
            or any(ch.isspace() for ch in url)
            or not url.endswith(".ipa")
        ):
            raise SystemExit(
                f"Invalid {flag} '{url}': must be an https:// URL ending in .ipa with no whitespace"
            )


def main() -> int:
    args = parse_args()
    validate_inputs(args)
    source_path = Path(args.source)

    if source_path.exists():
        with source_path.open("r", encoding="utf-8") as fh:
            manifest = json.load(fh)
    else:
        manifest = build_base_manifest(args.repo, args.branch)

    # Ensure top-level schema metadata stays canonical
    raw_base = f"https://raw.githubusercontent.com/{args.repo}/{args.branch}"
    manifest["$schema"] = SCHEMA_URL
    manifest["identifier"] = "com.altimaos.source"
    manifest["sourceURL"] = f"{raw_base}/source.json"
    manifest.setdefault("news", [])

    updates = [
        ("com.altimaos.infotainment", args.ios_ipa, args.ios_url),
        ("com.altimaos.link", args.link_ipa, args.link_url),
    ]

    applied = 0
    for bundle_id, ipa_path, download_url in updates:
        if not ipa_path and not download_url:
            continue
        if not ipa_path or not download_url:
            raise SystemExit(
                f"Both IPA path and download URL are required for {bundle_id}."
            )
        if not os.path.isfile(ipa_path):
            raise SystemExit(f"IPA file not found: {ipa_path}")

        size_bytes = os.path.getsize(ipa_path)
        if size_bytes <= 0:
            raise SystemExit(f"IPA file is empty: {ipa_path}")

        version_entry = {
            "version": args.version,
            "buildVersion": str(args.build_version),
            "date": args.date,
            "localizedDescription": args.notes,
            "downloadURL": download_url,
            "size": size_bytes,
            "minOSVersion": args.min_os,
        }
        upsert_app_version(manifest, bundle_id, version_entry, args.repo, args.branch)
        applied += 1

    if applied == 0:
        raise SystemExit("No app IPA inputs provided (--ios-ipa/--ios-url or --link-ipa/--link-url).")

    rendered = json.dumps(manifest, indent=2, ensure_ascii=False) + "\n"
    if args.dry_run:
        print(rendered, end="")
    else:
        source_path.write_text(rendered, encoding="utf-8")
        print(f"Updated {source_path} ({applied} app(s)) for v{args.version} (build {args.build_version}).")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
