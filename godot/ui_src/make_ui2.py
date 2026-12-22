"""Оформление интерфейса «Столетий», вторая версия: тёмно-синие панели с золотыми рамками,
завитки в углах, золотые и тёмные кнопки, круглые медальоны, лента с гербом, знамя,
роза ветров, замки по краям, облака. Всё рисуется кодом (cairo), гладко, без пикселей.
Запуск: python3 ui_src/make_ui2.py → ui/v2_*.png
"""
import math
import os
import random
import cairocffi as cairo

OUT = os.path.join(os.path.dirname(__file__), "..", "ui")
NAVY0 = (0.055, 0.075, 0.115)
NAVY1 = (0.035, 0.045, 0.07)
GOLD_L = (1.0, 0.9, 0.58)
GOLD_M = (0.88, 0.68, 0.27)
GOLD_D = (0.5, 0.33, 0.08)
INK = (0.06, 0.04, 0.02)


def surf(w, h):
    s = cairo.ImageSurface(cairo.FORMAT_ARGB32, w, h)
    c = cairo.Context(s)
    c.set_line_join(cairo.LINE_JOIN_ROUND)
    c.set_line_cap(cairo.LINE_CAP_ROUND)
    return s, c


def save(s, name):
    s.write_to_png(os.path.join(OUT, "v2_%s.png" % name))


def rrect(c, x, y, w, h, r):
    c.new_path()
    c.arc(x + w - r, y + r, r, -math.pi / 2, 0)
    c.arc(x + w - r, y + h - r, r, 0, math.pi / 2)
    c.arc(x + r, y + h - r, r, math.pi / 2, math.pi)
    c.arc(x + r, y + r, r, math.pi, 3 * math.pi / 2)
    c.close_path()


def gold_grad(c, x0, y0, x1, y1, light=1.0):
    g = cairo.LinearGradient(x0, y0, x1, y1)
    g.add_color_stop_rgb(0, *[min(1, v * light) for v in GOLD_L])
    g.add_color_stop_rgb(0.45, *[min(1, v * light) for v in GOLD_M])
    g.add_color_stop_rgb(0.55, *[min(1, v * light) for v in GOLD_D])
    g.add_color_stop_rgb(1, *[min(1, v * light) for v in GOLD_M])
    return g


def gold_line(c, w, y0, y1, light=1.0):
    """Обвести текущий путь золотом: тёмная кайма, золотая полоса, светлый блик"""
    c.save()
    c.set_source_rgba(*INK, 0.9)
    c.set_line_width(w + 2)
    c.stroke_preserve()
    c.set_source(gold_grad(c, 0, y0, 0, y1, light))
    c.set_line_width(w)
    c.stroke_preserve()
    c.set_source_rgba(1, 0.97, 0.8, 0.35)
    c.set_line_width(max(0.6, w * 0.25))
    c.stroke()
    c.restore()


def navy_fill(c, y0, y1, a=0.97, top=NAVY0, bot=NAVY1):
    g = cairo.LinearGradient(0, y0, 0, y1)
    g.add_color_stop_rgba(0, *top, a)
    g.add_color_stop_rgba(1, *bot, a)
    c.set_source(g)
    c.fill_preserve()


def curl(c, x, y, sx, sy, size):
    """Золотой завиток в углу: sx, sy — куда смотрит (±1)"""
    c.save()
    c.translate(x, y)
    c.scale(sx, sy)
    c.new_path()
    c.move_to(0, size)
    c.curve_to(0, size * 0.3, size * 0.3, 0, size, 0)
    c.move_to(size * 0.35, size * 0.95)
    c.curve_to(size * 0.2, size * 0.5, size * 0.5, size * 0.25, size * 0.75, size * 0.5)
    c.curve_to(size * 0.85, size * 0.65, size * 0.65, size * 0.8, size * 0.55, size * 0.65)
    c.move_to(size * 0.95, size * 0.35)
    c.curve_to(size * 0.5, size * 0.2, size * 0.25, size * 0.5, size * 0.5, size * 0.75)
    c.restore()
    gold_line(c, 1.6, y - size, y + size)
    # ромбик-заклёпка
    c.save()
    c.translate(x, y)
    c.new_path()
    d = size * 0.22
    c.move_to(0, -d)
    c.line_to(d, 0)
    c.line_to(0, d)
    c.line_to(-d, 0)
    c.close_path()
    c.set_source(gold_grad(c, 0, -d, 0, d, 1.15))
    c.fill_preserve()
    c.set_source_rgba(*INK, 0.9)
    c.set_line_width(0.8)
    c.stroke()
    c.restore()


