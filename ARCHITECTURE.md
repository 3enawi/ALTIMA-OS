# ARCHITECTURE.md — System Architecture & Alternatives

## Architecture Options Compared

| Arch | Description | Direct CarPlay? | Touch on iPad? | Cost | Reliability | Verdict |
|---|---|---|---|---|---|---|
| **A** | Direct wireless CarPlay on stock iPadOS (no companion/HW/JB) | Target | Target | $0 | Impossible | **`BLOCKED`** (BT Classic/iAP2/MFi/BAA) |
| **B** | Direct wired CarPlay on iPad Lightning | No public API | No | $0 | Impossible | **`UNSUPPORTED`** |
| **C** | External HW dongle (e.g., `LIVI` + `LIVI Link` flashed Carlinkit) | Yes | Yes | ~$45–80 | High once flashed | Optional future upgrade |
| **D** | AirPlay screen mirroring | No (Mirroring only) | No | $0 | High | Supported externally, honestly labeled |
| **E** | Independent native iPad dashboard (`ALTIMAOS`) | No | Yes | $0 | Very High | **Implemented** |
| **F** | Companion-assisted ecosystem (`ALTIMAOS` + `ALTIMALink`) | No (Custom Infotainment) | Yes (on iPad) | $0 | Very High | **Implemented (GPS Bridge + Remote + Cast)** |

## System Diagram

```mermaid
flowchart LR
    subgraph iPhone["iPhone — ALTIMALink"]
        GPS["CoreLocation GPS"]
        Remote["Cinema Remote UI"]
        Cast["Cast URL / Place Search"]
        Client["AltimaLinkClient (NWBrowser/TCP)"]
        GPS --> Client
        Remote --> Client
        Cast --> Client
    end

    subgraph LAN["Local Wi-Fi / Personal Hotspot (_altimalink._tcp)"]
        TCP["Length-Prefixed JSON (TCP)"]
    end

    subgraph iPad["iPad 8 (4:3, A12, 3GB) — ALTIMAOS"]
        Server["AltimaLinkServer (NWListener)"]
        Coord["AppCoordinator"]
        Dash["OEM Dashboard & Parked Split"]
        Nav["MKMapView + Turn-by-Turn"]
        HUD["Performance + G-Force + HUD"]
        Cinema["AVPlayer + Arabic SRT/VTT"]
        WiFiDrop["Wi-Fi Drop HTTP (:8080)"]
        Audio["AVAudioEngine 5-Band AUX EQ"]
        Diag["Diagnostics & CarPlay Gates"]
        Server --> Coord
        Coord --> Dash
        Coord --> Nav
        Coord --> HUD
        Coord --> Cinema
        Coord --> Audio
        Diag --> Coord
    end

    Client <--> TCP <--> Server
    Win["Windows PC Browser"] -->|Chunked Upload + PIN| WiFiDrop
    Audio -->|3.5mm Lightning-AUX| Car["Nissan Altima 2013 Audio"]
```
