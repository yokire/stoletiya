#!/usr/bin/env python3
"""Квадратные города «Столетий» сверху: стены толстыми линиями, круглые башни по углам и вдоль стен,
много домов по кварталам, площадь, у столицы — замок, у крепости — двойная стена, у порта — гавань.

Каждый вид рисуется тремя слоями, чтобы крыши красились в цвета страны прямо в игре:
  base  — земля, улицы, тени, стены, башни, нейтральные крыши (черепица, дерево, камень);
  roofa — серые крыши для главного цвета страны (умножается на цвет);
  roofb — серые крыши для второго цвета флага.
Атлас: столбцы — виды (KINDS), строки — варианты; клетка CELL пикселей.
Запуск: python3 ui_src/make_cities.py  → art/cities2/<семья>_<слой>.png
"""
import math
import os
import random
import cairocffi as cairo

CELL = 192
VARIANTS = 6
KINDS = ["capital", "city", "fortress", "town", "village", "port_s", "port_n", "port_e", "port_w"]
FAMILIES = ["stone", "south", "wood"]
OUT = os.path.join(os.path.dirname(__file__), "..", "art", "cities2")

PAL = {
    "stone": {"ground": (0.66, 0.60, 0.50), "street": (0.55, 0.50, 0.43), "wall": (0.74, 0.71, 0.64), "wall_d": (0.42, 0.39, 0.34),
              "neutral": [(0.62, 0.30, 0.20), (0.50, 0.46, 0.42), (0.45, 0.32, 0.22), (0.68, 0.40, 0.26)], "tree": (0.30, 0.42, 0.22)},
    "south": {"ground": (0.83, 0.74, 0.56), "street": (0.74, 0.65, 0.48), "wall": (0.88, 0.80, 0.62), "wall_d": (0.58, 0.49, 0.34),
              "neutral": [(0.93, 0.89, 0.80), (0.85, 0.78, 0.64), (0.78, 0.62, 0.44), (0.95, 0.93, 0.88)], "tree": (0.36, 0.50, 0.26)},
    "wood": {"ground": (0.58, 0.55, 0.38), "street": (0.50, 0.44, 0.30), "wall": (0.52, 0.38, 0.22), "wall_d": (0.30, 0.20, 0.11),
             "neutral": [(0.62, 0.52, 0.30), (0.50, 0.38, 0.22), (0.70, 0.60, 0.38), (0.45, 0.35, 0.24)], "tree": (0.26, 0.40, 0.20)},
}


class Layers:
    def __init__(self):
        self.s = {k: cairo.ImageSurface(cairo.FORMAT_ARGB32, CELL, CELL) for k in ("base", "roofa", "roofb")}
        self.c = {k: cairo.Context(v) for k, v in self.s.items()}
        for c in self.c.values():
            c.set_antialias(cairo.ANTIALIAS_GOOD)


def rect(c, x, y, w, h, col, a=1.0):
    c.rectangle(x, y, w, h)
    c.set_source_rgba(col[0], col[1], col[2], a)
    c.fill()


def shade(col, f):
    return tuple(max(0.0, min(1.0, v * f)) for v in col)


def shadow(L, x, y, w, h, off=1.8, a=0.2):
    c = L.c["base"]
    c.rectangle(x + off, y + off * 1.2, w, h)
    c.set_source_rgba(0.08, 0.06, 0.04, a)
    c.fill()


