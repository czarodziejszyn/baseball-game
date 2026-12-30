"""Gamepass / developer product icons: 512x512 PNGs in the game's cartoon style.

    python3 passes.py [out_dir]          # default: ../../assets/icons/passes

Everything is drawn here (no images or emoji fonts): thick dark outlines, flat fills with a highlight,
a sunburst background. Roblox shows pass icons cropped to a circle, so the art and the label stay inside
the middle circle. Also writes _preview.png (all icons, circle-cropped, at full and small size).
"""

import math
import os
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont
from scipy import ndimage

S = 4  # supersampling: draw at 2048, shrink to 512
SIZE = 512 * S
FONT = "/usr/local/share/google-fonts/Fredoka[wdth,wght].ttf"
INK = (40, 30, 50, 255)  # outline colour


def rgb(h):
    return tuple(int(h[i : i + 2], 16) for i in (1, 3, 5))


# ---------------------------------------------------------------- drawing helpers


def layer():
    return Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))


def background(c_in, c_out, rays=18):
    y, x = np.mgrid[0:SIZE, 0:SIZE].astype(np.float32)
    c = SIZE / 2
    r = np.hypot(x - c, y - c) / (SIZE * 0.72)
    t = np.clip(r, 0, 1)[..., None]
    col = np.array(c_in, np.float32) * (1 - t) + np.array(c_out, np.float32) * t
    # sunburst: alternate wedges a little lighter
    ang = np.arctan2(y - c, x - c)
    wedge = (np.floor((ang + math.pi) / (2 * math.pi) * rays * 2) % 2 == 0)[..., None]
    col = np.where(wedge, col + (255 - col) * 0.10 * (1 - t), col)
    img = Image.fromarray(np.clip(col, 0, 255).astype(np.uint8), "RGB").convert("RGBA")
    return img


def poly_shape(points, fill):
    im = layer()
    ImageDraw.Draw(im).polygon([(float(x), float(y)) for x, y in points], fill=fill)
    return im


def stamp(canvas, sprite, outline=14, shadow=True):
    """Composite a sprite (full-canvas RGBA) with a dark outline around its silhouette and a soft drop
    shadow."""
    alpha = np.array(sprite.split()[3]) > 8
    w = outline * S
    dist = ndimage.distance_transform_edt(~alpha)
    ring = dist <= w
    out = Image.fromarray((ring * 255).astype(np.uint8), "L")
    if shadow:
        sh = Image.new("RGBA", (SIZE, SIZE), (20, 10, 30, 0))
        sh.putalpha(out.point(lambda v: int(v * 0.45)).filter(ImageFilter.GaussianBlur(10 * S)))
        canvas.alpha_composite(sh, (0, 7 * S))
    ink = Image.new("RGBA", (SIZE, SIZE), INK)
    ink.putalpha(out)
    canvas.alpha_composite(ink)
    canvas.alpha_composite(sprite)


def ellipse(d, cx, cy, rx, ry, fill):
    d.ellipse([cx - rx, cy - ry, cx + rx, cy + ry], fill=fill)


def rotate_about(points, cx, cy, deg):
    a = math.radians(deg)
    ca, sa = math.cos(a), math.sin(a)
    return [(cx + (x - cx) * ca - (y - cy) * sa, cy + (x - cx) * sa + (y - cy) * ca) for x, y in points]


def rounded_rect_pts(cx, cy, w, h, r, steps=10):
    pts = []
    for qx, qy, a0 in ((1, 1, 0), (-1, 1, 90), (-1, -1, 180), (1, -1, 270)):
        ox, oy = cx + qx * (w / 2 - r), cy + qy * (h / 2 - r)
        for i in range(steps + 1):
            a = math.radians(a0 + 90 * i / steps)
            pts.append((ox + r * math.cos(a), oy + r * math.sin(a)))
    return pts


def capsule_pts(x0, y0, x1, y1, r, steps=14):
    """A stadium shape from (x0,y0) to (x1,y1), radius r."""
    ang = math.atan2(y1 - y0, x1 - x0)
    pts = []
    for i in range(steps + 1):
        a = ang + math.pi / 2 + math.pi * i / steps
        pts.append((x0 + r * math.cos(a), y0 + r * math.sin(a)))
    for i in range(steps + 1):
        a = ang - math.pi / 2 + math.pi * i / steps
        pts.append((x1 + r * math.cos(a), y1 + r * math.sin(a)))
    return pts


