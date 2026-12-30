"""Game icon (512x512) and thumbnails (1920x1080) for the Roblox experience page.

    python3 promo.py PETS.jsonl MAPS_DIR [out_dir]     # default out: ../../assets/icons/game

PETS.jsonl: tools/pet-preview (lune run dump.luau). MAPS_DIR: tools/map-preview renders
(render.py ... --size 2880x1620 --views hero,overview). The art (pets, worlds) is the game's real
models drawn by the preview renderers; the logo, text, ball and bat are drawn here in the same cartoon
style as the pass icons (passes.py).

Thumbnails can also be made from your own Studio screenshots (they look better than the preview
renders: real lighting, terrain, water):

    python3 promo.py --shot screenshot.png "HIT IT MILES!" out.png
"""

import json
import math
import os
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFilter
from scipy import ndimage

import passes as P

RARITY_COLORS = {
    "Common": (190, 190, 200), "Uncommon": (86, 210, 96), "Rare": (62, 154, 255), "Epic": (170, 100, 245),
    "Legendary": (255, 198, 44), "Mythical": (255, 80, 140), "Secret": (40, 230, 210),
}

# ---------------------------------------------------------------- pets as cutouts


def _ellipsoid(sx, sy, sz, n=16):
    tris = []
    for i in range(n):
        for j in range(2 * n):
            def p(a, b):
                th, ph = math.pi * a / n, 2 * math.pi * b / (2 * n)
                return np.array([sx / 2 * math.sin(th) * math.cos(ph), sy / 2 * math.cos(th), sz / 2 * math.sin(th) * math.sin(ph)])
            a, b, c, d = p(i, j), p(i + 1, j), p(i + 1, j + 1), p(i, j + 1)
            tris += [(a, b, c), (a, c, d)]
    return tris


def _box(sx, sy, sz):
    v = [np.array([x * sx / 2, y * sy / 2, z * sz / 2]) for x in (-1, 1) for y in (-1, 1) for z in (-1, 1)]
    idx = lambda x, y, z: v[(x > 0) * 4 + (y > 0) * 2 + (z > 0)]
    faces = []
    for axis in range(3):
        for s in (-1, 1):
            corners = []
            for a, b in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
                c = [0, 0, 0]
                c[axis] = s
                o = [i for i in range(3) if i != axis]
                c[o[0]] = a
                c[o[1]] = b
                corners.append(idx(*c))
            faces += [(corners[0], corners[1], corners[2]), (corners[0], corners[2], corners[3])]
    return faces


def _cylinder(sx, sy, sz, n=20):
    r = min(sy, sz) / 2
    h = sx / 2
    tris = []
    for i in range(n):
        a0, a1 = 2 * math.pi * i / n, 2 * math.pi * (i + 1) / n
        p = lambda x, a: np.array([x, r * math.cos(a), r * math.sin(a)])
        tris += [(p(-h, a0), p(h, a0), p(h, a1)), (p(-h, a0), p(h, a1), p(-h, a1))]
        tris += [(np.array([h, 0, 0]), p(h, a0), p(h, a1)), (np.array([-h, 0, 0]), p(-h, a1), p(-h, a0))]
    return tris


def _wedge(sx, sy, sz):
    x, y, z = sx / 2, sy / 2, sz / 2
    bfl, bfr, bbl, bbr = [np.array(v) for v in ((-x, -y, -z), (x, -y, -z), (-x, -y, z), (x, -y, z))]
    tbl, tbr = np.array((-x, y, z)), np.array((x, y, z))
    return [(bfl, bfr, bbr), (bfl, bbr, bbl), (bbl, bbr, tbr), (bbl, tbr, tbl), (bfl, tbl, tbr), (bfl, tbr, bfr),
            (bfl, bbl, tbl), (bfr, tbr, bbr)]


