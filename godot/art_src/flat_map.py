"""Плоские 2D-рисунки для карты: поселения (art/flat/settle) и горы (art/flat/peaks).
Вид спереди, ровные цвета, тёмный контур, без объёма и без земляной плашки.
Запуск: python3 art_src/flat_map.py (из папки godot)."""
import os, random
from PIL import Image, ImageDraw

K = 4  # рисуем вчетверо крупнее и уменьшаем: края гладкие
LINE = (40, 28, 18, 255)
OUT = os.path.join(os.path.dirname(__file__), "..", "art", "flat")

STYLES = {
    "west": {"wall": (222, 212, 192), "wall2": (196, 186, 166), "roof": (184, 67, 47), "roof2": (150, 50, 36),
             "tower_roof": "cone", "house_roof": "gable", "fence": "stone"},
    "south": {"wall": (234, 214, 168), "wall2": (210, 188, 140), "roof": (63, 127, 154), "roof2": (46, 98, 120),
              "tower_roof": "dome", "house_roof": "flat", "fence": "stone"},
    "wood": {"wall": (164, 112, 66), "wall2": (132, 88, 50), "roof": (98, 70, 44), "roof2": (74, 52, 32),
             "tower_roof": "cone", "house_roof": "gable", "fence": "wood"},
}