def roof(L, x, y, w, h, fam, layer, rng, col=None):
    """Крыша дома. layer: roofa/roofb — серая маска под цвет страны; base — нейтральный цвет col."""
    c = L.c[layer]
    v = rng.uniform(0.88, 1.0) if layer != "base" else 1.0
    g = (v, v, v) if layer != "base" else col
    shadow(L, x, y, w, h)
    if fam == "south":
        # плоская крыша: светлая плитка с бортиком
        rect(c, x, y, w, h, shade(g, 0.78))
        rect(c, x + 1, y + 1, w - 2, h - 2, shade(g, 1.0))
        if w > 6 and h > 6 and rng.random() < 0.35:
            rect(c, x + w * 0.3, y + h * 0.3, w * 0.4, h * 0.4, shade(g, 0.86))
        return
    # двускатная крыша: свет слева-сверху, конёк по длинной стороне
    if w >= h:
        rect(c, x, y, w, h / 2, shade(g, 1.0))
        rect(c, x, y + h / 2, w, h / 2, shade(g, 0.80))
        c.move_to(x, y + h / 2)
        c.line_to(x + w, y + h / 2)
    else:
        rect(c, x, y, w / 2, h, shade(g, 1.0))
        rect(c, x + w / 2, y, w / 2, h, shade(g, 0.80))
        c.move_to(x + w / 2, y)
        c.line_to(x + w / 2, y + h)
    c.set_source_rgba(*shade(g, 0.62), 1)
    c.set_line_width(0.9)
    c.stroke()
    c.rectangle(x, y, w, h)
    c.set_source_rgba(*shade(g, 0.6), 0.8)
    c.set_line_width(0.6)
    c.stroke()
    if fam == "wood" and layer == "base":
        # солома: штрихи
        c.set_line_width(0.4)
        c.set_source_rgba(*shade(g, 0.8), 0.7)
        for i in range(int(max(w, h) / 2.5)):
            if w >= h:
                c.move_to(x + i * 2.5, y)
                c.line_to(x + i * 2.5, y + h)
            else:
                c.move_to(x, y + i * 2.5)
                c.line_to(x + w, y + i * 2.5)
        c.stroke()


def dome(L, cx, cy, r, layer):
    c = L.c[layer]
    c.arc(cx + r * 0.25, cy + r * 0.3, r, 0, math.tau)
    c.set_source_rgba(0.08, 0.06, 0.04, 0.3)
    L.c["base"].arc(cx + r * 0.25, cy + r * 0.3, r, 0, math.tau)
    L.c["base"].set_source_rgba(0.08, 0.06, 0.04, 0.3)
    L.c["base"].fill()
    c.new_path()
    gr = cairo.RadialGradient(cx - r * 0.35, cy - r * 0.35, r * 0.1, cx, cy, r)
    gr.add_color_stop_rgba(0, 1, 1, 1, 1)
    gr.add_color_stop_rgba(1, 0.55, 0.55, 0.55, 1)
    c.arc(cx, cy, r, 0, math.tau)
    c.set_source(gr)
    c.fill()
    c.arc(cx, cy, r, 0, math.tau)
    c.set_source_rgba(0.4, 0.4, 0.4, 1)
    c.set_line_width(0.6)
    c.stroke()


def tree(L, x, y, r, fam, rng):
    c = L.c["base"]
    col = PAL[fam]["tree"]
    c.arc(x + 1.2, y + 1.5, r, 0, math.tau)
    c.set_source_rgba(0.06, 0.05, 0.03, 0.3)
    c.fill()
    c.arc(x, y, r, 0, math.tau)
    c.set_source_rgba(*shade(col, rng.uniform(0.85, 1.1)), 1)
    c.fill()
    c.arc(x - r * 0.3, y - r * 0.3, r * 0.45, 0, math.tau)
    c.set_source_rgba(*shade(col, 1.35), 0.8)
    c.fill()


