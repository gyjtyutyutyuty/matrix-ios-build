"""Import the supplied glass-apple logo and derive the icon set.

Source: the glossy white tile with the chrome apple mark delivered by the
owner. The tile is cropped square, so iOS can apply its own corner mask, and
the same crop feeds the favicon, the web entry screen and the iOS catalog.

    python apple-store/ios/tools/import_logo.py [--source PATH]
"""

from __future__ import annotations

import argparse
import shutil
from pathlib import Path

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parents[3]
BRAND = ROOT / "apple-store" / "assets" / "brand"
IOS = ROOT / "apple-store" / "ios" / "Nexium" / "Resources" / "Assets.xcassets"
DEFAULT_SOURCE = BRAND / "logo-source.png"


def crop_tile(image: Image.Image, threshold: int = 120, pad: float = -0.006) -> Image.Image:
    """Crop to the bright tile, ignoring the black margin and outer glow."""
    rgb = np.asarray(image.convert("RGB"), dtype=np.float32)
    luma = rgb.mean(axis=2)
    mask = luma > threshold
    rows = np.where(mask.any(axis=1))[0]
    cols = np.where(mask.any(axis=0))[0]
    if rows.size == 0 or cols.size == 0:
        raise ValueError("logo source has no bright tile")

    top, bottom = int(rows[0]), int(rows[-1])
    left, right = int(cols[0]), int(cols[-1])
    side = max(bottom - top, right - left)
    margin = int(side * pad)
    side += margin * 2

    cx = (left + right) / 2.0
    cy = (top + bottom) / 2.0
    box = (
        int(round(cx - side / 2)),
        int(round(cy - side / 2)),
        int(round(cx + side / 2)),
        int(round(cy + side / 2)),
    )

    canvas = Image.new("RGB", (side, side), (5, 2, 3))
    patch = image.convert("RGB").crop(
        (
            max(box[0], 0),
            max(box[1], 0),
            min(box[2], image.width),
            min(box[3], image.height),
        )
    )
    canvas.paste(patch, (max(-box[0], 0), max(-box[1], 0)))
    return canvas


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--source", type=Path, default=DEFAULT_SOURCE)
    args = parser.parse_args()

    source = args.source if args.source.is_absolute() else ROOT / args.source
    if not source.exists():
        raise SystemExit(f"missing logo source: {source}")

    BRAND.mkdir(parents=True, exist_ok=True)
    image = Image.open(source)
    tile = crop_tile(image)

    outputs = {
        BRAND / "nexium-icon-1024.png": 1024,
        BRAND / "nexium-icon-512.png": 512,
        BRAND / "nexium-icon-180.png": 180,
    }
    for path, size in outputs.items():
        tile.resize((size, size), Image.LANCZOS).save(path)

    app_icon = IOS / "AppIcon.appiconset"
    app_icon.mkdir(parents=True, exist_ok=True)
    tile.resize((1024, 1024), Image.LANCZOS).save(app_icon / "icon-1024.png")

    full = BRAND / "nexium-logo.png"
    image.convert("RGB").save(full)

    print("wrote brand set")
    for path in [*outputs, app_icon / "icon-1024.png", full]:
        print(f"  {path.relative_to(ROOT)} · {path.stat().st_size} bytes")


if __name__ == "__main__":
    main()
