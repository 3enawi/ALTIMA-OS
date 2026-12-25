#!/usr/bin/env python3
"""Generate clean 1024x1024 OEM app icons for ALTIMAOS and ALTIMALink using Python stdlib only."""

import json
import math
import os
import struct
import zlib


def write_png(path: str, width: int, height: int, rgba_bytes: bytearray) -> None:
    def chunk(chunk_type: bytes, data: bytes) -> bytes:
        c = chunk_type + data
        return struct.pack(">I", len(data)) + c + struct.pack(">I", zlib.crc32(c) & 0xFFFFFFFF)

    raw = bytearray()
    stride = width * 4
    for y in range(height):
        raw.append(0)  # Filter type 0 (None)
        raw.extend(rgba_bytes[y * stride : (y + 1) * stride])

    ihdr = struct.pack(">IIBBBBB", width, height, 8, 6, 0, 0, 0)
    png = bytearray(b"\x89PNG\r\n\x1a\n")
    png.extend(chunk(b"IHDR", ihdr))
    png.extend(chunk(b"IDAT", zlib.compress(bytes(raw), level=6)))
    png.extend(chunk(b"IEND", b""))

    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "wb") as f:
        f.write(png)


def dist_to_segment(px: float, py: float, x1: float, y1: float, x2: float, y2: float) -> float:
    dx = x2 - x1
    dy = y2 - y1
    denom = dx * dx + dy * dy
    if denom == 0:
        return math.hypot(px - x1, py - y1)
    t = max(0.0, min(1.0, ((px - x1) * dx + (py - y1) * dy) / denom))
    proj_x = x1 + t * dx
    proj_y = y1 + t * dy
    return math.hypot(px - proj_x, py - proj_y)


def clamp_byte(v: float) -> int:
    return 0 if v < 0 else (255 if v > 255 else int(v + 0.5))


def blend(dst_r, dst_g, dst_b, src_r, src_g, src_b, alpha):
    inv = 1.0 - alpha
    return (
        dst_r * inv + src_r * alpha,
        dst_g * inv + src_g * alpha,
        dst_b * inv + src_b * alpha,
    )


