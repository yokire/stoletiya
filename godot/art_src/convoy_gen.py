"""Торговые караваны и корабли для карты «Столетий» (смотрят вправо, опора — середина низа).
Запуск: python3 art_src/convoy_gen.py → art/convoy/<имя>.png"""
import math, os
import cairocffi as cairo
OUT = os.path.join(os.path.dirname(__file__), "..", "art", "convoy")
S = 2.0

def surf(w, h):
    s = cairo.ImageSurface(cairo.FORMAT_ARGB32, int(w * S), int(h * S))
    c = cairo.Context(s); c.scale(S, S); c.set_line_join(cairo.LINE_JOIN_ROUND); c.set_line_cap(cairo.LINE_CAP_ROUND)
    return s, c

def ink(c, w=1.1, a=0.85):
    c.set_source_rgba(0.14, 0.1, 0.06, a); c.set_line_width(w); c.stroke_preserve()

def fill(c, col, a=1.0):
    c.set_source_rgba(*col, a); c.fill_preserve()

def grad(c, x0, y0, x1, y1, c0, c1):
    g = cairo.LinearGradient(x0, y0, x1, y1); g.add_color_stop_rgb(0, *c0); g.add_color_stop_rgb(1, *c1); c.set_source(g); c.fill_preserve()

def shadow(c, cx, cy, rx, ry, a=0.3):
    c.save(); c.translate(cx, cy); c.scale(rx, ry)
    g = cairo.RadialGradient(0, 0, 0, 0, 0, 1); g.add_color_stop_rgba(0, 0.05, 0.05, 0.08, a); g.add_color_stop_rgba(1, 0.05, 0.05, 0.08, 0)
    c.set_source(g); c.arc(0, 0, 1, 0, 2 * math.pi); c.fill(); c.restore()

def cog():
    s, c = surf(64, 64)
    # след на воде
    c.set_source_rgba(1, 1, 1, 0.55); c.set_line_width(1.2)
    for k in range(3):
        c.move_to(8 - k * 3, 54 + k * 1.5); c.line_to(18 - k * 2, 53 + k); c.stroke()
    # корпус
    c.new_path(); c.move_to(10, 44); c.line_to(54, 44); c.curve_to(52, 52, 46, 56, 32, 56); c.curve_to(18, 56, 12, 52, 10, 44); c.close_path()
    grad(c, 0, 44, 0, 56, (0.6, 0.4, 0.22), (0.32, 0.2, 0.1)); ink(c)
    c.new_path(); c.move_to(11, 47); c.line_to(53, 47); c.set_source_rgba(0.25, 0.15, 0.08, 0.8); c.set_line_width(0.8); c.stroke()
    # корма и нос
    c.new_path(); c.rectangle(10, 38, 9, 6); fill(c, (0.55, 0.36, 0.2)); ink(c, 0.9)
    # мачта
    c.new_path(); c.move_to(32, 45); c.line_to(32, 8); c.set_source_rgb(0.3, 0.2, 0.1); c.set_line_width(1.6); c.stroke()
    # парус с полосами
    c.new_path(); c.move_to(20, 12); c.curve_to(26, 22, 26, 32, 21, 40); c.line_to(44, 40); c.curve_to(48, 30, 48, 20, 44, 12); c.close_path()
    grad(c, 20, 0, 46, 0, (0.98, 0.95, 0.86), (0.78, 0.74, 0.64)); ink(c, 1.0)
    c.save(); c.clip()
    c.set_source_rgba(0.72, 0.22, 0.16, 0.85)
    for x in (26, 34, 42): c.rectangle(x - 2, 8, 3.2, 34)
    c.fill(); c.restore()
    # флажок
    c.new_path(); c.move_to(32, 8); c.line_to(39, 10); c.line_to(32, 12); c.close_path(); fill(c, (0.85, 0.7, 0.25)); ink(c, 0.7)
    s.write_to_png(os.path.join(OUT, "cog.png"))

def barge():
    s, c = surf(64, 48)
    c.set_source_rgba(1, 1, 1, 0.5); c.set_line_width(1.0); c.move_to(6, 40); c.line_to(14, 39); c.stroke()
    c.new_path(); c.move_to(8, 32); c.line_to(56, 32); c.line_to(52, 40); c.line_to(12, 40); c.close_path()
    grad(c, 0, 32, 0, 40, (0.6, 0.42, 0.24), (0.36, 0.24, 0.12)); ink(c)
    # тюки и бочки
    for x, col in ((16, (0.82, 0.72, 0.5)), (26, (0.7, 0.55, 0.35)), (36, (0.82, 0.72, 0.5))):
        c.new_path(); c.rectangle(x, 24, 9, 8); grad(c, x, 24, x + 9, 32, col, tuple(v * 0.7 for v in col)); ink(c, 0.8)
    c.new_path(); c.arc(50, 28, 4, 0, 2 * math.pi); grad(c, 46, 24, 54, 32, (0.66, 0.44, 0.24), (0.42, 0.26, 0.12)); ink(c, 0.8)
    # лодочник с шестом
    c.new_path(); c.move_to(46, 6); c.line_to(54, 46); c.set_source_rgb(0.35, 0.24, 0.12); c.set_line_width(1.2); c.stroke()
    c.new_path(); c.arc(46, 16, 2.6, 0, 2 * math.pi); fill(c, (0.88, 0.7, 0.55)); ink(c, 0.6)
    c.new_path(); c.rectangle(44, 18.5, 4.5, 6); fill(c, (0.35, 0.45, 0.6)); ink(c, 0.6)
    s.write_to_png(os.path.join(OUT, "barge.png"))

