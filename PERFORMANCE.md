# PERFORMANCE.md — A12 Bionic / 3 GB RAM Targets & Benchmarks

> **No fabricated measurements.** Fill the "Measured" column only after running on the physical iPad 8th Generation.

| Metric | Target | Measured on iPad 8 | Notes |
|---|---|---|---|
| Cold launch to dashboard | < 2.0 s | *Pending device test* | Lightweight boot splash |
| Dashboard scrolling / transitions | 60 FPS | *Pending device test* | Native SwiftUI |
| Local H.264/HEVC 1080p playback | 30–60 FPS hardware | *Pending device test* | `AVPlayer` VideoToolbox |
| Wi-Fi Drop upload RAM overhead | < 30 MB delta | *Pending device test* | Chunked `FileHandle` writes |
| Idle memory footprint (dashboard) | < 120 MB | *Pending device test* | 500-entry log ring buffer |
| `ALTIMA Link` GPS update latency | < 500 ms over LAN | *Pending device test* | Depends on Hotspot/Wi-Fi |
| Thermal state (30 min cinema) | `.nominal` / `.fair` | *Pending device test* | `CMMotionManager` stops when idle |