def tower(L, cx, cy, r, fam, round_=True):
    """Башня: тень, тело (камень или дерево), конусная крыша в цвет страны (roofa)."""
    b = L.c["base"]
    P = PAL[fam]
    if round_:
        b.arc(cx + r * 0.3, cy + r * 0.4, r * 1.05, 0, math.tau)
    else:
        b.rectangle(cx - r + r * 0.3, cy - r + r * 0.4, 2 * r, 2 * r)
    b.set_source_rgba(0.07, 0.05, 0.03, 0.38)
    b.fill()
    if round_:
        b.arc(cx, cy, r, 0, math.tau)
    else:
        b.rectangle(cx - r, cy - r, 2 * r, 2 * r)
    b.set_source_rgba(*P["wall"], 1)
    b.fill_preserve()
    b.set_source_rgba(*P["wall_d"], 1)
    b.set_line_width(max(1.0, r * 0.18))
    b.stroke()
    c = L.c["roofa"]
    if fam == "south":
        # плоская башня с зубцами и маленьким куполом
        for i in range(8):
            a = i * math.tau / 8
            rect(b, cx + math.cos(a) * r * 0.78 - 0.9, cy + math.sin(a) * r * 0.78 - 0.9, 1.8, 1.8, P["wall_d"])
        dome(L, cx, cy, r * 0.48, "roofa")
        return
    if round_:
        gr = cairo.LinearGradient(cx - r, cy - r, cx + r, cy + r)
        gr.add_color_stop_rgba(0, 1, 1, 1, 1)
        gr.add_color_stop_rgba(1, 0.5, 0.5, 0.5, 1)
        c.arc(cx, cy, r * 0.82, 0, math.tau)
        c.set_source(gr)
        c.fill()
        c.set_source_rgba(0.42, 0.42, 0.42, 1)
        c.set_line_width(0.5)
        for i in range(6):
            a = i * math.tau / 6
            c.move_to(cx, cy)
            c.line_to(cx + math.cos(a) * r * 0.82, cy + math.sin(a) * r * 0.82)
        c.stroke()
    else:
        # деревянная вышка: четырёхскатная крыша
        h = r * 0.85
        for (pts, v) in (([(-h, -h), (h, -h), (0, 0)], 1.0), ([(h, -h), (h, h), (0, 0)], 0.62), ([(h, h), (-h, h), (0, 0)], 0.7), ([(-h, h), (-h, -h), (0, 0)], 0.9)):
            c.move_to(cx + pts[0][0], cy + pts[0][1])
            for p in pts[1:]:
                c.line_to(cx + p[0], cy + p[1])
            c.close_path()
            c.set_source_rgba(v, v, v, 1)
            c.fill()


def wall(L, x0, y0, x1, y1, tw, fam, gates, open_side=None):
    """Стена-прямоугольник толстой линией: тень, кладка, тёмные края, зубцы снаружи, проходы-ворота."""
    b = L.c["base"]
    P = PAL[fam]
    segs = [((x0, y0), (x1, y0), "n"), ((x1, y0), (x1, y1), "e"), ((x1, y1), (x0, y1), "s"), ((x0, y1), (x0, y0), "w")]
    for (a, c2, side) in segs:
        if side == open_side:
            continue
        for (lw, col, al, off) in ((tw + 2.4, (0.07, 0.05, 0.03), 0.35, 1.6), (tw + 1.6, P["wall_d"], 1, 0), (tw - 1.2, P["wall"], 1, 0)):
            b.move_to(a[0] + off, a[1] + off * 1.2)
            b.line_to(c2[0] + off, c2[1] + off * 1.2)
            b.set_line_width(lw)
            b.set_line_cap(cairo.LINE_CAP_SQUARE)
            b.set_source_rgba(col[0], col[1], col[2], al)
            b.stroke()
        # дорожка по стене и кладка / брёвна
        b.move_to(*a)
        b.line_to(*c2)
        b.set_line_width(0.6)
        b.set_source_rgba(*shade(P["wall"], 0.8), 1)
        b.set_dash([2.0, 2.4] if fam != "wood" else [1.2, 1.2])
        b.stroke()
        b.set_dash([])
    # ворота: проём со створками
    for (gx, gy, horiz) in gates:
        w = tw * 1.9
        if horiz:
            rect(b, gx - w / 2, gy - tw / 2 - 1, w, tw + 2, P["street"])
            rect(b, gx - w / 2 - 1.5, gy - tw / 2 - 1.5, 1.8, tw + 3, P["wall_d"])
            rect(b, gx + w / 2 - 0.3, gy - tw / 2 - 1.5, 1.8, tw + 3, P["wall_d"])
        else:
            rect(b, gx - tw / 2 - 1, gy - w / 2, tw + 2, w, P["street"])
            rect(b, gx - tw / 2 - 1.5, gy - w / 2 - 1.5, tw + 3, 1.8, P["wall_d"])
            rect(b, gx - tw / 2 - 1.5, gy + w / 2 - 0.3, tw + 3, 1.8, P["wall_d"])


