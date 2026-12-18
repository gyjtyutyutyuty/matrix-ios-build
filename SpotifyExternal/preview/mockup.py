"""Compose the Spotify External screens into studio device mockups."""

from __future__ import annotations

from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

ROOT = Path(__file__).resolve().parent
SHOTS = ROOT / "shots"
OUT = ROOT / "mockups"
OUT.mkdir(exist_ok=True)

S = 2
GREEN = (30, 215, 96)


def vertical_gradient(size, stops):
    w, h = size
    ys = np.linspace(0, 1, h)
    pos = np.array([p for p, _ in stops], dtype=np.float32)
    cols = np.array([c for _, c in stops], dtype=np.float32)
    out = np.zeros((h, 3), dtype=np.float32)
    for channel in range(3):
        out[:, channel] = np.interp(ys, pos, cols[:, channel])
    arr = np.repeat(out[:, None, :], w, axis=1)
    return Image.fromarray(np.clip(arr, 0, 255).astype(np.uint8), "RGB")


def radial(size, center, radius, color, falloff=2.0):
    w, h = size
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    cx, cy = center
    r = np.sqrt((xx - cx) ** 2 + (yy - cy) ** 2) / radius
    alpha = np.clip(1 - r, 0, 1) ** falloff
    layer = np.zeros((h, w, 4), dtype=np.float32)
    layer[..., 0] = color[0]
    layer[..., 1] = color[1]
    layer[..., 2] = color[2]
    layer[..., 3] = alpha * 255 * (color[3] / 255 if len(color) > 3 else 1)
    return Image.fromarray(layer.astype(np.uint8), "RGBA")


def rounded_mask(size, radius):
    mask = Image.new("L", size, 0)
    ImageDraw.Draw(mask).rounded_rectangle(
        [0, 0, size[0] - 1, size[1] - 1], radius=radius, fill=255
    )
    return mask