def star_pts(cx, cy, r_out, r_in, points=4, rot=-90):
    pts = []
    for i in range(points * 2):
        r = r_out if i % 2 == 0 else r_in
        a = math.radians(rot + 180 * i / points)
        pts.append((cx + r * math.cos(a), cy + r * math.sin(a)))
    return pts


def sparkle(canvas, cx, cy, r, color=(255, 255, 255, 255)):
    sp = poly_shape(star_pts(cx * S, cy * S, r * S, r * S * 0.28), color)
    stamp(canvas, sp, outline=5, shadow=False)


def font(px, weight="Bold"):
    f = ImageFont.truetype(FONT, px * S)
    try:
        f.set_variation_by_name(weight)
    except Exception:
        pass
    return f


def label(canvas, text, cy, px, fill, rot=-6):
    """Big bold text with a thick dark outline, centred at y=cy (512 scale), slightly tilted."""
    f = font(px)
    im = layer()
    d = ImageDraw.Draw(im)
    d.text((SIZE / 2, cy * S + 6 * S), text, font=f, anchor="mm", fill=(20, 10, 30, 120), stroke_width=13 * S,
           stroke_fill=(20, 10, 30, 120))
    im = im.filter(ImageFilter.GaussianBlur(4 * S))
    d = ImageDraw.Draw(im)
    d.text((SIZE / 2, cy * S), text, font=f, anchor="mm", fill=fill, stroke_width=12 * S, stroke_fill=INK)
    # top half of the letters a touch lighter (glossy)
    gloss = layer()
    ImageDraw.Draw(gloss).text((SIZE / 2, cy * S), text, font=f, anchor="mm", fill=(255, 255, 255, 90))
    mask = Image.new("L", (SIZE, SIZE), 0)
    ImageDraw.Draw(mask).rectangle([0, 0, SIZE, cy * S - px * S * 0.05], fill=255)
    gl = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
    gl.paste(gloss, (0, 0), mask)
    im.alpha_composite(gl)
    im = im.rotate(rot, center=(SIZE / 2, cy * S), resample=Image.BICUBIC)
    canvas.alpha_composite(im)


def finish(canvas, path):
    img = canvas.resize((512, 512), Image.LANCZOS).convert("RGB")
    img.save(path, optimize=True)
    return img


# ---------------------------------------------------------------- art pieces (coordinates on 512 scale)


def bill(canvas, cx, cy, rot):
    w, h = 250, 130
    green, dark, light = rgb("#4cc25a"), rgb("#2e8a3c"), rgb("#a8eeb0")
    im = layer()
    d = ImageDraw.Draw(im)
    d.rounded_rectangle([(cx - w / 2) * S, (cy - h / 2) * S, (cx + w / 2) * S, (cy + h / 2) * S], 16 * S, fill=green)
    d.rounded_rectangle([(cx - w / 2 + 14) * S, (cy - h / 2 + 14) * S, (cx + w / 2 - 14) * S, (cy + h / 2 - 14) * S],
                        10 * S, outline=dark, width=5 * S)
    ellipse(d, cx * S, cy * S, 38 * S, 38 * S, light)
    d.text((cx * S, cy * S + 2 * S), "$", font=font(60), anchor="mm", fill=dark)
    for sx in (-1, 1):
        ellipse(d, (cx + sx * 88) * S, cy * S, 12 * S, 12 * S, light)
    im = im.rotate(rot, center=(cx * S, cy * S), resample=Image.BICUBIC)
    stamp(canvas, im, outline=9)


def coin(canvas, cx, cy, r, text="$"):
    gold, dark, light = rgb("#ffc928"), rgb("#d98e04"), rgb("#fff1a8")
    im = layer()
    d = ImageDraw.Draw(im)
    ellipse(d, cx * S, (cy + 8) * S, r * S, r * S, dark)  # coin edge
    ellipse(d, cx * S, cy * S, r * S, r * S, gold)
    ellipse(d, cx * S, cy * S, r * 0.78 * S, r * 0.78 * S, dark)
    ellipse(d, cx * S, cy * S, r * 0.72 * S, r * 0.72 * S, gold)
    d.text((cx * S, cy * S + 3 * S), text, font=font(int(r * 1.1)), anchor="mm", fill=dark)
    d.pieslice([(cx - r * 0.9) * S, (cy - r * 0.9) * S, (cx + r * 0.9) * S, (cy + r * 0.9) * S], 200, 250, fill=light)
    stamp(canvas, im, outline=9)


