# Draws the Gearscout Forever icon (original art): media/logo PNGs with a frame and the 64x64 in-game Icon.tga.
# Usage: python3 tools/icon/make_icon.py <output folder>   (needs Pillow)
import math, sys
from PIL import Image, ImageDraw, ImageFilter

S = 1024
out = sys.argv[1]


def radial(size, inner, outer, center, radius):
    w, h = size
    img = Image.new("RGBA", size)
    px = img.load()
    for y in range(h):
        for x in range(w):
            t = min(1, math.hypot(x - center[0], y - center[1]) / radius)
            px[x, y] = tuple(int(inner[i] + (outer[i] - inner[i]) * t) for i in range(3)) + (255,)
    return img


img = radial((128, 128), (40, 92, 110), (8, 16, 26), (52, 48), 110).resize((S, S), Image.BICUBIC)
glow = Image.new("RGBA", (S, S), (0, 0, 0, 0))
ImageDraw.Draw(glow).ellipse((120, 380, 760, 1000), fill=(255, 200, 90, 110))
img = Image.alpha_composite(img, glow.filter(ImageFilter.GaussianBlur(110)))
d = ImageDraw.Draw(img, "RGBA")

# sword behind the shield: hilt above its top left corner, tip below its point
def thick(p0, p1, w, col):
    d.line((p0, p1), fill=col, width=w)

bx0, by0 = 225, 120
ux, uy = 0.331, 0.944
nx, ny = -uy, ux
def P(t, s=0):
    return (bx0 + ux * t + nx * s, by0 + uy * t + ny * s)
blade = [P(215, -44), P(820, -44), P(900, 0), P(820, 44), P(215, 44)]
d.polygon(blade, fill=(196, 210, 222, 255))
d.polygon([P(215, 0), P(900, 0), P(820, 44), P(215, 44)], fill=(140, 156, 172, 255))
d.line([P(225, 0), P(840, 0)], fill=(235, 242, 248, 255), width=8)
d.line(blade + [blade[0]], fill=(40, 46, 56, 255), width=10)
thick(P(205, -125), P(205, 125), 58, (40, 26, 10, 255))
thick(P(205, -115), P(205, 115), 40, (214, 164, 52, 255))
thick(P(50, 0), P(195, 0), 62, (40, 22, 10, 255))
thick(P(50, 0), P(195, 0), 42, (110, 60, 30, 255))
for k in range(3):
    thick(P(80 + k * 40, -21), P(95 + k * 40, 21), 6, (70, 36, 16, 255))
px, py = P(38, 0)
d.ellipse((px - 42, py - 42, px + 42, py + 42), fill=(214, 164, 52, 255), outline=(60, 36, 8, 255), width=8)

# heater shield
cx, top, w, h = 380, 400, 400, 500
shield = [(cx - w / 2, top), (cx + w / 2, top), (cx + w / 2, top + h * 0.42),
          (cx + w * 0.32, top + h * 0.78), (cx, top + h), (cx - w * 0.32, top + h * 0.78), (cx - w / 2, top + h * 0.42)]
d.polygon(shield, fill=(150, 30, 34, 255))
inner = [(x + (cx - x) * 0.16, y + (top + h * 0.45 - y) * 0.16) for x, y in shield]
d.polygon([shield[0], shield[1], shield[2], shield[3], shield[4], (cx, top)], fill=(120, 20, 26, 255))
d.line(shield + [shield[0]], fill=(214, 164, 52, 255), width=34, joint="curve")
d.line(shield + [shield[0]], fill=(60, 36, 8, 255), width=8, joint="curve")
# chevron on the shield
ch = [(cx - 130, top + 250), (cx, top + 150), (cx + 130, top + 250), (cx + 130, top + 315), (cx, top + 215), (cx - 130, top + 315)]
d.polygon(ch, fill=(232, 190, 80, 255), outline=(90, 56, 12, 255))

# magnifier in front
mx, my, R = 650, 330, 185
lens = Image.new("RGBA", (S, S), (0, 0, 0, 0))
ImageDraw.Draw(lens).ellipse((mx - R, my - R, mx + R, my + R), fill=(190, 235, 255, 80))
img = Image.alpha_composite(img, lens)
d = ImageDraw.Draw(img, "RGBA")
ang = math.radians(45)
h0 = (mx + math.cos(ang) * (R + 30), my + math.sin(ang) * (R + 30))
h1 = (mx + math.cos(ang) * (R + 240), my + math.sin(ang) * (R + 280))
d.line((h0, h1), fill=(40, 22, 10, 255), width=104)
d.line((h0, h1), fill=(118, 64, 28, 255), width=78)
d.line(((h0[0] + 12, h0[1] - 12), (h1[0] + 12, h1[1] - 12)), fill=(160, 96, 46, 255), width=20)
c0 = (mx + math.cos(ang) * (R + 20), my + math.sin(ang) * (R + 20))
c1 = (mx + math.cos(ang) * (R + 90), my + math.sin(ang) * (R + 90))
d.line((c0, c1), fill=(200, 150, 40, 255), width=114)
d.ellipse((mx - R - 34, my - R - 34, mx + R + 34, my + R + 34), outline=(60, 36, 8, 255), width=58)
d.ellipse((mx - R - 30, my - R - 30, mx + R + 30, my + R + 30), outline=(222, 170, 52, 255), width=42)
d.arc((mx - R - 26, my - R - 26, mx + R + 26, my + R + 26), 200, 290, fill=(255, 236, 150, 255), width=14)
d.arc((mx - R + 40, my - R + 40, mx + R - 40, my + R - 40), 205, 255, fill=(255, 255, 255, 200), width=26)
d.ellipse((mx - R * 0.5 - 22, my - R * 0.55 - 22, mx - R * 0.5 + 22, my - R * 0.55 + 22), fill=(255, 255, 255, 230))


def star(x, y, s, a=255):
    d.polygon([(x, y - s), (x + s * 0.22, y - s * 0.22), (x + s, y), (x + s * 0.22, y + s * 0.22), (x, y + s),
               (x - s * 0.22, y + s * 0.22), (x - s, y), (x - s * 0.22, y - s * 0.22)], fill=(255, 250, 220, a))


star(730, 390, 44)
star(160, 560, 28, 210)
star(900, 860, 30, 200)

img.resize((64, 64), Image.LANCZOS).convert("RGBA").save(out + "/Icon.tga")
f = ImageDraw.Draw(img, "RGBA")
for i, c in enumerate([(0, 0, 0, 255), (70, 56, 30, 255), (150, 120, 60, 255), (40, 30, 15, 255)]):
    f.rectangle((i * 9, i * 9, S - 1 - i * 9, S - 1 - i * 9), outline=c, width=9)
img.convert("RGB").save(out + "/logo-1024.png")
img.resize((400, 400), Image.LANCZOS).convert("RGB").save(out + "/logo-400.png")
img.resize((64, 64), Image.LANCZOS).resize((256, 256), Image.NEAREST).save(out + "/preview-64.png")