def wheel(c, x, y, r):
    c.new_path(); c.arc(x, y, r, 0, 2 * math.pi); fill(c, (0.45, 0.3, 0.16)); ink(c, 0.9)
    c.set_source_rgba(0.25, 0.16, 0.08, 0.9); c.set_line_width(0.7)
    for k in range(4):
        a = k * math.pi / 4; c.move_to(x - math.cos(a) * r, y - math.sin(a) * r); c.line_to(x + math.cos(a) * r, y + math.sin(a) * r)
    c.stroke()

def cart():
    s, c = surf(72, 48)
    shadow(c, 38, 44, 28, 3)
    # вол
    c.new_path(); c.save(); c.translate(56, 30); c.scale(10, 6.5); c.arc(0, 0, 1, 0, 2 * math.pi); c.restore()
    grad(c, 46, 24, 66, 36, (0.62, 0.48, 0.34), (0.4, 0.3, 0.2)); ink(c)
    c.new_path(); c.save(); c.translate(67, 27); c.scale(4.2, 3.4); c.arc(0, 0, 1, 0, 2 * math.pi); c.restore(); fill(c, (0.55, 0.42, 0.3)); ink(c, 0.9)
    c.new_path(); c.move_to(65, 24); c.line_to(63, 20); c.move_to(69, 24); c.line_to(71, 20); c.set_source_rgb(0.92, 0.88, 0.8); c.set_line_width(1.1); c.stroke()
    for x in (49, 53, 60, 63):
        c.new_path(); c.move_to(x, 34); c.line_to(x, 42); c.set_source_rgb(0.32, 0.22, 0.14); c.set_line_width(1.6); c.stroke()
    # дышло
    c.new_path(); c.move_to(34, 33); c.line_to(48, 30); c.set_source_rgb(0.4, 0.27, 0.14); c.set_line_width(1.3); c.stroke()
    # телега с тентом
    c.new_path(); c.rectangle(6, 26, 30, 9); grad(c, 6, 26, 6, 35, (0.62, 0.44, 0.24), (0.42, 0.28, 0.14)); ink(c)
    c.new_path(); c.move_to(7, 27); c.curve_to(8, 10, 34, 10, 35, 27); c.close_path(); grad(c, 7, 12, 35, 27, (0.96, 0.92, 0.8), (0.74, 0.68, 0.56)); ink(c)
    c.set_source_rgba(0.5, 0.42, 0.3, 0.6); c.set_line_width(0.7)
    for x in (14, 21, 28): c.move_to(x, 14); c.line_to(x, 27)
    c.stroke()
    wheel(c, 13, 37, 5.5); wheel(c, 30, 37, 5.5)
    s.write_to_png(os.path.join(OUT, "cart.png"))

def camel():
    s, c = surf(72, 52)
    shadow(c, 36, 48, 26, 3)
    for x, k in ((22, 0.92), (50, 1.0)):
        # ноги
        for dx in (-7, -3, 5, 9):
            c.new_path(); c.move_to(x + dx, 30); c.line_to(x + dx + 0.5, 46); c.set_source_rgb(0.55, 0.42, 0.26); c.set_line_width(1.8); c.stroke()
        # тело и горб
        c.new_path(); c.move_to(x - 11, 30); c.curve_to(x - 10, 18, x - 4, 14, x, 16); c.curve_to(x + 4, 12, x + 10, 18, x + 11, 28); c.curve_to(x + 6, 33, x - 6, 34, x - 11, 30); c.close_path()
        grad(c, x - 10, 14, x + 10, 32, (0.86 * k, 0.7 * k, 0.48 * k), (0.6 * k, 0.46 * k, 0.3 * k)); ink(c)
        # шея и голова
        c.new_path(); c.move_to(x + 9, 24); c.curve_to(x + 16, 22, x + 15, 12, x + 18, 9); c.line_to(x + 22, 10); c.line_to(x + 18, 14); c.curve_to(x + 17, 22, x + 14, 28, x + 9, 28); c.close_path()
        fill(c, (0.78 * k, 0.62 * k, 0.42 * k)); ink(c, 0.9)
        # вьюки
        c.new_path(); c.rectangle(x - 8, 18, 6, 9); grad(c, x - 8, 18, x - 2, 27, (0.7, 0.24, 0.18), (0.45, 0.14, 0.1)); ink(c, 0.8)
        c.new_path(); c.rectangle(x + 1, 17, 6, 9); grad(c, x + 1, 17, x + 7, 26, (0.3, 0.42, 0.6), (0.18, 0.26, 0.4)); ink(c, 0.8)
    c.new_path(); c.move_to(33, 14); c.line_to(40, 20); c.set_source_rgba(0.3, 0.2, 0.1, 0.8); c.set_line_width(0.8); c.stroke()
    s.write_to_png(os.path.join(OUT, "camel.png"))

os.makedirs(OUT, exist_ok=True)
cog(); barge(); cart(); camel(); print("ok")
