"""Legacy glyph renderer for the chrome N mark.

The shipped app icon is the owner's glass-apple artwork, imported by
``import_logo.py``. Running this file overwrites the brand PNG set with the
N mark, so treat it as a reference renderer, not the current icon source.

Deterministic: same seed, same pixels. Outputs the PNG set used by the web
panel and by the iOS asset catalog.

    python apple-store/ios/tools/render_app_icon.py
"""

from __future__ import annotations

import math
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

ROOT = Path(__file__).resolve().parents[3]
BRAND = ROOT / "apple-store" / "assets" / "brand"
IOS = ROOT / "apple-store" / "ios" / "Nexium" / "Resources" / "Assets.xcassets"

SIZE = 4096
OUT = 1024


def smoothstep(edge0: float, edge1: float, x: np.ndarray) -> np.ndarray:
    t = np.clip((x - edge0) / (edge1 - edge0), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def rounded_mask(size: int, inset: int, radius: int) -> np.ndarray:
    mask = Image.new("L", (size, size), 0)
    draw = ImageDraw.Draw(mask)
    draw.rounded_rectangle(
        (inset, inset, size - inset - 1, size - inset - 1),
        radius=radius,
        fill=255,
    )
    return np.asarray(mask, dtype=np.float32) / 255.0


def vertical_gradient(size: int, stops: list[tuple[float, tuple[int, int, int]]]) -> np.ndarray:
    ys = np.linspace(0.0, 1.0, size, dtype=np.float32)
    out = np.zeros((size, 3), dtype=np.float32)
    positions = np.array([s[0] for s in stops], dtype=np.float32)
    colors = np.array([s[1] for s in stops], dtype=np.float32)
    for channel in range(3):
        out[:, channel] = np.interp(ys, positions, colors[:, channel])
    return out[None, :, :]


def main() -> None:
    size = SIZE
    inset = int(size * 0.035)
    radius = int(size * 0.225)

    tile_mask = rounded_mask(size, inset, radius)

    # ── tile base -------------------------------------------------------
    base = vertical_gradient(size, [
        (0.00, (255, 255, 255)),
        (0.30, (252, 253, 255)),
        (0.60, (238, 242, 247)),
        (0.84, (222, 228, 236)),
        (1.00, (248, 250, 253)),
    ])
    canvas = np.repeat(base, size, axis=0)

    # ── silk waves ------------------------------------------------------
    xs = np.arange(size, dtype=np.float32)[None, :]
    ys = np.arange(size, dtype=np.float32)[:, None]
    phase = (ys - inset) / size * 6.4
    wave = np.sin(xs / size * math.pi * 2.1 + 0.6) * 0.10 + 0.18

    band_a = np.exp(-((phase - wave - 0.18) / 0.13) ** 2)
    band_b = np.exp(-((phase + wave - 1.05) / 0.10) ** 2)
    band_c = np.exp(-((phase - 0.9 - wave * 0.4) / 0.18) ** 2)
    band_d = np.exp(-((phase + wave * 1.6 - 2.2) / 0.12) ** 2)
    band_e = np.exp(-((phase - wave * 0.5 - 3.05) / 0.09) ** 2)

    lighten = np.clip(band_a * 0.95 + band_c * 0.55 + band_e * 0.45, 0, 1)[:, :, None]
    canvas = canvas + (255.0 - canvas) * lighten

    shade = np.clip(band_b * 0.2 + band_d * 0.12, 0, 1)[:, :, None]
    canvas = canvas * (1.0 - shade) + np.array([176, 184, 196], dtype=np.float32) * shade

    crease = Image.new("L", (size, size), 0)
    crease_draw = ImageDraw.Draw(crease)
    crease_points = []
    for px in range(0, size, 8):
        center = math.sin(px / size * math.pi * 2.1 + 0.6) * 0.1 + 0.36
        py = int(inset + center / 6.4 * size)
        crease_points.append((px, py))
    crease_draw.line(crease_points, fill=120, width=int(size * 0.006), joint="curve")
    crease = crease.filter(ImageFilter.GaussianBlur(int(size * 0.004)))
    crease_np = np.asarray(crease, dtype=np.float32) / 255.0
    canvas = canvas + (255.0 - canvas) * (crease_np * 0.22)[:, :, None]

    fold = Image.new("L", (size, size), 0)
    fold_draw = ImageDraw.Draw(fold)
    fold_points = []
    for px in range(0, size, 8):
        center = math.sin(px / size * math.pi * 2.1 + 0.6) * 0.1 + 1.02
        py = int(inset + center / 6.4 * size)
        fold_points.append((px, py))
    fold_draw.line(fold_points, fill=110, width=int(size * 0.004), joint="curve")
    fold = fold.filter(ImageFilter.GaussianBlur(int(size * 0.003)))
    fold_np = np.asarray(fold, dtype=np.float32) / 255.0
    canvas = canvas * (1.0 - fold_np * 0.1)[:, :, None] + np.array([158, 166, 178], dtype=np.float32) * (fold_np * 0.1)[:, :, None]

    # diagonal sheen across the whole tile
    diag = smoothstep(0.0, 1.0, (xs + ys) / (size * 2.0))
    sheen = (0.3 * diag)[:, :, None]
    canvas = canvas + (255.0 - canvas) * sheen

    # crisp glass streak, like a specular wipe across the tile
    streak_phase = (xs * 0.82 + ys * 0.58) / size
    streak = np.exp(-((streak_phase - 0.34) / 0.045) ** 2)
    canvas = canvas + (255.0 - canvas) * (streak * 0.32)[:, :, None]

    # ── tile rim --------------------------------------------------------
    inner = Image.fromarray((tile_mask * 255).astype(np.uint8))
    rim = np.asarray(inner.filter(ImageFilter.FIND_EDGES), dtype=np.float32) / 255.0
    rim = np.asarray(
        Image.fromarray((np.clip(rim * 2.2, 0, 1) * 255).astype(np.uint8)).filter(
            ImageFilter.GaussianBlur(3)
        ),
        dtype=np.float32,
    ) / 255.0

    top_light = np.clip(1.0 - ys / (size * 0.5), 0, 1) ** 2
    canvas = canvas + (255.0 - canvas) * (rim * top_light * 0.8)[:, :, None]
    canvas = canvas * (1.0 - rim * 0.22)[:, :, None] + np.array([126, 134, 146], dtype=np.float32) * (rim * 0.22)[:, :, None]

    # ── glyph -------------------------------------------------------------
    glyph = Image.new("L", (size, size), 0)
    draw = ImageDraw.Draw(glyph)
    width = int(size * 0.125)
    left = int(size * 0.292)
    right = int(size * 0.708)
    top = int(size * 0.268)
    bottom = int(size * 0.732)
    points = [(left, bottom), (left, top), (right, bottom), (right, top)]
    draw.line(points, fill=255, width=width, joint="curve")
    for x, y in points:
        draw.ellipse(
            (x - width // 2, y - width // 2, x + width // 2, y + width // 2),
            fill=255,
        )
    glyph_np = np.asarray(glyph, dtype=np.float32) / 255.0

    # chrome gradient inside the glyph
    chrome = vertical_gradient(size, [
        (0.00, (255, 255, 255)),
        (0.13, (248, 251, 255)),
        (0.28, (150, 160, 176)),
        (0.38, (242, 246, 251)),
        (0.46, (255, 255, 255)),
        (0.52, (142, 152, 168)),
        (0.59, (52, 60, 74)),
        (0.70, (176, 185, 198)),
        (0.85, (248, 250, 253)),
        (1.00, (255, 255, 255)),
    ])
    chrome_img = np.repeat(chrome, size, axis=0)
    horizontal = np.interp(
        xs / size,
        [0.0, 0.22, 0.44, 0.62, 0.8, 1.0],
        [1.04, 1.2, 0.74, 1.14, 0.82, 1.0],
    )[0][:, None, None]
    chrome_img = np.clip(chrome_img * horizontal, 0, 255)
    specular = np.exp(-(((xs - ys * 0.35) / (size * 0.16)) ** 2))
    chrome_img = chrome_img + (255.0 - chrome_img) * (specular * 0.5)[:, :, None]

    glyph_img = Image.fromarray((glyph_np * 255).astype(np.uint8))
    shadow = glyph_img.transform(
        (size, size), Image.AFFINE, (1, 0, -int(size * 0.01), 0, 1, -int(size * 0.018))
    ).filter(ImageFilter.GaussianBlur(30))
    shadow_np = np.asarray(shadow, dtype=np.float32) / 255.0
    canvas = canvas * (1.0 - shadow_np * 0.32)[:, :, None]

    canvas = canvas * (1.0 - glyph_np)[:, :, None] + chrome_img * glyph_np[:, :, None]

    # glyph bevel: dark lower-right edge, white upper-left edge
    shifted_dark = np.asarray(
        Image.fromarray((glyph_np * 255).astype(np.uint8)).transform(
            (size, size), Image.AFFINE, (1, 0, -int(size * 0.007), 0, 1, -int(size * 0.007))
        ),
        dtype=np.float32,
    ) / 255.0
    dark_edge = np.clip(shifted_dark - glyph_np, 0, 1)
    dark_edge = np.asarray(
        Image.fromarray((dark_edge * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(5)),
        dtype=np.float32,
    ) / 255.0

    shifted_light = np.asarray(
        Image.fromarray((glyph_np * 255).astype(np.uint8)).transform(
            (size, size), Image.AFFINE, (1, 0, int(size * 0.006), 0, 1, int(size * 0.006))
        ),
        dtype=np.float32,
    ) / 255.0
    light_edge = np.clip(shifted_light - glyph_np, 0, 1)
    light_edge = np.asarray(
        Image.fromarray((light_edge * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(4)),
        dtype=np.float32,
    ) / 255.0

    canvas = canvas * (1.0 - dark_edge * 0.68)[:, :, None] + np.array([38, 44, 54], dtype=np.float32) * (dark_edge * 0.68)[:, :, None]
    canvas = canvas + (255.0 - canvas) * (light_edge * 0.85)[:, :, None]

    # ── crimson rim -------------------------------------------------------
    crimson = np.array([255, 46, 66], dtype=np.float32)
    edge_band = np.clip(rim * 2.2, 0, 1)[:, :, None]
    canvas = canvas * (1.0 - edge_band * 0.46) + crimson * (edge_band * 0.46)

    glow_src = Image.new("L", (size, size), 0)
    ImageDraw.Draw(glow_src).rounded_rectangle(
        (inset + 4, inset + 4, size - inset - 5, size - inset - 5),
        radius=radius,
        outline=255,
        width=14,
    )
    undim = Image.fromarray((tile_mask * 255).astype(np.uint8))
    glow = glow_src.filter(ImageFilter.GaussianBlur(26))
    glow = Image.composite(glow, Image.new("L", (size, size), 0), undim)
    glow_np = np.asarray(glow, dtype=np.float32) / 255.0
    canvas = canvas + crimson[None, None, :] * (glow_np * 0.85)[:, :, None]

    # ── compose over black ------------------------------------------------
    canvas = np.clip(canvas, 0, 255)
    final = np.zeros((size, size, 3), dtype=np.float32) + np.array([5, 2, 3], dtype=np.float32)
    final = final * (1.0 - tile_mask)[:, :, None] + canvas * tile_mask[:, :, None]

    image = Image.fromarray(final.astype(np.uint8), mode="RGB")

    BRAND.mkdir(parents=True, exist_ok=True)
    image.resize((OUT, OUT), Image.LANCZOS).save(BRAND / "nexium-icon-1024.png")
    image.resize((180, 180), Image.LANCZOS).save(BRAND / "nexium-icon-180.png")
    image.resize((512, 512), Image.LANCZOS).save(BRAND / "nexium-icon-512.png")

    app_icon = IOS / "AppIcon.appiconset"
    app_icon.mkdir(parents=True, exist_ok=True)
    image.resize((1024, 1024), Image.LANCZOS).save(app_icon / "icon-1024.png")

    print("wrote icon set")
    for path in [
        BRAND / "nexium-icon-1024.png",
        BRAND / "nexium-icon-180.png",
        BRAND / "nexium-icon-512.png",
        app_icon / "icon-1024.png",
    ]:
        print(f"  {path.relative_to(ROOT)} · {path.stat().st_size} bytes")


if __name__ == "__main__":
    main()
