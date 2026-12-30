"""Renders the map dump (dump.luau) with a small z-buffer rasterizer (numpy).

    python3 render.py map.jsonl OUTDIR [--size 1280x720] [--world Backyard]

Per world: "batter" (behind the plate, looking down the field, like the game's start) and
"overview" (high up at an angle). Flat colours with sun shading (no textures), Neon parts glow,
distant things fade into the sky like Roblox's Atmosphere. Not Roblox's renderer: use it for
shapes, colours and layout.
"""

import json
import math
import os
import sys

import numpy as np
from PIL import Image


# ---------------------------------------------------------------- meshes (unit shapes, local space)

def tri_box():
    v = np.array([[x, y, z] for x in (-0.5, 0.5) for y in (-0.5, 0.5) for z in (-0.5, 0.5)])
    faces = []
    for axis in range(3):
        for s in (-0.5, 0.5):
            idx = [i for i in range(8) if v[i][axis] == s]
            o = [a for a in range(3) if a != axis]
            idx.sort(key=lambda i: math.atan2(v[i][o[1]], v[i][o[0]]))
            faces += [(idx[0], idx[1], idx[2]), (idx[0], idx[2], idx[3])]
    return v[np.array(faces)]


def tri_sphere(n):
    tris = []
    for i in range(n):
        for j in range(2 * n):
            def p(a, b):
                th, ph = math.pi * a / n, math.pi * b / n
                return [0.5 * math.sin(th) * math.cos(ph), 0.5 * math.cos(th), 0.5 * math.sin(th) * math.sin(ph)]
            a, b, c, d = p(i, j), p(i + 1, j), p(i + 1, j + 1), p(i, j + 1)
            tris += [(a, b, c), (a, c, d)]
    return np.array(tris)


def tri_cylinder(n):
    """Along X (Roblox cylinders), radius 0.5, length 1."""
    tris = []
    for i in range(n):
        a0, a1 = 2 * math.pi * i / n, 2 * math.pi * (i + 1) / n
        p = lambda x, a: [x, 0.5 * math.cos(a), 0.5 * math.sin(a)]
        tris += [(p(-0.5, a0), p(0.5, a0), p(0.5, a1)), (p(-0.5, a0), p(0.5, a1), p(-0.5, a1))]
        tris += [([0.5, 0, 0], p(0.5, a0), p(0.5, a1)), ([-0.5, 0, 0], p(-0.5, a1), p(-0.5, a0))]
    return np.array(tris)


def tri_wedge():
    # full height at the back (+Z), slope down to the bottom front edge (-Z)
    v = {
        "bl": [-0.5, -0.5, -0.5], "br": [0.5, -0.5, -0.5],
        "BL": [-0.5, -0.5, 0.5], "BR": [0.5, -0.5, 0.5],
        "TL": [-0.5, 0.5, 0.5], "TR": [0.5, 0.5, 0.5],
    }
    f = [("bl", "br", "BR"), ("bl", "BR", "BL"), ("BL", "BR", "TR"), ("BL", "TR", "TL"),
         ("bl", "TL", "TR"), ("bl", "TR", "br"), ("bl", "BL", "TL"), ("br", "TR", "BR")]
    return np.array([[v[a], v[b], v[c]] for a, b, c in f])


def tri_cornerwedge():
    v = {"a": [-0.5, -0.5, -0.5], "b": [0.5, -0.5, -0.5], "c": [0.5, -0.5, 0.5], "d": [-0.5, -0.5, 0.5], "t": [0.5, 0.5, -0.5]}
    f = [("a", "b", "c"), ("a", "c", "d"), ("a", "t", "b"), ("b", "t", "c"), ("c", "t", "d"), ("d", "t", "a")]
    return np.array([[v[a], v[b], v[c]] for a, b, c in f])


MESH = {"Block": tri_box(), "Wedge": tri_wedge(), "CornerWedge": tri_cornerwedge()}
SPHERES = {n: tri_sphere(n) for n in (5, 8, 12)}
CYLS = {n: tri_cylinder(n) for n in (8, 12, 18)}