def panel(name, W, inset, r, curls=True, a=0.96):
    s, c = surf(W, W)
    x0, y0, w, h = inset, inset, W - 2 * inset, W - 2 * inset
    rrect(c, x0, y0, w, h, r)
    navy_fill(c, y0, y0 + h, a)
    c.new_path()
    # двойная рамка
    rrect(c, x0, y0, w, h, r)
    gold_line(c, 2.2, y0, y0 + h)
    rrect(c, x0 + 5, y0 + 5, w - 10, h - 10, max(2, r - 4))
    c.set_source_rgba(*GOLD_M, 0.55)
    c.set_line_width(0.9)
    c.stroke()
    if curls:
        k = inset + 3
        for (x, y, sx, sy) in [(k, k, 1, 1), (W - k, k, -1, 1), (k, W - k, 1, -1), (W - k, W - k, -1, -1)]:
            curl(c, x, y, sx, sy, inset * 1.7)
    save(s, name)


def button(name, W, H, kind):
    s, c = surf(W, H)
    x0, y0, w, h = 4, 3, W - 8, H - 6
    rrect(c, x0, y0, w, h, 6)
    if kind == "primary" or kind == "primary_hover":
        k = 1.12 if kind == "primary_hover" else 1.0
        g = cairo.LinearGradient(0, y0, 0, y0 + h)
        g.add_color_stop_rgb(0, min(1, 1.0 * k), min(1, 0.86 * k), min(1, 0.45 * k))
        g.add_color_stop_rgb(0.5, min(1, 0.86 * k), min(1, 0.62 * k), min(1, 0.2 * k))
        g.add_color_stop_rgb(1, 0.6 * k, 0.4 * k, 0.1 * k)
        c.set_source(g)
        c.fill_preserve()
        gold_line(c, 1.8, y0, y0 + h, 1.15)
        # блик сверху
        rrect(c, x0 + 4, y0 + 3, w - 8, h * 0.35, 4)
        c.set_source_rgba(1, 1, 0.9, 0.22)
        c.fill()
    else:
        top = {"normal": (0.09, 0.11, 0.16), "hover": (0.14, 0.16, 0.22), "pressed": (0.04, 0.05, 0.08), "disabled": (0.08, 0.08, 0.09)}[kind]
        bot = {"normal": (0.03, 0.035, 0.05), "hover": (0.06, 0.07, 0.1), "pressed": (0.08, 0.09, 0.12), "disabled": (0.05, 0.05, 0.05)}[kind]
        navy_fill(c, y0, y0 + h, 0.97, top, bot)
        c.new_path()
        rrect(c, x0, y0, w, h, 6)
        if kind == "disabled":
            c.set_source_rgba(0.45, 0.42, 0.36, 0.8)
            c.set_line_width(1.4)
            c.stroke()
        else:
            gold_line(c, 1.6, y0, y0 + h, 1.15 if kind == "hover" else 1.0)
            rrect(c, x0 + 3, y0 + 3, w - 6, h - 6, 4)
            c.set_source_rgba(*GOLD_M, 0.35)
            c.set_line_width(0.7)
            c.stroke()
    # концевые узоры: ромбики по бокам
    for x in (x0 + 1, x0 + w - 1):
        c.new_path()
        d = 3.2
        c.move_to(x, H / 2 - d)
        c.line_to(x + d, H / 2)
        c.line_to(x, H / 2 + d)
        c.line_to(x - d, H / 2)
        c.close_path()
        c.set_source(gold_grad(c, 0, H / 2 - d, 0, H / 2 + d, 1.1))
        c.fill_preserve()
        c.set_source_rgba(*INK, 0.9)
        c.set_line_width(0.7)
        c.stroke()
    save(s, "btn_" + name)


