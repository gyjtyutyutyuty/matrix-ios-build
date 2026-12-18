"""Import the supplied MATRIX bag logo and derive the icon set.

Source: the dark glass tile with the white Apple shopping bag and MATRIX
wordmark delivered by the owner. The tile is cropped square, so iOS can apply
its own corner mask, and the same crop feeds the favicon, the web entry screen
and the in-app emblem.

    python apple-store/ios/tools/import_logo.py [--source PATH]
"""

from __future__ import annotations

import argparse
from pathlib import Path

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parents[3]
BRAND = ROOT / "apple-store" / "assets" / "brand"
IOS = ROOT / "apple-store" / "ios" / "Nexium" / "Resources" / "Assets.xcassets"
DEFAULT_SOURCE = BRAND / "logo-source.png"

# The tile is dark glass on a pure black margin. A low luma threshold finds
# the rounded square; the coverage floor drops isolated JPEG specks so the
# crop stays anchored on the real tile edge.
TILE_LUMA = 24
TILE_COVERAGE = 0.04


def crop_tile(image: Image.Image, threshold: int = TILE_LUMA) -> Image.Image:
    """Crop to the glass tile, ignoring the black margin and stray noise."""
    rgb = np.asarray(image.convert("RGB"), dtype=np.float32)
    luma = rgb.mean(axis=2)
    mask = luma > threshold
    rows = np.where(mask.sum(axis=1) > mask.shape[1] * TILE_COVERAGE)[0]
    cols = np.where(mask.sum(axis=0) > mask.shape[0] * TILE_COVERAGE)[0]
    if rows.size == 0 or cols.size == 0:
        raise ValueError("logo source has no visible tile")

    top, bottom = int(rows[0]), int(rows[-1])
    left, right = int(cols[0]), int(cols[-1])
    tile = image.convert("RGB").crop((left, top, right + 1, bottom + 1))
    # The supplied tile is a hair taller than wide. Filling a square keeps the
    # tile edge-to-edge under the iOS mask; the sub-2% stretch is invisible.
    side = max(tile.width, tile.height)
    return tile.resize((side, side), Image.LANCZOS)


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--source", type=Path, default=DEFAULT_SOURCE)
    args = parser.parse_args()

    source = args.source if args.source.is_absolute() else ROOT / args.source
    if not source.exists():
        raise SystemExit(f"missing logo source: {source}")

    BRAND.mkdir(parents=True, exist_ok=True)
    image = Image.open(source).convert("RGB")
    tile = crop_tile(image)
    print(f"tile crop: {tile.width}x{tile.height} from {image.width}x{image.height}")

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

    emblem = IOS / "NexiumIcon.imageset"
    emblem.mkdir(parents=True, exist_ok=True)
    for name, size in [
        ("nexium-icon-1024.png", 1024),
        ("nexium-icon-512.png", 512),
        ("nexium-icon-180.png", 180),
    ]:
        tile.resize((size, size), Image.LANCZOS).save(emblem / name)

    full = BRAND / "nexium-logo.png"
    image.save(full)

    print("wrote logo set")
    for path in [
        *outputs,
        app_icon / "icon-1024.png",
        emblem / "nexium-icon-1024.png",
        emblem / "nexium-icon-512.png",
        emblem / "nexium-icon-180.png",
        full,
    ]:
        print(f"  {path.relative_to(ROOT)} - {path.stat().st_size} bytes")


if __name__ == "__main__":
    main()
