"""Front + side view sheets of every pet (from dump.jsonl), one row per pet."""
import json, math, sys, os
import numpy as np
from PIL import Image, ImageDraw, ImageFont
os.chdir(os.path.dirname(os.path.abspath(__file__)))
import importlib.util
spec = importlib.util.spec_from_file_location("r", "render.py")
src = open("render.py").read().split("pets = [json.loads")[0]  # reuse the shape + rasterizer code only
exec(src)

def render_view(pet, size, camdir, light_dir):
    tris = []; allpts = []
    for p in pet["parts"]:
        c = p["cf"]; pos = np.array(c[:3]); R = np.array(c[3:]).reshape(3, 3); col = np.array(p["color"])
        for t in part_tris(p):
            w = [R @ v + pos for v in t]; tris.append((w, col, p["t"])); allpts += w
    pts = np.array(allpts); lo, hi = pts.min(0), pts.max(0); center = (lo + hi) / 2
    dist = np.linalg.norm(hi - lo) * 3.2
    cam = center + np.array(camdir) / np.linalg.norm(camdir) * dist
    f = center - cam; f /= np.linalg.norm(f); r = np.cross(f, [0, 1, 0]); r /= np.linalg.norm(r); u = np.cross(r, f)
    light = -np.array(light_dir, float); light /= np.linalg.norm(light)
    tanh = math.tan(math.radians(17) / 2)
    img = Image.new("RGB", (size, size), (44, 48, 64)); draw = ImageDraw.Draw(img, "RGBA")
    # ground line
    gy = None
    items = []
    for w, col, t in tris:
        n = np.cross(w[1] - w[0], w[2] - w[0]); nn = np.linalg.norm(n)
        if nn < 1e-9: continue
        n /= nn; cen = sum(w) / 3
        if n @ (cen - cam) > 0: n = -n
        shade = 0.45 + 0.55 * max(0, n @ light)
        proj = []
        for v in w:
            d = v - cam; z = d @ f
            proj.append((size / 2 + (d @ r) / z / tanh * size / 2, size / 2 - (d @ u) / z / tanh * size / 2))
        items.append(((cen - cam) @ f, proj, tuple(int(min(255, c * 255 * shade)) for c in col) + (int(255 * (1 - t)),)))
    for _, proj, color in sorted(items, key=lambda x: -x[0]):
        draw.polygon(proj, fill=color)
    return img

pets = [json.loads(l) for l in open("dump.jsonl")]
order = {"w1": 1, "w2": 2, "w3": 3}
rarity = ["Common", "Uncommon", "Rare", "Epic", "Legendary", "Mythical", "Secret"]
pets.sort(key=lambda d: (d["id"][:2], rarity.index(d["rarity"])))
out = os.path.expanduser("~/Pictures/pet_previews"); os.makedirs(out, exist_ok=True)
try:
    font = ImageFont.truetype("DejaVuSans-Bold.ttf", 22); small = ImageFont.truetype("DejaVuSans.ttf", 16)
except OSError:
    font = small = ImageFont.load_default()
worlds = {1: "Backyard", 2: "Sandlot", 3: "Stadium"}
V = 380; LABEL = 230
files = []
for w in (1, 2, 3):
    group = [p for p in pets if p["id"].startswith(f"w{w}_")]
    sheet = Image.new("RGB", (LABEL + 2 * V, 50 + len(group) * V), (30, 32, 44))
    d = ImageDraw.Draw(sheet)
    d.text((12, 12), f"World {w}: {worlds[w]}", fill=(255, 220, 80), font=font)
    d.text((LABEL + V // 2 - 30, 16), "FRONT", fill=(200, 200, 210), font=small)
    d.text((LABEL + V + V // 2 - 25, 16), "SIDE", fill=(200, 200, 210), font=small)
    for i, pet in enumerate(group):
        y = 50 + i * V
        num = f"{w}.{i + 1}"
        d.text((12, y + V // 2 - 40), num, fill=(255, 220, 80), font=font)
        d.text((12, y + V // 2 - 8), pet["name"], fill=(255, 255, 255), font=font)
        d.text((12, y + V // 2 + 22), pet["rarity"], fill=(180, 180, 190), font=small)
        sheet.paste(render_view(pet, V - 8, (0, 0.12, -1), (-0.4, -1, 0.6)), (LABEL + 4, y + 4))
        sheet.paste(render_view(pet, V - 8, (1, 0.1, 0), (-1, -1, 0.3)), (LABEL + V + 4, y + 4))
    name = os.path.join(out, f"pets_world{w}_{worlds[w].lower()}.png"); sheet.save(name); files.append(name)
print("\n".join(files))
