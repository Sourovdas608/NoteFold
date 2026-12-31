#!/usr/bin/env python3
"""Generate Notefold v3.0 Assets.xcassets (colors, 13 SVG tool icons, 1024x1024 AppIcons).

Zero third-party dependencies — renders anti-aliased geometric folded-nib PNGs using
pure Python + zlib/struct so asset generation works cleanly in any macOS environment.
"""

from __future__ import annotations

import json
import math
import os
import shutil
import struct
import zlib
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
TOKENS_PATH = ROOT / "docs" / "design_system" / "notefold_tokens_v3.json"
ICONS_SRC = ROOT / "docs" / "design_system" / "icons"
ASSETS_DIR = ROOT / "Resources" / "Assets.xcassets"


def hex_to_rgba(hex_color: str) -> tuple[float, float, float, float]:
    h = hex_color.lstrip("#")
    r = int(h[0:2], 16) / 255.0
    g = int(h[2:4], 16) / 255.0
    b = int(h[4:6], 16) / 255.0
    return (r, g, b, 1.0)


def color_entry(hex_color: str, appearance: str | None = None) -> dict:
    r, g, b, a = hex_to_rgba(hex_color)
    entry: dict = {
        "color": {
            "color-space": "srgb",
            "components": {
                "alpha": f"{a:.3f}",
                "blue": f"{b:.3f}",
                "green": f"{g:.3f}",
                "red": f"{r:.3f}",
            },
        },
        "idiom": "universal",
    }
    if appearance == "dark":
        entry["appearances"] = [{"appearance": "luminosity", "value": "dark"}]
    return entry


def write_colorset(name: str, light_hex: str, dark_hex: str) -> None:
    d = ASSETS_DIR / "Colors" / f"{name}.colorset"
    d.mkdir(parents=True, exist_ok=True)
    contents = {
        "colors": [
            color_entry(light_hex),
            color_entry(dark_hex, appearance="dark"),
        ],
        "info": {"author": "xcode", "version": 1},
    }
    (d / "Contents.json").write_text(json.dumps(contents, indent=2) + "\n", encoding="utf-8")


def write_png(path: Path, width: int, height: int, pixels: bytearray) -> None:
    def chunk(tag: bytes, data: bytes) -> bytes:
        crc = zlib.crc32(tag + data) & 0xFFFFFFFF
        return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", crc)

    raw = bytearray()
    stride = width * 4
    for y in range(height):
        raw.append(0)  # filter byte None
        raw.extend(pixels[y * stride : (y + 1) * stride])

    ihdr = struct.pack(">IIBBBBB", width, height, 8, 6, 0, 0, 0)
    idat = zlib.compress(bytes(raw), level=6)
    png = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", ihdr) + chunk(b"IDAT", idat) + chunk(b"IEND", b"")
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_bytes(png)


def lerp(a: float, b: float, t: float) -> float:
    return a + (b - a) * t


def clamp01(v: float) -> float:
    return 0.0 if v < 0.0 else (1.0 if v > 1.0 else v)


def smoothstep(edge0: float, edge1: float, x: float) -> float:
    t = clamp01((x - edge0) / (edge1 - edge0))
    return t * t * (3.0 - 2.0 * t)


def point_in_poly_sdf(px: float, py: float, poly: list[tuple[float, float]]) -> float:
    """Signed distance to polygon (negative inside)."""
    n = len(poly)
    inside = False
    min_d2 = float("inf")
    j = n - 1
    for i in range(n):
        x1, y1 = poly[i]
        x2, y2 = poly[j]
        dx, dy = x2 - x1, y2 - y1
        if (y1 > py) != (y2 > py):
            ix = x1 + (py - y1) * dx / (dy if abs(dy) > 1e-12 else 1e-12)
            if px < ix:
                inside = not inside
        denom = dx * dx + dy * dy
        t = clamp01(((px - x1) * dx + (py - y1) * dy) / (denom if denom > 1e-12 else 1e-12))
        cx, cy = x1 + t * dx, y1 + t * dy
        d2 = (px - cx) ** 2 + (py - cy) ** 2
        if d2 < min_d2:
            min_d2 = d2
        j = i
    d = math.sqrt(min_d2)
    return -d if inside else d