def bar(name, W, H, flip=False):
    """Верхняя (и нижняя) полоса: тёмно-синяя, снизу золотой кант с узором"""
    s, c = surf(W, H)
    c.save()
    if flip:
        c.translate(0, H)
        c.scale(1, -1)
    c.rectangle(0, 0, W, H - 8)
    navy_fill(c, 0, H, 0.97)
    c.new_path()
    c.move_to(0, H - 8)
    c.line_to(W, H - 8)
    gold_line(c, 2.4, H - 10, H - 6)
    c.move_to(0, H - 3)
    c.line_to(W, H - 3)
    c.set_source_rgba(*GOLD_M, 0.6)
    c.set_line_width(0.9)
    c.stroke()
    # ромбик в середине плитки
    c.new_path()
    d = 3.5
    c.move_to(W / 2, H - 8 - d)
    c.line_to(W / 2 + d, H - 8)
    c.line_to(W / 2, H - 8 + d)
    c.line_to(W / 2 - d, H - 8)
    c.close_path()
    c.set_source(gold_grad(c, 0, H - 12, 0, H - 4, 1.1))
    c.fill()
    c.restore()
    save(s, name)


def nav_active():
    W, H = 120, 34
    s, c = surf(W, H)
    c.new_path()
    c.move_to(2, 3)
    c.line_to(W - 16, 3)
    c.line_to(W - 3, H / 2)
    c.line_to(W - 16, H - 3)
    c.line_to(2, H - 3)
    c.close_path()
    g = cairo.LinearGradient(0, 0, W, 0)
    g.add_color_stop_rgba(0, 0.95, 0.75, 0.3, 0.95)
    g.add_color_stop_rgba(0.7, 0.7, 0.48, 0.14, 0.9)
    g.add_color_stop_rgba(1, 0.55, 0.36, 0.08, 0.9)
    c.set_source(g)
    c.fill_preserve()
    gold_line(c, 1.4, 3, H - 3, 1.2)
    save(s, "nav_active")


def tile():
    W = 40
    s, c = surf(W, W)
    rrect(c, 2, 2, W - 4, W - 4, 4)
    navy_fill(c, 2, W - 2, 0.9, (0.04, 0.05, 0.08), (0.07, 0.09, 0.13))
    c.new_path()
    rrect(c, 2, 2, W - 4, W - 4, 4)
    c.set_source_rgba(*GOLD_M, 0.75)
    c.set_line_width(1.1)
    c.stroke()
    save(s, "tile")


def card():
    W = 64
    s, c = surf(W, W)
    rrect(c, 3, 3, W - 6, W - 6, 5)
    navy_fill(c, 3, W - 3, 0.93, (0.06, 0.08, 0.12), (0.035, 0.045, 0.07))
    c.new_path()
    rrect(c, 3, 3, W - 6, W - 6, 5)
    c.set_source_rgba(*GOLD_M, 0.8)
    c.set_line_width(1.2)
    c.stroke()
    for (x, y) in [(3, 3), (W - 3, 3), (3, W - 3), (W - 3, W - 3)]:
        c.new_path()
        d = 3.4
        c.move_to(x, y - d)
        c.line_to(x + d, y)
        c.line_to(x, y + d)
        c.line_to(x - d, y)
        c.close_path()
        c.set_source(gold_grad(c, 0, y - d, 0, y + d, 1.1))
        c.fill()
    save(s, "card")


def medallion(name, red=False, size=48):
    s, c = surf(size, size)
    r = size / 2 - 2
    c.arc(size / 2, size / 2, r, 0, 2 * math.pi)
    g = cairo.RadialGradient(size / 2 - r * 0.3, size / 2 - r * 0.4, 1, size / 2, size / 2, r)
    if red:
        g.add_color_stop_rgb(0, 0.75, 0.2, 0.14)
        g.add_color_stop_rgb(1, 0.35, 0.05, 0.04)
    else:
        g.add_color_stop_rgb(0, 0.16, 0.19, 0.27)
        g.add_color_stop_rgb(1, 0.03, 0.04, 0.07)
    c.set_source(g)
    c.fill_preserve()
    gold_line(c, 2.6, 2, size - 2, 1.1)
    c.arc(size / 2, size / 2, r - 4, 0, 2 * math.pi)
    c.set_source_rgba(*GOLD_M, 0.5)
    c.set_line_width(0.8)
    c.stroke()
    save(s, name)


def pill(name, active):
    W, H = 44, 30
    s, c = surf(W, H)
    rrect(c, 2, 2, W - 4, H - 4, (H - 4) / 2)
    if active:
        g = cairo.LinearGradient(0, 2, 0, H - 2)
        g.add_color_stop_rgb(0, 1.0, 0.86, 0.45)
        g.add_color_stop_rgb(1, 0.66, 0.44, 0.12)
        c.set_source(g)
        c.fill_preserve()
    else:
        navy_fill(c, 2, H - 2, 0.95, (0.1, 0.12, 0.17), (0.03, 0.04, 0.06))
    gold_line(c, 1.4, 2, H - 2)
    save(s, name)


