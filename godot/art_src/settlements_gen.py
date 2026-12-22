"""Рисованные поселения для карты «Столетий»: столица-замок, крепость, город, порт, посёлок, деревня
в трёх обликах: west (камень и черепица), wood (дерево, шатровые крыши, луковки), south (глина, купола).
Вид сверху-сбоку (три четверти), свет с северо-запада, мягкая тень на земле.
Запуск: python3 art_src/settlements_gen.py → art/settle/<тип>_<облик>.png
Точка опоры (стоит на карте) — середина по ширине, 82% по высоте.
"""
import math
import os
import random
import cairocffi as cairo

OUT = os.path.join(os.path.dirname(__file__), "..", "art", "settle")

STYLES = {
    "west": {"wall": (0.86, 0.82, 0.74), "wall2": (0.62, 0.57, 0.5), "stone": (0.74, 0.71, 0.66), "stone2": (0.52, 0.49, 0.45),
             "roofs": [(0.66, 0.3, 0.2), (0.58, 0.26, 0.18), (0.34, 0.36, 0.42), (0.72, 0.38, 0.24)], "spire": (0.3, 0.33, 0.4),
             "timber": False, "dome": None},
    "wood": {"wall": (0.72, 0.56, 0.38), "wall2": (0.5, 0.37, 0.24), "stone": (0.78, 0.76, 0.72), "stone2": (0.55, 0.53, 0.5),
             "roofs": [(0.42, 0.3, 0.2), (0.36, 0.42, 0.3), (0.5, 0.36, 0.22), (0.3, 0.38, 0.32)], "spire": (0.36, 0.5, 0.36),
             "timber": True, "dome": (0.82, 0.68, 0.3)},
    "south": {"wall": (0.9, 0.82, 0.66), "wall2": (0.7, 0.6, 0.45), "stone": (0.86, 0.78, 0.62), "stone2": (0.66, 0.57, 0.43),
              "roofs": [(0.78, 0.66, 0.48), (0.72, 0.58, 0.4), (0.82, 0.72, 0.55)], "spire": (0.3, 0.5, 0.55),
              "timber": False, "dome": (0.3, 0.52, 0.56), "flat": True},
}


def shade(c, k):
    return tuple(max(0.0, min(1.0, v * k)) for v in c)


def mixc(a, b, t):
    return tuple(a[i] + (b[i] - a[i]) * t for i in range(3))