def render_icon(size: int, is_link: bool) -> bytearray:
    buf = bytearray(size * size * 4)
    cx = size * 0.5
    cy = size * 0.5
    half = size * 0.5

    # Glyph geometry ("A" stylized automotive emblem)
    apex = (cx, size * 0.25)
    left_base = (size * 0.30, size * 0.74)
    right_base = (size * 0.70, size * 0.74)
    cross_l = (size * 0.37, size * 0.57)
    cross_r = (size * 0.63, size * 0.57)

    stroke_half = size * 0.038
    ring_r_outer = size * 0.42
    ring_r_inner = size * 0.395
    inner_glow_r = size * 0.45

    accent_r, accent_g, accent_b = (224.0, 58.0, 62.0) if not is_link else (74.0, 163.0, 255.0)
    silver_r, silver_g, silver_b = (232.0, 236.0, 242.0)

    idx = 0
    for y in range(size):
        dy = y - cy
        for x in range(size):
            dx = x - cx
            d = math.hypot(dx, dy)

            # Deep obsidian vertical gradient
            t_y = y / float(size - 1)
            r = 11.0 + 10.0 * (1.0 - t_y)
            g = 13.0 + 11.0 * (1.0 - t_y)
            b = 17.0 + 13.0 * (1.0 - t_y)

            # Subtle radial metallic vignette
            rad = min(1.0, d / (half * 1.15))
            r += (1.0 - rad) * 14.0
            g += (1.0 - rad) * 15.0
            b += (1.0 - rad) * 19.0

            # Outer subtle accent halo near ring
            halo = max(0.0, 1.0 - abs(d - ring_r_outer) / (size * 0.07))
            if halo > 0 and d < inner_glow_r + size * 0.08:
                r, g, b = blend(r, g, b, accent_r, accent_g, accent_b, halo * halo * 0.14)

            # Metallic silver bezel ring
            if ring_r_inner - 1.5 <= d <= ring_r_outer + 1.5:
                outer_a = max(0.0, min(1.0, ring_r_outer + 0.75 - d))
                inner_a = max(0.0, min(1.0, d - (ring_r_inner - 0.75)))
                ring_a = outer_a * inner_a
                sheen = 0.55 + 0.45 * (1.0 - (dy + ring_r_outer) / (2.0 * ring_r_outer))
                sr = 120.0 + 115.0 * sheen
                sg = 128.0 + 115.0 * sheen
                sb = 140.0 + 110.0 * sheen
                r, g, b = blend(r, g, b, sr, sg, sb, ring_a * 0.85)

            # Stylized "A" glyph legs (silver)
            d_left = dist_to_segment(x, y, left_base[0], left_base[1], apex[0], apex[1])
            d_right = dist_to_segment(x, y, right_base[0], right_base[1], apex[0], apex[1])
            d_leg = min(d_left, d_right)
            if d_leg <= stroke_half + 1.5:
                leg_a = max(0.0, min(1.0, stroke_half + 0.75 - d_leg))
                r, g, b = blend(r, g, b, silver_r, silver_g, silver_b, leg_a)

            # Accent crossbar
            d_bar = dist_to_segment(x, y, cross_l[0], cross_l[1], cross_r[0], cross_r[1])
            bar_half = stroke_half * 0.72
            if d_bar <= bar_half + 1.5:
                bar_a = max(0.0, min(1.0, bar_half + 0.75 - d_bar))
                r, g, b = blend(r, g, b, accent_r, accent_g, accent_b, bar_a)

            # Link badge arc for ALTIMALink companion app
            if is_link:
                d_dot = math.hypot(x - cx, y - size * 0.78)
                dot_r = size * 0.032
                if d_dot <= dot_r + 1.5:
                    dot_a = max(0.0, min(1.0, dot_r + 0.75 - d_dot))
                    r, g, b = blend(r, g, b, accent_r, accent_g, accent_b, dot_a)
                for arc_r in (size * 0.075, size * 0.115):
                    angle = math.atan2(y - size * 0.78, x - cx)
                    if -2.35 <= angle <= -0.79:
                        d_arc = abs(d_dot - arc_r)
                        arc_w = size * 0.011
                        if d_arc <= arc_w + 1.5:
                            arc_a = max(0.0, min(1.0, arc_w + 0.75 - d_arc))
                            r, g, b = blend(r, g, b, accent_r, accent_g, accent_b, arc_a * 0.9)

            buf[idx] = clamp_byte(r)
            buf[idx + 1] = clamp_byte(g)
            buf[idx + 2] = clamp_byte(b)
            buf[idx + 3] = 255
            idx += 4

    return buf


def write_asset_catalog(base_dir: str, is_link: bool) -> None:
    os.makedirs(base_dir, exist_ok=True)
    root_contents = {"info": {"author": "xcode", "version": 1}}
    with open(os.path.join(base_dir, "Contents.json"), "w", encoding="utf-8") as f:
        json.dump(root_contents, f, indent=2)

    iconset = os.path.join(base_dir, "AppIcon.appiconset")
    os.makedirs(iconset, exist_ok=True)
    icon_contents = {
        "images": [
            {
                "filename": "AppIcon.png",
                "idiom": "universal",
                "platform": "ios",
                "size": "1024x1024",
            }
        ],
        "info": {"author": "xcode", "version": 1},
    }
    with open(os.path.join(iconset, "Contents.json"), "w", encoding="utf-8") as f:
        json.dump(icon_contents, f, indent=2)

    pixels = render_icon(1024, is_link=is_link)
    write_png(os.path.join(iconset, "AppIcon.png"), 1024, 1024, pixels)


def main() -> None:
    repo_root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    write_asset_catalog(os.path.join(repo_root, "ALTIMAOS", "Resources", "Assets.xcassets"), is_link=False)
    write_asset_catalog(os.path.join(repo_root, "ALTIMALink", "Resources", "Assets.xcassets"), is_link=True)
    print("Generated 1024x1024 OEM app icons for ALTIMAOS and ALTIMALink.")


if __name__ == "__main__":
    main()