def baseball(canvas, cx, cy, r):
    im = layer()
    d = ImageDraw.Draw(im)
    ellipse(d, cx * S, cy * S, r * S, r * S, (250, 248, 240, 255))
    # soft shade on the lower right
    shade = layer()
    ellipse(ImageDraw.Draw(shade), (cx + r * 0.25) * S, (cy + r * 0.25) * S, r * 0.95 * S, r * 0.95 * S, (215, 208, 195, 255))
    mask = layer()
    ellipse(ImageDraw.Draw(mask), cx * S, cy * S, r * S, r * S, (255, 255, 255, 255))
    shade_only = Image.composite(shade, layer(), mask.split()[3])
    im.alpha_composite(shade_only)
    d = ImageDraw.Draw(im)
    ellipse(d, (cx - r * 0.1) * S, (cy - r * 0.1) * S, r * 0.82 * S, r * 0.82 * S, (250, 248, 240, 255))
    red = rgb("#e0342c")
    for side in (-1, 1):  # the two seams curving in from the sides, with V stitches
        pts = []
        for i in range(25):
            t = -1 + 2 * i / 24
            y = cy + t * r * 0.82
            x = cx + side * (r * 0.78 - (1 - t * t) * r * 0.38)
            pts.append((x, y))
        d.line([(x * S, y * S) for x, y in pts], fill=red, width=5 * S)
        for i in range(2, 23, 3):
            x, y = pts[i]
            nx = -side
            for dy in (-1, 1):
                d.line([(x * S, y * S), ((x + nx * 13) * S, (y + dy * 8) * S)], fill=red, width=4 * S)
    stamp(canvas, im, outline=9)


def bat(canvas, x0, y0, x1, y1):
    """A bat from the knob (x0,y0) to the barrel end (x1,y1)."""
    wood, dark, light = rgb("#d99a52"), rgb("#a9692c"), rgb("#f5c98e")
    im = layer()
    d = ImageDraw.Draw(im)
    L = math.hypot(x1 - x0, y1 - y0)
    ux, uy = (x1 - x0) / L, (y1 - y0) / L
    nx, ny = -uy, ux
    prof = [(0.0, 9), (0.05, 9), (0.07, 12), (0.35, 13), (0.55, 20), (0.75, 28), (0.97, 30), (1.0, 24)]
    left = [((x0 + ux * L * t + nx * w) * S, (y0 + uy * L * t + ny * w) * S) for t, w in prof]
    right = [((x0 + ux * L * t - nx * w) * S, (y0 + uy * L * t - ny * w) * S) for t, w in reversed(prof)]
    d.polygon(left + right, fill=wood)
    ellipse(d, (x1 - ux * 6) * S, (y1 - uy * 6) * S, 25 * S, 25 * S, wood)
    ellipse(d, x0 * S, y0 * S, 17 * S, 17 * S, dark)  # knob
    # grip tape
    for t in np.linspace(0.08, 0.32, 6):
        px, py = x0 + ux * L * t, y0 + uy * L * t
        d.line([((px + nx * 12) * S, (py + ny * 12) * S), ((px - nx * 12 + ux * 10) * S, (py - ny * 12 + uy * 10) * S)],
               fill=(50, 50, 60, 255), width=7 * S)
    # highlight along the barrel
    hl = [((x0 + ux * L * t + nx * w * 0.5) * S, (y0 + uy * L * t + ny * w * 0.5) * S) for t, w in prof[3:7]]
    d.line(hl, fill=light, width=7 * S)
    stamp(canvas, im, outline=9)


def loop_arrows(canvas, cx, cy, r, color):
    im = layer()
    d = ImageDraw.Draw(im)
    w = 26
    for start in (200, 20):
        end = start + 125
        d.arc([(cx - r) * S, (cy - r) * S, (cx + r) * S, (cy + r) * S], start, end, fill=color, width=w * S)
        a = math.radians(end)
        hx, hy = cx + r * math.cos(a), cy + r * math.sin(a)
        tx, ty = -math.sin(a), math.cos(a)  # direction of travel (clockwise in image coords)
        nx, ny = math.cos(a), math.sin(a)
        head = [
            ((hx + tx * 36) * S, (hy + ty * 36) * S),
            ((hx + nx * 34 - tx * 8) * S, (hy + ny * 34 - ty * 8) * S),
            ((hx - nx * 34 - tx * 8) * S, (hy - ny * 34 - ty * 8) * S),
        ]
        d.polygon(head, fill=color)
    stamp(canvas, im, outline=8)