def _tris(p):
    sx, sy, sz = p["size"]
    if p["shape"] == "Wedge":
        return _wedge(sx, sy, sz)
    if p["shape"] == "Ball":
        d = min(sx, sy, sz)
        return _ellipsoid(d, d, d)
    if p["shape"] == "Cylinder":
        return _cylinder(sx, sy, sz)
    if p.get("sphereMesh"):
        return _ellipsoid(sx, sy, sz)
    return _box(sx, sy, sz)


def pet_cutout(pet, size, yaw=0.0, outline=0.018, rings=False):
    """A pet drawn on a transparent square, 3/4 view, with a dark cartoon outline. yaw turns the camera
    around the pet (degrees). rings=False leaves out the flat rarity rings at its feet."""
    k = 3  # supersampling
    W = size * k
    tris = []
    pts = []
    for p in pet["parts"]:
        if not rings and p["shape"] != "Ball" and p["size"][1] < 0.25 and max(p["size"]) > 1.5 and p.get("t", 0) > 0.1:
            continue
        c = p["cf"]
        pos = np.array(c[:3])
        R = np.array(c[3:]).reshape(3, 3)
        col = np.array(p["color"])
        for t in _tris(p):
            w = [R @ v + pos for v in t]
            tris.append((w, col, p.get("t", 0)))
            pts += w
    pts = np.array(pts)
    lo, hi = pts.min(0), pts.max(0)
    center = (lo + hi) / 2
    dist = np.linalg.norm(hi - lo) * 1.6
    a = math.radians(yaw)
    dirv = np.array([0.5 * math.cos(a) + 0.85 * math.sin(a), 0.28, -0.85 * math.cos(a) + 0.5 * math.sin(a)])
    cam = center + dirv / np.linalg.norm(dirv) * dist
    f = center - cam
    f /= np.linalg.norm(f)
    r = np.cross(f, [0, 1, 0])
    r /= np.linalg.norm(r)
    u = np.cross(r, f)
    light = np.array([0.6, 1.0, -0.8])
    light /= np.linalg.norm(light)
    tanh = math.tan(math.radians(30) / 2)
    img = Image.new("RGBA", (W, W), (0, 0, 0, 0))
    draw = ImageDraw.Draw(img, "RGBA")
    items = []
    for w, col, t in tris:
        n = np.cross(w[1] - w[0], w[2] - w[0])
        nn = np.linalg.norm(n)
        if nn < 1e-9 or t > 0.9:
            continue
        n /= nn
        cen = sum(w) / 3
        if n @ (cen - cam) > 0:
            n = -n
        shade = 0.5 + 0.6 * max(0, n @ light)
        proj = []
        for v in w:
            d = v - cam
            z = d @ f
            proj.append((W / 2 + (d @ r) / z / tanh * W / 2, W / 2 - (d @ u) / z / tanh * W / 2))
        items.append(((cen - cam) @ f, proj, tuple(int(min(255, c * 255 * shade)) for c in col) + (int(255 * (1 - t)),)))
    for _, proj, color in sorted(items, key=lambda x: -x[0]):
        draw.polygon(proj, fill=color)
    # cartoon outline around the silhouette
    alpha = np.array(img.split()[3]) > 20
    ring = ndimage.distance_transform_edt(~alpha) <= outline * W
    ink = Image.new("RGBA", (W, W), P.INK)
    ink.putalpha(Image.fromarray((ring * 255).astype(np.uint8)))
    out = Image.new("RGBA", (W, W), (0, 0, 0, 0))
    out.alpha_composite(ink)
    out.alpha_composite(img)
    bbox = out.getbbox()
    out = out.crop(bbox)
    scale = size / max(out.size)
    return out.resize((max(1, int(out.width * scale)), max(1, int(out.height * scale))), Image.LANCZOS)


# ---------------------------------------------------------------- generic drawing at any size


def font(px):
    from PIL import ImageFont

    f = ImageFont.truetype(P.FONT, int(px))
    f.set_variation_by_name("Bold")
    return f


