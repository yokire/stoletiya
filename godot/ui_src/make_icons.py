# Пиксельные рисунки «Столетий»: ресурсы, запасы, разделы, дипломатия, верхняя панель.
# Всё рисуется этим кодом по пикселям (объём, контур, блики), чужих картинок нет.
# Запуск: python3 make_icons.py (нужен Pillow). Картинки 24×24 ложатся в ../icons/,
# гербы окон 48×48 (медальон с рисунком) в ../icons/emblem_<раздел>.png.
import os

from PIL import Image, ImageDraw

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "icons")
N = 24
O = (26, 16, 8, 255)

R = {
    "gold": [(92, 62, 16), (168, 120, 30), (236, 190, 72), (255, 238, 160)],
    "wood": [(70, 40, 18), (120, 74, 34), (170, 112, 54), (214, 160, 96)],
    "bark": [(48, 28, 14), (86, 52, 26), (124, 80, 40), (160, 110, 60)],
    "cut": [(150, 98, 46), (204, 154, 92), (232, 192, 132), (248, 222, 170)],
    "stone": [(62, 60, 62), (106, 102, 98), (152, 146, 136), (200, 194, 180)],
    "iron": [(40, 44, 56), (74, 82, 98), (120, 130, 148), (186, 196, 210)],
    "steel": [(70, 78, 92), (140, 150, 166), (200, 208, 220), (250, 252, 255)],
    "silver": [(88, 94, 108), (150, 158, 172), (208, 214, 224), (248, 250, 255)],
    "wheat": [(128, 86, 22), (196, 146, 46), (236, 200, 92), (255, 238, 168)],
    "red": [(88, 18, 22), (154, 34, 38), (210, 72, 60), (252, 146, 120)],
    "green": [(22, 54, 22), (52, 108, 40), (110, 168, 64), (170, 214, 110)],
    "blue": [(20, 38, 78), (40, 78, 148), (78, 138, 208), (168, 210, 250)],
    "sea": [(18, 52, 70), (34, 96, 118), (70, 150, 168), (150, 210, 214)],
    "wine": [(52, 14, 40), (98, 28, 70), (150, 48, 100), (206, 112, 164)],
    "skin": [(110, 64, 38), (176, 118, 80), (226, 174, 132), (248, 214, 180)],
    "cloth": [(132, 120, 100), (196, 186, 164), (236, 230, 212), (255, 252, 240)],
    "fur": [(58, 34, 18), (108, 66, 34), (158, 104, 60), (204, 154, 102)],
    "horse": [(56, 32, 18), (104, 60, 30), (150, 92, 50), (194, 136, 86)],
    "paper": [(150, 120, 74), (206, 176, 120), (236, 214, 166), (252, 240, 206)],
    "purple": [(44, 22, 70), (82, 44, 128), (130, 80, 190), (196, 160, 240)],
    "dark": [(24, 20, 16), (44, 36, 28), (70, 58, 44), (104, 88, 66)],
    "teal": [(14, 60, 60), (24, 110, 104), (60, 170, 156), (150, 230, 210)],
    "orange": [(110, 46, 10), (190, 90, 20), (238, 146, 46), (255, 206, 120)],
    "pink": [(110, 40, 56), (190, 86, 104), (236, 140, 150), (255, 204, 210)],
    "salt": [(150, 150, 156), (200, 202, 208), (236, 238, 242), (255, 255, 255)],
}


class Can:
    def __init__(self, n=N):
        self.n = n
        self.im = Image.new("RGBA", (n, n), (0, 0, 0, 0))

    def shape(self, draw, ramp, light=0.38, dark=0.72, edges=True, hi=None):
        """Фигура с объёмом: свет сверху слева, тень снизу справа, край светлее/темнее."""
        m = Image.new("L", (self.n, self.n), 0)
        draw(ImageDraw.Draw(m))
        mp = m.load()
        pts = [(x, y) for y in range(self.n) for x in range(self.n) if mp[x, y]]
        if not pts:
            return
        xs = [p[0] for p in pts]
        ys = [p[1] for p in pts]
        x0, x1, y0, y1 = min(xs), max(xs), min(ys), max(ys)
        span = max(1, (x1 - x0) + (y1 - y0))
        rp = R[ramp] if isinstance(ramp, str) else ramp
        for x, y in pts:
            t = ((x - x0) + (y - y0)) / span
            c = rp[2] if t < light else (rp[0] if t > dark else rp[1])
            if edges:
                def inside(a, b):
                    return 0 <= a < self.n and 0 <= b < self.n and mp[a, b]
                if not inside(x, y - 1) or not inside(x - 1, y):
                    c = rp[3] if len(rp) > 3 and t < 0.6 else rp[2]
                if not inside(x, y + 1) or not inside(x + 1, y):
                    c = rp[0]
            self.im.putpixel((x, y), c + (255,))
        if hi:
            for p in hi:
                self.dot(p[0], p[1], rp[3] if len(rp) > 3 else rp[2])

    def poly(self, pts, ramp, **kw):
        self.shape(lambda d: d.polygon(pts, fill=255), ramp, **kw)

    def ell(self, box, ramp, **kw):
        self.shape(lambda d: d.ellipse(box, fill=255), ramp, **kw)

    def rect(self, box, ramp, **kw):
        self.shape(lambda d: d.rectangle(box, fill=255), ramp, **kw)

    def line(self, pts, col, w=1):
        ImageDraw.Draw(self.im).line(pts, fill=(col if len(col) == 4 else col + (255,)), width=w)

    def dot(self, x, y, col):
        if 0 <= x < self.n and 0 <= y < self.n:
            self.im.putpixel((x, y), col if len(col) == 4 else col + (255,))

    def outline(self):
        src = self.im.copy()
        sp = src.load()
        for y in range(self.n):
            for x in range(self.n):
                if sp[x, y][3]:
                    continue
                for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                    a, b = x + dx, y + dy
                    if 0 <= a < self.n and 0 <= b < self.n and sp[a, b][3] > 0 and sp[a, b] != O:
                        self.im.putpixel((x, y), O)
                        break
        return self