class P:
    def __init__(self, w, h, seed):
        self.w, self.h = w, h
        self.s = cairo.ImageSurface(cairo.FORMAT_ARGB32, w, h)
        self.c = cairo.Context(self.s)
        self.c.set_line_join(cairo.LINE_JOIN_ROUND)
        self.r = random.Random(seed)
        self.items = []  # (y, fn) — рисуем от дальних к ближним

    def add(self, y, fn):
        self.items.append((y, len(self.items), fn))

    def flush(self):
        for _, _, fn in sorted(self.items):
            fn()
        self.items = []

    def outline(self, lw=1.4, a=0.85):
        self.c.set_source_rgba(0.16, 0.11, 0.07, a)
        self.c.set_line_width(lw)
        self.c.stroke_preserve()

    def fill(self, col, a=1.0):
        self.c.set_source_rgba(*col, a)
        self.c.fill_preserve()

    def poly(self, pts):
        self.c.new_path()
        self.c.move_to(*pts[0])
        for p in pts[1:]:
            self.c.line_to(*p)
        self.c.close_path()

    def shadow(self, cx, cy, rx, ry, a=0.35):
        c = self.c
        c.save()
        c.translate(cx, cy)
        c.scale(rx, ry)
        g = cairo.RadialGradient(0, 0, 0, 0, 0, 1)
        g.add_color_stop_rgba(0, 0.08, 0.06, 0.03, a)
        g.add_color_stop_rgba(1, 0.08, 0.06, 0.03, 0)
        c.set_source(g)
        c.arc(0, 0, 1, 0, 2 * math.pi)
        c.fill()
        c.restore()

    # --- постройки ---
    def house(self, x, y, w, d, hw, roof, st, roof_h=None, flat=False):
        """Дом: x,y — передний левый нижний угол; w — ширина фасада, d — глубина (уходит вправо-вверх), hw — высота стен"""
        c = self.c
        dx, dy = d * 0.55, -d * 0.4
        rh = roof_h if roof_h is not None else w * 0.55
        wall = st["wall"]

        def draw():
            # тень
            self.shadow(x + w * 0.5 + dx * 0.6 + 3, y + 1 + dy * 0.3, w * 0.75 + d * 0.3, 3.5 + d * 0.15, 0.3)
            # бок (в тени)
            self.poly([(x + w, y), (x + w + dx, y + dy), (x + w + dx, y + dy - hw), (x + w, y - hw)])
            self.fill(shade(wall, 0.72))
            self.outline(1.0, 0.6)
            # фасад
            self.poly([(x, y), (x + w, y), (x + w, y - hw), (x, y - hw)])
            g = cairo.LinearGradient(x, y - hw, x + w, y)
            g.add_color_stop_rgb(0, *shade(wall, 1.06))
            g.add_color_stop_rgb(1, *shade(wall, 0.9))
            c.set_source(g)
            c.fill_preserve()
            self.outline(1.0, 0.7)
            if st.get("timber"):
                c.set_source_rgba(*shade(st["wall2"], 0.8), 0.7)
                c.set_line_width(0.8)
                for k in range(1, 4):
                    yy = y - hw * k / 4
                    c.move_to(x + 0.5, yy)
                    c.line_to(x + w - 0.5, yy)
                c.stroke()
            # окно и дверь
            c.set_source_rgba(0.22, 0.15, 0.09, 0.85)
            c.rectangle(x + w * 0.42, y - hw * 0.62, w * 0.16, hw * 0.62)
            c.fill()
            if w > 8:
                c.set_source_rgba(0.95, 0.8, 0.45, 0.6)
                c.rectangle(x + w * 0.14, y - hw * 0.72, w * 0.12, hw * 0.22)
                c.rectangle(x + w * 0.74, y - hw * 0.72, w * 0.12, hw * 0.22)
                c.fill()
            if flat:
                # плоская крыша с парапетом
                self.poly([(x, y - hw), (x + w, y - hw), (x + w + dx, y + dy - hw), (x + dx, y + dy - hw)])
                self.fill(shade(roof, 1.05))
                self.outline(1.0, 0.6)
                return
            # двускатная крыша: передний фронтон и скат
            top = (x + w * 0.5, y - hw - rh)
            topb = (x + w * 0.5 + dx, y - hw - rh + dy)
            # дальний скат (виден справа, в тени)
            self.poly([top, topb, (x + w + dx, y + dy - hw), (x + w, y - hw)])
            self.fill(shade(roof, 0.7))
            self.outline(1.0, 0.7)
            # фронтон
            self.poly([(x, y - hw), (x + w, y - hw), top])
            self.fill(shade(wall, 0.95))
            self.outline(1.0, 0.7)
            # ближний скат (на свету) — над фронтоном слева
            self.poly([(x - 1.2, y - hw + 0.8), top, topb, (x - 1.2 + dx, y + dy - hw + 0.8)])
            g2 = cairo.LinearGradient(x, y - hw - rh, x + dx, y - hw)
            g2.add_color_stop_rgb(0, *shade(roof, 1.15))
            g2.add_color_stop_rgb(1, *shade(roof, 0.92))
            c.set_source(g2)
            c.fill_preserve()
            self.outline(1.1, 0.8)
            # черепица штрихами
            c.set_source_rgba(*shade(roof, 0.7), 0.5)
            c.set_line_width(0.6)
            for k in range(1, 4):
                t = k / 4
                a = (x - 1.2 + (top[0] - x + 1.2) * t, y - hw + 0.8 + (top[1] - y + hw - 0.8) * t)
                c.move_to(*a)
                c.line_to(a[0] + dx, a[1] + dy)
            c.stroke()

        self.add(y, draw)

    def tower(self, x, y, r, hgt, st, roof=None, cone=True, crenel=True):
        c = self.c
        stone = st["stone"]

        def draw():
            self.shadow(x + r * 0.9, y + 1, r * 1.6, r * 0.55, 0.35)
            # тело — цилиндр
            c.new_path()
            c.move_to(x - r, y - hgt)
            c.line_to(x - r, y)
            c.curve_to(x - r, y + r * 0.45, x + r, y + r * 0.45, x + r, y)
            c.line_to(x + r, y - hgt)
            c.close_path()
            g = cairo.LinearGradient(x - r, 0, x + r, 0)
            g.add_color_stop_rgb(0, *shade(stone, 1.12))
            g.add_color_stop_rgb(0.45, *shade(stone, 1.0))
            g.add_color_stop_rgb(1, *shade(stone, 0.62))
            c.set_source(g)
            c.fill_preserve()
            self.outline(1.1, 0.8)
            # кладка
            c.set_source_rgba(*shade(stone, 0.6), 0.35)
            c.set_line_width(0.5)
            yy = y - 3
            while yy > y - hgt + 2:
                c.move_to(x - r + 0.5, yy)
                c.curve_to(x - r, yy + r * 0.4, x + r, yy + r * 0.4, x + r - 0.5, yy)
                yy -= 3.2
            c.stroke()
            # бойница
            c.set_source_rgba(0.12, 0.08, 0.05, 0.85)
            c.rectangle(x - r * 0.15, y - hgt * 0.62, r * 0.3, hgt * 0.16)
            c.fill()
            top = y - hgt
            if crenel and not cone:
                for k in range(4):
                    bx = x - r + k * (2 * r / 3.5)
                    c.rectangle(bx, top - 2.6, r * 0.38, 2.8)
                    self.fill(shade(stone, 1.05 - k * 0.12))
                    self.outline(0.7, 0.7)
                    c.new_path()
            if cone:
                rc = roof or st["roofs"][0]
                h2 = r * 2.4
                c.new_path()
                c.move_to(x - r - 1.2, top)
                c.curve_to(x - r, top + r * 0.4, x + r, top + r * 0.4, x + r + 1.2, top)
                c.line_to(x, top - h2)
                c.close_path()
                g = cairo.LinearGradient(x - r, 0, x + r, 0)
                g.add_color_stop_rgb(0, *shade(rc, 1.2))
                g.add_color_stop_rgb(0.5, *shade(rc, 1.0))
                g.add_color_stop_rgb(1, *shade(rc, 0.6))
                c.set_source(g)
                c.fill_preserve()
                self.outline(1.1, 0.85)
            else:
                c.new_path()
                c.save()
                c.translate(x, top)
                c.scale(r, r * 0.42)
                c.arc(0, 0, 1, 0, 2 * math.pi)
                c.restore()
                self.fill(shade(stone, 0.8))
                self.outline(0.8, 0.6)

        self.add(y, draw)

    def dome(self, x, y, r, hgt, st, onion=False):
        c = self.c
        col = st["dome"] or st["roofs"][0]
        wall = st["wall"]

        def draw():
            self.shadow(x + r, y + 1, r * 1.7, r * 0.55, 0.35)
            # барабан
            c.new_path()
            c.rectangle(x - r * 0.8, y - hgt, r * 1.6, hgt)
            g = cairo.LinearGradient(x - r, 0, x + r, 0)
            g.add_color_stop_rgb(0, *shade(wall, 1.08))
            g.add_color_stop_rgb(1, *shade(wall, 0.68))
            c.set_source(g)
            c.fill_preserve()
            self.outline(1.0, 0.75)
            top = y - hgt
            c.new_path()
            if onion:
                c.move_to(x - r * 0.8, top)
                c.curve_to(x - r * 1.35, top - r * 0.9, x - r * 0.2, top - r * 1.5, x, top - r * 2.3)
                c.curve_to(x + r * 0.2, top - r * 1.5, x + r * 1.35, top - r * 0.9, x + r * 0.8, top)
            else:
                c.move_to(x - r * 0.95, top)
                c.curve_to(x - r * 0.95, top - r * 1.3, x + r * 0.95, top - r * 1.3, x + r * 0.95, top)
            c.close_path()
            g = cairo.RadialGradient(x - r * 0.4, top - r * 0.9, r * 0.1, x, top - r * 0.6, r * 1.4)
            g.add_color_stop_rgb(0, *shade(col, 1.45))
            g.add_color_stop_rgb(0.5, *shade(col, 1.0))
            g.add_color_stop_rgb(1, *shade(col, 0.55))
            c.set_source(g)
            c.fill_preserve()
            self.outline(1.0, 0.85)
            c.new_path()
            c.set_source_rgba(0.85, 0.7, 0.3, 1)
            c.set_line_width(1.0)
            tip = top - (r * 2.3 if onion else r * 1.0)
            c.move_to(x, tip)
            c.line_to(x, tip - 4)
            c.stroke()

        self.add(y, draw)

    def church(self, x, y, st, sc=1.0):
        w, d, hw = 9 * sc, 12 * sc, 8 * sc
        self.house(x, y, w, d, hw, st["roofs"][2 % len(st["roofs"])], st, flat=st.get("flat", False))
        if st.get("flat"):
            self.dome(x + w * 0.5 + 3 * sc, y - 4 * sc, 4.2 * sc, hw + 2 * sc, st)
            self.tower(x + w + 5 * sc, y - 3 * sc, 1.7 * sc, 18 * sc, st, cone=False, crenel=False)
        elif st.get("dome"):
            self.dome(x + w * 0.5, y - 1, 3.4 * sc, hw + 6 * sc, st, onion=True)
        else:
            self.tower(x + w * 0.35, y - 0.5, 2.3 * sc, hw + 6 * sc, st, roof=st["spire"], cone=True)

    def wall(self, pts, st, hgt=7.0, closed=True):
        """Крепостная стена по точкам (по часовой), рисуется кусками по глубине"""
        n = len(pts)
        segs = range(n) if closed else range(n - 1)
        stone = st["stone"]
        c = self.c
        for i in segs:
            a = pts[i]
            b = pts[(i + 1) % n]

            def draw(a=a, b=b):
                self.poly([a, b, (b[0], b[1] - hgt), (a[0], a[1] - hgt)])
                nx = b[1] - a[1]
                lit = 0.78 + 0.32 * (1 if nx >= 0 else -0.6) * min(1, abs(nx) / (abs(b[0] - a[0]) + 1e-3) * 0.5 + 0.4)
                self.fill(shade(stone, lit))
                self.outline(1.0, 0.75)
                # зубцы
                L = math.hypot(b[0] - a[0], b[1] - a[1])
                k = int(L / 4)
                for j in range(k):
                    t0 = (j + 0.2) / max(k, 1)
                    t1 = (j + 0.65) / max(k, 1)
                    p0 = (a[0] + (b[0] - a[0]) * t0, a[1] + (b[1] - a[1]) * t0 - hgt)
                    p1 = (a[0] + (b[0] - a[0]) * t1, a[1] + (b[1] - a[1]) * t1 - hgt)
                    self.poly([p0, p1, (p1[0], p1[1] - 2.4), (p0[0], p0[1] - 2.4)])
                    self.fill(shade(stone, lit * 1.05))
                    self.outline(0.6, 0.6)
                c.new_path()

            self.add(max(a[1], b[1]) - 0.5, draw)

    def palisade(self, pts, st):
        c = self.c
        n = len(pts)
        for i in range(n):
            a = pts[i]
            b = pts[(i + 1) % n]

            def draw(a=a, b=b):
                L = math.hypot(b[0] - a[0], b[1] - a[1])
                k = max(2, int(L / 2.2))
                for j in range(k):
                    t = j / k
                    x = a[0] + (b[0] - a[0]) * t
                    y = a[1] + (b[1] - a[1]) * t
                    h = 6 + (j % 2)
                    self.poly([(x - 1, y), (x + 1, y), (x + 1, y - h), (x, y - h - 1.6), (x - 1, y - h)])
                    self.fill(shade(st["wall2"], 1.1 if (b[1] - a[1]) >= 0 else 0.8))
                    self.outline(0.5, 0.7)
                    c.new_path()

            self.add(max(a[1], b[1]) - 0.3, draw)

    def tree(self, x, y, s=1.0, conifer=False):
        c = self.c

        def draw():
            self.shadow(x + 3 * s, y + 0.5, 5 * s, 1.8 * s, 0.3)
            if conifer:
                for k, (yy, ww) in enumerate([(0, 4.5), (-4, 3.6), (-7.5, 2.6)]):
                    self.poly([(x - ww * s, y + (yy - 1) * s), (x + ww * s, y + (yy - 1) * s), (x, y + (yy - 7) * s)])
                    self.fill(shade((0.2, 0.36, 0.26), 1.15 - k * 0.05))
                    self.outline(0.8, 0.6)
            else:
                c.set_source_rgba(0.3, 0.2, 0.12, 1)
                c.rectangle(x - 0.7 * s, y - 4 * s, 1.4 * s, 4 * s)
                c.fill()
                c.new_path()
                c.arc(x, y - 7 * s, 4.4 * s, 0, 2 * math.pi)
                g = cairo.RadialGradient(x - 1.8 * s, y - 9 * s, 0.5, x, y - 7 * s, 4.6 * s)
                g.add_color_stop_rgb(0, 0.58, 0.68, 0.32)
                g.add_color_stop_rgb(1, 0.24, 0.36, 0.14)
                c.set_source(g)
                c.fill_preserve()
                self.outline(0.8, 0.6)

        self.add(y, draw)

    def field_patch(self, cx, cy, w, h, col, ang=0.0):
        c = self.c

        def draw():
            c.save()
            c.translate(cx, cy)
            c.scale(1, 0.55)
            c.rotate(ang)
            c.rectangle(-w / 2, -h / 2, w, h)
            c.set_source_rgba(*col, 0.85)
            c.fill()
            c.set_source_rgba(*shade(col, 0.75), 0.6)
            c.set_line_width(0.7)
            k = -w / 2 + 2
            while k < w / 2:
                c.move_to(k, -h / 2)
                c.line_to(k, h / 2)
                k += 2.4
            c.stroke()
            c.restore()

        self.add(-9999 + cy, draw)

    def haystack(self, x, y):
        c = self.c

        def draw():
            self.shadow(x + 2, y + 0.5, 4, 1.5, 0.3)
            c.new_path()
            c.move_to(x - 3.2, y)
            c.curve_to(x - 3.4, y - 5, x + 3.4, y - 5, x + 3.2, y)
            c.close_path()
            g = cairo.LinearGradient(x - 3, 0, x + 3, 0)
            g.add_color_stop_rgb(0, 0.92, 0.8, 0.45)
            g.add_color_stop_rgb(1, 0.66, 0.54, 0.26)
            c.set_source(g)
            c.fill_preserve()
            self.outline(0.7, 0.6)

        self.add(y, draw)

    def pier(self, x, y, L, st):
        c = self.c

        def draw():
            # мостки в воду и лодка с парусом
            self.poly([(x, y), (x + L, y + L * 0.35), (x + L + 2.5, y + L * 0.35 - 1.5), (x + 2.5, y - 1.5)])
            self.fill((0.5, 0.36, 0.22))
            self.outline(0.8, 0.7)
            for k in range(4):
                px = x + L * k / 3
                py = y + L * 0.35 * k / 3
                c.rectangle(px, py, 0.9, 2.5)
            c.set_source_rgb(0.3, 0.2, 0.12)
            c.fill()
            bx, by = x + L + 6, y + L * 0.35 + 5
            c.new_path()
            c.move_to(bx - 7, by - 2)
            c.curve_to(bx - 5, by + 2.5, bx + 5, by + 2.5, bx + 8, by - 2.5)
            c.close_path()
            self.fill((0.42, 0.28, 0.16))
            self.outline(0.9, 0.8)
            c.new_path()
            c.set_source_rgb(0.25, 0.17, 0.1)
            c.set_line_width(0.9)
            c.move_to(bx, by - 1)
            c.line_to(bx, by - 16)
            c.stroke()
            self.poly([(bx + 0.5, by - 15), (bx + 7, by - 5), (bx + 0.5, by - 4)])
            self.fill((0.94, 0.9, 0.8))
            self.outline(0.7, 0.6)

        self.add(y + 50, draw)