def part_tris(p, dist):
    size = np.array(p["size"], dtype=float)
    shape = p["shape"]
    mesh = p.get("mesh")
    lod = 0 if dist > 400 else (1 if dist > 120 else 2)
    if mesh and mesh["type"] == "Sphere":
        t = SPHERES[(5, 8, 12)[lod]] * (size * np.array(mesh["scale"]))
        return t + np.array(mesh["offset"])
    if shape == "Ball":
        d = size.min()
        return SPHERES[(5, 8, 12)[lod]] * d
    if shape == "Cylinder":
        r = min(size[1], size[2])
        return CYLS[(8, 12, 18)[lod]] * np.array([size[0], r, r])
    scale = size
    if mesh and mesh["type"] in ("Brick", "FileMesh"):
        scale = size * np.array(mesh["scale"])
    return MESH.get(shape, MESH["Block"]) * scale


# ---------------------------------------------------------------- rasterizer

class Camera:
    def __init__(self, pos, look, fov, w, h):
        self.pos = np.array(pos, float)
        f = np.array(look, float) - self.pos
        self.f = f / np.linalg.norm(f)
        r = np.cross(self.f, [0, 1, 0])
        self.r = r / np.linalg.norm(r)
        self.u = np.cross(self.r, self.f)
        self.w, self.h = w, h
        self.tan = math.tan(math.radians(fov) / 2)

    def project(self, pts):
        d = pts - self.pos
        z = d @ self.f
        x = d @ self.r
        y = d @ self.u
        zs = np.maximum(z, 1e-3)
        sx = self.w / 2 + x / zs / self.tan * self.h / 2
        sy = self.h / 2 - y / zs / self.tan * self.h / 2
        return sx, sy, z


def render(world, cam, sky_top, sky_bottom, sun_dir, haze):
    W, H = cam.w, cam.h
    # sky
    t = np.linspace(0, 1, H)[:, None, None]
    img = (np.array(sky_top) * (1 - t) + np.array(sky_bottom) * t) * np.ones((H, W, 3))
    depth = np.full((H, W), np.inf)
    sun = np.array(sun_dir, float)
    sun /= np.linalg.norm(sun)
    fog_col = np.array(sky_bottom)
    for p in world["parts"]:
        c = p["cf"]
        pos = np.array(c[:3])
        R = np.array(c[3:]).reshape(3, 3)
        dist = np.linalg.norm(pos - cam.pos)
        # cull parts behind the camera
        ext = np.linalg.norm(p["size"]) / 2
        if (pos - cam.pos) @ cam.f < -ext:
            continue
        tris = part_tris(p, dist) @ R.T + pos
        col = np.array(p["color"]) * 255
        neon = p["mat"] == "Neon"
        alpha = 1 - p["t"]
        v0, v1, v2 = tris[:, 0], tris[:, 1], tris[:, 2]
        n = np.cross(v1 - v0, v2 - v0)
        nl = np.linalg.norm(n, axis=1)
        ok = nl > 1e-9
        v0, v1, v2, n, nl = v0[ok], v1[ok], v2[ok], n[ok], nl[ok]
        n = n / nl[:, None]
        cen = (v0 + v1 + v2) / 3
        flip = np.einsum("ij,ij->i", n, cen - cam.pos) > 0
        n[flip] *= -1
        shade = 0.58 + 0.42 * np.clip(n @ sun, 0, 1)
        if neon:
            shade = np.full(len(n), 1.15)
        for k in range(len(v0)):
            tri = np.array([v0[k], v1[k], v2[k]])
            depths = (tri - cam.pos) @ cam.f
            if np.all(depths <= NEAR):
                continue
            pieces = [tri] if np.all(depths > NEAR) else clip_near(tri, depths)
            for piece in pieces:
                draw_tri(piece, cam, img, depth, col * shade[k], alpha, fog_col, haze)
    return Image.fromarray(np.clip(img, 0, 255).astype("uint8"))


NEAR = 0.5


def clip_near(tri, depths):
    """Cuts a triangle at the near plane; returns 0-2 triangles in front of it."""
    out = []
    n = 3
    for i in range(n):
        a, b = tri[i], tri[(i + 1) % n]
        da, db = depths[i], depths[(i + 1) % n]
        if da > NEAR:
            out.append(a)
        if (da > NEAR) != (db > NEAR):
            t = (NEAR - da) / (db - da)
            out.append(a + (b - a) * t)
    if len(out) < 3:
        return []
    return [np.array([out[0], out[i], out[i + 1]]) for i in range(1, len(out) - 1)]