def dist_segment(px: float, py: float, ax: float, ay: float, bx: float, by: float) -> float:
    dx, dy = bx - ax, by - ay
    denom = dx * dx + dy * dy
    t = clamp01(((px - ax) * dx + (py - ay) * dy) / (denom if denom > 1e-12 else 1e-12))
    return math.hypot(px - (ax + t * dx), py - (ay + t * dy))


def blend(dst: tuple[float, float, float], src: tuple[float, float, float], alpha: float) -> tuple[float, float, float]:
    a = clamp01(alpha)
    return (dst[0] * (1 - a) + src[0] * a, dst[1] * (1 - a) + src[1] * a, dst[2] * (1 - a) + src[2] * a)


def render_app_icon(mode: str, size: int = 1024) -> bytearray:
    """Render Notefold folded fountain-pen-nib icon inside central 78% safe zone."""
    pixels = bytearray(size * size * 4)

    # Folded nib geometry in normalized [0, 1] coordinates (kept within 78% safe zone)
    # Rotated subtly upward-right around center (0.5, 0.5)
    angle = -math.radians(24)
    ca, sa = math.cos(angle), math.sin(angle)

    def to_local(nx: float, ny: float) -> tuple[float, float]:
        dx, dy = nx - 0.5, ny - 0.5
        return (dx * ca - dy * sa, dx * sa + dy * ca)

    # Left half of folded fountain pen nib
    left_wing = [
        (0.0, -0.34),
        (-0.22, -0.04),
        (-0.15, 0.25),
        (-0.008, 0.25),
        (-0.008, -0.03),
    ]
    # Right half (folded luminous ribbon wing)
    right_wing = [
        (0.0, -0.34),
        (0.008, -0.03),
        (0.008, 0.25),
        (0.15, 0.25),
        (0.22, -0.04),
    ]
    # Folded paper ribbon collar at bottom
    ribbon = [
        (-0.20, 0.24),
        (0.20, 0.24),
        (0.16, 0.34),
        (-0.16, 0.34),
    ]

    if mode == "light":
        bg_top = (248 / 255, 250 / 255, 252 / 255)   # #F8FAFC
        bg_bot = (232 / 255, 238 / 255, 252 / 255)   # soft indigo tint
        l_top, l_bot = (37 / 255, 99 / 255, 235 / 255), (29 / 255, 27 / 255, 75 / 255)
        r_top, r_bot = (109 / 255, 40 / 255, 217 / 255), (67 / 255, 97 / 255, 238 / 255)
        rib_l, rib_r = (29 / 255, 27 / 255, 75 / 255), (14 / 255, 116 / 255, 144 / 255)
        hole_col = (248 / 255, 250 / 255, 252 / 255)
        glow_col = (99 / 255, 102 / 255, 241 / 255)
        glow_strength = 0.14
    elif mode == "dark":
        bg_top = (29 / 255, 27 / 255, 75 / 255)      # #1D1B4B
        bg_bot = (15 / 255, 23 / 255, 42 / 255)      # #0F172A
        l_top, l_bot = (96 / 255, 165 / 255, 250 / 255), (56 / 255, 189 / 255, 248 / 255)
        r_top, r_bot = (167 / 255, 139 / 255, 250 / 255), (99 / 255, 102 / 255, 241 / 255)
        rib_l, rib_r = (34 / 255, 211 / 255, 238 / 255), (129 / 255, 140 / 255, 248 / 255)
        hole_col = (15 / 255, 23 / 255, 42 / 255)
        glow_col = (34 / 255, 211 / 255, 238 / 255)
        glow_strength = 0.28
    else:  # tinted (monochrome silver/indigo compatible with Home Screen tinting)
        bg_top = (30 / 255, 32 / 255, 40 / 255)
        bg_bot = (15 / 255, 17 / 255, 22 / 255)
        l_top, l_bot = (242 / 255, 244 / 255, 248 / 255), (186 / 255, 192 / 255, 206 / 255)
        r_top, r_bot = (210 / 255, 216 / 255, 228 / 255), (138 / 255, 146 / 255, 164 / 255)
        rib_l, rib_r = (196 / 255, 202 / 255, 216 / 255), (118 / 255, 126 / 255, 146 / 255)
        hole_col = (24 / 255, 26 / 255, 34 / 255)
        glow_col = (220 / 255, 226 / 255, 240 / 255)
        glow_strength = 0.16

    aa = 1.6 / size
    inv_s = 1.0 / size

    for y in range(size):
        ny = (y + 0.5) * inv_s
        bg_base = (
            lerp(bg_top[0], bg_bot[0], ny),
            lerp(bg_top[1], bg_bot[1], ny),
            lerp(bg_top[2], bg_bot[2], ny),
        )
        row_off = y * size * 4
        for x in range(size):
            nx = (x + 0.5) * inv_s
            col = bg_base

            # Radial ambient glow behind nib
            rc = math.hypot(nx - 0.5, ny - 0.52)
            glow = max(0.0, 1.0 - rc / 0.44) ** 2 * glow_strength
            col = blend(col, glow_col, glow)

            lx, ly = to_local(nx, ny)
            # Subtle bounding-box quick reject for speed outside nib region
            if -0.28 < lx < 0.28 and -0.39 < ly < 0.39:
                dl = point_in_poly_sdf(lx, ly, left_wing)
                dr = point_in_poly_sdf(lx, ly, right_wing)
                drb = point_in_poly_sdf(lx, ly, ribbon)

                t_v = clamp01((ly + 0.34) / 0.59)
                if dl < aa:
                    a = 1.0 - smoothstep(-aa, aa, dl)
                    fc = (lerp(l_top[0], l_bot[0], t_v), lerp(l_top[1], l_bot[1], t_v), lerp(l_top[2], l_bot[2], t_v))
                    # Subtle luminous edge highlight on outer left bevel
                    rim = max(0.0, 1.0 - abs(dl + 0.008) / 0.012) * 0.22
                    fc = blend(fc, (1.0, 1.0, 1.0), rim)
                    col = blend(col, fc, a)

                if dr < aa:
                    a = 1.0 - smoothstep(-aa, aa, dr)
                    fc = (lerp(r_top[0], r_bot[0], t_v), lerp(r_top[1], r_bot[1], t_v), lerp(r_top[2], r_bot[2], t_v))
                    rim = max(0.0, 1.0 - abs(dr + 0.008) / 0.012) * 0.26
                    fc = blend(fc, (1.0, 1.0, 1.0), rim)
                    col = blend(col, fc, a)

                # Slit cutout down center of nib
                d_slit = dist_segment(lx, ly, 0.0, -0.34, 0.0, -0.025) - 0.0085
                if d_slit < aa:
                    col = blend(col, hole_col, 1.0 - smoothstep(-aa, aa, d_slit))

                # Teardrop breather hole
                d_hole = math.hypot(lx, ly + 0.012) - 0.042
                if d_hole < aa:
                    col = blend(col, hole_col, 1.0 - smoothstep(-aa, aa, d_hole))

                # Folded paper ribbon collar
                if drb < aa:
                    a = 1.0 - smoothstep(-aa, aa, drb)
                    t_h = clamp01((lx + 0.20) / 0.40)
                    fc = (lerp(rib_l[0], rib_r[0], t_h), lerp(rib_l[1], rib_r[1], t_h), lerp(rib_l[2], rib_r[2], t_h))
                    col = blend(col, fc, a)

                # Subtle fold crease highlight at top of ribbon
                d_crease = dist_segment(lx, ly, -0.18, 0.245, 0.18, 0.245) - 0.006
                if d_crease < aa:
                    col = blend(col, (1.0, 1.0, 1.0), (1.0 - smoothstep(-aa, aa, d_crease)) * 0.45)

            idx = row_off + x * 4
            pixels[idx] = int(clamp01(col[0]) * 255 + 0.5)
            pixels[idx + 1] = int(clamp01(col[1]) * 255 + 0.5)
            pixels[idx + 2] = int(clamp01(col[2]) * 255 + 0.5)
            pixels[idx + 3] = 255

    return pixels