def heart_pts(cx, cy, size, rot):
    """A heart whose tip sits at (cx, cy), pointing toward it, lobes `size` away, turned by `rot`."""
    pts = []
    for i in range(80):
        t = 2 * math.pi * i / 80
        x = 16 * math.sin(t) ** 3
        y = 13 * math.cos(t) - 5 * math.cos(2 * t) - 2 * math.cos(3 * t) - math.cos(4 * t)
        # tip at y=-17 (bottom); move tip to origin, lobes point "up" (negative y in image)
        pts.append((x * size * 0.62 / 17, -(y + 17) * size / 30))
    a = math.radians(rot)
    ca, sa = math.cos(a), math.sin(a)
    return [(cx + x * ca - y * sa, cy + x * sa + y * ca) for x, y in pts]


def clover(canvas, cx, cy, size, fill, dark, light, tilt=-12):
    im = layer()
    d = ImageDraw.Draw(im)
    # stem
    d.line([(cx * S, cy * S), ((cx + size * 0.35) * S, (cy + size * 0.9) * S), ((cx + size * 0.55) * S, (cy + size * 1.25) * S)],
           fill=dark, width=int(size * 0.16 * S), joint="curve")
    for k in range(4):
        rot = tilt + 45 + 90 * k
        pts = heart_pts(cx, cy, size, rot)
        d.polygon([(x * S, y * S) for x, y in pts], fill=fill)
    for k in range(4):  # vein + highlight on each leaf
        a = math.radians(tilt + 45 + 90 * k - 90)
        d.line([(cx * S, cy * S), ((cx + math.cos(a) * size * 0.75) * S, (cy + math.sin(a) * size * 0.75) * S)],
               fill=dark, width=int(size * 0.05 * S))
        b = math.radians(tilt + 45 + 90 * k - 90 - 22)
        ellipse(d, (cx + math.cos(b) * size * 0.62) * S, (cy + math.sin(b) * size * 0.62) * S, size * 0.1 * S,
                size * 0.1 * S, light)
    ellipse(d, cx * S, cy * S, size * 0.12 * S, size * 0.12 * S, dark)
    stamp(canvas, im, outline=10)


def paw(canvas, cx, cy, s, fill, shade):
    im = layer()
    d = ImageDraw.Draw(im)
    # main pad: a soft rounded triangle from three circles
    for ox, oy, r in ((0, 0.2, 0.42), (-0.3, 0.38, 0.3), (0.3, 0.38, 0.3), (0, 0.45, 0.32)):
        ellipse(d, (cx + ox * s) * S, (cy + oy * s) * S, r * s * S, r * s * S, fill)
    toes = [(-0.58, -0.2, 0.17, 0.21, -25), (-0.22, -0.52, 0.18, 0.23, -8), (0.22, -0.52, 0.18, 0.23, 8),
            (0.58, -0.2, 0.17, 0.21, 25)]
    for ox, oy, rx, ry, _ in toes:
        ellipse(d, (cx + ox * s) * S, (cy + oy * s) * S, rx * s * S, ry * s * S, fill)
    stamp(canvas, im, outline=10)
    hl = layer()
    d = ImageDraw.Draw(hl)
    for ox, oy, rx, ry, _ in toes:
        ellipse(d, (cx + ox * s - rx * s * 0.3) * S, (cy + oy * s - ry * s * 0.35) * S, rx * s * 0.3 * S,
                ry * s * 0.3 * S, (255, 255, 255, 150))
    ellipse(d, (cx - 0.15 * s) * S, (cy + 0.08 * s) * S, 0.14 * s * S, 0.1 * s * S, (255, 255, 255, 150))
    canvas.alpha_composite(hl)