ICONS = {}


def icon(name):
    def deco(fn):
        ICONS[name] = fn
        return fn
    return deco


# ---------- Запасы и ресурсы ----------

@icon("grain")
def _(c):
    # сноп пшеницы с перевязью
    for i, dx in enumerate([-5, -2, 1, 4]):
        c.line([(11 + dx // 2, 21), (11 + dx, 8)], R["wheat"][1], 1)
    for i, (x, y) in enumerate([(5, 4), (8, 2), (11, 1), (14, 2), (17, 4)]):
        c.ell((x - 2, y, x + 2, y + 6), "wheat")
        c.dot(x, y + 2, R["wheat"][0])
        c.dot(x - 1, y + 4, R["wheat"][0])
    c.rect((6, 14, 16, 21), "wheat")
    for y in (15, 17, 19):
        c.line([(7, y), (15, y)], R["wheat"][0])
    c.rect((6, 12, 16, 13), "red")


@icon("wood")
def _(c):
    # поленница: три бревна, светлые спилы с кольцами
    for (x, y) in [(2, 13), (11, 13), (6, 5)]:
        c.poly([(x + 4, y), (x + 12, y - 2), (x + 13, y + 6), (x + 5, y + 9)], "bark")
        c.ell((x, y, x + 9, y + 9), "cut")
        c.shape(lambda d, x=x, y=y: d.ellipse((x + 2, y + 2, x + 7, y + 7), outline=255), "wood", edges=False, light=0.9)
        c.dot(x + 4, y + 4, R["wood"][0])


@icon("stone")
def _(c):
    c.poly([(2, 21), (4, 13), (11, 12), (12, 21)], "stone")
    c.poly([(11, 21), (12, 11), (20, 12), (22, 21)], "stone")
    c.poly([(6, 12), (8, 4), (16, 3), (17, 12)], "stone")
    c.line([(4, 17), (8, 16)], R["stone"][0])
    c.line([(15, 16), (19, 17)], R["stone"][0])
    c.line([(10, 7), (13, 8)], R["stone"][0])


@icon("iron")
def _(c):
    # слитки железа
    c.poly([(2, 20), (5, 14), (13, 14), (14, 20)], "iron", hi=[(6, 15), (7, 15)])
    c.poly([(10, 20), (13, 14), (21, 14), (22, 20)], "iron", hi=[(14, 15), (15, 15)])
    c.poly([(6, 13), (9, 7), (17, 7), (18, 13)], "iron", hi=[(10, 8), (11, 8)])


@icon("horses")
def _(c):
    # голова коня в профиль
    c.poly([(7, 22), (9, 12), (6, 9), (3, 13), (2, 11), (6, 4), (10, 2), (15, 4), (19, 10), (20, 22)], "horse")
    c.poly([(10, 2), (12, 0), (13, 4)], "horse")
    c.poly([(14, 3), (20, 8), (22, 18), (19, 21), (17, 10)], "dark", edges=False)
    c.dot(8, 6, (20, 12, 6))
    c.dot(3, 11, R["horse"][0])
    c.line([(5, 9), (9, 10)], R["red"][1])


@icon("swords")
def _(c):
    # два скрещённых меча
    for flip in (False, True):
        def X(x):
            return 23 - x if flip else x
        c.poly([(X(3), 2), (X(5), 2), (X(16), 13), (X(14), 15), (X(3), 4)], "steel")
        c.poly([(X(13), 17), (X(17), 13), (X(19), 15), (X(15), 19)], "gold")
        c.poly([(X(17), 18), (X(18), 17), (X(21), 20), (X(20), 21)], "wood")
        c.ell((X(20) - 1, 20, X(20) + 2, 23) if not flip else (X(20) - 2, 20, X(20) + 1, 23), "gold")


@icon("weapons")
def _(c):
    # лук и копьё
    c.line([(4, 22), (19, 3)], R["wood"][1], 2)
    c.poly([(18, 1), (23, 0), (21, 5), (17, 5)], "steel")
    c.shape(lambda d: d.arc((2, 2, 16, 22), 100, 260, fill=255, width=2), "wood")
    c.line([(7, 3), (7, 21)], (230, 224, 200))


@icon("gold")
def _(c):
    # горка золотых монет
    for (x, y) in [(3, 15), (10, 16), (6, 10), (13, 10), (9, 4)]:
        c.ell((x, y, x + 8, y + 6), "gold")
        c.line([(x + 2, y + 2), (x + 6, y + 2)], R["gold"][0])
    c.dot(11, 5, R["gold"][3])


@icon("silver")
def _(c):
    c.poly([(2, 20), (5, 14), (13, 14), (14, 20)], "silver", hi=[(6, 15), (7, 15)])
    c.poly([(10, 20), (13, 14), (21, 14), (22, 20)], "silver", hi=[(14, 15), (15, 15)])
    c.poly([(6, 13), (9, 7), (17, 7), (18, 13)], "silver", hi=[(10, 8), (11, 8)])
    c.dot(19, 4, (255, 255, 255))
    c.dot(18, 5, (255, 255, 255))
    c.dot(20, 5, (255, 255, 255))
    c.dot(19, 6, (255, 255, 255))


@icon("diamond")
def _(c):
    c.poly([(5, 4), (18, 4), (22, 9), (11, 22), (1, 9)], "blue")
    c.poly([(1, 9), (22, 9), (11, 22)], "teal", edges=False, light=0.1, dark=0.6)
    c.line([(5, 4), (8, 9), (11, 4), (15, 9), (18, 4)], R["blue"][3])
    c.line([(8, 9), (11, 21)], R["blue"][0])
    c.line([(15, 9), (11, 21)], R["blue"][0])
    c.dot(7, 6, (255, 255, 255))


@icon("salt")
def _(c):
    # миска с солью
    c.ell((4, 5, 19, 14), "salt")
    for (x, y) in [(8, 7), (12, 6), (15, 8), (10, 10)]:
        c.dot(x, y, (255, 255, 255))
    c.shape(lambda d: d.chord((1, 2, 22, 22), 0, 180, fill=255), "wood")
    c.rect((1, 11, 22, 12), "wood", edges=False, light=0.9)


@icon("spices")
def _(c):
    # мешочек с красной пряностью
    c.poly([(4, 22), (3, 14), (7, 8), (16, 8), (20, 14), (19, 22)], "cloth")
    c.ell((6, 4, 17, 11), "orange")
    c.ell((8, 3, 15, 7), "red")
    c.line([(6, 10), (17, 10)], R["red"][0], 2)
    c.dot(11, 16, R["orange"][1])
    c.dot(14, 18, R["orange"][1])
    c.dot(8, 18, R["orange"][1])


@icon("silk")
def _(c):
    # рулон шёлка
    c.poly([(7, 4), (21, 4), (21, 15), (7, 15)], "purple")
    c.poly([(7, 13), (21, 13), (16, 22), (3, 22)], "pink")
    c.ell((2, 3, 10, 16), "purple")
    c.ell((4, 7, 8, 12), "purple", edges=False, light=0.9)
    c.line([(12, 6), (19, 6)], R["purple"][3])


@icon("wine")
def _(c):
    # кувшин и гроздь
    c.ell((2, 8, 13, 22), "wine")
    c.rect((5, 3, 10, 9), "wine")
    c.rect((4, 2, 11, 3), "wood")
    c.shape(lambda d: d.arc((9, 7, 15, 16), 270, 90, fill=255, width=2), "wine")
    for (x, y) in [(14, 10), (18, 10), (16, 13), (20, 13), (14, 16), (18, 16), (16, 19)]:
        c.ell((x - 2, y - 2, x + 2, y + 2), "purple")
    c.poly([(16, 4), (21, 6), (17, 8)], "green")
    c.dot(5, 12, R["wine"][3])


@icon("furs")
def _(c):
    # растянутая шкура
    c.poly([(5, 2), (9, 5), (15, 5), (19, 2), (19, 8), (22, 12), (18, 14), (18, 20), (14, 22),
            (10, 22), (6, 20), (6, 14), (2, 12), (5, 8)], "fur")
    for (x, y) in [(10, 9), (14, 11), (11, 15), (13, 18)]:
        c.dot(x, y, R["fur"][0])
        c.dot(x + 1, y, R["fur"][0])


@icon("fish")
def _(c):
    c.poly([(1, 12), (6, 6), (14, 5), (18, 10), (23, 5), (21, 12), (23, 19), (18, 14), (14, 19), (6, 18)], "sea")
    c.poly([(9, 5), (13, 2), (14, 6)], "sea")
    c.dot(5, 10, (12, 12, 12))
    c.line([(9, 9), (9, 15)], R["sea"][0])
    c.line([(12, 9), (13, 11)], R["sea"][3])

@icon("ore")
def _(c):
    # куча руды с рыжими прожилками
    c.poly([(1, 21), (4, 13), (9, 9), (15, 10), (20, 14), (22, 21)], "stone")
    for (x, y) in [(6, 16), (11, 13), (15, 17), (9, 19), (17, 12)]:
        c.rect((x, y, x + 2, y + 1), "orange", edges=False, light=0.9)
    c.poly([(7, 9), (10, 4), (14, 6), (13, 10)], "stone")


@icon("flour")
def _(c):
    # мешок муки с белой горкой
    c.poly([(4, 22), (3, 12), (7, 7), (16, 7), (20, 12), (19, 22)], "cloth")
    c.ell((7, 3, 16, 10), "salt")
    c.line([(6, 8), (17, 8)], R["wood"][1], 1)
    c.line([(8, 14), (15, 14)], R["cloth"][0], 1)


@icon("planks")
def _(c):
    for i, y in enumerate([15, 10, 5]):
        c.poly([(2 + i, y + 4), (17 + i, y), (21 + i - 1, y + 2), (6 + i, y + 6)], "wood")
        c.line([(4 + i, y + 4), (18 + i, y + 1)], R["wood"][3], 1)


@icon("cloth")
def _(c):
    # рулон сукна
    c.poly([(6, 5), (21, 5), (21, 16), (6, 16)], "red")
    c.poly([(6, 14), (21, 14), (17, 22), (2, 22)], "red")
    c.ell((1, 4, 10, 17), "red")
    c.ell((4, 8, 7, 13), "red", edges=False, light=0.0, dark=0.0)
    c.line([(11, 8), (19, 8)], R["red"][3], 1)


@icon("leather")
def _(c):
    c.poly([(3, 4), (8, 6), (15, 5), (20, 3), (21, 10), (19, 20), (13, 22), (6, 20), (2, 12)], "wood")
    c.line([(6, 9), (17, 8)], R["wood"][0], 1)
    c.line([(5, 15), (17, 16)], R["wood"][0], 1)


@icon("bread")
def _(c):
    c.ell((2, 8, 21, 20), "wheat")
    for x in (6, 11, 16):
        c.line([(x, 10), (x - 2, 15)], R["wheat"][0], 1)
    c.dot(5, 10, R["wheat"][3])


@icon("clothes")
def _(c):
    # рубаха с поясом
    c.poly([(7, 2), (16, 2), (22, 7), (19, 11), (17, 9), (17, 22), (6, 22), (6, 9), (4, 11), (1, 7)], "blue")
    c.poly([(9, 2), (14, 2), (11, 6)], "cloth")
    c.rect((6, 14, 17, 15), "wood")
    c.dot(11, 15, R["gold"][2])


@icon("tools")
def _(c):
    # молоток и клещи крест-накрест
    c.line([(4, 21), (17, 6)], R["wood"][1], 2)
    c.poly([(13, 2), (21, 9), (19, 11), (11, 4)], "iron")
    c.line([(19, 21), (8, 8)], R["iron"][2], 2)
    c.line([(21, 19), (10, 6)], R["iron"][1], 1)
    c.ell((6, 5, 10, 9), "iron")


@icon("wool")
def _(c):
    for (x, y) in [(3, 10), (9, 6), (14, 9), (7, 13), (13, 14)]:
        c.ell((x, y, x + 8, y + 8), "salt")
    c.line([(18, 18), (22, 22)], R["wood"][1], 1)


@icon("hides")
def _(c):
    c.poly([(5, 2), (9, 5), (15, 5), (19, 2), (19, 8), (22, 12), (18, 14), (18, 20), (14, 22),
            (10, 22), (6, 20), (6, 14), (2, 12), (5, 8)], "fur")
    c.poly([(9, 8), (15, 8), (16, 17), (8, 17)], "wheat", edges=False, light=0.2)


@icon("grapes")
def _(c):
    for (x, y) in [(8, 7), (13, 7), (6, 11), (11, 11), (16, 11), (8, 15), (13, 15), (11, 19)]:
        c.ell((x - 3, y - 3, x + 2, y + 2), "purple")
    c.poly([(11, 1), (16, 2), (12, 4)], "green")
    c.line([(11, 1), (11, 5)], R["wood"][1], 1)


@icon("ships")
def _(c):
    c.poly([(1, 15), (22, 15), (18, 21), (5, 21)], "wood")
    c.line([(11, 15), (11, 2)], R["wood"][0], 1)
    c.poly([(5, 4), (11, 3), (11, 13), (4, 12)], "cloth")
    c.poly([(12, 3), (19, 4), (19, 12), (12, 13)], "cloth")
    c.poly([(11, 1), (15, 2), (11, 3)], "red")
    c.line([(2, 22), (21, 22)], R["sea"][2], 1)


# ---------- Верхняя панель ----------

@icon("coins")
def _(c):
    for i in range(5):
        c.ell((3, 17 - i * 3, 13, 22 - i * 3), "gold")
    for i in range(3):
        c.ell((11, 17 - i * 3, 21, 22 - i * 3), "gold")
    c.dot(7, 6, R["gold"][3])


@icon("people")
def _(c):
    c.ell((12, 3, 19, 10), "skin")
    c.poly([(10, 22), (11, 13), (15, 11), (19, 12), (22, 22)], "blue")
    c.ell((4, 6, 11, 13), "skin")
    c.poly([(2, 22), (3, 16), (7, 14), (11, 15), (13, 22)], "red")
    c.rect((4, 5, 11, 7), "wood")


@icon("army")
def _(c):
    # шлем с плюмажем
    c.poly([(11, 1), (14, 0), (15, 5), (12, 6)], "red")
    c.poly([(4, 20), (4, 10), (7, 5), (16, 5), (19, 10), (19, 20), (14, 22), (9, 22)], "steel")
    c.rect((6, 11, 17, 12), "dark", edges=False, light=0)
    c.rect((11, 12, 12, 19), "dark", edges=False, light=0)
    c.line([(4, 9), (19, 9)], R["gold"][2])


@icon("order")
def _(c):
    # весы правосудия
    c.rect((11, 3, 12, 19), "gold")
    c.poly([(6, 22), (17, 22), (15, 19), (8, 19)], "gold")
    c.rect((2, 5, 21, 6), "gold")
    c.line([(4, 6), (2, 12)], R["gold"][1])
    c.line([(4, 6), (7, 12)], R["gold"][1])
    c.line([(19, 6), (16, 12)], R["gold"][1])
    c.line([(19, 6), (22, 12)], R["gold"][1])
    c.shape(lambda d: d.chord((1, 9, 8, 16), 0, 180, fill=255), "gold")
    c.shape(lambda d: d.chord((15, 9, 22, 16), 0, 180, fill=255), "gold")
    c.ell((10, 1, 13, 4), "red")


@icon("mood")
def _(c):
    # улыбающееся солнце-лицо (настроение народа)
    for (a, b) in [(11, 0), (11, 21), (0, 11), (21, 11), (3, 3), (18, 3), (3, 18), (18, 18)]:
        c.rect((a, b, a + 2, b + 2), "orange")
    c.ell((4, 4, 19, 19), "wheat")
    c.dot(8, 9, O[:3])
    c.dot(15, 9, O[:3])
    c.line([(8, 14), (10, 16), (13, 16), (15, 14)], O[:3])
    c.dot(7, 12, R["red"][2])
    c.dot(16, 12, R["red"][2])


@icon("income")
def _(c):
    # монета и зелёная стрелка вверх
    c.ell((1, 7, 15, 21), "gold")
    c.shape(lambda d: d.ellipse((4, 10, 12, 18), outline=255), "gold", edges=False, light=0.0, dark=0.0)
    c.rect((7, 12, 9, 16), "gold", edges=False, light=0.0, dark=0.0)
    c.poly([(12, 9), (17, 1), (23, 9)], "green")
    c.rect((15, 9, 19, 16), "green")


@icon("region")
def _(c):
    # клочок земли с флажком
    c.poly([(1, 18), (4, 12), (10, 11), (14, 13), (21, 12), (23, 17), (18, 22), (6, 22)], "green")
    c.line([(5, 17), (9, 16)], R["green"][0])
    c.line([(14, 18), (18, 17)], R["green"][0])
    c.rect((11, 2, 12, 14), "wood")
    c.poly([(13, 2), (21, 4), (13, 8)], "red")


@icon("date")
def _(c):
    # песочные часы
    c.rect((4, 1, 19, 3), "wood")
    c.rect((4, 20, 19, 22), "wood")
    c.poly([(6, 4), (17, 4), (13, 12), (17, 19), (6, 19), (10, 12)], "cloth", edges=True)
    c.poly([(8, 6), (15, 6), (12, 11), (11, 11)], "wheat")
    c.poly([(11, 13), (12, 13), (16, 19), (7, 19)], "wheat")


@icon("relation")
def _(c):
    c.shape(lambda d: (d.ellipse((2, 4, 12, 14), fill=255), d.ellipse((11, 4, 21, 14), fill=255),
                       d.polygon([(3, 11), (20, 11), (11, 21)], fill=255)), "red", hi=[(5, 6), (6, 6), (5, 7)])


# ---------- Разделы (кнопки верхней панели) ----------

@icon("build")
def _(c):
    # молот над домиком
    c.rect((4, 12, 17, 22), "cloth")
    c.poly([(2, 13), (10, 5), (19, 13)], "red")
    c.rect((9, 16, 12, 22), "wood")
    c.line([(14, 10), (22, 2)], R["wood"][1], 2)
    c.poly([(17, 1), (21, 0), (23, 3), (21, 6), (19, 4)], "iron")


@icon("journal")
def _(c):
    # раскрытая книга с закладкой
    c.poly([(1, 6), (11, 4), (11, 21), (1, 21)], "paper")
    c.poly([(12, 4), (22, 6), (22, 21), (12, 21)], "paper")
    c.rect((11, 4, 12, 21), "wood")
    for y in (8, 11, 14, 17):
        c.line([(3, y), (9, y)], R["paper"][0])
        c.line([(14, y), (20, y)], R["paper"][0])
    c.poly([(17, 2), (20, 2), (20, 10), (18, 8), (17, 10)], "red")


@icon("economy")
def _(c):
    # кошель с монетами
    c.poly([(4, 22), (2, 15), (6, 9), (17, 9), (21, 15), (19, 22)], "wood")
    c.poly([(7, 9), (5, 4), (9, 6), (12, 3), (15, 6), (18, 4), (16, 9)], "wood")
    c.rect((6, 8, 17, 9), "gold")
    c.ell((8, 13, 15, 20), "gold")
    c.dot(11, 16, R["gold"][0])


@icon("army_tab")
def _(c):
    # щит и мечи
    for flip in (False, True):
        def X(x):
            return 23 - x if flip else x
        c.line([(X(2), 2), (X(17), 17)], R["steel"][2], 2)
        c.poly([(X(15), 19), (X(19), 15), (X(20), 16), (X(16), 20)], "gold")
    c.poly([(6, 6), (17, 6), (17, 13), (11, 20), (6, 13)], "red")
    c.rect((11, 7, 12, 18), "gold", edges=False, light=0.9)
    c.rect((7, 10, 16, 11), "gold", edges=False, light=0.9)


@icon("news")
def _(c):
    # свиток с печатью
    c.rect((5, 4, 19, 19), "paper")
    c.ell((2, 2, 7, 7), "paper")
    c.ell((17, 16, 22, 21), "paper")
    for y in (8, 11, 14):
        c.line([(8, y), (17, y)], R["paper"][0])
    c.ell((13, 14, 19, 20), "red")
    c.dot(15, 16, R["red"][3])


@icon("diplomacy")
def _(c):
    # рукопожатие
    c.poly([(0, 9), (5, 7), (8, 9), (8, 14), (3, 15), (0, 14)], "blue")
    c.poly([(23, 9), (18, 7), (15, 9), (15, 14), (20, 15), (23, 14)], "red")
    c.poly([(7, 9), (12, 7), (17, 9), (17, 14), (13, 17), (8, 15)], "skin")
    c.line([(10, 11), (14, 14)], R["skin"][0])
    c.line([(12, 10), (15, 12)], R["skin"][0])


@icon("realm")
def _(c):
    # корона
    c.poly([(2, 19), (2, 7), (7, 12), (11, 4), (16, 12), (21, 7), (21, 19)], "gold")
    c.rect((2, 17, 21, 21), "gold")
    for (x, col) in [(6, "red"), (11, "blue"), (16, "green")]:
        c.ell((x, 15, x + 2, 17), col)
    for (x, y) in [(2, 5), (11, 2), (21, 5)]:
        c.ell((x - 1, y, x + 1, y + 2), "gold")


@icon("menu")
def _(c):
    # шестерня
    import math
    pts = []
    for i in range(16):
        a = i * math.pi / 8
        r = 10.5 if i % 2 == 0 else 7.5
        pts.append((11.5 + r * math.cos(a), 11.5 + r * math.sin(a)))
    c.poly(pts, "gold")
    c.ell((8, 8, 15, 15), "dark", edges=False, light=0)


# ---------- Дипломатия ----------

@icon("war")
def _(c):
    ICONS["swords"](c)
    c.poly([(9, 18), (11, 14), (13, 18), (11, 22)], "red")


@icon("alliance")
def _(c):
    # два щита рядом
    c.poly([(1, 4), (11, 4), (11, 12), (6, 20), (1, 12)], "blue")
    c.poly([(12, 4), (22, 4), (22, 12), (17, 20), (12, 12)], "gold")
    c.rect((5, 6, 6, 14), "cloth", edges=False, light=0.9)
    c.rect((16, 6, 17, 14), "red", edges=False, light=0.9)
    c.rect((7, 1, 16, 3), "dark", edges=False, light=0.9)


@icon("peace")
def _(c):
    # оливковая ветвь
    c.line([(3, 21), (20, 3)], R["wood"][1], 1)
    for (x, y, s) in [(6, 15, 1), (9, 12, -1), (11, 10, 1), (14, 7, -1), (16, 5, 1), (8, 18, -1)]:
        c.ell((x - 2 + 2 * s, y - 4, x + 3 + 2 * s, y), "green")
    c.ell((12, 15, 16, 19), "green")
    c.ell((17, 10, 21, 14), "green")


@icon("trade")
def _(c):
    # весы с монетой и мешком
    ICONS["order"](c)


@icon("pact")
def _(c):
    # грамота с печатью
    c.poly([(3, 3), (18, 3), (20, 20), (5, 20)], "paper")
    for y in (7, 10, 13):
        c.line([(6, y), (16, y)], R["paper"][0])
    c.line([(16, 18), (21, 23)], R["red"][1], 2)
    c.ell((12, 13, 20, 21), "red")
    c.dot(15, 15, R["red"][3])


@icon("gift")
def _(c):
    # сундук с золотом
    c.rect((2, 11, 21, 21), "wood")
    c.shape(lambda d: d.chord((2, 4, 21, 17), 180, 360, fill=255), "wood")
    c.rect((2, 10, 21, 12), "gold")
    c.rect((10, 9, 13, 15), "gold")
    for x in (3, 20):
        c.rect((x, 6, x + 0, 21), "gold", edges=False)
    c.dot(11, 13, O[:3])


@icon("spy")
def _(c):
    # глаз в капюшоне
    c.poly([(2, 22), (4, 10), (11, 2), (19, 10), (21, 22)], "dark")
    c.ell((6, 10, 17, 18), "cloth")
    c.ell((9, 11, 14, 17), "teal")
    c.ell((10, 12, 13, 15), "dark", edges=False, light=0)
    c.dot(11, 12, (255, 255, 255))


@icon("tribute")
def _(c):
    ICONS["economy"](c)


@icon("marriage")
def _(c):
    c.shape(lambda d: d.ellipse((1, 7, 13, 19), outline=255, width=2), "gold")
    c.shape(lambda d: d.ellipse((10, 7, 22, 19), outline=255, width=2), "gold")
    c.poly([(5, 7), (7, 3), (9, 7)], "blue")


@icon("neighbor")
def _(c):
    # две башни рядом
    c.rect((2, 8, 9, 21), "stone")
    c.rect((14, 8, 21, 21), "stone")
    for x in (2, 6, 14, 18):
        c.rect((x, 5, x + 2, 7), "stone")
    c.rect((9, 14, 14, 21), "stone")
    c.rect((5, 16, 6, 21), "dark", edges=False, light=0)
    c.rect((17, 16, 18, 21), "dark", edges=False, light=0)
    c.poly([(5, 0), (9, 2), (5, 4)], "blue")
    c.poly([(17, 0), (21, 2), (17, 4)], "red")


@icon("world")
def _(c):
    c.ell((1, 1, 22, 22), "sea")
    c.poly([(5, 6), (10, 4), (12, 8), (8, 12), (5, 11)], "green")
    c.poly([(13, 12), (18, 10), (20, 15), (15, 19), (12, 17)], "green")
    c.poly([(14, 4), (17, 5), (16, 7)], "green")


@icon("bloc")
def _(c):
    ICONS["alliance"](c)


# ---------- Торговые пути ----------

@icon("route_ship")
def _(c):
    # торговый когг: пузатый корпус с кормовой надстройкой, парус надут ветром, мачта видна
    c.poly([(1, 14), (22, 14), (19, 20), (4, 20)], "wood")
    c.rect((16, 11, 21, 14), "wood")
    c.line([(3, 17), (20, 17)], R["wood"][0])
    c.poly([(5, 3), (17, 3), (19, 7), (18, 12), (11, 13), (4, 12), (3, 7)], "cloth")
    c.line([(4, 8), (18, 8)], R["red"][1])
    c.line([(4, 9), (18, 9)], R["red"][2])
    c.line([(11, 1), (11, 14)], R["bark"][0], 1)
    c.line([(5, 3), (17, 3)], R["bark"][0], 1)
    c.poly([(11, 0), (16, 1), (11, 2)], "red", edges=False)
    c.line([(1, 21), (22, 21)], R["sea"][2])


@icon("route_camel")
def _(c):
    # верблюд с тюками
    c.ell((5, 8, 17, 15), "horse")
    c.ell((8, 5, 13, 10), "horse")
    c.poly([(16, 10), (19, 4), (21, 4), (21, 6), (19, 7), (18, 12)], "horse")
    for x in (6, 9, 13, 16):
        c.rect((x, 14, x + 1, 21), "horse", edges=False)
    c.rect((5, 10, 8, 14), "red")
    c.rect((14, 10, 16, 13), "cloth")
    c.line([(5, 9), (17, 9)], R["wheat"][2])


@icon("route_cart")
def _(c):
    # повозка с бочкой и мешком, впереди лошадка
    c.rect((2, 11, 14, 15), "wood")
    c.ell((3, 5, 9, 11), "wood")
    c.line([(3, 8), (9, 8)], R["bark"][0])
    c.ell((9, 6, 14, 11), "cloth")
    c.ell((3, 14, 8, 19), "bark")
    c.ell((9, 14, 14, 19), "bark")
    c.dot(5, 16, R["iron"][3])
    c.dot(11, 16, R["iron"][3])
    c.ell((15, 9, 21, 14), "horse")
    c.poly([(19, 10), (21, 5), (23, 6), (22, 11)], "horse")
    c.rect((16, 13, 17, 19), "horse", edges=False)
    c.rect((20, 13, 21, 19), "horse", edges=False)
    c.line([(14, 12), (16, 11)], R["bark"][0])


@icon("route_barge")
def _(c):
    # речная барка: плоское дно, тюки, гребец с шестом
    c.poly([(1, 14), (22, 14), (20, 18), (3, 18)], "wood")
    c.rect((4, 10, 9, 14), "cloth")
    c.rect((10, 9, 14, 14), "wheat")
    c.ell((16, 6, 19, 9), "skin")
    c.rect((16, 9, 19, 14), "blue")
    c.line([(21, 4), (15, 20)], R["bark"][1])
    c.line([(0, 20), (23, 20)], R["sea"][2])


@icon("strait")
def _(c):
    # проливная цепь между двух башен
    c.rect((1, 6, 6, 21), "stone")
    c.rect((17, 6, 22, 21), "stone")
    for x in (1, 4):
        c.rect((x, 4, x + 1, 6), "stone", edges=False)
    for x in (17, 20):
        c.rect((x, 4, x + 1, 6), "stone", edges=False)
    for i, x in enumerate(range(6, 17, 3)):
        c.ell((x, 11 + (1 if i in (1, 2) else 0), x + 3, 14 + (1 if i in (1, 2) else 0)), "iron")
    c.line([(6, 20), (17, 20)], R["sea"][2])
    c.line([(6, 22), (17, 22)], R["sea"][1])


@icon("warehouse")
def _(c):
    c.poly([(1, 10), (12, 3), (22, 10)], "red")
    c.rect((3, 10, 20, 21), "wood")
    c.rect((9, 13, 14, 21), "bark")
    c.line([(9, 13), (14, 21)], R["wood"][2])
    c.line([(14, 13), (9, 21)], R["wood"][2])
    c.rect((15, 16, 19, 20), "wheat")


@icon("caravan")
def _(c):
    ICONS["route_camel"](c)


@icon("routes")
def _(c):
    # карта с пунктирной дорогой
    c.poly([(1, 4), (8, 2), (15, 4), (22, 2), (22, 20), (15, 22), (8, 20), (1, 22)], "paper")
    for (x, y) in [(4, 18), (6, 15), (8, 13), (11, 12), (14, 10), (17, 8)]:
        c.rect((x, y, x + 1, y + 1), "red", edges=False)
    c.poly([(17, 4), (21, 6), (19, 10)], "red")


@icon("finance")
def _(c):
    # окованный сундук казны, сверху монеты и свиток долговой расписки
    c.rect((2, 11, 21, 21), "wood")
    c.poly([(2, 11), (4, 7), (19, 7), (21, 11)], "wood")
    c.rect((2, 13, 21, 14), "iron", edges=False)
    c.rect((10, 12, 13, 16), "gold")
    c.dot(11, 14, R["dark"][0])
    for (x, y) in [(5, 4), (8, 3), (11, 4)]:
        c.ell((x, y, x + 4, y + 3), "gold")
    c.rect((14, 2, 21, 6), "paper")
    c.line([(15, 4), (20, 4)], R["red"][1])


@icon("loan")
def _(c):
    # расписка с печатью
    c.rect((4, 2, 19, 21), "paper")
    for y in (6, 9, 12):
        c.line([(7, y), (16, y)], R["paper"][0])
    c.ell((12, 14, 19, 21), "red")
    c.dot(15, 17, R["red"][3])


@icon("coin_purity")
def _(c):
    # большая монета, сбоку надпил
    c.ell((2, 2, 21, 21), "silver")
    c.ell((6, 6, 17, 17), "silver", light=0.6, dark=0.3)
    c.line([(11, 8), (11, 15)], R["silver"][0])
    c.line([(8, 11), (14, 11)], R["silver"][0])


@icon("prices")
def _(c):
    # хлеб и стрелка вверх
    c.ell((2, 11, 15, 20), "wheat")
    c.line([(5, 14), (7, 13)], R["wheat"][0])
    c.line([(9, 15), (11, 14)], R["wheat"][0])
    c.poly([(17, 2), (22, 9), (19, 9), (19, 19), (15, 19), (15, 9), (12, 9)], "red")


# ---------- Сословия ----------

@icon("est_peasants")
def _(c):
    # соломенная шляпа и вилы
    c.line([(17, 3), (17, 22)], R["wood"][1], 1)
    for x in (14, 17, 20):
        c.line([(x, 1), (x, 6)], R["iron"][2])
    c.line([(14, 6), (20, 6)], R["iron"][1])
    c.ell((1, 9, 15, 15), "wheat")
    c.ell((4, 5, 12, 12), "wheat")
    c.line([(4, 11), (12, 11)], R["red"][1])
    c.ell((4, 14, 12, 21), "skin")


@icon("est_artisans")
def _(c):
    # молот над наковальней
    c.poly([(3, 15), (20, 15), (17, 18), (6, 18)], "iron")
    c.rect((9, 18, 14, 21), "iron")
    c.rect((3, 21, 20, 22), "iron", edges=False)
    c.line([(6, 3), (15, 12)], R["wood"][1], 2)
    c.poly([(2, 4), (7, 0), (11, 4), (6, 8)], "steel")


@icon("est_merchants")
def _(c):
    # кошель с монетами и весы
    c.ell((3, 9, 16, 21), "red")
    c.rect((7, 6, 12, 9), "red")
    c.line([(6, 8), (13, 8)], R["wheat"][2])
    for (x, y) in [(15, 15), (17, 18), (13, 19)]:
        c.ell((x, y, x + 5, y + 3), "gold")
    c.dot(9, 14, R["gold"][3])


@icon("est_clergy")
def _(c):
    # свеча и раскрытая книга
    c.poly([(1, 16), (11, 14), (11, 22), (1, 22)], "paper")
    c.poly([(12, 14), (22, 16), (22, 22), (12, 22)], "paper")
    c.line([(11, 14), (11, 22)], R["paper"][0])
    c.rect((15, 6, 18, 14), "cloth")
    c.ell((15, 1, 18, 6), "orange")
    c.dot(16, 3, (255, 250, 200))


@icon("est_nobles")
def _(c):
    # шлем с короной и пером
    c.ell((4, 7, 19, 22), "steel")
    c.rect((7, 14, 16, 15), "dark", edges=False)
    c.poly([(5, 8), (7, 3), (9, 6), (11, 2), (13, 6), (15, 3), (18, 8)], "gold")
    c.poly([(17, 8), (21, 1), (22, 3), (19, 9)], "red")


@icon("est_scholars")
def _(c):
    # свиток, перо и чернильница
    c.rect((2, 6, 16, 18), "paper")
    c.ell((0, 5, 4, 19), "paper")
    for y in (9, 12, 15):
        c.line([(6, y), (14, y)], R["paper"][0])
    c.rect((16, 16, 21, 21), "dark")
    c.line([(20, 2), (18, 16)], R["cloth"][1], 1)
    c.poly([(20, 1), (23, 3), (19, 10)], "cloth")


@icon("revolt")
def _(c):
    # горящий факел и вилы крест-накрест
    c.line([(4, 21), (18, 4)], R["wood"][1], 2)
    c.line([(19, 21), (6, 6)], R["wood"][0], 2)
    for x in (3, 6, 9):
        c.line([(x, 2), (x + 2, 7)], R["iron"][2])
    c.ell((15, 0, 22, 7), "orange")
    c.ell((16, 1, 20, 5), "wheat")


@icon("monastery")
def _(c):
    c.rect((2, 10, 21, 21), "stone")
    c.poly([(1, 10), (11, 4), (22, 10)], "red")
    c.rect((14, 2, 18, 10), "stone")
    c.poly([(13, 3), (16, 0), (19, 3)], "red")
    c.rect((9, 14, 13, 21), "dark")


@icon("university")
def _(c):
    c.rect((2, 9, 21, 21), "cloth")
    c.poly([(1, 9), (11, 2), (22, 9)], "blue")
    for x in (4, 9, 14, 18):
        c.rect((x, 11, x + 1, 20), "stone", edges=False)
    c.rect((10, 4, 13, 7), "gold")


# ---------- Гильдии, компании, вложения ----------

@icon("guild")
def _(c):
    # цеховой щит с молотом и ключом над ним
    c.poly([(3, 3), (20, 3), (20, 12), (11, 21), (3, 12)], "blue")
    c.line([(7, 7), (15, 15)], R["wood"][2], 2)
    c.rect((5, 5, 9, 8), "steel")
    c.line([(15, 7), (8, 14)], R["gold"][2], 1)
    c.ell((14, 5, 18, 9), "gold")


@icon("company")
def _(c):
    # знамя компании на мачте и тюк с печатью
    c.line([(5, 2), (5, 22)], R["wood"][1], 1)
    c.poly([(6, 2), (19, 4), (15, 7), (19, 10), (6, 10)], "red")
    c.ell((9, 4, 13, 8), "gold")
    c.rect((9, 13, 21, 21), "cloth")
    c.line([(9, 17), (21, 17)], R["wood"][1])
    c.line([(15, 13), (15, 21)], R["wood"][1])
    c.ell((13, 15, 17, 19), "red")


@icon("invest")
def _(c):
    # мешок монет переходит в мастерскую: стрелка между ними
    c.rect((12, 10, 22, 21), "wood")
    c.poly([(11, 10), (17, 5), (23, 10)], "red")
    c.rect((15, 14, 18, 21), "bark")
    c.ell((1, 11, 10, 21), "gold")
    c.rect((4, 9, 7, 11), "gold")
    c.poly([(4, 3), (10, 3), (10, 1), (13, 4), (10, 7), (10, 5), (4, 5)], "green")


# ---------- Режимы карты и статистика ----------

@icon("stats")
def _(c):
    # свиток с ломаной линией и столбиками
    c.rect((2, 3, 21, 20), "paper")
    for x, h in [(5, 6), (9, 9), (13, 5), (17, 11)]:
        c.rect((x, 18 - h, x + 2, 18), "blue")
    c.line([(4, 13), (8, 9), (12, 11), (16, 6), (20, 4)], R["red"][1], 1)


@icon("strategy")
def _(c):
    # шахматный конь
    c.poly([(7, 20), (7, 13), (5, 11), (8, 4), (12, 2), (17, 6), (18, 12), (14, 11), (15, 20)], "stone")
    c.rect((4, 19, 18, 22), "stone")
    c.dot(11, 6, R["dark"][0])


@icon("mode_political")
def _(c):
    # карта, раскрашенная в цвета стран
    c.poly([(1, 4), (8, 2), (15, 4), (22, 2), (22, 20), (15, 22), (8, 20), (1, 22)], "paper")
    c.poly([(3, 5), (8, 4), (10, 11), (3, 12)], "red")
    c.poly([(11, 5), (20, 4), (20, 11), (11, 12)], "blue")
    c.poly([(3, 13), (12, 13), (12, 19), (3, 20)], "green")
    c.poly([(13, 13), (20, 12), (20, 19), (13, 20)], "wheat")


# ---------- Медальон для заголовка окна ----------

def medallion(inner):
    S = 40
    big = Can(S)
    # золотое кольцо с объёмом, лавровые листья внизу, рубины по сторонам
    big.ell((1, 1, S - 2, S - 2), "gold")
    big.ell((4, 4, S - 5, S - 5), "dark", light=0.2, dark=0.5)
    for (x, y) in [(3, 27), (6, 32), (11, 35), (36, 27), (33, 32), (28, 35)]:
        big.ell((x - 2, y - 1, x + 2, y + 2), "green")
    for (x, y) in [(19, 0), (0, 19), (38, 19)]:
        big.ell((x, y, x + 1, y + 1), "red")
    big.outline()
    big.im.alpha_composite(inner, (8, 8))
    return big.im


def main():
    os.makedirs(OUT, exist_ok=True)
    made = {}
    for name, fn in ICONS.items():
        c = Can()
        fn(c)
        c.outline()
        c.im.save(os.path.join(OUT, name + ".png"))
        made[name] = c.im
    for tab, src in [("build", "build"), ("journal", "journal"), ("economy", "economy"), ("army", "army_tab"),
                     ("news", "news"), ("diplomacy", "diplomacy"), ("realm", "realm"), ("nation", "realm"),
                     ("province", "region"), ("history", "journal"), ("menu", "menu"), ("army_one", "army"),
                     ("army_group", "army_tab"), ("market", "trade"), ("finance", "finance"), ("estates", "est_nobles"), ("guilds", "guild"), ("stats", "stats")]:
        medallion(made[src]).save(os.path.join(OUT, "emblem_%s.png" % tab))
    # лист для проверки глазами
    names = list(made)
    cols = 10
    rows = (len(names) + cols - 1) // cols
    sheet = Image.new("RGBA", (cols * 52, rows * 52), (30, 24, 16, 255))
    for i, nm in enumerate(names):
        sheet.alpha_composite(made[nm].resize((48, 48), Image.NEAREST), ((i % cols) * 52 + 2, (i // cols) * 52 + 2))
    sheet.save(os.path.join(os.path.dirname(os.path.abspath(__file__)), "icons_sheet.png"))
    print("готово:", len(made), "рисунков")


if __name__ == "__main__":
    main()