def notif():
    W, H = 96, 40
    s, c = surf(W, H)
    rrect(c, 3, 3, W - 6, H - 6, 8)
    g = cairo.LinearGradient(0, 3, 0, H - 3)
    g.add_color_stop_rgb(0, 0.72, 0.18, 0.12)
    g.add_color_stop_rgb(1, 0.38, 0.06, 0.04)
    c.set_source(g)
    c.fill_preserve()
    gold_line(c, 1.8, 3, H - 3, 1.1)
    save(s, "btn_notif")


def divider():
    W, H = 64, 10
    s, c = surf(W, H)
    c.move_to(0, H / 2)
    c.line_to(W, H / 2)
    c.set_source(gold_grad(c, 0, 3, 0, 7))
    c.set_line_width(1.2)
    c.stroke()
    c.new_path()
    d = 2.6
    c.move_to(W / 2, H / 2 - d)
    c.line_to(W / 2 + d, H / 2)
    c.line_to(W / 2, H / 2 + d)
    c.line_to(W / 2 - d, H / 2)
    c.close_path()
    c.set_source(gold_grad(c, 0, 2, 0, 8, 1.15))
    c.fill()
    save(s, "divider")


# ---------- значки (белые, их подкрашивает интерфейс) ----------

def icon(name, fn, size=48):
    s, c = surf(size, size)
    c.scale(size / 48.0, size / 48.0)
    c.set_source_rgb(1, 1, 1)
    fn(c)
    save(s, "ic_" + name)


def ic_play(c):
    c.move_to(16, 11)
    c.line_to(37, 24)
    c.line_to(16, 37)
    c.close_path()
    c.fill()


def ic_pause(c):
    c.rectangle(14, 11, 7, 26)
    c.rectangle(27, 11, 7, 26)
    c.fill()


def ic_ff(c):
    for x in (9, 24):
        c.move_to(x, 12)
        c.line_to(x + 15, 24)
        c.line_to(x, 36)
        c.close_path()
    c.fill()


def ic_gear(c):
    cx, cy = 24, 24
    c.new_path()
    for i in range(16):
        a = i * math.pi / 8
        r = 17 if i % 2 == 0 else 13
        a2 = a + math.pi / 16
        c.line_to(cx + math.cos(a - 0.12) * r, cy + math.sin(a - 0.12) * r)
        c.line_to(cx + math.cos(a2 - 0.12) * r, cy + math.sin(a2 - 0.12) * r)
    c.close_path()
    c.new_sub_path()
    c.arc_negative(cx, cy, 6, 0, -2 * math.pi)
    c.set_fill_rule(cairo.FILL_RULE_EVEN_ODD)
    c.fill()


def ic_full(c):
    c.set_line_width(4)
    for (x, y, dx, dy) in [(10, 10, 1, 1), (38, 10, -1, 1), (10, 38, 1, -1), (38, 38, -1, -1)]:
        c.move_to(x + dx * 10, y)
        c.line_to(x, y)
        c.line_to(x, y + dy * 10)
        c.move_to(x, y)
        c.line_to(x + dx * 8, y + dy * 8)
    c.stroke()


def ic_crown(c):
    c.move_to(8, 34)
    c.line_to(6, 14)
    c.line_to(16, 24)
    c.line_to(24, 10)
    c.line_to(32, 24)
    c.line_to(42, 14)
    c.line_to(40, 34)
    c.close_path()
    c.fill()
    c.rectangle(8, 36, 32, 4)
    c.fill()


def ic_exit(c):
    c.set_line_width(4)
    c.move_to(26, 10)
    c.line_to(10, 10)
    c.line_to(10, 38)
    c.line_to(26, 38)
    c.stroke()
    c.move_to(18, 24)
    c.line_to(40, 24)
    c.move_to(32, 16)
    c.line_to(40, 24)
    c.line_to(32, 32)
    c.stroke()


def ic_note(c):
    c.set_line_width(4)
    c.move_to(20, 34)
    c.line_to(20, 10)
    c.line_to(36, 6)
    c.line_to(36, 30)
    c.stroke()
    c.arc(15, 34, 6, 0, 2 * math.pi)
    c.fill()
    c.arc(31, 30, 6, 0, 2 * math.pi)
    c.fill()