def draw_tri(tri, cam, img, depth, colour_in, alpha, fog_col, haze):
    H, W = depth.shape
    xs, ys, zs = cam.project(tri)
    x0, x1 = int(max(0, math.floor(xs.min()))), int(min(W - 1, math.ceil(xs.max())))
    y0, y1 = int(max(0, math.floor(ys.min()))), int(min(H - 1, math.ceil(ys.max())))
    if x1 < x0 or y1 < y0:
        return
    d = (ys[1] - ys[2]) * (xs[0] - xs[2]) + (xs[2] - xs[1]) * (ys[0] - ys[2])
    if abs(d) < 1e-9:
        return
    gx, gy = np.meshgrid(np.arange(x0, x1 + 1) + 0.5, np.arange(y0, y1 + 1) + 0.5)
    a = ((ys[1] - ys[2]) * (gx - xs[2]) + (xs[2] - xs[1]) * (gy - ys[2])) / d
    b = ((ys[2] - ys[0]) * (gx - xs[2]) + (xs[0] - xs[2]) * (gy - ys[2])) / d
    cc = 1 - a - b
    inside = (a >= -1e-6) & (b >= -1e-6) & (cc >= -1e-6)
    if not inside.any():
        return
    # perspective-correct depth
    zpix = 1 / np.maximum(a / zs[0] + b / zs[1] + cc / zs[2], 1e-9)
    sub = depth[y0:y1 + 1, x0:x1 + 1]
    win = inside & (zpix < sub)
    if not win.any():
        return
    # per-pixel fog (big parts like the field span hundreds of studs)
    fog = (1 - np.exp(-np.maximum(0.0, zpix[win] - 60) * haze))[:, None]
    colour = np.clip(colour_in, 0, 255)[None, :] * (1 - fog) + np.asarray(fog_col)[None, :] * fog
    region = img[y0:y1 + 1, x0:x1 + 1]
    if alpha >= 0.99:
        region[win] = colour
        sub[win] = zpix[win]
    else:
        region[win] = region[win] * (1 - alpha) + colour * alpha


def views(world_name, origin_x, length):
    o = np.array([origin_x, 0, 0])
    return {
        "batter": (o + [22, 9, -36], o + [0, 4, 140], 70),
        "far": (o + [0, 25, length * 0.55], o + [0, 30, length + 100], 65),
        "overview": (o + [-260, 190, -170], o + [0, 0, 260], 55),
        "side": (o + [230, 45, 60], o + [0, 5, 130], 60),
        "machine": (o + [12, 6, -4], o + [0, 3, 16], 50),  # close-up of the middle plates' dispensers
        "hero": (o + [-34, 16, -44], o + [14, 4, 160], 62),  # promo shot: over the plates, down the field
    }


def main():
    args = sys.argv[1:]
    size = (1280, 720)
    only = None
    if "--size" in args:
        i = args.index("--size")
        size = tuple(int(v) for v in args[i + 1].split("x"))
        del args[i:i + 2]
    only_views = None
    if "--views" in args:
        i = args.index("--views")
        only_views = args[i + 1].split(",")
        del args[i:i + 2]
    if "--world" in args:
        i = args.index("--world")
        only = args[i + 1]
        del args[i:i + 2]
    src, out = args[0], args[1]
    os.makedirs(out, exist_ok=True)
    for line in open(src):
        if not line.startswith("{"):
            continue
        world = json.loads(line)
        if only and only not in world["world"]:
            continue
        wid = int(world["world"].split("_")[0])
        origin_x = (wid - 1) * 900
        env = world["env"]
        atmo = env.get("atmosphere") or {}
        sky_top = world.get("sky_top") or [95, 155, 225]
        sky_bottom = [c * 255 for c in atmo.get("color", [0.78, 0.84, 0.9])]
        haze = 0.0011 * (atmo.get("density", 0.3) / 0.3)
        wall_z = world.get("wallZ", 600)
        for name, (pos, look, fov) in views(world["world"], origin_x, wall_z).items():
            if only_views and name not in only_views:
                continue
            cam = Camera(pos, look, fov, *size)
            img = render(world, cam, sky_top, sky_bottom, [-0.45, 0.85, -0.35], haze)
            path = os.path.join(out, f"{world['world']}-{name}.png")
            img.save(path)
            print(path)


if __name__ == "__main__":
    main()
