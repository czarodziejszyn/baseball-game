"""Draws a UI dump from scene.luau the way Roblox lays it out (close, not pixel-perfect).

    python3 render.py dump.json out.png [--ratio 2]

Supported: ScreenGui (DisplayOrder, IgnoreGuiInset), Frame, TextLabel, TextButton, ScrollingFrame,
ViewportFrame (drawn as a labelled placeholder), ImageLabel (placeholder); UICorner, UIStroke, UIGradient,
UIPadding, UIListLayout, UIGridLayout, UIScale, UISizeConstraint, UIAspectRatioConstraint,
UITextSizeConstraint. Text: TextScaled (+wrap), TextSize, alignment, RichText <font color>, strokes,
emoji, Rotation (of the object itself, like Roblox). Not supported: images, AutomaticSize (except
ScrollingFrame canvas).
Also marks the Roblox top bar, and on touch screens the thumbstick and jump button areas.
"""

import json
import math
import re
import sys
from functools import lru_cache

from fontTools.ttLib import TTFont
from PIL import Image, ImageDraw, ImageFont

FONT_DIR = "/usr/local/share/google-fonts/"
FREDOKA = FONT_DIR + "Fredoka[wdth,wght].ttf"
MONTSERRAT = FONT_DIR + "Montserrat[wght].ttf"
# The colour emoji font on this machine maps codepoints to the wrong glyphs, so emoji are drawn
# with the single-colour Noto Emoji (Roblox shows them in colour).
EMOJI = None
SYMBOLS = FONT_DIR + "NotoEmoji[wght].ttf"
SYMBOLS2 = FONT_DIR + "NotoSansSymbols2-Regular.ttf"  # check marks, stars, arrows

TOP_INSET = 58  # Roblox top bar (GuiService:GetGuiInset)
MODIFIERS = {"UICorner", "UIStroke", "UIGradient", "UIPadding", "UIListLayout", "UIGridLayout", "UIScale",
             "UISizeConstraint", "UIAspectRatioConstraint", "UITextSizeConstraint", "UIFlexItem"}
GUI = {"Frame", "TextLabel", "TextButton", "ScrollingFrame", "ViewportFrame", "ImageLabel", "ImageButton",
       "CanvasGroup", "TextBox"}
TEXT = {"TextLabel", "TextButton", "TextBox"}

K = 1.0  # pixel ratio (drawing scale)


# ---------------------------------------------------------------- values

def val(p, key, default=None):
    v = p.get(key)
    if v is None:
        return default
    if isinstance(v, dict):
        t, x = v["_t"], v["v"]
        if t == "Color3":
            return tuple(int(round(c * 255)) for c in x)
        if t in ("UDim2", "UDim", "Vector2", "ColorSequence", "NumberSequence"):
            return x
        if t == "Enum":
            return x
    return v


class Node:
    def __init__(self, d):
        self.cls = d["class"]
        self.p = d["props"]
        self.attrs = d.get("attrs") or {}
        self.order = d["order"]
        kids = [Node(c) for c in d["children"]]
        self.mods = {}
        self.kids = []
        for k in kids:
            if k.cls in MODIFIERS:
                self.mods.setdefault(k.cls, k)
            else:
                self.kids.append(k)
        self.rect = None

    def get(self, key, default=None):
        return val(self.p, key, default)

    def mod(self, cls):
        return self.mods.get(cls)


# ---------------------------------------------------------------- fonts & text

@lru_cache(maxsize=None)
def cmap(path):
    return TTFont(path).getBestCmap()


@lru_cache(maxsize=None)
def font(path, size, weight=600):
    size = max(1, int(round(size)))
    if path == EMOJI:
        return ImageFont.truetype(EMOJI, 109)
    f = ImageFont.truetype(path, size)
    try:
        axes = f.get_variation_axes()
        values = []
        for a in axes:
            name = a.get("name", b"")
            name = name.decode() if isinstance(name, bytes) else str(name)
            if "eight" in name or name == "wght":
                values.append(weight)
            else:
                values.append(a.get("default", 100))
        f.set_variation_by_axes(values)
    except Exception:
        pass
    return f