def ic_speaker(c):
    c.move_to(8, 18)
    c.line_to(16, 18)
    c.line_to(26, 9)
    c.line_to(26, 39)
    c.line_to(16, 30)
    c.line_to(8, 30)
    c.close_path()
    c.fill()
    c.set_line_width(3)
    c.arc(26, 24, 8, -0.8, 0.8)
    c.stroke()
    c.arc(26, 24, 14, -0.8, 0.8)
    c.stroke()


def ic_bell(c):
    c.move_to(24, 7)
    c.curve_to(14, 7, 13, 18, 13, 26)
    c.line_to(9, 34)
    c.line_to(39, 34)
    c.line_to(35, 26)
    c.curve_to(35, 18, 34, 7, 24, 7)
    c.fill()
    c.arc(24, 38, 4, 0, 2 * math.pi)
    c.fill()


# ---------- большие украшения ----------

def emblem(c, cx, cy, s):
    """Герб «Столетий»: синий щит, золотая корона и два скрещённых меча"""
    c.save()
    c.translate(cx, cy)
    c.scale(s, s)
    c.new_path()
    c.move_to(-30, -34)
    c.line_to(30, -34)
    c.line_to(30, 4)
    c.curve_to(30, 26, 12, 38, 0, 44)
    c.curve_to(-12, 38, -30, 26, -30, 4)
    c.close_path()
    g = cairo.LinearGradient(0, -34, 0, 44)
    g.add_color_stop_rgb(0, 0.2, 0.34, 0.68)
    g.add_color_stop_rgb(1, 0.06, 0.12, 0.32)
    c.set_source(g)
    c.fill_preserve()
    gold_line(c, 3.5, -34, 44, 1.1)
    # мечи
    for sgn in (-1, 1):
        c.save()
        c.rotate(sgn * 0.6)
        c.new_path()
        c.rectangle(-2.2, -30, 4.4, 46)
        c.set_source_rgb(0.9, 0.92, 0.96)
        c.fill_preserve()
        c.set_source_rgba(*INK, 0.8)
        c.set_line_width(0.8)
        c.stroke()
        c.rectangle(-9, 12, 18, 4)
        c.set_source(gold_grad(c, 0, 12, 0, 16, 1.1))
        c.fill()
        c.rectangle(-2, 16, 4, 10)
        c.set_source_rgb(0.4, 0.22, 0.08)
        c.fill()
        c.restore()
    # корона
    c.new_path()
    c.move_to(-16, -2)
    c.line_to(-18, -20)
    c.line_to(-8, -11)
    c.line_to(0, -24)
    c.line_to(8, -11)
    c.line_to(18, -20)
    c.line_to(16, -2)
    c.close_path()
    c.set_source(gold_grad(c, 0, -24, 0, -2, 1.15))
    c.fill_preserve()
    c.set_source_rgba(*INK, 0.85)
    c.set_line_width(1.0)
    c.stroke()
    c.restore()


def ribbon_crest():
    W, H = 520, 150
    s, c = surf(W, H)
    # синяя лента
    for side in (-1, 1):
        c.save()
        c.translate(W / 2, 0)
        c.scale(side, 1)
        c.new_path()
        c.move_to(30, 62)
        c.curve_to(110, 52, 170, 74, 240, 66)
        c.line_to(258, 88)
        c.line_to(236, 104)
        c.curve_to(170, 110, 110, 92, 30, 104)
        c.close_path()
        g = cairo.LinearGradient(0, 60, 0, 106)
        g.add_color_stop_rgb(0, 0.22, 0.38, 0.75)
        g.add_color_stop_rgb(1, 0.07, 0.15, 0.4)
        c.set_source(g)
        c.fill_preserve()
        gold_line(c, 2.0, 60, 106)
        c.restore()
    # лавровые ветви
    for side in (-1, 1):
        for i in range(6):
            a = math.pi * (0.55 + i * 0.08)
            x = W / 2 + side * (46 + i * 9)
            y = 112 - i * 7
            c.save()
            c.translate(x, y)
            c.rotate(side * (0.9 - i * 0.15))
            c.new_path()
            c.save()
            c.scale(9, 3.6)
            c.arc(0, 0, 1, 0, 2 * math.pi)
            c.restore()
            c.set_source(gold_grad(c, 0, -4, 0, 4, 1.05))
            c.fill()
            c.restore()
    emblem(c, W / 2, 70, 1.25)
    save(s, "ribbon_crest")


