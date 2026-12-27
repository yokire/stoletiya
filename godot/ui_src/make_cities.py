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


# ---------- Живые города: кривые стены по рельефу, разбросанные дома вдоль кривых улиц ----------

def blob(cx, cy, rx, ry, rng, n, wob=0.18, rot=0.0):
    """Неровный контур: эллипс с волнами разной частоты — стена «по рельефу», бывает вытянутой змейкой."""
    ph = [rng.uniform(0, math.tau) for _ in range(4)]
    amp = [wob, wob * 0.6, wob * 0.35, wob * 0.2]
    fr = [2, 3, 5, 7]
    pts = []
    for i in range(n):
        a = i * math.tau / n + rng.uniform(-0.25, 0.25) * math.tau / n
        k = 1.0 + sum(amp[j] * math.sin(fr[j] * a + ph[j]) for j in range(4))
        x, y = math.cos(a) * rx * k, math.sin(a) * ry * k
        pts.append((cx + x * math.cos(rot) - y * math.sin(rot), cy + x * math.sin(rot) + y * math.cos(rot)))
    return pts


def inside(pts, x, y):
    c = False
    n = len(pts)
    for i in range(n):
        x1, y1 = pts[i]
        x2, y2 = pts[(i + 1) % n]
        if (y1 > y) != (y2 > y) and x < (x2 - x1) * (y - y1) / (y2 - y1 + 1e-9) + x1:
            c = not c
    return c


def poly_path(c, pts):
    c.move_to(*pts[0])
    for p in pts[1:]:
        c.line_to(*p)
    c.close_path()


def ground_patch(L, pts, col, rng):
    """Утоптанная земля под городом с мягким краем."""
    b = L.c["base"]
    cx = sum(p[0] for p in pts) / len(pts)
    cy = sum(p[1] for p in pts) / len(pts)
    for i, (g, a) in enumerate(((1.22, 0.10), (1.14, 0.16), (1.07, 0.3), (1.0, 0.9))):
        poly_path(b, [(cx + (x - cx) * g, cy + (y - cy) * g) for (x, y) in pts])
        b.set_source_rgba(*col, a)
        b.fill()
    xs = [p[0] for p in pts]
    ys = [p[1] for p in pts]
    for _ in range(int((max(xs) - min(xs)) * (max(ys) - min(ys)) / 18)):
        x, y = rng.uniform(min(xs), max(xs)), rng.uniform(min(ys), max(ys))
        if inside(pts, x, y):
            b.rectangle(x, y, rng.uniform(0.8, 2.0), rng.uniform(0.8, 2.0))
            b.set_source_rgba(*shade(col, rng.uniform(0.85, 1.12)), 0.35)
            b.fill()


def road(cx, cy, ang, length, rng, bend=0.35):
    """Кривая улица из центра наружу."""
    pts = [(cx, cy)]
    a = ang
    step = 7.0
    x, y = cx, cy
    for _ in range(int(length / step)):
        a += rng.uniform(-bend, bend) * 0.5
        x += math.cos(a) * step
        y += math.sin(a) * step
        pts.append((x, y))
    return pts


def draw_road(L, pts, w, col):
    b = L.c["base"]
    b.move_to(*pts[0])
    for p in pts[1:]:
        b.line_to(*p)
    b.set_line_join(cairo.LINE_JOIN_ROUND)
    b.set_line_cap(cairo.LINE_CAP_ROUND)
    b.set_line_width(w + 1.2)
    b.set_source_rgba(*shade(col, 0.82), 0.8)
    b.stroke_preserve()
    b.set_line_width(w)
    b.set_source_rgba(*col, 1)
    b.stroke()


def seg_dist(px, py, pts):
    best = 1e9
    ang = 0.0
    for i in range(len(pts) - 1):
        x1, y1 = pts[i]
        x2, y2 = pts[i + 1]
        dx, dy = x2 - x1, y2 - y1
        l2 = dx * dx + dy * dy + 1e-9
        t = max(0.0, min(1.0, ((px - x1) * dx + (py - y1) * dy) / l2))
        qx, qy = x1 + t * dx, y1 + t * dy
        d = math.hypot(px - qx, py - qy)
        if d < best:
            best = d
            ang = math.atan2(dy, dx)
    return best, ang


def house(L, cx, cy, w, h, ang, fam, rng, accent=0.08, neutral=0.34, layer=None):
    """Дом, повёрнутый вдоль улицы."""
    if layer is None:
        r = rng.random()
        layer = "base" if r < neutral else ("roofb" if r < neutral + accent else "roofa")
    col = rng.choice(PAL[fam]["neutral"])
    for c in L.c.values():
        c.save()
        c.translate(cx, cy)
        c.rotate(ang)
    roof(L, -w / 2, -h / 2, w, h, fam, layer, rng, col)
    for c in L.c.values():
        c.restore()