def noise(L, x, y, w, h, col, rng, n=260, a=0.12):
    b = L.c["base"]
    for _ in range(n):
        px, py = rng.uniform(x, x + w), rng.uniform(y, y + h)
        f = rng.uniform(0.85, 1.15)
        b.rectangle(px, py, rng.uniform(0.8, 2.2), rng.uniform(0.8, 2.2))
        b.set_source_rgba(*shade(col, f), a)
        b.fill()


def fill_block(L, x, y, w, h, fam, rng, density=1.0, accent=0.08, neutral=0.34):
    """Квартал: дома по краям квартала, внутри двор или сад."""
    P = PAL[fam]
    if w < 5 or h < 5:
        return
    rnd = rng.random
    # двор-сад
    if w > 16 and h > 16 and rnd() < 0.5:
        inner = (x + 5.5, y + 5.5, w - 11, h - 11)
        rect(L.c["base"], *inner, shade(P["tree"], 1.25), 0.55)
        for _ in range(rng.randint(1, 3)):
            tree(L, rng.uniform(inner[0] + 2, inner[0] + inner[2] - 2), rng.uniform(inner[1] + 2, inner[1] + inner[3] - 2), rng.uniform(1.6, 2.8), fam, rng)
        depth = 5.0
        strips = [(x, y, w, depth, True), (x, y + h - depth, w, depth, True), (x, y + depth, depth, h - 2 * depth, False), (x + w - depth, y + depth, depth, h - 2 * depth, False)]
    elif min(w, h) > 11:
        # глубокий квартал — два ряда домов спина к спине
        if w >= h:
            strips = [(x, y, w, h / 2 - 0.5, True), (x, y + h / 2 + 0.5, w, h / 2 - 0.5, True)]
        else:
            strips = [(x, y, w / 2 - 0.5, h, False), (x + w / 2 + 0.5, y, w / 2 - 0.5, h, False)]
    else:
        strips = [(x, y, w, h, w >= h)]
    for (sx, sy, sw, sh, horiz) in strips:
        pos = 0.0
        length = sw if horiz else sh
        while pos < length - 2.5:
            seg = min(length - pos, rng.uniform(9.0, 15.0) * (1.15 if fam == "south" else 1.0))
            if rnd() > density:
                pos += seg
                continue
            if horiz:
                bx, by, bw, bh = sx + pos, sy, seg - 1.2, sh
            else:
                bx, by, bw, bh = sx, sy + pos, sh, seg - 1.2
            r = rnd()
            if r < neutral:
                roof(L, bx, by, bw, bh, fam, "base", rng, rng.choice(P["neutral"]))
            elif r < neutral + accent:
                roof(L, bx, by, bw, bh, fam, "roofb", rng)
            else:
                roof(L, bx, by, bw, bh, fam, "roofa", rng)
            pos += seg


def town_grid(L, x0, y0, x1, y1, fam, rng, plaza, density=1.0, step=(17, 25)):
    """Улицы сеткой с главным крестом через ворота; кварталы застроены."""
    P = PAL[fam]
    cx, cy = (x0 + x1) / 2, (y0 + y1) / 2
    xs = [x0]
    while xs[-1] < x1 - step[0]:
        xs.append(xs[-1] + rng.uniform(*step))
    xs[-1] = x1
    ys = [y0]
    while ys[-1] < y1 - step[0]:
        ys.append(ys[-1] + rng.uniform(*step))
    ys[-1] = y1
    st = 4.2
    for i in range(len(xs) - 1):
        for j in range(len(ys) - 1):
            bx0, bx1 = xs[i] + st / 2, xs[i + 1] - st / 2
            by0, by1 = ys[j] + st / 2, ys[j + 1] - st / 2
            # главный крест шире
            if abs((bx0 + bx1) / 2 - cx) < 1:
                pass
            if plaza and plaza[0] < (bx0 + bx1) / 2 < plaza[2] and plaza[1] < (by0 + by1) / 2 < plaza[3]:
                continue
            fill_block(L, bx0, by0, bx1 - bx0, by1 - by0, fam, rng, density)
    # главные улицы через центр
    b = L.c["base"]
    rect(b, cx - 3.4, y0, 6.8, y1 - y0, shade(P["street"], 0.92))
    rect(b, x0, cy - 3.4, x1 - x0, 6.8, shade(P["street"], 0.92))