def banner():
    W, H = 110, 230
    s, c = surf(W, H)
    c.new_path()
    c.rectangle(4, 6, W - 8, 8)
    c.set_source(gold_grad(c, 0, 6, 0, 14, 1.1))
    c.fill()
    c.new_path()
    c.move_to(12, 14)
    c.line_to(W - 12, 14)
    c.line_to(W - 12, H - 40)
    c.line_to(W / 2, H - 14)
    c.line_to(12, H - 40)
    c.close_path()
    g = cairo.LinearGradient(12, 0, W - 12, 0)
    g.add_color_stop_rgb(0, 0.08, 0.16, 0.42)
    g.add_color_stop_rgb(0.5, 0.18, 0.32, 0.66)
    g.add_color_stop_rgb(1, 0.06, 0.12, 0.34)
    c.set_source(g)
    c.fill_preserve()
    gold_line(c, 2.4, 14, H - 14)
    # бахрома
    for i in range(14):
        x = 14 + i * (W - 28) / 13.0
        y = H - 40 + (abs(x - W / 2) / (W / 2 - 12)) * -0 + (1 - abs(x - W / 2) / (W / 2 - 12)) * 26
        c.move_to(x, y - 2)
        c.line_to(x, y + 8)
    c.set_source_rgba(*GOLD_M, 0.9)
    c.set_line_width(1.6)
    c.stroke()
    emblem(c, W / 2, 92, 0.8)
    save(s, "banner")


def compass():
    S = 200
    s, c = surf(S, S)
    cx = cy = S / 2
    c.arc(cx, cy, 52, 0, 2 * math.pi)
    gold_line(c, 2.0, cy - 52, cy + 52)
    c.arc(cx, cy, 44, 0, 2 * math.pi)
    c.set_source_rgba(*GOLD_M, 0.6)
    c.set_line_width(1)
    c.stroke()
    for i in range(8):
        a = i * math.pi / 4 - math.pi / 2
        L = 74 if i % 2 == 0 else 46
        for half in (-1, 1):
            c.new_path()
            c.move_to(cx, cy)
            c.line_to(cx + math.cos(a) * L, cy + math.sin(a) * L)
            c.line_to(cx + math.cos(a + half * 0.35) * 14, cy + math.sin(a + half * 0.35) * 14)
            c.close_path()
            if half < 0:
                c.set_source(gold_grad(c, 0, cy - L, 0, cy + L, 1.15))
            else:
                c.set_source_rgb(*GOLD_D)
            c.fill_preserve()
            c.set_source_rgba(*INK, 0.7)
            c.set_line_width(0.7)
            c.stroke()
    c.arc(cx, cy, 5, 0, 2 * math.pi)
    c.set_source(gold_grad(c, 0, cy - 5, 0, cy + 5, 1.2))
    c.fill()
    c.select_font_face("serif", cairo.FONT_SLANT_NORMAL, cairo.FONT_WEIGHT_BOLD)
    c.set_font_size(15)
    for t, (dx, dy) in [("N", (0, -82)), ("S", (0, 92)), ("E", (86, 5)), ("W", (-86, 5))]:
        ext = c.text_extents(t)
        c.move_to(cx + dx - ext[2] / 2, cy + dy)
        c.text_path(t)
        c.set_source_rgb(*GOLD_L)
        c.fill_preserve()
        c.set_source_rgba(*INK, 0.8)
        c.set_line_width(0.6)
        c.stroke()
    save(s, "compass")


