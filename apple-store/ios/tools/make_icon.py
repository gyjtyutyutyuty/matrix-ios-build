import math

from PIL import Image, ImageDraw, ImageFilter

SIZE = 1024
BG = (5, 8, 14, 255)
BLUE = (47, 134, 255)
ICE = (143, 231, 255)


def hexagon(draw, cx, cy, r, color, width):
    points = []
    for index in range(6):
        angle = math.radians(60 * index - 30)
        points.append((cx + r * math.cos(angle), cy + r * math.sin(angle)))
    draw.line(points + [points[0]], fill=color, width=width, joint="curve")


image = Image.new("RGBA", (SIZE, SIZE), BG)
draw = ImageDraw.Draw(image)

# subtle inner gradient
for radius in range(520, 0, -8):
    alpha = int(22 * (radius / 520) ** 2)
    draw.ellipse(
        (512 - radius, 512 - radius, 512 + radius, 512 + radius),
        fill=(10, 28, 62, alpha),
    )

# hex frame
hexagon(draw, 512, 512, 430, BLUE + (150,), 14)
hexagon(draw, 512, 512, 372, BLUE + (60,), 4)

# glow layer for the monogram
glow = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
gdraw = ImageDraw.Draw(glow)
stroke = 120
gdraw.line([(330, 700), (330, 324)], fill=BLUE, width=stroke)
gdraw.line([(330, 324), (694, 700)], fill=BLUE, width=stroke)
gdraw.line([(694, 700), (694, 324)], fill=BLUE, width=stroke)
glow = glow.filter(ImageFilter.GaussianBlur(42))
image.alpha_composite(glow)

# crisp monogram
stroke = 80
draw = ImageDraw.Draw(image)
draw.line([(330, 700), (330, 324)], fill=(255, 255, 255, 255), width=stroke)
draw.line([(330, 324), (694, 700)], fill=(255, 255, 255, 255), width=stroke)
draw.line([(694, 700), (694, 324)], fill=(255, 255, 255, 255), width=stroke)
draw.line([(330, 324), (694, 700)], fill=ICE + (235,), width=26)

# top and bottom energy bars
draw.rounded_rectangle((250, 760, 774, 776), radius=8, fill=BLUE + (190,))
draw.rounded_rectangle((330, 792, 694, 802), radius=5, fill=ICE + (110,))

# rounded mask
mask = Image.new("L", (SIZE, SIZE), 0)
mdraw = ImageDraw.Draw(mask)
mdraw.rounded_rectangle((0, 0, SIZE, SIZE), radius=228, fill=255)
image.putalpha(mask)

image.save("apple-store/ios/Nexium/Resources/Assets.xcassets/AppIcon.appiconset/icon-1024.png")
print("icon written")
