"""Make the NgcFarm_Buff icon: an old-gold shield with a plus, in the NgcFarm family frame.

    python3 tools/make_icon.py [preview.png]

This script is the editable source. It draws everything at 1024 px and writes
  Media/buff_source_1024.png   high resolution master (PNG, transparent background)
  Media/buff.tga               64 px: TOC IconTexture, NgcFarm Modules list, shortcut, minimap
  Media/buff_logo.tga          128 px: header of the options window and the NgcFarm page
32-bit uncompressed TGA with alpha, power-of-two sizes: what the WoW client reads, the same
format as NgcFarm's own Media/icon.tga and the module icons (mailer.tga, destroyer.tga).

Family look, measured from NgcFarm's logo.png: dark plate (20, 20, 23), thin warm gold ring
(217, 160, 107), gold (232, 180, 110), dark outlines. The shield replaces the paw: massive heater
shield of worn old gold, bevelled rim, a raised pale-gold plus with a dark outline so that it
still reads at 16 px, and a faint warm glow behind it. No text.
"""
import pathlib
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

S = 1024
ROOT = pathlib.Path(__file__).resolve().parent.parent
BG = (20, 20, 23)
RING = (217, 160, 107)
OUTLINE = (12, 10, 9)
SHIELD = 1.08      # shield size: as large as the ring allows, for 16 px


def shield_points(scale=1.0, cx=0.5, cy=0.505):
    """Heater shield outline in pixels. Normalised half width 0.30 of the icon."""
    scale *= SHIELD
    w, top, mid, tip = 0.300 * scale, -0.300 * scale, 0.040 * scale, 0.335 * scale
    pts = []
    # top edge: gently convex, with the corners slightly raised (classic heater)
    for i in range(41):
        t = i / 40
        x = -w + 2 * w * t
        y = top + 0.030 * scale * (1 - (2 * t - 1) ** 2) * -1 + 0.012 * scale * (2 * t - 1) ** 2
        pts.append((x, y))
    # right side straight down, then a curve to the bottom point
    pts.append((w, mid))
    for i in range(1, 41):
        t = i / 40
        # quadratic bezier (w, mid) -> control (w, tip*0.72) -> (0, tip)
        x = (1 - t) ** 2 * w + 2 * (1 - t) * t * (w * 0.98) + t * t * 0
        y = (1 - t) ** 2 * mid + 2 * (1 - t) * t * (tip * 0.70) + t * t * tip
        pts.append((x, y))
    left = [(-x, y) for x, y in reversed(pts[42:])]
    pts += left[1:] + [(-w, mid)]
    return [((cx + x) * S, (cy + y) * S) for x, y in pts]


def mask_from(points):
    m = Image.new('L', (S, S), 0)
    ImageDraw.Draw(m).polygon(points, fill=255)
    return m


def arr(img):
    return np.asarray(img, dtype=np.float32) / 255.0