def scatter(L, fam, rng, n, area_pts, roads, wall_pts, cx, cy, spread, hs, placed, near_road=9.0, outside_ok=True):
    """Разбросать n домов: гуще у центра и вдоль улиц, не налезая друг на друга."""
    tries = 0
    made = 0
    while made < n and tries < n * 40:
        tries += 1
        r = abs(rng.gauss(0, spread))
        a = rng.uniform(0, math.tau)
        x, y = cx + math.cos(a) * r, cy + math.sin(a) * r
        if not (6 < x < CELL - 6 and 6 < y < CELL - 6):
            continue
        if area_pts and not inside(area_pts, x, y):
            continue
        in_wall = wall_pts is not None and inside(wall_pts, x, y)
        if wall_pts is not None and not in_wall and not outside_ok:
            continue
        # дома держатся улиц
        best, ang = 1e9, rng.uniform(0, math.pi)
        for rd in roads:
            d, a2 = seg_dist(x, y, rd)
            if d < best:
                best, ang = d, a2
        if best < 3.4 or (not in_wall and best > near_road):
            continue
        if in_wall and best > near_road * 2.2:
            # в глубине квартала дома смотрят в ту же сторону, что и ближайшая улица
            pass
        # не на стене
        if wall_pts is not None:
            dw, _ = seg_dist(x, y, wall_pts + [wall_pts[0]])
            if dw < 6.5:
                continue
        w = rng.uniform(*hs)
        h = w * rng.uniform(0.7, 0.95)
        rr = max(w, h) * 0.6 + 0.9
        if any(math.hypot(x - px, y - py) < rr + pr for (px, py, pr) in placed):
            continue
        placed.append((x, y, rr))
        house(L, x, y, w, h, ang + rng.uniform(-0.12, 0.12), fam, rng)
        made += 1
    return made


def curvy_wall(L, pts, tw, fam, gates_at, towers_every, rng, open_arc=None):
    """Стена по неровному контуру толстой линией; башни на изгибах; ворота там, где выходят улицы."""
    b = L.c["base"]
    P = PAL[fam]
    n = len(pts)
    def skip(i):
        return open_arc is not None and open_arc(pts[i], pts[(i + 1) % n])
    for (lw, col, al, off) in ((tw + 2.6, (0.07, 0.05, 0.03), 0.3, 1.6), (tw + 1.6, P["wall_d"], 1, 0), (tw - 1.0, P["wall"], 1, 0)):
        for i in range(n):
            if skip(i):
                continue
            p1, p2 = pts[i], pts[(i + 1) % n]
            b.move_to(p1[0] + off, p1[1] + off * 1.2)
            b.line_to(p2[0] + off, p2[1] + off * 1.2)
            b.set_line_width(lw)
            b.set_line_cap(cairo.LINE_CAP_ROUND)
            b.set_source_rgba(col[0], col[1], col[2], al)
            b.stroke()
    for i in range(n):
        if skip(i):
            continue
        p1, p2 = pts[i], pts[(i + 1) % n]
        b.move_to(*p1)
        b.line_to(*p2)
        b.set_line_width(0.6)
        b.set_dash([2.0, 2.2] if fam != "wood" else [1.1, 1.1])
        b.set_source_rgba(*shade(P["wall"], 0.78), 1)
        b.stroke()
        b.set_dash([])
    for (gx, gy) in gates_at:
        b.arc(gx, gy, tw * 0.95, 0, math.tau)
        b.set_source_rgba(*PAL[fam]["street"], 1)
        b.fill()
    gate_pts = list(gates_at)
    for i in range(n):
        if skip(i) and skip((i - 1) % n):
            continue
        if i % towers_every:
            continue
        x, y = pts[i]
        if any(math.hypot(x - gx, y - gy) < tw * 2.2 for (gx, gy) in gate_pts):
            continue
        tower(L, x, y, tw * rng.uniform(0.95, 1.2), fam, fam != "wood")
    # у ворот по башне с каждой стороны
    for (gx, gy) in gate_pts:
        best = min(range(n), key=lambda i: math.hypot(pts[i][0] - gx, pts[i][1] - gy))
        for j in (best - 1, best + 1):
            x, y = pts[j % n]
            if math.hypot(x - gx, y - gy) > tw * 1.6:
                tower(L, x, y, tw * 0.85, fam, fam != "wood")