def generate_app_icons() -> None:
    appicon_dir = ASSETS_DIR / "AppIcon.appiconset"
    appicon_dir.mkdir(parents=True, exist_ok=True)
    for mode, fname in [("light", "AppIcon-Light.png"), ("dark", "AppIcon-Dark.png"), ("tinted", "AppIcon-Tinted.png")]:
        print(f"Rendering {fname} (1024x1024)...")
        px = render_app_icon(mode, 1024)
        write_png(appicon_dir / fname, 1024, 1024, px)

    contents = {
        "images": [
            {
                "filename": "AppIcon-Light.png",
                "idiom": "universal",
                "platform": "ios",
                "size": "1024x1024",
            },
            {
                "appearances": [{"appearance": "luminosity", "value": "dark"}],
                "filename": "AppIcon-Dark.png",
                "idiom": "universal",
                "platform": "ios",
                "size": "1024x1024",
            },
            {
                "appearances": [{"appearance": "luminosity", "value": "tinted"}],
                "filename": "AppIcon-Tinted.png",
                "idiom": "universal",
                "platform": "ios",
                "size": "1024x1024",
            },
        ],
        "info": {"author": "xcode", "version": 1},
    }
    (appicon_dir / "Contents.json").write_text(json.dumps(contents, indent=2) + "\n", encoding="utf-8")