def plate(L, x0, y0, x1, y1, fam, rng):
    P = PAL[fam]
    b = L.c["base"]
    # мягкая тень под городом
    for i in range(6):
        g = 7 - i
        b.rectangle(x0 - g, y0 - g, (x1 - x0) + 2 * g, (y1 - y0) + 2 * g)
        b.set_source_rgba(0.1, 0.08, 0.05, 0.035)
        b.fill()
    rect(b, x0, y0, x1 - x0, y1 - y0, shade(P["street"], 0.95))
    noise(L, x0, y0, x1 - x0, y1 - y0, shade(P["street"], 1.1), rng, n=500, a=0.25)


def castle(L, cx, cy, s, fam, rng):
    """Замок в центре: своя стена, четыре угловые башни, донжон и двор."""
    P = PAL[fam]
    rect(L.c["base"], cx - s, cy - s, 2 * s, 2 * s, shade(P["ground"], 0.92))
    noise(L, cx - s, cy - s, 2 * s, 2 * s, P["ground"], rng, n=60, a=0.2)
    if fam == "south":
        roof(L, cx - s * 0.62, cy - s * 0.62, s * 1.24, s * 1.24, fam, "base", rng, P["neutral"][0])
        dome(L, cx, cy, s * 0.5, "roofa")
        for (dx, dy) in ((-1, -1), (1, 1)):
            dome(L, cx + dx * s * 0.45, cy + dy * s * 0.45, s * 0.16, "roofb")
    else:
        roof(L, cx - s * 0.55, cy - s * 0.4, s * 1.1, s * 0.8, fam, "roofa", rng)
        tower(L, cx + s * 0.18, cy - s * 0.05, s * 0.26, fam)
    wall(L, cx - s, cy - s, cx + s, cy + s, max(3.0, s * 0.16), fam, [(cx, cy + s, True)])
    for (dx, dy) in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
        tower(L, cx + dx * s, cy + dy * s, max(3.2, s * 0.24), fam, fam != "wood")


def water_side(L, x0, y0, x1, y1, fam, rng):
    """Гавань снизу: вода, причалы, лодки."""
    b = L.c["base"]
    for i in range(10):
        b.rectangle(x0 - 8 + i * 0.4, y1, (x1 - x0) + 16 - i * 0.8, CELL - y1 - 6 - i * 1.6)
        b.set_source_rgba(0.20, 0.38, 0.52, 0.11)
        b.fill()
    for i in range(14):
        yy = y1 + 4 + rng.uniform(0, CELL - y1 - 6)
        xx = rng.uniform(x0, x1 - 8)
        b.move_to(xx, yy)
        b.line_to(xx + rng.uniform(4, 9), yy)
        b.set_source_rgba(0.75, 0.85, 0.9, 0.35)
        b.set_line_width(0.7)
        b.stroke()
    # набережная
    rect(b, x0, y1 - 1.5, x1 - x0, 4, (0.55, 0.52, 0.47))
    for i in range(4):
        px = x0 + (x1 - x0) * (0.15 + i * 0.23)
        rect(b, px, y1 + 1, 3.2, 14 + rng.uniform(0, 6), (0.45, 0.33, 0.2))
        # лодка у причала
        bx, by = px + 5, y1 + 6 + rng.uniform(0, 6)
        b.move_to(bx, by)
        b.line_to(bx + 9, by)
        b.line_to(bx + 7, by + 3.4)
        b.line_to(bx + 1.5, by + 3.4)
        b.close_path()
        b.set_source_rgba(0.38, 0.25, 0.14, 1)
        b.fill()
        L.c["roofa"].rectangle(bx + 3.2, by - 4.5, 3.2, 4.3)
        L.c["roofa"].set_source_rgba(0.95, 0.95, 0.95, 1)
        L.c["roofa"].fill()