def ground_patch(p, cx, cy, rx, ry):
    """Утоптанная земля под поселением — чтобы постройки стояли на земле, а не висели"""
    c = p.c
    c.save()
    c.translate(cx, cy)
    c.scale(rx, ry)
    g = cairo.RadialGradient(0, 0, 0, 0, 0, 1)
    g.add_color_stop_rgba(0, 0.55, 0.48, 0.34, 0.55)
    g.add_color_stop_rgba(0.7, 0.5, 0.45, 0.32, 0.3)
    g.add_color_stop_rgba(1, 0.5, 0.45, 0.32, 0)
    c.set_source(g)
    c.arc(0, 0, 1, 0, 2 * math.pi)
    c.fill()
    c.restore()


def ring(cx, cy, rx, ry, n, rot=0.0):
    return [(cx + rx * math.cos(rot + 2 * math.pi * i / n), cy + ry * math.sin(rot + 2 * math.pi * i / n)) for i in range(n)]


def houses_cluster(p, st, cx, cy, rx, ry, n, size=1.0, seed=0, avoid=None):
    r = random.Random(seed)
    placed = []
    tries = 0
    while len(placed) < n and tries < 600:
        tries += 1
        a = r.uniform(0, 2 * math.pi)
        d = math.sqrt(r.uniform(0.0, 1.0))
        x = cx + math.cos(a) * rx * d
        y = cy + math.sin(a) * ry * d
        if avoid and any(abs(x - ax) < aw and abs(y - ay) < ah for ax, ay, aw, ah in avoid):
            continue
        if any(abs(x - px) < 9 * size and abs(y - py) < 5.5 * size for px, py in placed):
            continue
        placed.append((x, y))
        w = r.uniform(7, 10) * size
        roof = r.choice(st["roofs"])
        p.house(x - w / 2, y, w, r.uniform(7, 10) * size, r.uniform(5, 7) * size, roof, st, flat=st.get("flat", False))
    return placed