def generate_colorsets() -> None:
    tokens = json.loads(TOKENS_PATH.read_text(encoding="utf-8"))
    c = tokens["color"]

    # Map every v3.0 token into semantic color sets
    pairs = {
        "brandIndigo": (c["brand"]["indigo"]["light"]["$value"], c["brand"]["indigo"]["dark"]["$value"]),
        "brandRoyalAzure": (c["brand"]["royalAzure"]["light"]["$value"], c["brand"]["royalAzure"]["dark"]["$value"]),
        "brandRoyalAzureFill": (c["brand"]["royalAzure"]["light"]["$value"], c["brand"]["royalAzureFillDark"]["dark"]["$value"]),
        "accentCyanText": (c["accent"]["cyanText"]["light"]["$value"], c["accent"]["cyanText"]["dark"]["$value"]),
        "accentCyanDecorative": (c["accent"]["cyanDecorative"]["light"]["$value"], c["accent"]["cyanDecorative"]["dark"]["$value"]),
        "accentVioletText": (c["accent"]["violetText"]["light"]["$value"], c["accent"]["violetText"]["dark"]["$value"]),
        "accentVioletDecorative": (c["accent"]["violetDecorative"]["light"]["$value"], c["accent"]["violetDecorative"]["dark"]["$value"]),
        "surfaceCanvas": (c["surface"]["canvas"]["light"]["$value"], c["surface"]["canvas"]["dark"]["$value"]),
        "surfaceElevated": (c["surface"]["elevated"]["light"]["$value"], c["surface"]["elevated"]["dark"]["$value"]),
        "calloutSurface": (c["surface"]["callout"]["light"]["$value"], c["surface"]["callout"]["dark"]["$value"]),
        "paperDefault": (c["surface"]["paperDefault"]["light"]["$value"], c["surface"]["paperDefault"]["dark"]["$value"]),
        "textPrimary": (c["text"]["primary"]["light"]["$value"], c["text"]["primary"]["dark"]["$value"]),
        "textSecondary": (c["text"]["secondary"]["light"]["$value"], c["text"]["secondary"]["dark"]["$value"]),
        "borderSubtle": (c["border"]["subtle"]["light"]["$value"], c["border"]["subtle"]["dark"]["$value"]),
        "borderInteractive": (c["border"]["interactive"]["light"]["$value"], c["border"]["interactive"]["dark"]["$value"]),
        "statusSuccess": (c["status"]["success"]["light"]["$value"], c["status"]["success"]["dark"]["$value"]),
        "statusWarning": (c["status"]["warning"]["light"]["$value"], c["status"]["warning"]["dark"]["$value"]),
        "statusDanger": (c["status"]["danger"]["light"]["$value"], c["status"]["danger"]["dark"]["$value"]),
        "statusDangerOnCallout": ("#B91C1C", c["status"]["danger"]["dark"]["$value"]),
        "inkOnLightPastel": ("#1C1917", "#1C1917"),
        "inkInvertedBlue": ("#2563EB", "#93C5FD"),
        "stickyYellow": ("#FEF08A", "#FEF08A"),
        "stickyRose": ("#FCE7F3", "#FCE7F3"),
        "nodeBlue": ("#DBEAFE", "#DBEAFE"),
        "nodeTeal": ("#CCFBF1", "#CCFBF1"),
        "amberAccent": ("#B45309", "#FBBF24"),
    }

    for folder_name, vals in c["folder"].items():
        cap = folder_name[0].upper() + folder_name[1:]
        pairs[f"folder{cap}Fill"] = (vals["lightFill"], vals["darkFill"])
        pairs[f"folder{cap}Text"] = (vals["lightText"], vals["darkText"])

    for name, (light_hex, dark_hex) in pairs.items():
        write_colorset(name, light_hex, dark_hex)

    # Namespace folder Contents.json
    (ASSETS_DIR / "Colors" / "Contents.json").write_text(
        json.dumps({"info": {"author": "xcode", "version": 1}}, indent=2) + "\n", encoding="utf-8"
    )
    print(f"Generated {len(pairs)} WCAG AA colorsets.")


