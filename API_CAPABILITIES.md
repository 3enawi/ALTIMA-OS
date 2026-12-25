# API_CAPABILITIES.md — Public Apple Framework Capabilities Used

| Framework | Purpose in ALTIMA OS / ALTIMA Link | Public API? | Permission Required | Stock iPadOS Limitation |
|---|---|---|---|---|
| `SwiftUI` / `UIKit` | Native 4:3 OEM UI, Split View, Document Picker, `WKWebView` | Yes | None | Cannot replace SpringBoard or overlay other apps |
| `Network` | `NWListener`, `NWBrowser`, `NWPathMonitor`, Wi-Fi Drop HTTP | Yes | Local Network | Multicast may fail on guest/isolated Wi-Fi |
| `CoreBluetooth` | `CBCentralManager` live BLE state & scan diagnostics | Yes | Bluetooth | BLE only; no Classic SDP/RFCOMM/iAP2 |
| `CoreLocation` | Local GPS (if available) + iPhone GPS broadcasting | Yes | When In Use | Wi-Fi-only iPad lacks GNSS; solved via `ALTIMALink` |
| `MapKit` | `MKMapView`, `MKDirections`, `MKLocalSearch` | Yes | Network (+ Location) | Cannot read Google Maps internal turn state |
| `CoreMotion` | 30 Hz `CMMotionManager` 2D G-Force meter | Yes | None | Stopped when inactive/thermal warning; not CAN-bus |
| `AVFoundation` / `AVKit` | Hardware H.264/HEVC `AVPlayer`, `AVAudioEngine` 5-band EQ, route monitor | Yes | Background audio | Native codecs only (MP4/MOV/M4V/AAC/MP3/ALAC) |
| `MediaPlayer` | Now Playing metadata & remote command center | Yes | None | Cannot freely hijack unrelated app internal state |
| `Speech` | On-demand AR/EN local voice commands | Yes | Microphone + Speech | Works best with internet or on-device language pack |
| `Security` | Keychain wrapper for sensitive local values | Yes | None | N/A |
| `OSLog` | Structured unified logging | Yes | None | Exported logs redacted via `LogRedactor` |