def make(kind, fam, var):
    rng = random.Random(hash((kind, fam, var)) & 0xFFFFFFFF if False else (KINDS.index(kind) * 1000 + FAMILIES.index(fam) * 100 + var) * 7919 + 13)
    L = Layers()
    P = PAL[fam]
    C = CELL
    base_kind = "port" if kind.startswith("port") else kind
    m = {"capital": 10, "city": 18, "fortress": 26, "town": 30, "port": 16, "village": 50}[base_kind]
    asp = rng.uniform(0.92, 1.08)
    x0, x1 = m, C - m
    hh = (x1 - x0) * asp
    y0 = (C - hh) / 2
    y1 = y0 + hh
    if base_kind == "port":
        y0, y1 = m - 4, C - 50
    cx, cy = (x0 + x1) / 2, (y0 + y1) / 2
    if base_kind == "village":
        # деревня: поля вокруг, дома вокруг площадки, плетень
        b = L.c["base"]
        for i in range(4):
            fx, fy = rng.uniform(4, C - 60), rng.uniform(4, C - 60)
            fw, fh = rng.uniform(30, 55), rng.uniform(22, 45)
            fc = rng.choice([(0.72, 0.66, 0.36), (0.55, 0.62, 0.30), (0.62, 0.52, 0.30)])
            rect(b, fx, fy, fw, fh, fc, 0.75)
            b.set_source_rgba(*shade(fc, 0.75), 0.6)
            b.set_line_width(0.6)
            for k in range(int(fh / 3)):
                b.move_to(fx, fy + k * 3)
                b.line_to(fx + fw, fy + k * 3)
            b.stroke()
        plate(L, x0, y0, x1, y1, fam, rng)
        rect(b, cx - 9, cy - 9, 18, 18, shade(P["ground"], 1.1))
        spots = [(x0 + 4, y0 + 4), (cx + 13, y0 + 5), (x0 + 5, cy + 14), (cx + 14, cy + 13), (cx - 10, y0 + 4), (x0 + 4, cy - 9)]
        rng.shuffle(spots)
        for (hx, hy) in spots[: rng.randint(4, 6)]:
            w, h = rng.uniform(18, 24), rng.uniform(12, 16)
            r = rng.random()
            roof(L, hx, hy, w, h, fam, "base" if r < 0.4 else "roofa", rng, rng.choice(P["neutral"]))
        tree(L, cx + rng.uniform(-4, 4), cy + rng.uniform(-4, 4), 3.0, fam, rng)
        for _ in range(3):
            tree(L, rng.choice([x0 - 4, x1 + 4]), rng.uniform(y0, y1), rng.uniform(2.5, 3.5), fam, rng)
        # плетень
        b.rectangle(x0 - 2, y0 - 2, (x1 - x0) + 4, (y1 - y0) + 4)
        b.set_source_rgba(*P["wall_d"] if fam != "south" else P["wall"], 1)
        b.set_line_width(1.6)
        b.set_dash([3, 1.2])
        b.stroke()
        b.set_dash([])
        return L, kind
    plate(L, x0, y0, x1, y1, fam, rng)
    tw = {"capital": 9.0, "city": 8.0, "fortress": 10.0, "town": 5.0, "port": 8.0}[base_kind]
    inner = tw / 2 + 2.5
    plaza = None
    if base_kind in ("city", "town", "port"):
        ps = {"city": 13, "town": 10, "port": 12}[base_kind]
        plaza = (cx - ps, cy - ps, cx + ps, cy + ps)
    if base_kind == "capital":
        plaza = (cx - 26, cy - 26, cx + 26, cy + 26)
    if base_kind == "fortress":
        # крепость: двор, казармы рядами, донжон, внутренняя стена
        b = L.c["base"]
        ix0, iy0, ix1, iy1 = x0 + inner, y0 + inner, x1 - inner, y1 - inner
        for i in range(3):
            roof(L, ix0 + 4, iy0 + 6 + i * 14, (ix1 - ix0) * 0.32, 8, fam, "base" if i == 1 else "roofa", rng, P["neutral"][1])
            roof(L, ix1 - 4 - (ix1 - ix0) * 0.32, iy0 + 6 + i * 14, (ix1 - ix0) * 0.32, 8, fam, "roofb" if i == 0 else "roofa", rng)
        castle(L, cx, cy + 10, 22, fam, rng)
        # ров вокруг
        L.c["base"].rectangle(x0 - tw - 3, y0 - tw - 3, (x1 - x0) + 2 * tw + 6, (y1 - y0) + 2 * tw + 6)
        L.c["base"].set_source_rgba(0.22, 0.38, 0.48, 0.9)
        L.c["base"].set_line_width(4.0)
        L.c["base"].stroke()
    else:
        town_grid(L, x0 + inner, y0 + inner, x1 - inner, y1 - inner, fam, rng, plaza,
                  density={"capital": 1.0, "city": 0.95, "town": 0.8, "port": 0.95}[base_kind],
                  step=(22, 30) if base_kind == "capital" else (24, 34))
        b = L.c["base"]
        if plaza:
            rect(b, plaza[0], plaza[1], plaza[2] - plaza[0], plaza[3] - plaza[1], shade(P["ground"], 1.04))
            noise(L, plaza[0], plaza[1], plaza[2] - plaza[0], plaza[3] - plaza[1], P["ground"], rng, n=80, a=0.25)
        if base_kind == "capital":
            castle(L, cx, cy, 20, fam, rng)
        elif base_kind in ("city", "port"):
            # храм на площади и рынок
            if fam == "south":
                roof(L, cx - 8, cy - 8, 16, 16, fam, "base", rng, P["neutral"][3])
                dome(L, cx, cy, 6.5, "roofb")
                tower(L, cx + 9, cy - 9, 2.6, fam)
            else:
                roof(L, cx - 4, cy - 10, 8, 18, fam, "roofb", rng)
                roof(L, cx - 9, cy - 3, 18, 6, fam, "roofb", rng)
                tower(L, cx, cy + 9, 3.2, fam, fam != "wood")
            for i in range(5):
                sx, sy = cx - 12 + i * 5, cy + 13
                rect(b, sx, sy, 3.4, 2.6, rng.choice([(0.85, 0.3, 0.2), (0.9, 0.8, 0.4), (0.3, 0.5, 0.7), (0.9, 0.9, 0.85)]))
        else:
            # колодец посреди посёлка
            b.arc(cx, cy, 2.8, 0, math.tau)
            b.set_source_rgba(*P["wall_d"], 1)
            b.fill()
            b.arc(cx, cy, 1.6, 0, math.tau)
            b.set_source_rgba(0.2, 0.35, 0.45, 1)
            b.fill()
    open_side = "s" if base_kind == "port" else None
    if base_kind == "port":
        water_side(L, x0, y0, x1, y1, fam, rng)
    gates = [((x0 + x1) / 2, y0, True), (x1, (y0 + y1) / 2, False), (x0, (y0 + y1) / 2, False)]
    if open_side is None:
        gates.append(((x0 + x1) / 2, y1, True))
    wall(L, x0, y0, x1, y1, tw, fam, gates, open_side)
    # башни: по углам и вдоль стен
    tr = tw * (0.95 if base_kind != "town" else 1.05)
    rnd_t = fam != "wood"
    corners = [(x0, y0), (x1, y0), (x1, y1), (x0, y1)]
    if base_kind == "port":
        corners = [(x0, y0), (x1, y0), (x1, y1 + 2), (x0, y1 + 2)]
    for (tx, ty) in corners:
        tower(L, tx, ty, tr * 1.15, fam, rnd_t)
    nmid = {"capital": 3, "city": 2, "fortress": 2, "town": 1, "port": 2}[base_kind]
    for i in range(1, nmid + 1):
        f = i / (nmid + 1)
        if abs(f - 0.5) < 0.12:
            # у ворот — две башни по бокам
            for dd in (-1, 1):
                g = 0.5 + dd * (tw * 1.6) / (x1 - x0)
                tower(L, x0 + (x1 - x0) * g, y0, tr * 0.8, fam, rnd_t)
                tower(L, x1, y0 + (y1 - y0) * g, tr * 0.8, fam, rnd_t)
                tower(L, x0, y0 + (y1 - y0) * g, tr * 0.8, fam, rnd_t)
                if open_side is None:
                    tower(L, x0 + (x1 - x0) * g, y1, tr * 0.8, fam, rnd_t)
            continue
        tower(L, x0 + (x1 - x0) * f, y0, tr * 0.85, fam, rnd_t)
        tower(L, x1, y0 + (y1 - y0) * f, tr * 0.85, fam, rnd_t)
        tower(L, x0, y0 + (y1 - y0) * f, tr * 0.85, fam, rnd_t)
        if open_side is None:
            tower(L, x0 + (x1 - x0) * f, y1, tr * 0.85, fam, rnd_t)
    # деревья у стен снаружи
    for _ in range(rng.randint(2, 5)):
        side = rng.randint(0, 3)
        if side == 0:
            tree(L, rng.uniform(x0, x1), y0 - tw - 4, rng.uniform(2.4, 3.6), fam, rng)
        elif side == 1:
            tree(L, x1 + tw + 4, rng.uniform(y0, y1), rng.uniform(2.4, 3.6), fam, rng)
        elif side == 2 and open_side is None:
            tree(L, rng.uniform(x0, x1), y1 + tw + 4, rng.uniform(2.4, 3.6), fam, rng)
        else:
            tree(L, x0 - tw - 4, rng.uniform(y0, y1), rng.uniform(2.4, 3.6), fam, rng)
    return L, kind


