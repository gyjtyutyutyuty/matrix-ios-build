#!/usr/bin/env python3
"""Render the External iOS app icon.

Green plate, black open-square arrow. Full bleed: iOS applies the mask, so the
artwork must not carry its own rounded corners. Run from the project root:

    python tools/make_icon.py
"""

from __future__ import annotations

from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter

SIZE = 1024
SS = 2  # supersample factor

TOP = (42, 227, 107)
BOTTOM = (14, 156, 72)
WHITE = (0, 0, 0)


def gradient(size: int) -> Image.Image:
    image = Image.new("RGB", (size, size))
    draw = ImageDraw.Draw(image)
    for y in range(size):
        t = y / max(1, size - 1)
        color = tuple(int(TOP[i] + (BOTTOM[i] - TOP[i]) * t) for i in range(3))
        draw.line([(0, y), (size, y)], fill=color)
    return image


def line(draw: ImageDraw.ImageDraw, a, b, width: int) -> None:
    draw.line([a, b], fill=WHITE, width=width)
    radius = width / 2
    for x, y in (a, b):
        draw.ellipse([x - radius, y - radius, x + radius, y + radius], fill=WHITE)


def main() -> int:
    canvas = gradient(SIZE * SS)
    draw = ImageDraw.Draw(canvas)
    s = SIZE * SS / 1024.0
    stroke = int(54 * s)

    def p(x: float, y: float):
        return (x * s, y * s)

    # Open square: left, bottom, and the two stubs that stop before the arrow.
    line(draw, p(292, 732), p(292, 292), stroke)
    line(draw, p(292, 292), p(468, 292), stroke)
    line(draw, p(292, 732), p(732, 732), stroke)
    line(draw, p(732, 732), p(732, 566), stroke)

    # Arrow leaving through the open corner.
    line(draw, p(512, 512), p(716, 308), stroke)
    line(draw, p(620, 300), p(724, 300), stroke)
    line(draw, p(724, 300), p(724, 404), stroke)

    # Soft top highlight, low enough to stay behind the glyph.
    glow = Image.new("L", canvas.size, 0)
    glow_draw = ImageDraw.Draw(glow)
    glow_draw.ellipse(
        [-0.25 * SIZE * SS, -0.60 * SIZE * SS, 1.25 * SIZE * SS, 0.30 * SIZE * SS],
        fill=30,
    )
    glow = glow.filter(ImageFilter.GaussianBlur(radius=70 * SS))
    canvas = Image.composite(Image.new("RGB", canvas.size, (255, 255, 255)), canvas, glow)

    icon = canvas.resize((SIZE, SIZE), Image.LANCZOS)

    root = Path(__file__).resolve().parent.parent
    iconset = root / "ThreeOneOSFive" / "Assets.xcassets" / "AppIcon.appiconset"
    iconset.mkdir(parents=True, exist_ok=True)
    sizes = {
        "AppIcon-20@2x.png": 40,
        "AppIcon-20@3x.png": 60,
        "AppIcon-29@2x.png": 58,
        "AppIcon-29@3x.png": 87,
        "AppIcon-40@2x.png": 80,
        "AppIcon-40@3x.png": 120,
        "AppIcon-60@2x.png": 120,
        "AppIcon-60@3x.png": 180,
        "AppIcon-76@2x.png": 152,
        "AppIcon-83.5@2x.png": 167,
        "AppIcon-1024.png": 1024,
    }
    for name, side in sizes.items():
        icon.resize((side, side), Image.LANCZOS).save(iconset / name)

    icon.save(root / "externalios-icon-1024.png")
    print(f"wrote {len(sizes)} icons + preview to {iconset}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