def font_for_enum(name):
    if name in ("FredokaOne", None):
        return FREDOKA, 600
    if name in ("GothamBold", "GothamBlack", "SourceSansBold", "ArialBold"):
        return MONTSERRAT, 700
    return MONTSERRAT, 500


def char_font(ch, main):
    cp = ord(ch)
    if cp in cmap(main):
        return main
    if cp in cmap(SYMBOLS):
        return SYMBOLS
    if cp in cmap(SYMBOLS2):
        return SYMBOLS2
    return main


def runs_of(text, main):
    """Split into runs that use the same font."""
    out = []
    for ch in text:
        if ch in "️‍":
            continue
        f = char_font(ch, main)
        if out and out[-1][0] == f:
            out[-1][1] += ch
        else:
            out.append([f, ch])
    return out


def text_width(text, size, main, weight):
    w = 0.0
    for f, s in runs_of(text, main):
        if f == EMOJI:
            w += size * 1.15 * len(s)
        else:
            w += font(f, size, weight).getlength(s)
    return w


def parse_rich(text, default_color, rich):
    """-> list of (char, color)."""
    if not rich:
        return [(c, default_color) for c in text]
    out = []
    stack = [default_color]
    pos = 0
    for m in re.finditer(r"<[^>]+>", text):
        for c in text[pos:m.start()]:
            out.append((c, stack[-1]))
        tag = m.group(0)
        cm = re.match(r'<font\s+color\s*=\s*["\']#?([0-9A-Fa-f]{6})["\']', tag)
        if cm:
            h = cm.group(1)
            stack.append(tuple(int(h[i:i + 2], 16) for i in (0, 2, 4)))
        elif tag.startswith("</font"):
            if len(stack) > 1:
                stack.pop()
        pos = m.end()
    for c in text[pos:]:
        out.append((c, stack[-1]))
    return out


def wrap(chars, size, main, weight, width, do_wrap):
    """chars: [(ch, color)] -> lines of [(ch, color)]."""
    lines = []
    for para in split_on(chars, "\n"):
        if not do_wrap:
            lines.append(para)
            continue
        words = split_words(para)
        line = []
        for word in words:
            trial = line + word
            if line and text_width("".join(c for c, _ in trial).rstrip(), size, main, weight) > width:
                lines.append(strip_line(line))
                line = [c for c in word if c[0] != " "] if word and word[0][0] == " " else list(word)
            else:
                line = trial
        lines.append(strip_line(line))
    return lines


def split_on(chars, sep):
    out, cur = [], []
    for c in chars:
        if c[0] == sep:
            out.append(cur)
            cur = []
        else:
            cur.append(c)
    out.append(cur)
    return out


def split_words(chars):
    words, cur = [], []
    for c in chars:
        if c[0] == " " and cur and cur[-1][0] != " ":
            words.append(cur)
            cur = [c]
        else:
            cur.append(c)
    if cur:
        words.append(cur)
    return words


def strip_line(line):
    while line and line[-1][0] == " ":
        line = line[:-1]
    while line and line[0][0] == " ":
        line = line[1:]
    return line


def fit_text_size(chars, box_w, box_h, main, weight, maxsize, minsize=1):
    lo, hi, best = minsize, maxsize, minsize
    while lo <= hi:
        mid = (lo + hi) // 2
        lines = wrap(chars, mid, main, weight, box_w, True)
        too_wide = any(text_width("".join(c for c, _ in l), mid, main, weight) > box_w + 0.5 for l in lines)
        if not too_wide and len(lines) * mid * 1.0 <= box_h + 0.5:
            best = mid
            lo = mid + 1
        else:
            hi = mid - 1
    return best


# ---------------------------------------------------------------- layout

def udim2(u, pw, ph, s):
    if not u:
        return 0.0, 0.0
    return u[0] * pw + u[1] * s, u[2] * ph + u[3] * s