def wall_cross(wall_pts, rd):
    """Где улица пересекает стену — там ворота."""
    for i in range(len(rd) - 1):
        a, b2 = rd[i], rd[i + 1]
        if inside(wall_pts, *a) and not inside(wall_pts, *b2):
            return ((a[0] + b2[0]) / 2, (a[1] + b2[1]) / 2)
    return None


def fields(L, rng, n, cx, cy, rmin, rmax):
    b = L.c["base"]
    for _ in range(n):
        a = rng.uniform(0, math.tau)
        r = rng.uniform(rmin, rmax)
        fx, fy = cx + math.cos(a) * r, cy + math.sin(a) * r
        fw, fh = rng.uniform(16, 30), rng.uniform(10, 20)
        fc = rng.choice([(0.74, 0.68, 0.38), (0.56, 0.64, 0.32), (0.66, 0.55, 0.32), (0.62, 0.66, 0.36)])
        b.save()
        b.translate(fx, fy)
        b.rotate(rng.uniform(-0.6, 0.6))
        b.rectangle(-fw / 2, -fh / 2, fw, fh)
        b.set_source_rgba(*fc, 0.55)
        b.fill()
        b.set_source_rgba(*shade(fc, 0.72), 0.45)
        b.set_line_width(0.5)
        for k in range(int(fh / 2.6)):
            b.move_to(-fw / 2, -fh / 2 + k * 2.6)
            b.line_to(fw / 2, -fh / 2 + k * 2.6)
        b.stroke()
        b.restore()


