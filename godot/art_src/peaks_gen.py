"""Рисованные горные вершины для карты «Столетий»: скалистый пик со снежной шапкой,
свет слева сверху, тёмный правый склон, низ растворяется в земле.
Запуск: python3 art_src/peaks_gen.py → art/peaks/peak_<n>.png (опора — середина низа, 90% высоты)
"""
import math
import os
import random
import cairocffi as cairo

OUT = os.path.join(os.path.dirname(__file__), "..", "art", "peaks")
W, H = 200, 150


def jag(r, a, b, n, amp):
    pts = []
    for i in range(n + 1):
        t = i / n
        x = a[0] + (b[0] - a[0]) * t
        y = a[1] + (b[1] - a[1]) * t
        if 0 < i < n:
            x += r.uniform(-amp, amp) * 0.6
            y += r.uniform(-amp, amp)
        pts.append((x, y))
    return pts


def peak(c, r, cx, base, w, h, snow_k, tone):
    top = (cx + r.uniform(-w * 0.08, w * 0.08), base - h)
    left = (cx - w / 2, base)
    right = (cx + w / 2, base)
    ridge_foot = (cx + r.uniform(w * 0.12, w * 0.24), base + 2)
    lpath = jag(r, left, top, 7, h * 0.05)
    rpath = jag(r, top, right, 7, h * 0.05)
    mid = jag(r, top, ridge_foot, 7, w * 0.05)
    # освещённый левый склон
    c.new_path()
    c.move_to(*lpath[0])
    for p in lpath[1:]:
        c.line_to(*p)
    for p in mid[1:]:
        c.line_to(*p)
    c.close_path()
    g = cairo.LinearGradient(cx - w / 2, base - h, cx, base)
    g.add_color_stop_rgb(0, 0.8 * tone, 0.76 * tone, 0.7 * tone)
    g.add_color_stop_rgb(1, 0.56 * tone, 0.52 * tone, 0.45 * tone)
    c.set_source(g)
    c.fill()
    # теневой правый склон
    c.new_path()
    c.move_to(*mid[0])
    for p in rpath[1:]:
        c.line_to(*p)
    for p in reversed(mid[:-1]):
        c.line_to(*p)
    c.close_path()
    g = cairo.LinearGradient(cx, base - h, cx + w / 2, base)
    g.add_color_stop_rgb(0, 0.42 * tone, 0.4 * tone, 0.4 * tone)
    g.add_color_stop_rgb(1, 0.3 * tone, 0.28 * tone, 0.27 * tone)
    c.set_source(g)
    c.fill()
    # расщелины на склонах
    c.set_line_width(1.1)
    for k in range(6):
        t = r.uniform(0.15, 0.7)
        side = r.choice([-1, 1])
        sx = top[0] + (left[0] - top[0]) * t * (1 if side < 0 else 0) + (right[0] - top[0]) * t * (1 if side > 0 else 0)
        sy = top[1] + (base - top[1]) * t
        c.set_source_rgba(0.2, 0.17, 0.14, 0.45 if side > 0 else 0.3)
        c.move_to(sx, sy)
        c.line_to(sx + side * r.uniform(2, 6) * -0.6, sy + r.uniform(6, 14))
        c.stroke()
    # снег: шапка с рваным краем, на тени — голубоватый
    if snow_k > 0:
        sh = h * snow_k
        c.new_path()
        sl = (top[0] + (left[0] - top[0]) * snow_k, top[1] + sh)
        sr = (top[0] + (right[0] - top[0]) * snow_k, top[1] + sh)
        c.move_to(*top)
        edge = jag(r, sl, sr, 8, sh * 0.35)
        c.line_to(*sl)
        for p in edge[1:]:
            c.line_to(p[0], p[1] + r.uniform(-sh * 0.2, sh * 0.35))
        c.close_path()
        c.save()
        c.clip()
        c.set_source_rgb(0.97, 0.97, 0.98)
        c.paint()
        c.new_path()
        c.move_to(*top)
        for p in mid[1:4]:
            c.line_to(*p)
        c.line_to(right[0], base)
        c.line_to(right[0], top[1] - 5)
        c.close_path()
        c.set_source_rgb(0.7, 0.76, 0.86)
        c.fill()
        c.restore()
    # контур
    c.new_path()
    c.move_to(*lpath[0])
    for p in lpath[1:]:
        c.line_to(*p)
    for p in rpath[1:]:
        c.line_to(*p)
    c.set_source_rgba(0.18, 0.14, 0.1, 0.75)
    c.set_line_width(1.4)
    c.stroke()


def make(n):
    r = random.Random(77 + n)
    s = cairo.ImageSurface(cairo.FORMAT_ARGB32, W, H)
    c = cairo.Context(s)
    c.set_line_join(cairo.LINE_JOIN_ROUND)
    base = H * 0.9
    # тень у подножия
    c.save()
    c.translate(W * 0.58, base)
    c.scale(W * 0.5, 10)
    g = cairo.RadialGradient(0, 0, 0, 0, 0, 1)
    g.add_color_stop_rgba(0, 0.1, 0.08, 0.05, 0.35)
    g.add_color_stop_rgba(1, 0.1, 0.08, 0.05, 0)
    c.set_source(g)
    c.arc(0, 0, 1, 0, 2 * math.pi)
    c.fill()
    c.restore()
    # 1-3 вершины: задние меньше и светлее
    k = [1, 2, 3, 2][n % 4]
    specs = []
    if k >= 2:
        specs.append((W * r.uniform(0.25, 0.35), base - 6, W * 0.5, H * r.uniform(0.45, 0.55), 0.95))
    if k >= 3:
        specs.append((W * r.uniform(0.68, 0.76), base - 4, W * 0.45, H * r.uniform(0.4, 0.5), 0.92))
    specs.append((W * r.uniform(0.47, 0.55), base, W * 0.66, H * r.uniform(0.68, 0.8), 1.0))
    for cx, b, w, h, tone in specs:
        peak(c, r, cx, b, w, h, r.uniform(0.25, 0.38), tone)
    # низ растворяется: стираем альфу снизу
    c.set_operator(cairo.OPERATOR_DEST_OUT)
    g = cairo.LinearGradient(0, base - 8, 0, H)
    g.add_color_stop_rgba(0, 0, 0, 0, 0)
    g.add_color_stop_rgba(1, 0, 0, 0, 1)
    c.set_source(g)
    c.rectangle(0, base - 8, W, H)
    c.fill()
    s.write_to_png(os.path.join(OUT, "peak_%d.png" % n))


os.makedirs(OUT, exist_ok=True)
for n in range(6):
    make(n)
print("ok")