def castles():
    W, H = 420, 200
    rnd = random.Random(3)
    s, c = surf(W, H)
    # холм
    c.new_path()
    c.move_to(0, H)
    c.line_to(0, 140)
    c.curve_to(80, 120, 160, 128, 260, 150)
    c.curve_to(320, 162, 380, 178, W, 190)
    c.line_to(W, H)
    c.close_path()
    g = cairo.LinearGradient(0, 120, 0, H)
    g.add_color_stop_rgba(0, 0.05, 0.07, 0.1, 0.95)
    g.add_color_stop_rgba(1, 0.02, 0.03, 0.05, 1)
    c.set_source(g)
    c.fill()
    # башни
    towers = [(30, 70, 18), (62, 50, 22), (100, 82, 16), (130, 40, 26), (172, 74, 18), (205, 96, 14), (240, 112, 12)]
    for (x, top, w) in towers:
        base = 150
        c.new_path()
        c.rectangle(x, top, w, base - top)
        c.set_source_rgba(0.06, 0.08, 0.12, 1)
        c.fill()
        # шпиль
        c.move_to(x - 3, top)
        c.line_to(x + w / 2, top - w * 1.4)
        c.line_to(x + w + 3, top)
        c.close_path()
        c.set_source_rgba(0.08, 0.1, 0.15, 1)
        c.fill()
        # окна
        for k in range(rnd.randint(1, 3)):
            wy = top + 10 + k * 18
            if wy < base - 8:
                c.rectangle(x + w / 2 - 2, wy, 4, 6)
                c.set_source_rgba(1.0, 0.78, 0.35, 0.85)
                c.fill()
    # стена
    c.rectangle(20, 110, 240, 40)
    c.set_source_rgba(0.05, 0.07, 0.1, 1)
    c.fill()
    for x in range(20, 260, 10):
        c.rectangle(x, 104, 6, 7)
    c.fill()
    save(s, "castles")


def clouds():
    import numpy as np
    W, H = 512, 256
    rng = np.random.default_rng(7)
    w = rng.standard_normal((H, W))
    f = np.fft.fft2(w)
    fy = np.fft.fftfreq(H)[:, None]
    fx = np.fft.fftfreq(W)[None, :]
    k = np.sqrt(fx * fx + fy * fy) * 256
    k[0, 0] = 1
    n = np.real(np.fft.ifft2(f / k ** 2.3))
    n = (n - n.min()) / (n.max() - n.min())
    a = np.clip((n - 0.5) * 2.4, 0, 1) ** 1.2
    yy = np.linspace(0, 1, H)[:, None]
    a *= np.clip(1.0 - np.abs(yy - 0.5) * 1.6, 0, 1)
    img = np.zeros((H, W, 4), np.uint8)
    shade = 200 + 55 * np.clip(n, 0, 1)
    img[..., 0] = shade
    img[..., 1] = shade
    img[..., 2] = np.clip(shade + 10, 0, 255)
    img[..., 3] = (a * 200).astype(np.uint8)
    from PIL import Image
    Image.fromarray(img, "RGBA").save(os.path.join(OUT, "v2_clouds.png"))


def shield():
    """Рамка герба страны: снаружи щита — цвет верхней полосы, внутри — прозрачно (там флаг)"""
    W, H = 64, 72
    s, c = surf(W, H)
    def path(fresh=True):
        if fresh:
            c.new_path()
        c.move_to(6, 6)
        c.line_to(W - 6, 6)
        c.line_to(W - 6, 34)
        c.curve_to(W - 6, 54, W / 2 + 8, 62, W / 2, 68)
        c.curve_to(W / 2 - 8, 62, 6, 54, 6, 34)
        c.close_path()
    c.new_path()
    c.rectangle(0, 0, W, H)
    path(False)
    c.set_fill_rule(cairo.FILL_RULE_EVEN_ODD)
    g = cairo.LinearGradient(0, 0, 0, H)
    g.add_color_stop_rgb(0, *NAVY0)
    g.add_color_stop_rgb(1, *NAVY1)
    c.set_source(g)
    c.fill()
    c.set_fill_rule(cairo.FILL_RULE_WINDING)
    path()
    gold_line(c, 3.0, 6, 68, 1.1)
    save(s, "shield")


def main():
    shield()
    os.makedirs(OUT, exist_ok=True)
    panel("panel", 128, 10, 10)
    card()
    tile()
    for k in ["normal", "hover", "pressed", "disabled", "primary", "primary_hover"]:
        button(k, 96, 40, k)
    bar("topbar", 96, 56)
    bar("bottombar", 96, 56, flip=True)
    nav_active()
    medallion("round")
    medallion("round_red", red=True)
    pill("pill", False)
    pill("pill_on", True)
    notif()
    divider()
    for n, fn in [("play", ic_play), ("pause", ic_pause), ("ff", ic_ff), ("gear", ic_gear), ("full", ic_full),
                  ("crown", ic_crown), ("exit", ic_exit), ("note", ic_note), ("speaker", ic_speaker), ("bell", ic_bell)]:
        icon(n, fn)
    ribbon_crest()
    banner()
    compass()
    castles()
    clouds()
    print("ok")


if __name__ == "__main__":
    main()
