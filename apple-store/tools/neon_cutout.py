"""Add a neon halo and lifted color to transparent character cutouts.

The source art is a very dark PNG rip. This keeps the silhouette, lifts the
albedo through a gamma curve, then adds two blurred cyan halo layers and a
crisp inner rim so the art matches the NEXIUM neon theme on dark cards.

Usage:
  python apple-store/tools/neon_cutout.py <in.png> <out.png> [gamma] [gain]
"""

from __future__ import annotations

import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageChops, ImageFilter

CYAN = (64, 166, 255)
ICE = (168, 224, 255)


def lift(rgb: np.ndarray, gamma: float, gain: float) -> np.ndarray:
    out = np.power(rgb / 255.0, gamma) * gain
    return (np.clip(out, 0.0, 1.0) * 255.0 + 0.5).astype(np.uint8)


def solid(size: tuple[int, int], color: tuple[int, int, int], alpha: Image.Image) -> Image.Image:
    layer = Image.new("RGBA", size, color + (0,))
    layer.putalpha(alpha)
    return layer


def main(argv: list[str]) -> None:
    if len(argv) < 3:
        raise SystemExit(__doc__)

    src = Path(argv[1])
    dst = Path(argv[2])
    gamma = float(argv[3]) if len(argv) > 3 else 0.55
    gain = float(argv[4]) if len(argv) > 4 else 1.14

    image = Image.open(src).convert("RGBA")
    width, height = image.size
    alpha = image.getchannel("A")

    rgb = np.zeros((height, width, 3), dtype=np.uint8)
    rgb[:] = lift(np.asarray(image.convert("RGB")), gamma, gain)
    body = Image.fromarray(rgb, "RGB").convert("RGBA")
    body.putalpha(alpha)

    wide = alpha.filter(ImageFilter.GaussianBlur(max(width, height) * 0.045))
    wide = wide.point(lambda value: int(value * 0.42))
    mid = alpha.filter(ImageFilter.GaussianBlur(max(width, height) * 0.018))
    mid = mid.point(lambda value: int(value * 0.55))

    inner = ImageChops.subtract(alpha, alpha.filter(ImageFilter.MinFilter(7)))
    inner = inner.filter(ImageFilter.GaussianBlur(1.4))
    inner = inner.point(lambda value: int(value * 0.9))

    canvas = Image.new("RGBA", (width, height), (0, 0, 0, 0))
    canvas.alpha_composite(solid((width, height), CYAN, wide))
    canvas.alpha_composite(solid((width, height), (100, 190, 255), mid))
    canvas.alpha_composite(body)
    canvas.alpha_composite(solid((width, height), ICE, inner))

    dst.parent.mkdir(parents=True, exist_ok=True)
    canvas.save(dst)
    print(f"wrote {dst} ({dst.stat().st_size} bytes, {width}x{height})")


if __name__ == "__main__":
    main(sys.argv)