def to_pil(surf):
    import numpy as np
    from PIL import Image
    w, h = surf.get_width(), surf.get_height()
    arr = np.frombuffer(bytes(surf.get_data()), dtype=np.uint8).reshape(h, surf.get_stride() // 4, 4)[:, :w].astype(np.float32)
    b, g, r, a = arr[..., 0], arr[..., 1], arr[..., 2], arr[..., 3]
    # cairo хранит цвет умноженным на прозрачность — вернуть обычный
    k = np.where(a > 0, 255.0 / np.maximum(a, 1), 0)
    out = np.stack([np.clip(r * k, 0, 255), np.clip(g * k, 0, 255), np.clip(b * k, 0, 255), a], -1).astype(np.uint8)
    return Image.fromarray(out, "RGBA")


def main():
    from PIL import Image
    os.makedirs(OUT, exist_ok=True)
    rot = {"port_s": None, "port_n": Image.Transpose.ROTATE_180, "port_e": Image.Transpose.ROTATE_90, "port_w": Image.Transpose.ROTATE_270}
    for fam in FAMILIES:
        atl = {k: Image.new("RGBA", (CELL * len(KINDS), CELL * VARIANTS)) for k in ("base", "roofa", "roofb")}
        for ki, kind in enumerate(KINDS):
            for v in range(VARIANTS):
                gen_kind = "port_s" if kind.startswith("port") else kind
                L, _ = make(gen_kind, fam, v)
                for layer in ("base", "roofa", "roofb"):
                    im = to_pil(L.s[layer])
                    if kind in rot and rot[kind] is not None:
                        im = im.transpose(rot[kind])
                    atl[layer].paste(im, (ki * CELL, v * CELL))
        for layer, im in atl.items():
            im.save(os.path.join(OUT, "%s_%s.png" % (fam, layer)))
        print("готово", fam)


if __name__ == "__main__":
    main()