def text(img, s, xy, px, fill, anchor="mm", rot=0.0, stroke=None, shadow=True):
    """Big cartoon text: thick dark outline + soft shadow + gloss, optional tilt. xy in img pixels."""
    stroke = stroke if stroke is not None else max(4, int(px * 0.13))
    f = font(px)
    pad = int(px * 2)
    tmp = Image.new("RGBA", (int(f.getlength(s)) + pad * 2, int(px * 1.6) + pad * 2), (0, 0, 0, 0))
    cx, cy = tmp.width / 2, tmp.height / 2
    if shadow:
        sh = Image.new("RGBA", tmp.size, (0, 0, 0, 0))
        ImageDraw.Draw(sh).text((cx, cy + px * 0.07), s, font=f, anchor="mm", fill=(20, 10, 30, 140), stroke_width=stroke + 2,
                                stroke_fill=(20, 10, 30, 140))
        tmp.alpha_composite(sh.filter(ImageFilter.GaussianBlur(px * 0.05)))
    d = ImageDraw.Draw(tmp)
    d.text((cx, cy), s, font=f, anchor="mm", fill=fill, stroke_width=stroke, stroke_fill=P.INK)
    gloss = Image.new("RGBA", tmp.size, (0, 0, 0, 0))
    ImageDraw.Draw(gloss).text((cx, cy), s, font=f, anchor="mm", fill=(255, 255, 255, 80))
    mask = Image.new("L", tmp.size, 0)
    ImageDraw.Draw(mask).rectangle([0, 0, tmp.width, cy - px * 0.04], fill=255)
    tmp.paste(gloss, (0, 0), Image.composite(gloss.split()[3], Image.new("L", tmp.size, 0), mask))
    if rot:
        tmp = tmp.rotate(rot, resample=Image.BICUBIC, expand=True)
    ax = {"l": 0, "m": 0.5, "r": 1}[anchor[0]]
    ay = {"t": 0, "m": 0.5, "b": 1}[anchor[1]]
    # anchor on the text box (not the padded image)
    w, h = f.getlength(s), px
    x = xy[0] - (ax - 0.5) * w - tmp.width / 2
    y = xy[1] - (ay - 0.5) * h - tmp.height / 2
    img.alpha_composite(tmp, (int(x), int(y)))