def glove(canvas, cx, cy, s, leather, dark, light, strap, rot=-12):
    """A batting glove, fingers up, back of the hand toward us."""
    im = layer()
    d = ImageDraw.Draw(im)
    fingers = [(-0.36, -0.62, -8, 0.5), (-0.12, -0.74, -2, 0.62), (0.12, -0.72, 3, 0.6), (0.34, -0.58, 9, 0.48)]
    for fx, fy, ang, ln in fingers:
        x0, y0 = cx + fx * s, cy - 0.05 * s
        a = math.radians(-90 + ang)
        x1, y1 = x0 + math.cos(a) * ln * s, y0 + math.sin(a) * ln * s
        d.polygon([(x * S, y * S) for x, y in capsule_pts(x0, y0, x1, y1, 0.12 * s)], fill=leather)
    # thumb out to the left
    d.polygon([(x * S, y * S) for x, y in capsule_pts(cx - 0.3 * s, cy + 0.2 * s, cx - 0.72 * s, cy - 0.2 * s, 0.13 * s)],
              fill=leather)
    # back of the hand
    d.polygon([(x * S, y * S) for x, y in rounded_rect_pts(cx, cy + 0.12 * s, 0.98 * s, 0.75 * s, 0.22 * s)], fill=leather)
    # wrist cuff + velcro strap
    d.polygon([(x * S, y * S) for x, y in rounded_rect_pts(cx, cy + 0.62 * s, 0.9 * s, 0.36 * s, 0.1 * s)], fill=dark)
    d.polygon([(x * S, y * S) for x, y in rounded_rect_pts(cx + 0.05 * s, cy + 0.6 * s, 0.7 * s, 0.18 * s, 0.08 * s)],
              fill=strap)
    # knuckle seams and a padded stripe
    for fx, fy, ang, ln in fingers:
        x0 = cx + fx * s
        d.line([(x0 * S, (cy - 0.18 * s) * S), (x0 * S, (cy - 0.32 * s) * S)], fill=dark, width=int(0.03 * s * S))
    d.polygon([(x * S, y * S) for x, y in rounded_rect_pts(cx + 0.05 * s, cy + 0.18 * s, 0.62 * s, 0.2 * s, 0.09 * s)],
              fill=strap)
    ellipse(d, (cx - 0.28 * s) * S, (cy - 0.05 * s) * S, 0.08 * s * S, 0.16 * s * S, light)
    im = im.rotate(rot, center=(cx * S, cy * S), resample=Image.BICUBIC)
    stamp(canvas, im, outline=10)


def potion(canvas, cx, cy, s, liquid, liquid_dark):
    im = layer()
    d = ImageDraw.Draw(im)
    glass = (225, 240, 255, 255)
    ellipse(d, cx * S, (cy + 0.18 * s) * S, 0.5 * s * S, 0.5 * s * S, glass)
    d.rectangle([(cx - 0.15 * s) * S, (cy - 0.55 * s) * S, (cx + 0.15 * s) * S, (cy - 0.1 * s) * S], fill=glass)
    # liquid: lower part of the bulb
    liq = layer()
    ellipse(ImageDraw.Draw(liq), cx * S, (cy + 0.18 * s) * S, 0.43 * s * S, 0.43 * s * S, liquid)
    cut = Image.new("L", (SIZE, SIZE), 0)
    ImageDraw.Draw(cut).rectangle([0, (cy + 0.02 * s) * S, SIZE, SIZE], fill=255)
    im.paste(liq, (0, 0), Image.composite(liq.split()[3], Image.new("L", (SIZE, SIZE), 0), cut))
    ellipse(d, cx * S, (cy + 0.02 * s) * S, 0.41 * s * S, 0.07 * s * S, liquid_dark)
    for bx, by, br in ((-0.12, 0.3, 0.05), (0.1, 0.2, 0.04), (0.02, 0.42, 0.035)):
        ellipse(d, (cx + bx * s) * S, (cy + by * s) * S, br * s * S, br * s * S, (255, 255, 255, 170))
    # cork
    d.rounded_rectangle([(cx - 0.2 * s) * S, (cy - 0.78 * s) * S, (cx + 0.2 * s) * S, (cy - 0.5 * s) * S], 0.06 * s * S,
                        fill=rgb("#c98a4a"))
    # glass shine
    d.arc([(cx - 0.4 * s) * S, (cy - 0.22 * s) * S, (cx + 0.4 * s) * S, (cy + 0.58 * s) * S], 200, 245,
          fill=(255, 255, 255, 230), width=int(0.06 * s * S))
    stamp(canvas, im, outline=10)