def own_size(n, pw, ph, s):
    w, h = udim2(n.get("Size"), pw, ph, s)
    sc = n.mod("UISizeConstraint")
    if sc:
        mn = sc.get("MinSize", [0, 0])
        mx = sc.get("MaxSize", [math.inf, math.inf])
        w = min(max(w, mn[0] * s), mx[0] * s)
        h = min(max(h, mn[1] * s), mx[1] * s)
    ar = n.mod("UIAspectRatioConstraint")
    if ar:
        ratio = ar.get("AspectRatio", 1)
        if w / max(h, 1e-6) > ratio:
            w = h * ratio
        else:
            h = w / ratio
    us = n.mod("UIScale")
    if us:
        f = us.get("Scale", 1)
        w, h = w * f, h * f
    return max(w, 0), max(h, 0)


def child_scale(n, s):
    us = n.mod("UIScale")
    return s * (us.get("Scale", 1) if us else 1)


def padding(n, w, h, s):
    pad = n.mod("UIPadding")
    if not pad:
        return 0, 0, 0, 0
    def u(key, dim):
        x = pad.get(key, [0, 0])
        return x[0] * dim + x[1] * s
    return u("PaddingLeft", w), u("PaddingTop", h), u("PaddingRight", w), u("PaddingBottom", h)


def visible_gui(kids):
    return [k for k in kids if k.cls in GUI and k.get("Visible", True) is not False]


def layout(n, x, y, w, h, s):
    """n has its own rect (x, y, w, h) and scale s for its children; lay out its children."""
    n.rect = (x, y, w, h)
    cs = child_scale(n, s)
    pl, pt, pr, pb = padding(n, w, h, cs)
    cx, cy, cw, ch = x + pl, y + pt, max(0, w - pl - pr), max(0, h - pt - pb)
    if n.cls == "ScrollingFrame":
        bar = (n.get("ScrollBarThickness", 12) or 0) * cs
        cw = max(0, cw - bar)
        canvas = n.get("CanvasSize")
        if canvas and n.get("AutomaticCanvasSize") not in ("Y", "XY"):
            _, chh = udim2(canvas, cw, ch, cs)
            ch = max(ch, chh)
    kids = visible_gui(n.kids)
    lst, grid = n.mod("UIListLayout"), n.mod("UIGridLayout")
    if grid:
        layout_grid(n, grid, kids, cx, cy, cw, ch, cs)
    elif lst:
        layout_list(n, lst, kids, cx, cy, cw, ch, cs)
    else:
        for k in kids:
            kw, kh = own_size(k, cw, ch, cs)
            px, py = udim2(k.get("Position"), cw, ch, cs)
            ap = k.get("AnchorPoint", [0, 0])
            layout(k, cx + px - ap[0] * kw, cy + py - ap[1] * kh, kw, kh, cs)
    # non-visible children still get a rect (unused)
    n.content = (cx, cy, cw, ch)


def sort_layout(kids):
    return sorted(kids, key=lambda k: (k.get("LayoutOrder", 0) or 0, k.order))


def layout_list(n, lst, kids, cx, cy, cw, ch, s):
    horiz = lst.get("FillDirection") == "Horizontal"
    padv = lst.get("Padding", [0, 0])
    pad = padv[0] * (cw if horiz else ch) + padv[1] * s
    kids = sort_layout(kids)
    sizes = [own_size(k, cw, ch, s) for k in kids]
    total = sum(sz[0] if horiz else sz[1] for sz in sizes) + pad * max(0, len(kids) - 1)
    ha = lst.get("HorizontalAlignment", "Left")
    va = lst.get("VerticalAlignment", "Top")
    if horiz:
        start = cx + {"Left": 0, "Center": (cw - total) / 2, "Right": cw - total}.get(ha, 0)
        pos = start
        for k, (kw, kh) in zip(kids, sizes):
            ky = cy + {"Top": 0, "Center": (ch - kh) / 2, "Bottom": ch - kh}.get(va, 0)
            layout(k, pos, ky, kw, kh, s)
            pos += kw + pad
    else:
        start = cy + {"Top": 0, "Center": (ch - total) / 2, "Bottom": ch - total}.get(va, 0)
        pos = start
        for k, (kw, kh) in zip(kids, sizes):
            kx = cx + {"Left": 0, "Center": (cw - kw) / 2, "Right": cw - kw}.get(ha, 0)
            layout(k, kx, pos, kw, kh, s)
            pos += kh + pad
    n.extent = total


