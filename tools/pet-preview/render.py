"""Renders pet part dumps (JSON lines from dump.luau) with a tiny painter's-algorithm rasterizer."""
import json, sys, math
import numpy as np
from PIL import Image, ImageDraw, ImageFont

def ellipsoid(sx, sy, sz, n=14):
    tris = []
    for i in range(n):
        for j in range(2 * n):
            def p(a, b):
                th, ph = math.pi * a / n, 2 * math.pi * b / (2 * n)
                return np.array([sx / 2 * math.sin(th) * math.cos(ph), sy / 2 * math.cos(th), sz / 2 * math.sin(th) * math.sin(ph)])
            a, b, c, d = p(i, j), p(i + 1, j), p(i + 1, j + 1), p(i, j + 1)
            tris += [(a, b, c), (a, c, d)]
    return tris

def box(sx, sy, sz):
    v = [np.array([x * sx / 2, y * sy / 2, z * sz / 2]) for x in (-1, 1) for y in (-1, 1) for z in (-1, 1)]
    idx = lambda x, y, z: v[(x > 0) * 4 + (y > 0) * 2 + (z > 0)]
    faces = []
    for axis in range(3):
        for s in (-1, 1):
            corners = []
            for a, b in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
                c = [0, 0, 0]; c[axis] = s; o = [i for i in range(3) if i != axis]; c[o[0]] = a; c[o[1]] = b
                corners.append(idx(*c))
            faces += [(corners[0], corners[1], corners[2]), (corners[0], corners[2], corners[3])]
    return faces

def cylinder(sx, sy, sz, n=18):
    r = min(sy, sz) / 2; h = sx / 2; tris = []
    for i in range(n):
        a0, a1 = 2 * math.pi * i / n, 2 * math.pi * (i + 1) / n
        p = lambda x, a: np.array([x, r * math.cos(a), r * math.sin(a)])
        tris += [(p(-h, a0), p(h, a0), p(h, a1)), (p(-h, a0), p(h, a1), p(-h, a1))]
        tris += [(np.array([h, 0, 0]), p(h, a0), p(h, a1)), (np.array([-h, 0, 0]), p(-h, a1), p(-h, a0))]
    return tris

def wedge(sx, sy, sz):
    # Roblox WedgePart: full height at the back (+Z), slope down to the bottom front edge (-Z)
    x, y, z = sx / 2, sy / 2, sz / 2
    bfl, bfr, bbl, bbr = [np.array(v) for v in ((-x, -y, -z), (x, -y, -z), (-x, -y, z), (x, -y, z))]
    tbl, tbr = np.array((-x, y, z)), np.array((x, y, z))
    return [(bfl, bfr, bbr), (bfl, bbr, bbl), (bbl, bbr, tbr), (bbl, tbr, tbl), (bfl, tbl, tbr), (bfl, tbr, bfr),
            (bfl, bbl, tbl), (bfr, tbr, bbr)]

def part_tris(p):
    sx, sy, sz = p["size"]
    if p["shape"] == "Wedge":
        return wedge(sx, sy, sz)
    if p["shape"] == "Ball":
        d = min(sx, sy, sz); return ellipsoid(d, d, d)
    if p["shape"] == "Cylinder":
        return cylinder(sx, sy, sz)
    if p["sphereMesh"]:
        return ellipsoid(sx, sy, sz)
    return box(sx, sy, sz)

def render(pet, size=300):
    tris = []
    allpts = []
    for p in pet["parts"]:
        c = p["cf"]; pos = np.array(c[:3]); R = np.array(c[3:]).reshape(3, 3)
        col = np.array(p["color"])
        for t in part_tris(p):
            w = [R @ v + pos for v in t]
            tris.append((w, col, p["t"])); allpts += w
    pts = np.array(allpts); lo, hi = pts.min(0), pts.max(0); center = (lo + hi) / 2
    dist = np.linalg.norm(hi - lo) * 1.55
    cam = center + np.array([dist * 0.5, dist * 0.28, -dist * 0.85])
    f = center - cam; f /= np.linalg.norm(f); r = np.cross(f, [0, 1, 0]); r /= np.linalg.norm(r); u = np.cross(r, f)
    light = -np.array([-0.6, -1, -0.8]); light /= np.linalg.norm(light)
    tanh = math.tan(math.radians(30) / 2)
    img = Image.new("RGB", (size, size), (40, 44, 60)); draw = ImageDraw.Draw(img, "RGBA")
    items = []
    for w, col, t in tris:
        n = np.cross(w[1] - w[0], w[2] - w[0]); nn = np.linalg.norm(n)
        if nn < 1e-9:
            continue
        n /= nn
        cen = sum(w) / 3
        if n @ (cen - cam) > 0:
            n = -n  # two-sided (winding isn't consistent across shapes)
        shade = 0.45 + 0.55 * max(0, n @ light)
        proj = []
        for v in w:
            d = v - cam; z = d @ f
            proj.append((size / 2 + (d @ r) / z / tanh * size / 2, size / 2 - (d @ u) / z / tanh * size / 2))
        items.append(((cen - cam) @ f, proj, tuple(int(min(255, c * 255 * shade)) for c in col) + (int(255 * (1 - t)),)))
    for _, proj, color in sorted(items, key=lambda x: -x[0]):
        draw.polygon(proj, fill=color)
    draw.text((6, 6), f'{pet["name"]} ({pet["rarity"]})  {len(pet["parts"])} parts', fill=(255, 255, 255))
    return img

pets = [json.loads(l) for l in open(sys.argv[1]) if l.startswith("{")]
tile = 300; cols = 5; rows = math.ceil(len(pets) / cols)
sheets = []
for start in range(0, len(pets), 10):
    chunk = pets[start:start + 10]
    sheet = Image.new("RGB", (tile * cols, tile * math.ceil(len(chunk) / cols)))
    for i, pet in enumerate(chunk):
        sheet.paste(render(pet, tile), ((i % cols) * tile, (i // cols) * tile))
    name = f"pets_{start // 10 + 1}.png"; sheet.save(name); sheets.append(name)
print(sheets)