def make(kind, fam, var):
    rng = random.Random((KINDS.index(kind) * 1000 + FAMILIES.index(fam) * 100 + var) * 7919 + 13)
    L = Layers()
    P = PAL[fam]
    C = CELL
    cx, cy = C / 2 + rng.uniform(-4, 4), C / 2 + rng.uniform(-4, 4)
    base_kind = "port" if kind.startswith("port") else kind
    # масштаб: столица — большой город, областной — средний, посёлок и деревня — горстка домов, крепость — малая
    cfg = {
        "capital": dict(r=62, houses=230, hs=(5.0, 8.0), tw=6.0, roads=5, spread=40, outside=36, every=2, vert=22),
        "city": dict(r=50, houses=110, hs=(5.0, 8.0), tw=5.2, roads=4, spread=32, outside=20, every=2, vert=16),
        "port": dict(r=50, houses=105, hs=(5.0, 8.0), tw=5.2, roads=4, spread=32, outside=16, every=2, vert=16),
        "fortress": dict(r=28, houses=14, hs=(5.0, 8.0), tw=5.4, roads=2, spread=17, outside=6, every=1, vert=9),
        "town": dict(r=0, houses=36, hs=(5.0, 8.0), tw=0, roads=3, spread=26, outside=0, every=0, vert=0),
        "village": dict(r=0, houses=9, hs=(5.5, 8.5), tw=0, roads=2, spread=14, outside=0, every=0, vert=0),
    }[base_kind]
    water = None
    if base_kind == "port":
        # море снизу: неровный берег
        shore = []
        yb = C * 0.66 + rng.uniform(-6, 6)
        ph = rng.uniform(0, math.tau)
        for i in range(25):
            x = i * C / 24
            shore.append((x, yb + math.sin(x / 23 + ph) * 6 + math.sin(x / 9 + ph * 2) * 2.5))
        water = shore + [(C, C), (0, C)]
        b = L.c["base"]
        poly_path(b, water)
        b.set_source_rgba(0.2, 0.38, 0.52, 0.55)
        b.fill()
        cy = yb - cfg["r"] * 0.55
    if base_kind in ("town", "village"):
        fields(L, rng, 7 if base_kind == "village" else 9, cx, cy, cfg["spread"] * 0.9, cfg["spread"] * 2.2)
    # стена по неровному контуру; иногда вытянута змейкой вдоль «хребта»
    wall_pts = None
    if cfg["r"] > 0:
        elong = rng.uniform(1.0, 1.45) if rng.random() < 0.6 else 1.0
        rx, ry = cfg["r"] * elong, cfg["r"] / elong ** 0.5
        if base_kind == "port":
            ry *= 0.7
        wall_pts = blob(cx, cy, rx, ry, rng, cfg["vert"], wob=rng.uniform(0.1, 0.22), rot=rng.uniform(0, math.pi))
        # стена целиком в клетке: сжать к центру, если вылезает
        ext = max(max(abs(x - cx), abs(y - cy)) for (x, y) in wall_pts)
        lim = min(cx, cy, C - cx, C - cy) - 12
        if ext > lim:
            wall_pts = [(cx + (x - cx) * lim / ext, cy + (y - cy) * lim / ext) for (x, y) in wall_pts]
        if water:
            wall_pts = [(x, min(y, max(yy for (xx, yy) in water[:25] if abs(xx - x) < C / 24 + 1) - 3)) for (x, y) in wall_pts]
        ground_patch(L, [(cx + (x - cx) * 1.05, cy + (y - cy) * 1.05) for (x, y) in wall_pts], P["ground"], rng)
    else:
        ground_patch(L, blob(cx, cy, cfg["spread"] * 0.8, cfg["spread"] * 0.65, rng, 12, 0.2, rng.uniform(0, math.pi)), shade(P["ground"], 1.02), rng)
    # улицы из центра наружу, кривые
    roads = []
    a0 = rng.uniform(0, math.tau)
    for i in range(cfg["roads"]):
        ang = a0 + i * math.tau / cfg["roads"] + rng.uniform(-0.4, 0.4)
        ln = (cfg["r"] if cfg["r"] else cfg["spread"]) * rng.uniform(1.5, 2.1)
        rd = road(cx, cy, ang, ln, rng)
        if water:
            rd = [p for p in rd if not inside(water, *p)] or rd[:1]
        roads.append(rd)
    # переулки от улиц
    for _ in range(cfg["roads"] * (4 if base_kind == "capital" else (3 if base_kind in ("city", "port") else 1))):
        rd = rng.choice(roads)
        if len(rd) < 4:
            continue
        p0 = rd[rng.randint(1, len(rd) - 2)]
        lane = road(p0[0], p0[1], rng.uniform(0, math.tau), rng.uniform(14, 30), rng, 0.6)
        if water:
            lane = [p for p in lane if not inside(water, *p)] or lane[:1]
        roads.append(lane)
    for i, rd in enumerate(roads):
        if len(rd) > 1:
            draw_road(L, rd, 3.6 if i < cfg["roads"] else 2.4, P["street"])
    placed = [(cx, cy, 13.0 if base_kind in ("capital", "city", "port") else 6.0)]
    # центр: замок, храм, площадь, колодец
    if base_kind == "capital":
        b = L.c["base"]
        castle_pts = blob(cx, cy, 15, 13, rng, 7, 0.12, rng.uniform(0, math.pi))
        poly_path(b, castle_pts)
        b.set_source_rgba(*shade(P["ground"], 0.9), 1)
        b.fill()
        if fam == "south":
            dome(L, cx, cy, 7.5, "roofa")
        else:
            house(L, cx, cy, 13, 9, rng.uniform(0, math.pi), fam, rng, layer="roofa")
            tower(L, cx + 4, cy - 2, 3.6, fam)
        curvy_wall(L, castle_pts, 3.6, fam, [], 1, rng)
        placed.append((cx, cy, 20))
    elif base_kind in ("city", "port"):
        b = L.c["base"]
        b.arc(cx, cy, 9, 0, math.tau)
        b.set_source_rgba(*shade(P["ground"], 1.08), 1)
        b.fill()
        if fam == "south":
            dome(L, cx, cy, 5.0, "roofb")
        else:
            house(L, cx, cy, 11, 6, rng.uniform(0, math.pi), fam, rng, layer="roofb")
            tower(L, cx + 5, cy + 2, 2.6, fam, fam != "wood")
    elif base_kind == "fortress":
        if fam == "south":
            dome(L, cx, cy, 6.0, "roofa")
        else:
            tower(L, cx, cy, 7.0, fam, fam != "wood")
        placed.append((cx, cy, 11))
    elif base_kind == "town":
        house(L, cx, cy, 8, 5.5, rng.uniform(0, math.pi), fam, rng, layer="roofb")
    else:
        b = L.c["base"]
        b.arc(cx, cy, 2.2, 0, math.tau)
        b.set_source_rgba(0.22, 0.36, 0.46, 1)
        b.fill()
    # дома: внутри стен густо, снаружи слободы вдоль дорог
    inner_n = cfg["houses"] - cfg["outside"]
    scatter(L, fam, rng, inner_n, wall_pts, roads, wall_pts, cx, cy, cfg["spread"] * (0.75 if wall_pts else 1.0), cfg["hs"], placed, outside_ok=wall_pts is None)
    if cfg["outside"]:
        sub = [rd for rd in roads[: cfg["roads"]]]
        tries = 0
        made = 0
        while made < cfg["outside"] and tries < 2000:
            tries += 1
            rd = rng.choice(sub)
            if len(rd) < 3:
                continue
            p = rd[rng.randint(len(rd) // 2, len(rd) - 1)]
            x, y = p[0] + rng.uniform(-9, 9), p[1] + rng.uniform(-9, 9)
            if not (6 < x < C - 6 and 6 < y < C - 6) or inside(wall_pts, x, y) or (water and inside(water, x, y)):
                continue
            dw, _ = seg_dist(x, y, wall_pts + [wall_pts[0]])
            dr, ang = seg_dist(x, y, rd)
            if dw < 8 or dr < 3.4:
                continue
            w = rng.uniform(*cfg["hs"])
            rr = w * 0.62 + 0.8
            if any(math.hypot(x - px, y - py) < rr + pr for (px, py, pr) in placed):
                continue
            placed.append((x, y, rr))
            house(L, x, y, w, w * rng.uniform(0.55, 0.8), ang, fam, rng, neutral=0.5)
            made += 1
    # стена и ворота там, где её пересекают улицы
    if wall_pts:
        gates = [g for g in (wall_cross(wall_pts, rd) for rd in roads[: cfg["roads"]]) if g]
        open_arc = None
        if water:
            open_arc = lambda p1, p2: inside(water, p1[0], p1[1] + 6) and inside(water, p2[0], p2[1] + 6)
        curvy_wall(L, wall_pts, cfg["tw"], fam, gates, cfg["every"], rng, open_arc)
    elif base_kind == "town":
        # посёлок: низкий частокол не везде, кусками
        b = L.c["base"]
        pal = blob(cx, cy, cfg["spread"] * 1.05, cfg["spread"] * 0.9, rng, 14, 0.15, rng.uniform(0, math.pi))
        for i in range(len(pal)):
            if rng.random() < 0.35:
                continue
            p1, p2 = pal[i], pal[(i + 1) % len(pal)]
            b.move_to(*p1)
            b.line_to(*p2)
            b.set_line_width(1.8)
            b.set_dash([2.2, 1.0])
            b.set_source_rgba(*P["wall_d"], 1)
            b.stroke()
            b.set_dash([])
    if water:
        # причалы и лодки у берега
        b = L.c["base"]
        for i in range(rng.randint(3, 5)):
            x = cx + rng.uniform(-cfg["r"], cfg["r"]) * 0.8
            yb = min((yy for (xx, yy) in water[:25] if abs(xx - x) < C / 24 + 1), default=C * 0.66)
            rect(b, x - 1.3, yb - 1, 2.6, rng.uniform(10, 18), (0.45, 0.33, 0.2))
            bx, by = x + 3, yb + rng.uniform(4, 12)
            b.move_to(bx, by)
            b.line_to(bx + 8, by)
            b.line_to(bx + 6.5, by + 3)
            b.line_to(bx + 1.3, by + 3)
            b.close_path()
            b.set_source_rgba(0.38, 0.25, 0.14, 1)
            b.fill()
            L.c["roofa"].rectangle(bx + 3, by - 4, 2.8, 3.8)
            L.c["roofa"].set_source_rgba(0.95, 0.95, 0.95, 1)
            L.c["roofa"].fill()
    # деревья: рощи у города
    for _ in range(rng.randint(5, 12)):
        a = rng.uniform(0, math.tau)
        r = (cfg["r"] or cfg["spread"]) * rng.uniform(0.9, 1.6)
        x, y = cx + math.cos(a) * r, cy + math.sin(a) * r
        if not (5 < x < C - 5 and 5 < y < C - 5) or (water and inside(water, x, y)) or (wall_pts and inside(wall_pts, x, y)):
            continue
        if any(math.hypot(x - px, y - py) < pr + 3 for (px, py, pr) in placed):
            continue
        for j in range(rng.randint(1, 4)):
            tree(L, x + rng.uniform(-5, 5), y + rng.uniform(-5, 5), rng.uniform(2.0, 3.4), fam, rng)
    return L, kind


def to_pil(surf):
    import numpy as np
    from PIL import Image
    w, h = surf.get_width(), surf.get_height()
    arr = np.frombuffer(bytes(surf.get_data()), dtype=np.uint8).reshape(h, surf.get_stride() // 4, 4)[:, :w].astype(np.float32)
    b, g, r, a = arr[..., 0], arr[..., 1], arr[..., 2], arr[..., 3]
    # cairo хранит цвет умноженным на прозрачность — вернуть обычный
    k = np.where(a > 0, 255.0 / np.maximum(a, 1), 0)
    # к краям клетки всё плавно тает: вода гавани, дороги и поля не обрываются ровной линией
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    dist = np.minimum(np.minimum(xx, w - 1 - xx), np.minimum(yy, h - 1 - yy))
    fade = np.clip(dist / 22.0, 0, 1)
    fade = fade * fade * (3 - 2 * fade)
    a = a * fade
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