def poly(d, pts, fill, w=3):
    d.polygon([(x * K, y * K) for x, y in pts], fill=fill)
    d.line([(x * K, y * K) for x, y in pts + [pts[0]]], fill=LINE, width=w * K // 2, joint="curve")


def rect(d, x0, y0, x1, y1, fill, w=3):
    poly(d, [(x0, y0), (x1, y0), (x1, y1), (x0, y1)], fill, w)


def ellipse(d, x0, y0, x1, y1, fill, w=3):
    d.ellipse([x0 * K, y0 * K, x1 * K, y1 * K], fill=fill, outline=LINE, width=w * K // 2)


def window(d, cx, cy, s=1.0):
    rect(d, cx - 2.2 * s, cy - 3 * s, cx + 2.2 * s, cy + 3 * s, (255, 216, 122, 255), 2)


def door(d, cx, base, s=1.0):
    poly(d, [(cx - 3.2 * s, base), (cx - 3.2 * s, base - 6 * s), (cx, base - 8.5 * s), (cx + 3.2 * s, base - 6 * s), (cx + 3.2 * s, base)], (90, 58, 30, 255), 2)


def house(d, st, x, base, w, h, roof=None, rng=None):
    wall = st["wall"]
    roof_c = st["roof"] if rng is None or rng.random() < 0.7 else st["roof2"]
    kind = roof or st["house_roof"]
    rect(d, x - w / 2, base - h, x + w / 2, base, wall)
    if kind == "gable":
        poly(d, [(x - w / 2 - 3, base - h), (x, base - h - w * 0.55), (x + w / 2 + 3, base - h)], roof_c)
    elif kind == "flat":
        rect(d, x - w / 2 - 1.5, base - h - 3, x + w / 2 + 1.5, base - h, st["wall2"])
    elif kind == "dome":
        d.pieslice([(x - w / 2) * K, (base - h - w / 2) * K, (x + w / 2) * K, (base - h + w / 2) * K], 180, 360, fill=roof_c, outline=LINE, width=3 * K // 2)
    door(d, x, base, w / 14)
    if w > 14:
        window(d, x - w * 0.28, base - h * 0.6, w / 18)
        window(d, x + w * 0.28, base - h * 0.6, w / 18)


def tower(d, st, x, base, w, h, roof=None, flag=False):
    rect(d, x - w / 2, base - h, x + w / 2, base, st["wall"])
    kind = roof or st["tower_roof"]
    top = base - h
    if kind == "cone":
        poly(d, [(x - w / 2 - 2, top), (x, top - w * 1.1), (x + w / 2 + 2, top)], st["roof"])
        tip = top - w * 1.1
    elif kind == "dome":
        d.pieslice([(x - w / 2) * K, (top - w / 2) * K, (x + w / 2) * K, (top + w / 2) * K], 180, 360, fill=st["roof"], outline=LINE, width=3 * K // 2)
        tip = top - w / 2
    else:  # зубцы
        n = 3
        cw = w / (2 * n - 1)
        for i in range(n):
            rect(d, x - w / 2 + i * 2 * cw, top - 4, x - w / 2 + i * 2 * cw + cw, top, st["wall"], 2)
        tip = top - 4
    window(d, x, base - h * 0.55, w / 16)
    if flag:
        d.line([(x * K, tip * K), (x * K, (tip - 14) * K)], fill=LINE, width=2 * K)
        poly(d, [(x, tip - 14), (x + 11, tip - 11), (x, tip - 8)], (214, 40, 40, 255), 2)


def wall(d, st, x0, x1, base, h, gate=True):
    if st["fence"] == "wood":
        n = int((x1 - x0) / 6)
        for i in range(n):
            sx = x0 + i * (x1 - x0) / n
            ww = (x1 - x0) / n
            poly(d, [(sx, base), (sx, base - h), (sx + ww / 2, base - h - 5), (sx + ww, base - h), (sx + ww, base)], st["wall"] if i % 2 else st["wall2"], 2)
    else:
        rect(d, x0, base - h, x1, base, st["wall2"])
        n = int((x1 - x0) / 9)
        for i in range(n):
            cx = x0 + 2 + i * (x1 - x0 - 4) / n
            rect(d, cx, base - h - 4, cx + (x1 - x0) / n * 0.55, base - h, st["wall2"], 2)
    if gate:
        cx = (x0 + x1) / 2
        poly(d, [(cx - 6, base), (cx - 6, base - h * 0.6), (cx, base - h * 0.85), (cx + 6, base - h * 0.6), (cx + 6, base)], (70, 46, 24, 255), 2)


def tree(d, x, base, s=1.0):
    rect(d, x - 1.5 * s, base - 7 * s, x + 1.5 * s, base, (110, 74, 40, 255), 2)
    ellipse(d, x - 7 * s, base - 21 * s, x + 7 * s, base - 5 * s, (92, 140, 62, 255))


def boat(d, x, base):
    poly(d, [(x - 22, base - 8), (x + 22, base - 8), (x + 15, base), (x - 15, base)], (122, 80, 44, 255))
    d.line([(x * K, (base - 8) * K), (x * K, (base - 40) * K)], fill=LINE, width=2 * K)
    poly(d, [(x + 1, base - 38), (x + 18, base - 20), (x + 1, base - 13)], (240, 232, 210, 255), 2)


def water(d, x0, x1, base):
    poly(d, [(x0, base - 6), (x1, base - 6), (x1, base + 3), (x0, base + 3)], (74, 128, 170, 255), 2)


def canvas(w, h):
    im = Image.new("RGBA", (w * K, h * K), (0, 0, 0, 0))
    return im, ImageDraw.Draw(im)


def save(im, w, h, path):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    im.resize((w, h), Image.LANCZOS).save(path)


def village(st, rng):
    w, h = 144, 112
    im, d = canvas(w, h)
    base = h - 6
    tree(d, 22, base - 4, 1.2)
    house(d, st, 56, base - 8, 30, 22, rng=rng)
    house(d, st, 96, base, 34, 24, rng=rng)
    tree(d, 128, base, 1.0)
    return im, w, h


def town(st, rng):
    w, h = 180, 152
    im, d = canvas(w, h)
    base = h - 6
    tower(d, st, 92, base - 14, 16, 46, flag=False)
    house(d, st, 50, base - 10, 32, 24, rng=rng)
    house(d, st, 132, base - 10, 34, 26, rng=rng)
    house(d, st, 72, base, 30, 22, rng=rng)
    house(d, st, 114, base, 30, 22, rng=rng)
    tree(d, 18, base, 1.1)
    return im, w, h


def city(st, rng, kind="city"):
    big = kind == "capital"
    port = kind == "port"
    w, h = (300, 260) if big else ((300, 220) if port else (260, 220))
    im, d = canvas(w, h)
    base = h - 8
    cx = (w - (60 if port else 0)) / 2
    span = 190 if big else 160
    if kind == "fortress":
        span = 190
    x0, x1 = cx - span / 2, cx + span / 2
    # дома и башни за стеной
    if big:
        tower(d, st, cx, base - 48, 34, 92, flag=False)
        house(d, st, cx - 46, base - 40, 36, 34, rng=rng)
        house(d, st, cx + 46, base - 40, 36, 34, rng=rng)
    elif kind == "fortress":
        tower(d, st, cx, base - 44, 40, 80, roof="crenel", flag=False)
    else:
        tower(d, st, cx, base - 40, 22, 66, flag=False)
        house(d, st, cx - 42, base - 36, 34, 30, rng=rng)
        house(d, st, cx + 42, base - 36, 34, 30, rng=rng)
    wall(d, st, x0 + 10, x1 - 10, base, 34 if kind != "fortress" else 40)
    tw = 24 if kind != "fortress" else 28
    troof = "crenel" if kind == "fortress" else None
    tower(d, st, x0 + 8, base, tw, 58 if kind != "fortress" else 66, roof=troof)
    tower(d, st, x1 - 8, base, tw, 58 if kind != "fortress" else 66, roof=troof)
    if port:
        water(d, x1 + 6, w - 2, base)
        boat(d, x1 + 36, base - 2)
    return im, w, h


def peak(idx):
    w, h = 200, 150
    im, d = canvas(w, h)
    rng = random.Random(idx * 31 + 7)
    base = h - 6
    body = (150, 136, 116, 255)
    shade = (118, 105, 88, 255)
    snow = (246, 246, 240, 255)
    peaks = []
    n = 2 + idx % 2
    for i in range(n):
        px = 40 + i * (120 / max(1, n - 1)) + rng.uniform(-10, 10) if n > 1 else 100
        ph = rng.uniform(70, 120) if i != n // 2 else rng.uniform(110, 135)
        pw = rng.uniform(55, 80)
        peaks.append((px, ph, pw))
    peaks.sort(key=lambda p: p[1])
    for px, ph, pw in peaks:
        top = base - ph
        poly(d, [(px - pw, base), (px, top), (px + pw, base)], body)
        poly(d, [(px, top), (px + pw, base), (px + pw * 0.15, base)], shade, 2)
        sh = ph * 0.28
        poly(d, [(px - pw * sh / ph, top + sh), (px, top), (px + pw * sh / ph, top + sh),
                 (px + pw * sh / ph * 0.4, top + sh * 0.8), (px, top + sh * 1.05), (px - pw * sh / ph * 0.45, top + sh * 0.75)], snow, 2)
    return im, w, h


def main():
    for style, st in STYLES.items():
        rng = random.Random(hash(style) & 0xffff)
        for kind in ["village", "town", "city", "fortress", "port", "capital"]:
            if kind == "village":
                im, w, h = village(st, rng)
            elif kind == "town":
                im, w, h = town(st, rng)
            else:
                im, w, h = city(st, rng, kind)
            save(im, w, h, os.path.join(OUT, "settle", "%s_%s.png" % (kind, style)))
    for i in range(6):
        im, w, h = peak(i)
        save(im, w, h, os.path.join(OUT, "peaks", "peak_%d.png" % i))
    print("ok")


if __name__ == "__main__":
    main()