def main():
    yy, xx = np.mgrid[0:S, 0:S].astype(np.float32) / S
    rng = np.random.default_rng(616)

    out = np.zeros((S, S, 4), np.float32)

    def over(rgb, alpha):
        """Paint rgb (HxWx3 or tuple 0-255) with alpha (HxW, 0-1) over out."""
        rgb = np.broadcast_to(np.asarray(rgb, np.float32) / 255.0, (S, S, 3))
        a = alpha[..., None]
        out[..., :3] = rgb * a + out[..., :3] * (1 - a)
        out[..., 3:] = a + out[..., 3:] * (1 - a)

    # --- family frame: dark plate and a thin warm gold ring (as logo.png: ring ~4 % of the size)
    r = np.hypot(xx - 0.5, yy - 0.5)
    aa = 1.5 / S
    disc = np.clip((0.485 - r) / aa, 0, 1)
    over(BG, disc)
    ring = np.clip((0.485 - r) / aa, 0, 1) * np.clip((r - 0.447) / aa, 0, 1)
    ring_shade = 0.86 + 0.20 * np.clip((0.5 - yy) * 2, -1, 1) * 0.5        # lighter on top
    over(np.stack([RING[0] * ring_shade, RING[1] * ring_shade, RING[2] * ring_shade], -1), ring)
    # thin dark line inside the ring, like the logo's inner edge
    inner = np.clip((0.447 - r) / aa, 0, 1) * np.clip((r - 0.437) / aa, 0, 1)
    over((8, 8, 10), inner * 0.9)

    # --- faint warm glow behind the shield, kept inside the plate
    glow = arr(mask_from(shield_points(1.10)).filter(ImageFilter.GaussianBlur(S * 0.05)))
    over((255, 190, 100), glow * 0.22 * np.clip((0.44 - r) / 0.02, 0, 1))

    # --- shield: dark outline, rim, face
    outer = arr(mask_from(shield_points(1.00)).filter(ImageFilter.GaussianBlur(1.2)))
    body = arr(mask_from(shield_points(0.955)).filter(ImageFilter.GaussianBlur(1.0)))
    face = arr(mask_from(shield_points(0.80)).filter(ImageFilter.GaussianBlur(1.0)))
    over(OUTLINE, outer)

    # worn metal: soft large-scale blotches + fine grain + a few faint scratches
    blot = Image.fromarray((rng.random((S // 16, S // 16)) * 255).astype(np.uint8)).resize((S, S), Image.BICUBIC)
    blot = arr(blot.filter(ImageFilter.GaussianBlur(10))) - 0.5
    grain = rng.normal(0, 1, (S, S)).astype(np.float32)
    grain = arr(Image.fromarray(np.clip(grain * 40 + 128, 0, 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(0.8))) - 0.5
    scratches = Image.new('L', (S, S), 0)
    d = ImageDraw.Draw(scratches)
    for _ in range(16):
        x0, y0 = rng.uniform(0.25, 0.75) * S, rng.uniform(0.22, 0.80) * S
        ang, ln = rng.uniform(-0.6, 0.6) + 0.5, rng.uniform(0.03, 0.09) * S
        d.line([(x0, y0), (x0 + np.cos(ang) * ln, y0 + np.sin(ang) * ln)], fill=255, width=2)
    scratches = arr(scratches.filter(ImageFilter.GaussianBlur(0.7)))

    def metal(base_dark, base_light, light_x, light_y, spread):
        """Old gold shaded by a light from the top left."""
        t = np.clip(0.5 + ((light_x - xx) * 0.9 + (light_y - yy) * 1.1) / spread, 0, 1)
        lo, hi = np.asarray(base_dark, np.float32), np.asarray(base_light, np.float32)
        col = lo[None, None, :] * (1 - t[..., None]) + hi[None, None, :] * t[..., None]
        col *= (1 + 0.10 * blot[..., None] + 0.07 * grain[..., None])
        col = col * (1 - 0.18 * scratches[..., None]) + 255 * 0.05 * scratches[..., None]
        return np.clip(col, 0, 255)

    # rim: brighter, bevelled (lit top-left, shadowed bottom-right)
    rim_col = metal((150, 98, 40), (255, 222, 150), 0.30, 0.20, 0.70)
    over(rim_col, body)
    # inner edge of the rim: a dark groove, then the face
    groove = arr(mask_from(shield_points(0.835)).filter(ImageFilter.GaussianBlur(1.0)))
    over((40, 26, 14), groove * 0.85)
    face_col = metal((84, 52, 22), (176, 122, 58), 0.36, 0.24, 0.80)
    # a soft hollow: the middle of the face slightly darker (dished metal)
    dish = np.clip(1 - np.hypot((xx - 0.5) / 0.28, (yy - 0.49) / 0.33), 0, 1)
    face_col *= (1 - 0.10 * dish[..., None])
    over(face_col, face)
    # top-left highlight on the face, subtle
    hl = np.clip(1 - np.hypot((xx - 0.38) / 0.16, (yy - 0.33) / 0.10), 0, 1) ** 2
    over((255, 236, 190), hl * face * 0.22)

    # --- the plus: dark outline, pale gold raised arms with a bevel
    cx, cy = 0.5, 0.470
    arm_l, arm_w = 0.190, 0.068        # half length, half width (normalised)

    def plus_mask(grow):
        m = Image.new('L', (S, S), 0)
        dd = ImageDraw.Draw(m)
        L, Wd = (arm_l + grow) * S, (arm_w + grow) * S
        c = (cx * S, cy * S)
        rad = int(Wd * 0.25)
        dd.rounded_rectangle([c[0] - Wd, c[1] - L, c[0] + Wd, c[1] + L], radius=rad, fill=255)
        dd.rounded_rectangle([c[0] - L, c[1] - Wd, c[0] + L, c[1] + Wd], radius=rad, fill=255)
        return arr(m.filter(ImageFilter.GaussianBlur(1.0)))

    shadow = arr(Image.fromarray((plus_mask(0.028) * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(S * 0.012)))
    shadow = np.roll(np.roll(shadow, int(S * 0.012), 0), int(S * 0.010), 1)
    over((10, 8, 6), shadow * 0.55 * face)
    over(OUTLINE, plus_mask(0.022))
    plus = plus_mask(0.0)
    plus_col = metal((226, 168, 84), (255, 246, 210), 0.42, 0.34, 0.45)
    over(plus_col, plus)
    # bevel: light along the top-left edges of the arms, dark along the bottom-right
    inner_plus = plus_mask(-0.014)
    edge = np.clip(plus - inner_plus, 0, 1)
    dir_t = np.clip(0.5 + ((cx - xx) + (cy - yy)) * 6, 0, 1)
    over((255, 248, 220), edge * dir_t * 0.55)
    over((120, 76, 30), edge * (1 - dir_t) * 0.60)
    # a faint warm bloom on the plus (subtle glow, no neon)
    bloom = arr(Image.fromarray((plus * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(S * 0.02)))
    over((255, 220, 150), bloom * 0.12 * face * (1 - plus))

    img = Image.fromarray((np.clip(out, 0, 1) * 255).astype(np.uint8), 'RGBA')
    media = ROOT / 'Media'
    media.mkdir(exist_ok=True)
    img.save(media / 'buff_source_1024.png')
    for size, name in ((64, 'buff.tga'), (128, 'buff_logo.tga')):
        img.resize((size, size), Image.LANCZOS).save(media / name)

    if len(sys.argv) > 1:   # preview: 16, 32, 64, 128 px on NgcFarm's dark background and a lighter UI grey
        sizes = (16, 32, 64, 128)
        sheet = Image.new('RGBA', (sum(sizes) + 10 * (len(sizes) + 1) + 140, 2 * 140), (14, 14, 15, 255))
        ImageDraw.Draw(sheet).rectangle([0, 140, sheet.width, 280], fill=(58, 58, 62, 255))
        for row in range(2):
            x = 10
            for size in sizes:
                sheet.alpha_composite(img.resize((size, size), Image.LANCZOS), (x, row * 140 + 6))
                x += size + 10
            # 16 and 32 px blown up 4x / 2x without smoothing, to judge the pixels
            sheet.alpha_composite(img.resize((16, 16), Image.LANCZOS).resize((64, 64), Image.NEAREST), (x, row * 140 + 6))
            sheet.alpha_composite(img.resize((32, 32), Image.LANCZOS).resize((64, 64), Image.NEAREST), (x + 70, row * 140 + 6))
        family = [ROOT.parent / p for p in sys.argv[2:]]
        for i, p in enumerate(family):
            if p.exists():
                sheet.alpha_composite(Image.open(p).convert('RGBA').resize((64, 64), Image.LANCZOS), (10 + i * 74, 140 + 72))
        sheet.save(sys.argv[1])
    print('Media/buff_source_1024.png, Media/buff.tga (64), Media/buff_logo.tga (128)')


if __name__ == '__main__':
    main()