def generate_tool_icons() -> None:
    icons_out = ASSETS_DIR / "ToolIcons"
    icons_out.mkdir(parents=True, exist_ok=True)
    (icons_out / "Contents.json").write_text(
        json.dumps({"info": {"author": "xcode", "version": 1}}, indent=2) + "\n", encoding="utf-8"
    )
    count = 0
    for svg in sorted(ICONS_SRC.glob("*.svg")):
        # Strip UTF-8 BOM if present for clean Asset Catalog ingestion
        text = svg.read_text(encoding="utf-8-sig").strip() + "\n"
        name = f"nf_{svg.stem[3:]}"
        imageset = icons_out / f"{name}.imageset"
        imageset.mkdir(parents=True, exist_ok=True)
        (imageset / f"{name}.svg").write_text(text, encoding="utf-8")
        contents = {
            "images": [{"filename": f"{name}.svg", "idiom": "universal"}],
            "info": {"author": "xcode", "version": 1},
            "properties": {
                "preserves-vector-representation": True,
                "template-rendering-intent": "template",
            },
        }
        (imageset / "Contents.json").write_text(json.dumps(contents, indent=2) + "\n", encoding="utf-8")
        count += 1
    print(f"Imported {count} vector SVG tool icons.")


def main() -> None:
    ASSETS_DIR.mkdir(parents=True, exist_ok=True)
    (ASSETS_DIR / "Contents.json").write_text(
        json.dumps({"info": {"author": "xcode", "version": 1}}, indent=2) + "\n", encoding="utf-8"
    )
    generate_colorsets()
    generate_tool_icons()
    generate_app_icons()
    print("Asset catalog generation complete:", ASSETS_DIR)


if __name__ == "__main__":
    main()