def layout_grid(n, grid, kids, cx, cy, cw, ch, s):
    cell_w, cell_h = udim2(grid.get("CellSize", [0, 100, 0, 100]), cw, ch, s)
    pad_w, pad_h = udim2(grid.get("CellPadding", [0, 5, 0, 5]), cw, ch, s)
    per_row = max(1, int((cw + pad_w) // max(cell_w + pad_w, 1)))
    maxc = grid.get("FillDirectionMaxCells", 0) or 0
    if maxc:
        per_row = min(per_row, maxc)
    kids = sort_layout(kids)
    row_w = per_row * cell_w + (per_row - 1) * pad_w
    ha = grid.get("HorizontalAlignment", "Left")
    x0 = cx + {"Left": 0, "Center": (cw - row_w) / 2, "Right": cw - row_w}.get(ha, 0)
    for i, k in enumerate(kids):
        r, c = divmod(i, per_row)
        layout(k, x0 + c * (cell_w + pad_w), cy + r * (cell_h + pad_h), cell_w, cell_h, s)
    rows = math.ceil(len(kids) / per_row) if kids else 0
    n.extent = rows * cell_h + max(0, rows - 1) * pad_h


# ---------------------------------------------------------------- drawing

def gradient_image(w, h, grad, base=(255, 255, 255)):
    """RGBA multiplier image for a UIGradient (color * transparency)."""
    w, h = max(1, int(w)), max(1, int(h))
    cseq = grad.get("Color") or [[0, 1, 1, 1], [1, 1, 1, 1]]
    tseq = grad.get("Transparency") or [[0, 0], [1, 0]]
    rot = (grad.get("Rotation", 0) or 0) % 360
    off = grad.get("Offset", [0, 0])
    ang = math.radians(rot)
    dx, dy = math.cos(ang), math.sin(ang)
    import numpy as np
    ys, xs = np.mgrid[0:h, 0:w]
    u = ((xs + 0.5) / w - 0.5 - off[0]) * dx + ((ys + 0.5) / h - 0.5 - off[1]) * dy
    span = abs(dx) * 0.5 + abs(dy) * 0.5
    t = np.clip((u / max(span * 2, 1e-6)) + 0.5, 0, 1)
    ct = [k[0] for k in cseq]
    img = np.zeros((h, w, 4))
    for ci in range(3):
        img[..., ci] = np.interp(t, ct, [k[1 + ci] for k in cseq]) * base[ci]
    img[..., 3] = 255 * (1 - np.interp(t, [k[0] for k in tseq], [k[1] for k in tseq]))
    return Image.fromarray(img.astype("uint8"), "RGBA")


def rounded_mask(w, h, r):
    m = Image.new("L", (max(1, int(w)), max(1, int(h))), 0)
    ImageDraw.Draw(m).rounded_rectangle([0, 0, max(1, int(w)) - 1, max(1, int(h)) - 1], radius=max(0, int(r)), fill=255)
    return m


class Canvas:
    def __init__(self, w, h, bg):
        self.img = bg.convert("RGBA")

    def paste(self, layer, x, y, clip):
        """Composite an RGBA layer at (x, y), cropped to clip (x0, y0, x1, y1)."""
        x, y = int(round(x)), int(round(y))
        lw, lh = layer.size
        x0, y0 = max(x, int(clip[0])), max(y, int(clip[1]))
        x1, y1 = min(x + lw, int(clip[2])), min(y + lh, int(clip[3]))
        if x1 <= x0 or y1 <= y0:
            return
        part = layer.crop((x0 - x, y0 - y, x1 - x, y1 - y))
        self.img.alpha_composite(part, (x0, y0))


def corner_radius(n, w, h, s):
    c = n.mod("UICorner")
    if not c:
        return 0
    r = c.get("CornerRadius", [0, 8])
    return min(r[0] * min(w, h) + r[1] * s, min(w, h) / 2)


def draw_node(cv, n, s, clip):
    if n.get("Visible", True) is False or n.rect is None:
        return
    x, y, w, h = n.rect
    cs = child_scale(n, s)
    X, Y, W, H = x * K, y * K, w * K, h * K
    if W < 1 or H < 1:
        pass
    else:
        draw_self(cv, n, X, Y, W, H, cs, clip)
    child_clip = clip
    if n.cls == "ScrollingFrame" or n.get("ClipsDescendants") is True:
        child_clip = (max(clip[0], X), max(clip[1], Y), min(clip[2], X + W), min(clip[3], Y + H))
    for k in sorted(visible_gui(n.kids), key=lambda k: (k.get("ZIndex", 1) or 1, k.order)):
        draw_node(cv, k, cs, child_clip)
    if n.cls == "ScrollingFrame" and getattr(n, "extent", 0) > h + 1:
        # scrollbar hint
        bar = (n.get("ScrollBarThickness", 12) or 0) * cs * K
        if bar > 0:
            frac = H / (getattr(n, "extent", H / K) * K)
            layer = Image.new("RGBA", (max(1, int(bar)), max(1, int(H * frac))), (0, 0, 0, 0))
            ImageDraw.Draw(layer).rounded_rectangle([0, 0, layer.size[0] - 1, layer.size[1] - 1], radius=int(bar / 2), fill=(40, 40, 40, 140))
            cv.paste(layer, X + W - bar, Y, clip)


def draw_self(cv, n, X, Y, W, H, s, clip):
    stroke = n.mod("UIStroke")
    is_text = n.cls in TEXT
    border_stroke = stroke and (stroke.get("ApplyStrokeMode") == "Border" or not is_text)
    st = (stroke.get("Thickness", 1) or 1) * s * K if stroke else 0
    pad = int(math.ceil(st)) + 2 if border_stroke else 2
    lw, lh = int(math.ceil(W)) + 2 * pad, int(math.ceil(H)) + 2 * pad
    layer = Image.new("RGBA", (max(1, lw), max(1, lh)), (0, 0, 0, 0))
    r = corner_radius(n, W / K, H / K, s) * K

    bt = n.get("BackgroundTransparency", 0)
    if bt is None:
        bt = 0
    # element body (background + text) is drawn on its own, so a UIGradient can tint both
    body = Image.new("RGBA", (max(1, int(math.ceil(W))), max(1, int(math.ceil(H)))), (0, 0, 0, 0))
    if bt < 1:
        col = n.get("BackgroundColor3", (163, 162, 165))
        fill = Image.new("RGBA", body.size, col + (int(255 * (1 - bt)),))
        body.paste(fill, (0, 0), rounded_mask(body.size[0], body.size[1], r))
    if n.cls == "ViewportFrame" or n.cls in ("ImageLabel", "ImageButton"):
        label = n.attrs.get("Preview") or ("image" if "Image" in n.cls else "")
        if label:
            d = ImageDraw.Draw(body)
            cxp, cyp = body.size[0] / 2, body.size[1] * 0.45
            rr = min(body.size) * 0.3
            d.ellipse([cxp - rr, cyp - rr, cxp + rr, cyp + rr], fill=(255, 255, 255, 90), outline=(60, 60, 60, 160), width=max(1, int(K)))
            fs = max(6, int(min(body.size) * 0.16))
            f = font(FREDOKA, fs)
            tw = f.getlength(label)
            d.text((cxp - tw / 2, cyp + rr + 1), label, font=f, fill=(50, 50, 50, 200))
    if is_text:
        draw_text(body, n, s, stroke)
    grad = n.mod("UIGradient")
    if grad and grad.get("Enabled", True) is not False:
        gimg = gradient_image(body.size[0], body.size[1], grad)
        from PIL import ImageChops
        body = ImageChops.multiply(body, gimg)
    layer.alpha_composite(body, (pad, pad))

    if border_stroke and stroke.get("Enabled", True) is not False:
        scol = stroke.get("Color", (0, 0, 0))
        stt = stroke.get("Transparency", 0) or 0
        ring = Image.new("RGBA", layer.size, (0, 0, 0, 0))
        d = ImageDraw.Draw(ring)
        half = st / 2
        d.rounded_rectangle([pad - half - 0.5, pad - half - 0.5, pad + W + half - 0.5, pad + H + half - 0.5],
                            radius=int(r + half), outline=scol + (int(255 * (1 - stt)),), width=max(1, int(round(st))))
        layer.alpha_composite(ring)
    rot = n.get("Rotation", 0) or 0
    if rot:
        # Roblox rotates clockwise around the centre; children are not rotated with it
        big = layer.rotate(-rot, resample=Image.BICUBIC, expand=True)
        cx, cy = X - pad + layer.size[0] / 2, Y - pad + layer.size[1] / 2
        cv.paste(big, cx - big.size[0] / 2, cy - big.size[1] / 2, clip)
        return
    cv.paste(layer, X - pad, Y - pad, clip)


def draw_text(body, n, s, stroke):
    text = n.get("Text", "") or ""
    if not text:
        return
    tt = n.get("TextTransparency", 0) or 0
    if tt >= 1:
        return
    main, weight = font_for_enum(n.get("Font", "FredokaOne"))
    color = n.get("TextColor3", (0, 0, 0))
    chars = parse_rich(text, color, n.get("RichText") is True)
    W, H = body.size
    bw, bh = W / K, H / K
    scaled = n.get("TextScaled") is True
    tsc = n.mod("UITextSizeConstraint")
    if scaled:
        maxsize = int((tsc.get("MaxTextSize", 100) if tsc else 100) * s)
        minsize = int((tsc.get("MinTextSize", 1) if tsc else 1) * s)
        size = fit_text_size(chars, bw, bh, main, weight, max(1, min(maxsize, 100)), max(1, minsize))
        do_wrap = True
    else:
        size = (n.get("TextSize", 14) or 14) * s
        do_wrap = n.get("TextWrapped") is True
    lines = wrap(chars, size, main, weight, bw, do_wrap)
    px = size * K
    line_h = px * 1.0
    total_h = line_h * len(lines)
    ya = n.get("TextYAlignment", "Center")
    y0 = {"Top": 0, "Center": (H - total_h) / 2, "Bottom": H - total_h}.get(ya, (H - total_h) / 2)
    xa = n.get("TextXAlignment", "Center")
    stroke_on = stroke and stroke.get("ApplyStrokeMode") != "Border" and stroke.get("Enabled", True) is not False
    sw = int(round((stroke.get("Thickness", 1) or 1) * s * K)) if stroke_on else 0
    scol = stroke.get("Color", (0, 0, 0)) if stroke_on else (0, 0, 0)
    if not stroke_on and (n.get("TextStrokeTransparency", 1) or 1) < 1:
        sw, scol = max(1, int(K)), n.get("TextStrokeColor3", (0, 0, 0))
    a = int(255 * (1 - tt))
    d = ImageDraw.Draw(body)
    for li, line in enumerate(lines):
        lw = text_width("".join(c for c, _ in line), size, main, weight) * K
        x = {"Left": 0, "Center": (W - lw) / 2, "Right": W - lw}.get(xa, (W - lw) / 2)
        y = y0 + li * line_h
        # draw runs of same font + colour
        runs = []
        for ch, col in line:
            f = char_font(ch, main)
            if ch in "️‍":
                continue
            if runs and runs[-1][0] == f and runs[-1][1] == col:
                runs[-1][2] += ch
            else:
                runs.append([f, col, ch])
        for f, col, seg in runs:
            if f == EMOJI:
                for ch in seg:
                    em = Image.new("RGBA", (140, 140), (0, 0, 0, 0))
                    ImageDraw.Draw(em).text((0, 0), ch, font=font(EMOJI, 109), embedded_color=True)
                    bbox = em.getbbox()
                    if bbox:
                        em = em.crop(bbox)
                        target = max(1, int(px * 0.95))
                        em = em.resize((target, max(1, int(target * em.size[1] / em.size[0]))), Image.LANCZOS)
                        body.alpha_composite(em, (int(x + px * 0.08), int(y + (line_h - em.size[1]) / 2)))
                    x += px * 1.15
                continue
            fo = font(f, px, weight)
            asc, desc = fo.getmetrics()
            ty = y + (line_h - (asc + desc)) / 2
            d.text((x, ty), seg, font=fo, fill=tuple(col) + (a,), stroke_width=sw, stroke_fill=tuple(scol) + (a,))
            x += fo.getlength(seg)


# ---------------------------------------------------------------- scene

def backdrop(w, h):
    import numpy as np
    img = np.zeros((h, w, 3))
    horizon = int(h * 0.48)
    t = np.linspace(0, 1, horizon)[:, None]
    img[:horizon] = (np.array([70, 140, 220]) * (1 - t) + np.array([170, 210, 245]) * t)[:, None, :]
    g = np.linspace(0, 1, h - horizon)[:, None]
    img[horizon:] = (np.array([95, 170, 80]) * (1 - g) + np.array([60, 130, 50]) * g)[:, None, :]
    # dirt infield
    yy, xx = np.mgrid[0:h, 0:w]
    infield = ((xx - w * 0.5) / (w * 0.45)) ** 2 + ((yy - h * 1.05) / (h * 0.45)) ** 2 < 1
    img[infield] = [185, 140, 95]
    return Image.fromarray(img.astype("uint8")).convert("RGBA")


def roblox_chrome(cv, W, H, touch):
    d = ImageDraw.Draw(cv.img)
    k = K
    # top-left Roblox buttons
    d.ellipse([12 * k, 10 * k, 56 * k, 54 * k], fill=(20, 20, 25, 230))
    d.rounded_rectangle([64 * k, 10 * k, 160 * k, 54 * k], radius=int(22 * k), fill=(20, 20, 25, 230))
    if touch:
        # thumbstick (dynamic area, bottom-left) and jump button (bottom-right)
        d.ellipse([40 * k, H - 170 * k, 160 * k, H - 50 * k], outline=(255, 255, 255, 150), width=int(3 * k))
        d.ellipse([80 * k, H - 130 * k, 120 * k, H - 90 * k], fill=(255, 255, 255, 120))
        jx, jy, jr = W - 95 * k, H - 90 * k, 35 * k
        d.ellipse([jx - jr, jy - jr, jx + jr, jy + jr], outline=(255, 255, 255, 170), width=int(3 * k), fill=(255, 255, 255, 50))


def main():
    global K
    args = sys.argv[1:]
    if "--ratio" in args:
        i = args.index("--ratio")
        K = float(args[i + 1])
        del args[i:i + 2]
    rects_out = None
    if "--rects" in args:
        i = args.index("--rects")
        rects_out = args[i + 1]
        del args[i:i + 2]
    data = json.load(open(args[0]))
    out = args[1]
    W, H, touch = data["width"], data["height"], data["touch"]
    cv = Canvas(W, H, backdrop(int(W * K), int(H * K)))
    root = Node(data["tree"])
    guis = [g for g in root.kids if g.cls == "ScreenGui" and g.get("Enabled", True) is not False]
    guis.sort(key=lambda g: (g.get("DisplayOrder", 0) or 0, g.order))
    for g in guis:
        top = 0 if g.get("IgnoreGuiInset") is True else TOP_INSET
        side = 44 if touch else 0
        g.rect = (side, top, W - 2 * side, H - top)
        layout(g, side, top, W - 2 * side, H - top, 1.0)
    full = (0, 0, W * K, H * K)
    for g in guis:
        for k in sorted(visible_gui(g.kids), key=lambda k: (k.get("ZIndex", 1) or 1, k.order)):
            draw_node(cv, k, 1.0, full)
    roblox_chrome(cv, W * K, H * K, touch)
    cv.img.convert("RGB").save(out)
    if rects_out:
        # every laid-out object's screen rect by name path (ScreenGui/Frame/...), first one wins, so
        # scene.luau can run a second pass with real AbsolutePosition / AbsoluteSize (tutorial pointers)
        rects = {}

        def walk(n, path):
            if n.rect is not None:
                rects.setdefault(path, [round(v, 2) for v in n.rect])
            for k in n.kids:
                walk(k, path + "/" + str(k.get("Name", k.cls)))

        for g in guis:
            walk(g, str(g.get("Name", "ScreenGui")))
        json.dump(rects, open(rects_out, "w"))


GUI.add("ScreenGui")  # so ScreenGuis are kept as children of PlayerGui

if __name__ == "__main__":
    main()