def vault(canvas, cx, cy, s):
    steel, dark, light = rgb("#8c99ad"), rgb("#5b6678"), rgb("#c8d2e0")
    im = layer()
    d = ImageDraw.Draw(im)
    d.rounded_rectangle([(cx - s) * S, (cy - s * 0.85) * S, (cx + s) * S, (cy + s * 0.85) * S], 0.16 * s * S, fill=steel)
    d.rounded_rectangle([(cx - s * 0.82) * S, (cy - s * 0.68) * S, (cx + s * 0.82) * S, (cy + s * 0.68) * S], 0.1 * s * S,
                        fill=light)
    # open door showing gold inside
    d.rounded_rectangle([(cx - s * 0.7) * S, (cy - s * 0.56) * S, (cx + s * 0.7) * S, (cy + s * 0.56) * S], 0.08 * s * S,
                        fill=(60, 45, 40, 255))
    for i, (bx, by) in enumerate(((-0.35, 0.3), (0.05, 0.3), (0.45, 0.3), (-0.15, 0.05), (0.25, 0.05), (0.05, -0.2))):
        x, y = cx + bx * s, cy + by * s
        d.polygon([((x - 0.2 * s) * S, (y + 0.1 * s) * S), ((x + 0.2 * s) * S, (y + 0.1 * s) * S),
                   ((x + 0.14 * s) * S, (y - 0.1 * s) * S), ((x - 0.14 * s) * S, (y - 0.1 * s) * S)], fill=rgb("#ffc928"))
        d.line([((x - 0.12 * s) * S, (y - 0.06 * s) * S), ((x + 0.02 * s) * S, (y - 0.06 * s) * S)], fill=rgb("#fff1a8"),
               width=int(0.03 * s * S))
    for sx in (-1, 1):  # feet
        d.rectangle([(cx + sx * 0.7 * s - 0.15 * s) * S, (cy + 0.85 * s) * S, (cx + sx * 0.7 * s + 0.15 * s) * S,
                     (cy + 0.98 * s) * S], fill=dark)
    stamp(canvas, im, outline=10)


# ---------------------------------------------------------------- the icons


def icon_double_cash():
    c = background(rgb("#7fe08a"), rgb("#1d7a3a"))
    bill(c, 240, 230, 12)
    bill(c, 262, 200, -6)
    coin(c, 350, 268, 62)
    coin(c, 160, 292, 46)
    sparkle(c, 120, 150, 26)
    sparkle(c, 392, 138, 18)
    label(c, "2X CASH", 405, 92, rgb("#ffe14a"))
    return c


def icon_auto_swing():
    c = background(rgb("#7cc4ff"), rgb("#1f4fb8"))
    loop_arrows(c, 256, 225, 150, (255, 255, 255, 255))
    bat(c, 150, 330, 345, 120)
    baseball(c, 320, 262, 58)
    label(c, "AUTO", 410, 100, rgb("#ffe14a"))
    return c


def icon_lucky():
    c = background(rgb("#a6f28a"), rgb("#2c8a2c"))
    clover(c, 250, 205, 120, rgb("#4ccf4a"), rgb("#22862a"), rgb("#b6f5a0"))
    sparkle(c, 395, 120, 22)
    sparkle(c, 118, 300, 16)
    label(c, "x1.5 LUCK", 410, 80, rgb("#ffffff"))
    return c


def icon_super_lucky():
    c = background(rgb("#d69bff"), rgb("#5a1fa0"))
    clover(c, 250, 200, 125, rgb("#ffcc22"), rgb("#c98a00"), rgb("#fff3a0"))
    for x, y, r in ((110, 130, 30), (400, 110, 24), (410, 290, 18), (100, 300, 20), (260, 58, 16)):
        sparkle(c, x, y, r, (255, 245, 170, 255))
    label(c, "x2 LUCK", 410, 92, rgb("#ffe14a"))
    return c


def icon_extra_slots():
    c = background(rgb("#ffc27a"), rgb("#d35a12"))
    paw(c, 250, 220, 165, rgb("#fff6ea"), rgb("#e8c9a8"))
    label(c, "+3 SLOTS", 410, 84, rgb("#ffffff"))
    return c