def paste(img, sprite, center, shadow=True):
    x, y = int(center[0] - sprite.width / 2), int(center[1] - sprite.height / 2)
    if shadow:
        sh = Image.new("RGBA", sprite.size, (20, 10, 30, 0))
        sh.putalpha(sprite.split()[3].point(lambda v: int(v * 0.4)))
        sh = sh.filter(ImageFilter.GaussianBlur(max(2, sprite.width // 40)))
        img.alpha_composite(sh, (x + sprite.width // 60, y + sprite.height // 30))
    img.alpha_composite(sprite, (x, y))


def ball_sprite(size, flame=True, angle=35):
    """The flaming baseball (from passes.py's drawing kit) as a transparent sprite."""
    c = P.layer()
    if flame:
        flame_trail(c, 300, 300, 95, angle)
    P.baseball(c, 300, 300, 95)
    small = c.resize((512, 512), Image.LANCZOS)
    bbox = small.getbbox()
    small = small.crop(bbox)
    scale = size / max(small.size)
    return small.resize((int(small.width * scale), int(small.height * scale)), Image.LANCZOS)


def flame_trail(c, cx, cy, r, angle):
    """Fire streaming behind a ball that flies toward `angle` (degrees, 0 = right, 90 = up): several
    curling flame tongues in red, orange and yellow, outlined as one shape."""
    a = math.radians(angle)
    back = np.array([-math.cos(a), math.sin(a)])  # image y is down
    side = np.array([back[1], -back[0]])
    base = np.array([cx, cy])
    # (sideways offset at the ball, length, width, curl)
    tongues = [(-0.6, 2.2, 0.62, 0.4), (-0.18, 3.0, 0.78, -0.3), (0.25, 2.6, 0.74, 0.35), (0.62, 1.9, 0.6, -0.35)]

    def tongue_pts(off, length, width, curl, shrink=1.0):
        pts_l, pts_r = [], []
        for i in range(31):
            t = i / 30
            centre = base + side * (off * r * (1 - t * 0.5)) + back * (t * r * length * shrink) + side * (curl * r * t * t)
            w = r * width * shrink * (1 - t) ** 0.75
            pts_l.append(centre + side * w)
            pts_r.append(centre - side * w)
        return pts_l + pts_r[::-1]

    def shape(color, shrink):
        im = P.layer()
        d = ImageDraw.Draw(im)
        for off, length, width, curl in tongues:
            d.polygon([(x * P.S, y * P.S) for x, y in tongue_pts(off, length, width, curl, shrink)], fill=color)
        # a solid root behind the ball so the tongues join up
        rr = r * 0.95 * shrink
        d.ellipse([(cx - rr) * P.S, (cy - rr) * P.S, (cx + rr) * P.S, (cy + rr) * P.S], fill=color)
        return im

    # soft glow first
    glow = shape((255, 140, 40, 120), 1.15).filter(ImageFilter.GaussianBlur(14 * P.S))
    c.alpha_composite(glow)
    P.stamp(c, shape((240, 60, 30, 255), 1.0), outline=7, shadow=False)
    c.alpha_composite(shape((255, 150, 30, 255), 0.78))
    c.alpha_composite(shape((255, 232, 100, 255), 0.52))


def bat_sprite(size, angle):
    c = P.layer()
    L = 200
    a = math.radians(angle)
    x0, y0 = 256 - math.cos(a) * L, 256 + math.sin(a) * L
    x1, y1 = 256 + math.cos(a) * L, 256 - math.sin(a) * L
    P.bat(c, x0, y0, x1, y1)
    small = c.resize((512, 512), Image.LANCZOS)
    small = small.crop(small.getbbox())
    scale = size / max(small.size)
    return small.resize((int(small.width * scale), int(small.height * scale)), Image.LANCZOS)


def sunburst(w, h, c_in, c_out, center=(0.5, 0.5), rays=22):
    y, x = np.mgrid[0:h, 0:w].astype(np.float32)
    cx, cy = center[0] * w, center[1] * h
    r = np.hypot(x - cx, y - cy) / (max(w, h) * 0.75)
    t = np.clip(r, 0, 1)[..., None]
    col = np.array(c_in, np.float32) * (1 - t) + np.array(c_out, np.float32) * t
    ang = np.arctan2(y - cy, x - cx)
    wedge = (np.floor((ang + math.pi) / (2 * math.pi) * rays * 2) % 2 == 0)[..., None]
    col = np.where(wedge, col + (255 - col) * 0.09 * (1 - t), col)
    return Image.fromarray(np.clip(col, 0, 255).astype(np.uint8), "RGB").convert("RGBA")


def logo(img, center, width):
    """'BASEBALL SIMULATOR' stacked, gold + white, tilted a little."""
    px = width / 5.6
    text(img, "BASEBALL", (center[0], center[1] - px * 0.5), px, (255, 214, 60), rot=4)
    text(img, "SIMULATOR", (center[0] + px * 0.1, center[1] + px * 0.55), px * 0.78, (255, 255, 255), rot=4)


def sparkle_at(img, x, y, r, color=(255, 255, 255, 255)):
    sp = Image.new("RGBA", (int(r * 2.6), int(r * 2.6)), (0, 0, 0, 0))
    pts = P.star_pts(sp.width / 2, sp.height / 2, r, r * 0.28)
    d = ImageDraw.Draw(sp)
    big = [(px, py) for px, py in P.star_pts(sp.width / 2, sp.height / 2, r + max(2, r * 0.18), (r + max(2, r * 0.18)) * 0.3)]
    d.polygon(big, fill=P.INK)
    d.polygon(pts, fill=color)
    img.alpha_composite(sp, (int(x - sp.width / 2), int(y - sp.height / 2)))


def darken(img, amount):
    ov = Image.new("RGBA", img.size, (10, 10, 30, int(255 * amount)))
    out = img.copy()
    out.alpha_composite(ov)
    return out


def vignette(img, strength=0.5):
    w, h = img.size
    y, x = np.mgrid[0:h, 0:w].astype(np.float32)
    r = np.hypot((x - w / 2) / (w / 2), (y - h / 2) / (h / 2)) / 1.41
    a = (np.clip(r - 0.45, 0, 1) / 0.55) ** 1.6 * strength
    ov = Image.new("RGBA", img.size, (10, 8, 30, 0))
    ov.putalpha(Image.fromarray((a * 255).astype(np.uint8)))
    out = img.copy()
    out.alpha_composite(ov)
    return out


def load_bg(path, size=(1920, 1080)):
    im = Image.open(path).convert("RGBA")
    if path.endswith("-hero.png"):  # a pole right next to the preview camera shows at the right edge
        im = im.crop((0, 0, int(im.width * 0.95), im.height))
    # cover-fit
    s = max(size[0] / im.width, size[1] / im.height)
    im = im.resize((int(im.width * s), int(im.height * s)), Image.LANCZOS)
    x, y = (im.width - size[0]) // 2, (im.height - size[1]) // 2
    return im.crop((x, y, x + size[0], y + size[1]))


# ---------------------------------------------------------------- the pieces


def game_icon(pets):
    img = sunburst(512, 512, (140, 215, 255), (30, 90, 200), center=(0.62, 0.38))
    paste(img, bat_sprite(430, 50), (190, 300))
    paste(img, ball_sprite(260, True, 35), (330, 150))
    pup = pet_cutout(pets["w4_beach_pup"], 250, yaw=-30)
    paste(img, pup, (385, 345))
    for x, y, r in ((70, 70, 22), (455, 250, 14), (110, 200, 12)):
        sparkle_at(img, x, y, r)
    text(img, "BASEBALL", (256, 398), 92, (255, 214, 60), rot=4)
    text(img, "SIM", (256, 468), 80, (255, 255, 255), rot=4)
    return img


def thumb_hit(bg_path, pets):
    img = vignette(load_bg(bg_path), 0.55)
    # the ball flies off up and to the right
    paste(img, ball_sprite(520, True, 28), (1430, 330))
    for x, y, r in ((1170, 170, 34), (1760, 520, 26), (1080, 470, 20)):
        sparkle_at(img, x, y, r)
    logo(img, (470, 230), 760)
    text(img, "HIT IT MILES!", (1420, 900), 150, (255, 255, 255), rot=-3)
    return img


def thumb_pets(pets):
    img = sunburst(1920, 1080, (255, 200, 120), (200, 70, 140), center=(0.5, 0.55))
    row_back = ["w2_sand_dragon", "w1_unicorn_pup", "w3_grand_slam_dragon", "w4_pearl_pegasus", "w2_pharaoh_cat"]
    row_front = ["w1_golden_retriever", "w3_champion_lion", "w1_cosmic_corgi", "w4_tide_dragon", "w2_phoenix_chick", "w3_mvp_tiger"]
    for i, pid in enumerate(row_back):
        p = pets[pid]
        sp = pet_cutout(p, 330, yaw=(-20 if i < 2 else 20))
        x = 330 + i * 315
        glow(img, (x, 560), 180, RARITY_COLORS[p["rarity"]])
        paste(img, sp, (x, 560))
    for i, pid in enumerate(row_front):
        p = pets[pid]
        sp = pet_cutout(p, 330, yaw=(-25 if i < 3 else 25))
        x = 180 + i * 312
        glow(img, (x, 820), 170, RARITY_COLORS[p["rarity"]])
        paste(img, sp, (x, 820))
    text(img, "COLLECT 36 PETS!", (960, 150), 160, (255, 214, 60), rot=-2)
    text(img, "Common to SECRET", (960, 290), 70, (255, 255, 255), rot=-2)
    return img


def glow(img, center, r, color):
    g = Image.new("RGBA", img.size, (0, 0, 0, 0))
    ImageDraw.Draw(g).ellipse([center[0] - r, center[1] - r * 0.75, center[0] + r, center[1] + r * 0.75], fill=color + (150,))
    img.alpha_composite(g.filter(ImageFilter.GaussianBlur(r * 0.35)))


def thumb_worlds(map_dir):
    img = sunburst(1920, 1080, (120, 200, 255), (40, 60, 170))
    names = [("1_Backyard", "BACKYARD"), ("2_Sandlot", "SANDLOT"), ("3_Stadium", "STADIUM"), ("4_Beach", "BEACH")]
    cw, ch = 860, 430
    spots = [(80, 190), (980, 190), (80, 630), (980, 630)]
    for (fname, label), (x, y) in zip(names, spots):
        shot = load_bg(os.path.join(map_dir, f"{fname}-hero.png"), (cw, ch))
        mask = Image.new("L", (cw, ch), 0)
        ImageDraw.Draw(mask).rounded_rectangle([0, 0, cw - 1, ch - 1], 36, fill=255)
        frame = Image.new("RGBA", (cw + 16, ch + 16), (0, 0, 0, 0))
        ImageDraw.Draw(frame).rounded_rectangle([0, 0, cw + 15, ch + 15], 44, fill=P.INK)
        img.alpha_composite(frame, (x - 8, y - 8))
        img.paste(shot, (x, y), mask)
        text(img, label, (x + cw / 2, y + ch - 50), 76, (255, 255, 255))
    text(img, "4 WORLDS TO UNLOCK!", (960, 100), 120, (255, 214, 60), rot=-1)
    return img


def thumb_beach(bg_path, pets):
    img = vignette(load_bg(bg_path), 0.45)
    p = pets["w4_tide_dragon"]
    glow(img, (1500, 700), 260, RARITY_COLORS[p["rarity"]])
    paste(img, pet_cutout(p, 560, yaw=25), (1500, 690))
    paste(img, pet_cutout(pets["w4_sea_turtle"], 300, yaw=-20), (1120, 860))
    text(img, "NEW WORLD:", (560, 170), 110, (255, 255, 255), rot=-3)
    text(img, "THE BEACH!", (600, 310), 170, (255, 214, 60), rot=-3)
    return img


def from_shot(shot, caption, out):
    img = vignette(load_bg(shot), 0.45)
    logo(img, (440, 200), 700)
    text(img, caption, (1400, 930), 130, (255, 255, 255), rot=-3)
    img.convert("RGB").save(out, optimize=True)


def main():
    args = sys.argv[1:]
    if args and args[0] == "--shot":
        from_shot(args[1], args[2], args[3])
        return
    pets_path, map_dir = args[0], args[1]
    here = os.path.dirname(os.path.abspath(__file__))
    out = args[2] if len(args) > 2 else os.path.join(here, "..", "..", "assets", "icons", "game")
    os.makedirs(out, exist_ok=True)
    pets = {}
    for line in open(pets_path):
        if line.startswith("{"):
            d = json.loads(line)
            pets[d["id"]] = d
    game_icon(pets).convert("RGB").save(os.path.join(out, "GameIcon.png"), optimize=True)
    print("GameIcon")
    thumb_hit(os.path.join(map_dir, "3_Stadium-hero.png"), pets).convert("RGB").save(os.path.join(out, "Thumb1_HitItMiles.png"), optimize=True)
    print("Thumb1")
    thumb_pets(pets).convert("RGB").save(os.path.join(out, "Thumb2_Pets.png"), optimize=True)
    print("Thumb2")
    thumb_worlds(map_dir).convert("RGB").save(os.path.join(out, "Thumb3_Worlds.png"), optimize=True)
    print("Thumb3")
    thumb_beach(os.path.join(map_dir, "4_Beach-hero.png"), pets).convert("RGB").save(os.path.join(out, "Thumb4_Beach.png"), optimize=True)
    print("Thumb4")


if __name__ == "__main__":
    main()