def render_phone(shot_path: Path, screen_w: int = 430) -> Image.Image:
    shot = Image.open(shot_path).convert("RGB")
    sw = int(screen_w * S)
    sh = int(sw * shot.height / shot.width)
    shot = shot.resize((sw, sh), Image.LANCZOS)

    bezel = int(11 * S)
    bw, bh = sw + bezel * 2, sh + bezel * 2
    body_r = int(62 * S)
    screen_r = int(48 * S)

    body = vertical_gradient(
        (bw, bh),
        [
            (0.00, (104, 108, 110)),
            (0.05, (44, 47, 49)),
            (0.18, (26, 28, 30)),
            (0.50, (16, 17, 19)),
            (0.82, (24, 26, 28)),
            (0.95, (52, 55, 57)),
            (1.00, (96, 100, 102)),
        ],
    ).convert("RGBA")
    body.putalpha(rounded_mask((bw, bh), body_r))

    draw = ImageDraw.Draw(body)
    draw.rounded_rectangle(
        [1, 1, bw - 2, bh - 2], radius=body_r, outline=(150, 156, 158, 90), width=max(1, S)
    )
    draw.rounded_rectangle(
        [bezel - S, bezel - S, bw - bezel + S, bh - bezel + S],
        radius=screen_r + S,
        outline=(6, 7, 8, 255),
        width=max(2, 3 * S),
    )

    button = (14, 15, 17, 255)
    edge = (118, 124, 126, 120)

    def pill(x, y, w, h, r):
        layer = Image.new("RGBA", (w, h), (0, 0, 0, 0))
        ImageDraw.Draw(layer).rounded_rectangle(
            [0, 0, w - 1, h - 1], radius=r, fill=button, outline=edge, width=max(1, S // 2)
        )
        body.alpha_composite(layer, (x, y))

    pill(-int(2.5 * S), int(150 * S), int(5 * S), int(30 * S), int(3 * S))
    pill(-int(2.5 * S), int(196 * S), int(5 * S), int(56 * S), int(3 * S))
    pill(-int(2.5 * S), int(262 * S), int(5 * S), int(56 * S), int(3 * S))
    pill(bw - int(2.5 * S), int(214 * S), int(5 * S), int(82 * S), int(3 * S))

    screen = shot.convert("RGBA")
    screen.putalpha(rounded_mask((sw, sh), screen_r))
    body.alpha_composite(screen, (bezel, bezel))

    glare = Image.new("RGBA", (bw, bh), (0, 0, 0, 0))
    ImageDraw.Draw(glare).polygon(
        [
            (-bw * 0.10, bh * 0.05),
            (bw * 0.55, -bh * 0.10),
            (bw * 0.30, bh * 0.95),
            (-bw * 0.35, bh * 1.00),
        ],
        fill=(255, 255, 255, 11),
    )
    glare = glare.filter(ImageFilter.GaussianBlur(18 * S))
    glare.putalpha(
        Image.composite(glare.getchannel("A"), Image.new("L", (bw, bh), 0), rounded_mask((bw, bh), body_r))
    )
    body.alpha_composite(glare)

    bloom = radial((bw, bh), (bw * 0.24, bh * 0.09), bw * 0.9, (255, 255, 255, 22), 2.4)
    bloom.putalpha(
        Image.composite(bloom.getchannel("A"), Image.new("L", (bw, bh), 0), rounded_mask((bw, bh), body_r))
    )
    body.alpha_composite(bloom)
    return body


def place(canvas, phone, center, rotate=0.0, shadow_alpha=200, reflection=False):
    if rotate:
        phone = phone.rotate(rotate, resample=Image.BICUBIC, expand=True)
    x = int(center[0] - phone.width / 2)
    y = int(center[1] - phone.height / 2)

    shadow = Image.new("RGBA", (phone.width + 160 * S, phone.height + 160 * S), (0, 0, 0, 0))
    ImageDraw.Draw(shadow).rounded_rectangle(
        [80 * S, 90 * S, shadow.width - 80 * S, shadow.height - 60 * S],
        radius=int(70 * S),
        fill=(0, 0, 0, shadow_alpha),
    )
    shadow = shadow.filter(ImageFilter.GaussianBlur(28 * S))
    canvas.alpha_composite(shadow, (x - 80 * S, y - 60 * S))

    if reflection:
        ref = phone.transpose(Image.FLIP_TOP_BOTTOM)
        ref = ref.crop((0, 0, ref.width, int(ref.height * 0.26))).filter(
            ImageFilter.GaussianBlur(6 * S)
        )
        fade = Image.linear_gradient("L").resize((ref.width, ref.height))
        fade = Image.eval(fade, lambda v: int(v * 0.26))
        fade = Image.eval(fade, lambda v: 255 - v)
        ref.putalpha(Image.composite(ref.getchannel("A"), Image.new("L", ref.size, 0), fade))
        canvas.alpha_composite(ref, (x, y + phone.height - 6))

    canvas.alpha_composite(phone, (x, y))


def build(out_name, layout, size=(1800, 1350), title=None, subtitle=None):
    W, H = size
    bg = vertical_gradient(
        (W, H), [(0.00, (10, 12, 11)), (0.45, (7, 8, 8)), (1.00, (2, 3, 2))]
    ).convert("RGBA")

    bg.alpha_composite(radial((W, H), (W * 0.5, H * 0.30), W * 0.54, (*GREEN, 46), 2.2))
    bg.alpha_composite(radial((W, H), (W * 0.5, H * 1.02), W * 0.46, (*GREEN, 22), 2.6))
    bg.alpha_composite(radial((W, H), (W * 0.5, H * 0.52), W * 0.20, (255, 255, 255, 8), 2.0))

    grid = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    gd = ImageDraw.Draw(grid)
    for i in range(-14, 15):
        x = W / 2 + i * 92
        gd.line([(x, H * 0.62), (W / 2 + i * 190, H)], fill=(*GREEN, 12), width=1)
    for j in range(10):
        y = H * 0.62 + (H * 0.38) * (j / 10) ** 1.7
        gd.line([(0, y), (W, y)], fill=(*GREEN, 9), width=1)
    bg.alpha_composite(grid)

    canvas = bg
    for item in layout:
        phone = render_phone(SHOTS / f"{item['shot']}.png", item.get("screen_w", 430))
        scale = item.get("scale", 1.0)
        if scale != 1.0:
            phone = phone.resize((int(phone.width * scale), int(phone.height * scale)), Image.LANCZOS)
        place(
            canvas,
            phone,
            (W * item["x"], H * item["y"]),
            rotate=item.get("rotate", 0.0),
            shadow_alpha=item.get("shadow_alpha", 200),
            reflection=item.get("reflection", False),
        )

    canvas = canvas.convert("RGB").filter(ImageFilter.GaussianBlur(0.3))
    vignette = radial((W, H), (W / 2, H / 2), W * 0.78, (0, 0, 0, 120), 1.4)
    canvas = Image.alpha_composite(canvas.convert("RGBA"), vignette).convert("RGB")

    if title:
        canvas = canvas.convert("RGBA")
        draw = ImageDraw.Draw(canvas)
        title_font = ImageFont.truetype("C:/Windows/Fonts/segoeuib.ttf", 62)
        sub_font = ImageFont.truetype("C:/Windows/Fonts/segoeui.ttf", 26)
        draw.text((92, 84), title, font=title_font, fill=(246, 247, 248, 255))
        if subtitle:
            draw.text((94, 162), subtitle, font=sub_font, fill=(139, 144, 153, 255))
        canvas = canvas.convert("RGB")

    path = OUT / out_name
    canvas.save(path, quality=95)
    print(path, path.stat().st_size, canvas.size)


build(
    "spotify-external.png",
    [
        {"shot": "arsenal", "x": 0.155, "y": 0.580, "scale": 0.375, "rotate": -7.0, "shadow_alpha": 160},
        {"shot": "settings", "x": 0.845, "y": 0.580, "scale": 0.375, "rotate": 7.0, "shadow_alpha": 160},
        {"shot": "home", "x": 0.500, "y": 0.560, "scale": 0.575, "reflection": True},
    ],
    title="Spotify External",
    subtitle="Free Fire TH patch deck · five surfaces, one feed",
)

build(
    "spotify-external-wide.png",
    [
        {"shot": "home", "x": 0.140, "y": 0.560, "scale": 0.400, "rotate": -6.0, "shadow_alpha": 160},
        {"shot": "arsenal", "x": 0.380, "y": 0.560, "scale": 0.400, "rotate": -2.0, "shadow_alpha": 160},
        {"shot": "sentinel", "x": 0.620, "y": 0.560, "scale": 0.400, "rotate": 2.0, "shadow_alpha": 160},
        {"shot": "settings", "x": 0.860, "y": 0.560, "scale": 0.400, "rotate": 6.0, "shadow_alpha": 160},
    ],
    title="Spotify External",
    subtitle="Home · Arsenal · Sentinel · System",
)

build(
    "spotify-external-detail.png",
    [
        {"shot": "home", "x": 0.170, "y": 0.580, "scale": 0.375, "rotate": -7.5, "shadow_alpha": 150},
        {"shot": "detail", "x": 0.830, "y": 0.580, "scale": 0.375, "rotate": 7.5, "shadow_alpha": 150},
        {"shot": "arsenal", "x": 0.500, "y": 0.560, "scale": 0.575, "reflection": True},
    ],
    title="Package detail",
    subtitle="Tap a package for payload, target path, and restore",
)