def icon_gloves(pro):
    if pro:
        c = background(rgb("#6b6b7e"), rgb("#16161e"))
        glove(c, 262, 235, 205, rgb("#2d2d36"), rgb("#17171d"), rgb("#5a5a6a"), rgb("#ffc928"))
        for x, y, r in ((120, 120, 24), (400, 140, 18)):
            sparkle(c, x, y, r, (255, 230, 130, 255))
        label(c, "PRO -30%", 410, 80, rgb("#ffe14a"))
    else:
        c = background(rgb("#ff9a8a"), rgb("#b8242a"))
        glove(c, 262, 235, 205, rgb("#f2f0ea"), rgb("#c9c4b8"), rgb("#ffffff"), rgb("#e0342c"))
        label(c, "-15%", 410, 100, rgb("#ffffff"))
    return c


def icon_cash_small():
    c = background(rgb("#7fe08a"), rgb("#1d7a3a"))
    bill(c, 250, 250, -10)
    bill(c, 262, 222, 8)
    bill(c, 245, 196, -3)
    coin(c, 140, 300, 44)
    coin(c, 372, 300, 50)
    sparkle(c, 390, 130, 22)
    label(c, "CASH", 410, 100, rgb("#ffe14a"))
    return c


def icon_cash_big():
    c = background(rgb("#ffe27a"), rgb("#c27a06"))
    vault(c, 256, 215, 150)
    coin(c, 395, 300, 48)
    coin(c, 115, 305, 40)
    sparkle(c, 410, 110, 26)
    sparkle(c, 100, 120, 18)
    label(c, "VAULT", 410, 100, rgb("#ffffff"))
    return c


def icon_luck_potion():
    c = background(rgb("#8ef2d8"), rgb("#128a78"))
    potion(c, 256, 225, 210, (90, 220, 90, 255), (50, 160, 60, 255))
    clover(c, 350, 150, 40, rgb("#4ccf4a"), rgb("#22862a"), rgb("#b6f5a0"))
    sparkle(c, 130, 130, 24)
    sparkle(c, 395, 290, 16)
    label(c, "x2 LUCK", 410, 92, rgb("#ffffff"))
    return c


ICONS = {
    # gamepasses (keys as in Config.GamePasses)
    "Pass_DoubleCash": icon_double_cash,
    "Pass_AutoSwing": icon_auto_swing,
    "Pass_Lucky": icon_lucky,
    "Pass_SuperLucky": icon_super_lucky,
    "Pass_ExtraSlots": icon_extra_slots,
    "Pass_GlovesI": lambda: icon_gloves(False),
    "Pass_GlovesII": lambda: icon_gloves(True),
    # developer products (Config.DevProducts)
    "Product_CashSmall": icon_cash_small,
    "Product_CashBig": icon_cash_big,
    "Product_LuckPotion": icon_luck_potion,
}


def preview(images, path):
    """All icons circle-cropped like Roblox shows them, at 256 px and 96 px."""
    names = list(images)
    cols = 5
    rows = math.ceil(len(names) / cols)
    cell = 280
    sheet = Image.new("RGB", (cols * cell, rows * (cell + 130)), (35, 38, 48))
    mask = Image.new("L", (256, 256), 0)
    ImageDraw.Draw(mask).ellipse([0, 0, 255, 255], fill=255)
    small_mask = mask.resize((96, 96), Image.LANCZOS)
    d = ImageDraw.Draw(sheet)
    f = ImageFont.truetype(FONT, 16)
    for i, n in enumerate(names):
        x, y = (i % cols) * cell + 12, (i // cols) * (cell + 130) + 10
        big = images[n].resize((256, 256), Image.LANCZOS)
        sheet.paste(big, (x, y), mask)
        sheet.paste(images[n].resize((96, 96), Image.LANCZOS), (x + 80, y + 262), small_mask)
        d.text((x + 128, y + 370), n, font=f, fill=(220, 220, 230), anchor="mm")
    sheet.save(path)


def main():
    here = os.path.dirname(os.path.abspath(__file__))
    out = sys.argv[1] if len(sys.argv) > 1 else os.path.join(here, "..", "..", "assets", "icons", "passes")
    os.makedirs(out, exist_ok=True)
    images = {}
    for name, fn in ICONS.items():
        images[name] = finish(fn(), os.path.join(out, name + ".png"))
        print(name)
    preview(images, os.path.join(out, "_preview.png"))


if __name__ == "__main__":
    main()