def make(kind, style, scale=2.0):
    st = STYLES[style]
    seed = hash((kind, style)) % 10000
    sizes = {"capital": (150, 130), "fortress": (130, 110), "city": (130, 110), "port": (150, 110), "town": (90, 76), "village": (72, 56)}
    W, H = sizes[kind]
    p = P(int(W * scale), int(H * scale), seed)
    p.c.scale(scale, scale)
    cx, cy = W / 2, H * 0.82
    if kind == "capital":
        ground_patch(p, cx, cy - 12, 62, 26)
        pts = ring(cx, cy - 14, 46, 19, 8, math.pi / 8)
        p.wall(pts, st, hgt=10)
        for (x, y) in pts:
            p.tower(x, y, 4.6, 19, st, roof=st["roofs"][0], cone=(style != "south"), crenel=True)
        # донжон и дворец
        if style == "south":
            p.house(cx - 16, cy - 10, 30, 16, 14, st["roofs"][0], st, flat=True)
            p.dome(cx, cy - 18, 9, 16, st)
            p.tower(cx - 20, cy - 16, 2.4, 34, st, cone=False, crenel=False)
            p.tower(cx + 21, cy - 16, 2.4, 34, st, cone=False, crenel=False)
        else:
            p.house(cx - 18, cy - 12, 22, 14, 13, st["roofs"][2 % len(st["roofs"])], st)
            p.tower(cx + 9, cy - 14, 7.5, 38, st, roof=st["roofs"][0], cone=True)
            p.tower(cx - 6, cy - 22, 5, 30, st, roof=st["roofs"][0], cone=True)
            if st.get("dome"):
                p.dome(cx - 24, cy - 22, 4, 16, st, onion=True)
        houses_cluster(p, st, cx, cy - 8, 36, 10, 6, 0.85, seed, avoid=[(cx, cy - 14, 22, 12)])
    elif kind == "fortress":
        ground_patch(p, cx, cy - 10, 54, 24)
        pts = ring(cx, cy - 12, 38, 16, 6, math.pi / 6)
        p.wall(pts, st, hgt=10)
        for (x, y) in pts:
            p.tower(x, y, 4.8, 20, st, cone=False, crenel=True)
        if style == "south":
            p.house(cx - 12, cy - 8, 22, 14, 12, st["roofs"][0], st, flat=True)
            p.tower(cx + 4, cy - 14, 6, 30, st, cone=False, crenel=True)
        else:
            p.tower(cx, cy - 12, 8, 34, st, cone=False, crenel=True)
            p.house(cx - 22, cy - 6, 12, 9, 8, st["roofs"][0], st)
            p.house(cx + 12, cy - 6, 11, 9, 7, st["roofs"][1], st)
    elif kind in ("city", "port"):
        ccx = cx - (12 if kind == "port" else 0)
        ground_patch(p, ccx, cy - 10, 54, 24)
        pts = ring(ccx, cy - 10, 42, 17, 7, 0.3)
        if style == "wood":
            p.palisade(pts, st)
            for (x, y) in pts[::2]:
                p.tower(x, y, 3.2, 13, st, roof=st["roofs"][0], cone=True)
        else:
            p.wall(pts, st, hgt=7)
            for (x, y) in pts[::2]:
                p.tower(x, y, 3.6, 14, st, roof=st["roofs"][0], cone=(style == "west"), crenel=True)
        p.church(ccx - 4, cy - 12, st, 1.15)
        houses_cluster(p, st, ccx, cy - 9, 32, 12, 11, 0.9, seed, avoid=[(ccx + 2, cy - 14, 12, 8)])
        if kind == "port":
            p.pier(ccx + 40, cy - 2, 14, st)
    elif kind == "town":
        ground_patch(p, cx, cy - 6, 38, 16)
        p.church(cx - 3, cy - 8, st, 0.95)
        houses_cluster(p, st, cx, cy - 5, 26, 9, 6, 0.85, seed, avoid=[(cx + 2, cy - 10, 10, 6)])
        p.tree(cx - 30, cy - 4, 0.9, conifer=(style == "wood"))
        p.tree(cx + 30, cy - 9, 0.8, conifer=(style == "wood"))
    elif kind == "village":
        r = random.Random(seed)
        cols = [(0.72, 0.64, 0.34), (0.55, 0.62, 0.3), (0.78, 0.68, 0.4)]
        p.field_patch(cx - 18, cy - 2, 20, 12, cols[0], 0.15)
        p.field_patch(cx + 18, cy + 1, 16, 12, cols[1], -0.2)
        ground_patch(p, cx, cy - 4, 20, 9)
        thatch = (0.72, 0.6, 0.36) if style != "south" else st["roofs"][0]
        p.house(cx - 10, cy - 2, 9, 8, 5.5, thatch, st, flat=st.get("flat", False))
        p.house(cx + 2, cy - 6, 8, 7, 5, thatch, st, flat=st.get("flat", False))
        p.house(cx + 3, cy + 2, 7, 6, 4.5, mixc(thatch, (0.5, 0.36, 0.22), 0.3), st, flat=st.get("flat", False))
        p.haystack(cx - 15, cy + 4)
        p.tree(cx + 17, cy - 6, 0.8, conifer=(style == "wood"))
    p.flush()
    p.s.write_to_png(os.path.join(OUT, "%s_%s.png" % (kind, style)))


def main():
    os.makedirs(OUT, exist_ok=True)
    for style in STYLES:
        for kind in ["capital", "fortress", "city", "port", "town", "village"]:
            make(kind, style)
    print("ok")


if __name__ == "__main__":
    main()
