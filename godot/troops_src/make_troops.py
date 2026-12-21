# Пиксельные войска и корабли культур «Столетий»: арабы и кочевники.
# Рыцари — прежние картинки из Canva (troops/infantry.png и др., art/ships_*.png).
# Всё рисуется этим кодом по пикселям: объём, контур, 4 кадра шага или скачки.
# Запуск: python3 make_troops.py (нужен Pillow).
# Пишет ../troops/{infantry,cavalry,archer}_{arab,nomad}.png и *_mask.png
# (маска: красный — одежда/попона, перекрашивается в цвет страны; зелёный — знамя, в цвет флага)
# и корабли ../art/ships_{arab,nomad}_{0..3}.png.
import math
import os

from PIL import Image, ImageDraw

HERE = os.path.dirname(os.path.abspath(__file__))
TROOPS = os.path.join(HERE, "..", "troops")
ART = os.path.join(HERE, "..", "art")
O = (26, 16, 8, 255)

R = {
    "skin": [(120, 74, 44), (176, 120, 80), (214, 160, 116), (236, 196, 156)],
    "skin_d": [(80, 48, 28), (128, 82, 50), (166, 112, 72), (196, 146, 100)],
    "white": [(150, 142, 128), (206, 198, 182), (236, 230, 216), (252, 250, 242)],
    "grey": [(60, 60, 60), (110, 110, 110), (150, 150, 150), (190, 190, 190)],  # для маски: перекрашивается
    "steel": [(70, 78, 92), (140, 150, 166), (200, 208, 220), (250, 252, 255)],
    "gold": [(92, 62, 16), (168, 120, 30), (236, 190, 72), (255, 238, 160)],
    "wood": [(60, 36, 18), (110, 70, 34), (156, 104, 56), (196, 144, 90)],
    "leather": [(58, 36, 20), (98, 64, 36), (138, 94, 56), (176, 128, 82)],
    "fur": [(50, 34, 22), (96, 70, 46), (142, 112, 80), (186, 156, 118)],
    "boot": [(26, 18, 12), (46, 32, 20), (68, 48, 30), (90, 66, 42)],
    "horse_w": [(120, 114, 104), (176, 170, 160), (218, 212, 202), (244, 240, 232)],
    "horse_b": [(54, 32, 16), (98, 60, 30), (140, 92, 50), (176, 126, 76)],
    "mane": [(30, 22, 16), (50, 38, 28), (72, 56, 42), (96, 76, 58)],
    "red": [(88, 18, 22), (154, 34, 38), (210, 72, 60), (252, 146, 120)],
    "bark": [(48, 28, 14), (86, 52, 26), (124, 80, 40), (160, 110, 60)],
    "stone": [(62, 60, 62), (106, 102, 98), (152, 146, 136), (200, 194, 180)],
    "iron": [(40, 44, 56), (74, 82, 98), (120, 130, 148), (186, 196, 210)],
    "sail": [(170, 158, 130), (220, 208, 180), (240, 232, 210), (252, 248, 236)],
    "hide": [(110, 80, 50), (156, 120, 80), (190, 156, 110), (214, 186, 142)],
    "reed": [(110, 96, 40), (156, 140, 64), (196, 180, 96), (222, 210, 140)],
    "dark": [(24, 20, 16), (44, 36, 28), (70, 58, 44), (104, 88, 66)],
    "burlap": [(86, 70, 44), (128, 108, 72), (162, 140, 98), (190, 170, 126)],
    "rag": [(70, 56, 40), (104, 86, 62), (134, 114, 84), (160, 140, 108)],
    "patch": [(70, 40, 30), (110, 64, 44), (146, 92, 64), (176, 122, 90)],
    "straw": [(130, 104, 40), (180, 152, 70), (214, 190, 110), (236, 218, 150)],
    "hair": [(40, 26, 16), (66, 44, 26), (92, 64, 40), (118, 86, 56)],
    "teal": [(14, 60, 60), (24, 110, 104), (60, 170, 156), (150, 230, 210)],
}


class Can:
    def __init__(self, w, h):
        self.w, self.h = w, h
        self.im = Image.new("RGBA", (w, h), (0, 0, 0, 0))
        self.mask = Image.new("RGBA", (w, h), (0, 0, 0, 0))

    def shape(self, draw, ramp, mk=None, light=0.38, dark=0.72, edges=True):
        m = Image.new("L", (self.w, self.h), 0)
        draw(ImageDraw.Draw(m))
        mp = m.load()
        pts = [(x, y) for y in range(self.h) for x in range(self.w) if mp[x, y]]
        if not pts:
            return
        xs = [p[0] for p in pts]
        ys = [p[1] for p in pts]
        x0, x1, y0, y1 = min(xs), max(xs), min(ys), max(ys)
        span = max(1, (x1 - x0) + (y1 - y0))
        rp = R[ramp] if isinstance(ramp, str) else ramp

        def inside(a, b):
            return 0 <= a < self.w and 0 <= b < self.h and mp[a, b]
        for x, y in pts:
            t = ((x - x0) + (y - y0)) / span
            c = rp[2] if t < light else (rp[0] if t > dark else rp[1])
            if edges:
                if not inside(x, y - 1) or not inside(x - 1, y):
                    c = rp[3] if t < 0.6 else rp[2]
                if not inside(x, y + 1) or not inside(x + 1, y):
                    c = rp[0]
            self.im.putpixel((x, y), c + (255,))
            self.mask.putpixel((x, y), mk if mk else (0, 0, 0, 0))

    def poly(self, pts, ramp, mk=None, **kw):
        self.shape(lambda d: d.polygon(pts, fill=255), ramp, mk, **kw)

    def ell(self, box, ramp, mk=None, **kw):
        self.shape(lambda d: d.ellipse(box, fill=255), ramp, mk, **kw)

    def rect(self, box, ramp, mk=None, **kw):
        self.shape(lambda d: d.rectangle(box, fill=255), ramp, mk, **kw)

    def line(self, pts, ramp, w=2, mk=None):
        self.shape(lambda d: d.line(pts, fill=255, width=w), ramp, mk, edges=w > 2)

    def dot(self, x, y, col):
        if 0 <= x < self.w and 0 <= y < self.h:
            self.im.putpixel((x, y), col + (255,) if len(col) == 3 else col)
            self.mask.putpixel((x, y), (0, 0, 0, 0))

    def outline(self):
        src = self.im.copy()
        sp = src.load()
        for y in range(self.h):
            for x in range(self.w):
                if sp[x, y][3]:
                    continue
                for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                    a, b = x + dx, y + dy
                    if 0 <= a < self.w and 0 <= b < self.h and sp[a, b][3] and sp[a, b] != O:
                        self.im.putpixel((x, y), O)
                        break
        return self


MR = (255, 0, 0, 255)   # одежда — цвет страны
MG = (0, 255, 0, 255)   # знамя — цвет флага

# Шаг: смещение ступней (задняя, передняя) и подъём тела по кадрам
STEP = [(-5, 5, 0), (-2, 2, -1), (5, -5, 0), (2, -2, -1)]


def legs(c, cx, hip, foot_y, f, trousers, boots, mk=None):
    b, a, _ = STEP[f]
    for dx, far in ((b, True), (a, False)):
        ramp = trousers
        fx = cx + dx
        c.line([(cx + (1 if far else -1), hip), (fx, foot_y - 3)], ramp, 4, mk)
        c.poly([(fx - 2, foot_y - 4), (fx + 2, foot_y - 4), (fx + 5, foot_y), (fx - 2, foot_y)], boots)


# ---------- Арабы ----------

def arab_head(c, cx, cy, helmet=False):
    c.ell((cx - 5, cy - 5, cx + 5, cy + 6), "skin_d")
    c.dot(cx + 3, cy, (20, 14, 10))
    # борода
    c.poly([(cx - 1, cy + 3), (cx + 5, cy + 3), (cx + 3, cy + 8), (cx, cy + 7)], "dark")
    # тюрбан: белые витки и шпиль шлема у воинов
    c.ell((cx - 7, cy - 9, cx + 6, cy - 1), "white")
    c.line([(cx - 6, cy - 4), (cx + 5, cy - 6)], "white", 1)
    c.line([(cx - 6, cy - 6), (cx + 4, cy - 8)], "white", 1)
    if helmet:
        c.poly([(cx - 1, cy - 9), (cx + 1, cy - 15), (cx + 2, cy - 9)], "steel")
    # хвост тюрбана за спиной
    c.poly([(cx - 7, cy - 3), (cx - 10, cy + 5), (cx - 7, cy + 4)], "white")


def arab_infantry(f):
    c = Can(44, 51)
    cx = 22
    lift = STEP[f][2]
    # знамя: треугольное, на копье позади
    c.line([(cx - 11, 50), (cx - 11, 1 + lift)], "wood", 2)
    c.poly([(cx - 12, 2 + lift), (cx - 22, 6 + lift), (cx - 12, 11 + lift)], "grey", MG)
    c.dot(cx - 11, 0 + lift, R["gold"][2])
    legs(c, cx, 33 + lift, 50, f, "white", "boot")
    # длинная рубаха-кафтан (цвет страны) и белый пояс
    c.poly([(cx - 6, 19 + lift), (cx + 6, 19 + lift), (cx + 8, 38 + lift), (cx - 8, 38 + lift)], "grey", MR)
    c.rect((cx - 7, 28 + lift, cx + 7, 30 + lift), "white")
    # круглый щит на дальней руке
    c.ell((cx - 13, 22 + lift, cx - 2, 34 + lift), "red")
    c.ell((cx - 10, 25 + lift, cx - 5, 31 + lift), "gold")
    arab_head(c, cx + 1, 13 + lift, helmet=True)
    # ятаган в ближней руке
    sw = [(8, 22), (10, 20), (9, 23), (11, 21)][f]
    c.line([(cx + 4, 24 + lift), (cx + sw[0], sw[1] + 6 + lift)], "skin_d", 3)
    c.shape(lambda d: d.arc((cx + 4, 6 + lift, cx + 22, 30 + lift), 250, 330, fill=255, width=2), "steel", edges=False)
    c.rect((cx + sw[0] - 1, sw[1] + 5 + lift, cx + sw[0] + 2, sw[1] + 7 + lift), "gold")
    return c.outline()


def arab_archer(f):
    c = Can(41, 53)
    cx = 19
    lift = STEP[f][2]
    legs(c, cx, 35 + lift, 52, f, "white", "boot")
    c.poly([(cx - 6, 21 + lift), (cx + 6, 21 + lift), (cx + 7, 40 + lift), (cx - 7, 40 + lift)], "grey", MR)
    c.rect((cx - 6, 30 + lift, cx + 6, 32 + lift), "gold")
    # колчан за спиной
    c.poly([(cx - 9, 18 + lift), (cx - 6, 17 + lift), (cx - 3, 32 + lift), (cx - 6, 33 + lift)], "leather")
    for k in range(3):
        c.dot(cx - 9 + k, 16 + lift - k, R["white"][2])
    arab_head(c, cx + 1, 15 + lift)
    # лук-полумесяц впереди
    c.line([(cx + 4, 26 + lift), (cx + 11, 24 + lift)], "skin_d", 3)
    c.shape(lambda d: d.arc((cx + 6, 10 + lift, cx + 18, 40 + lift), 280, 80, fill=255, width=2), "wood", edges=False)
    c.line([(cx + 15, 11 + lift), (cx + 15, 39 + lift)], [(220, 214, 200)] * 4, 1)
    return c.outline()


# ---------- Кочевники ----------

def nomad_head(c, cx, cy, plume=False):
    c.ell((cx - 5, cy - 5, cx + 5, cy + 6), "skin")
    c.dot(cx + 3, cy, (20, 14, 10))
    c.line([(cx + 1, cy + 4), (cx + 5, cy + 5)], "dark", 1)  # усы
    # меховая шапка: меховой отворот и острый верх
    c.poly([(cx - 5, cy - 4), (cx, cy - 14), (cx + 5, cy - 4)], "grey", MR)
    c.rect((cx - 7, cy - 5, cx + 6, cy - 2), "fur")
    if plume:
        c.line([(cx, cy - 14), (cx - 4, cy - 19)], "red", 2)


def nomad_infantry(f):
    c = Can(44, 51)
    cx = 22
    lift = STEP[f][2]
    # бунчук: конский хвост на древке и полоса флага
    c.line([(cx - 11, 50), (cx - 11, 1 + lift)], "wood", 2)
    c.poly([(cx - 12, 2 + lift), (cx - 21, 2 + lift), (cx - 21, 9 + lift), (cx - 12, 9 + lift)], "grey", MG)
    c.poly([(cx - 13, 10 + lift), (cx - 9, 10 + lift), (cx - 8, 21 + lift), (cx - 14, 21 + lift)], "mane")
    legs(c, cx, 33 + lift, 50, f, "leather", "boot")
    # стёганый халат до колен с запахом
    c.poly([(cx - 7, 19 + lift), (cx + 6, 19 + lift), (cx + 9, 37 + lift), (cx - 8, 37 + lift)], "grey", MR)
    c.line([(cx + 5, 20 + lift), (cx - 2, 37 + lift)], "fur", 1)
    c.rect((cx - 7, 28 + lift, cx + 7, 30 + lift), "leather")
    nomad_head(c, cx + 1, 14 + lift, plume=True)
    # копьё с бунчуком
    sw = [0, 1, 0, -1][f]
    c.line([(cx + 3, 26 + lift), (cx + 9, 25 + lift)], "skin", 3)
    c.line([(cx + 10, 46 + lift), (cx + 13 + sw, 0 + lift)], "wood", 2)
    c.poly([(cx + 12 + sw, 0 + lift), (cx + 14 + sw, -5 + lift + 5), (cx + 15 + sw, 2 + lift)], "steel")
    c.poly([(cx + 12 + sw, 4 + lift), (cx + 15 + sw, 4 + lift), (cx + 14 + sw, 9 + lift)], "red")
    return c.outline()


def nomad_archer(f):
    c = Can(41, 53)
    cx = 19
    lift = STEP[f][2]
    legs(c, cx, 35 + lift, 52, f, "leather", "boot")
    c.poly([(cx - 7, 21 + lift), (cx + 6, 21 + lift), (cx + 8, 39 + lift), (cx - 8, 39 + lift)], "grey", MR)
    c.rect((cx - 7, 30 + lift, cx + 7, 32 + lift), "leather")
    # саадак на поясе
    c.poly([(cx - 10, 26 + lift), (cx - 5, 27 + lift), (cx - 6, 38 + lift), (cx - 10, 37 + lift)], "leather")
    nomad_head(c, cx + 1, 16 + lift)
    # тугой составной лук с изгибами на концах
    c.line([(cx + 4, 27 + lift), (cx + 11, 25 + lift)], "skin", 3)
    c.shape(lambda d: d.arc((cx + 7, 12 + lift, cx + 17, 40 + lift), 290, 70, fill=255, width=2), "wood", edges=False)
    c.line([(cx + 16, 11 + lift), (cx + 14, 13 + lift)], "wood", 1)
    c.line([(cx + 16, 41 + lift), (cx + 14, 39 + lift)], "wood", 1)
    c.line([(cx + 14, 13 + lift), (cx + 14, 39 + lift)], [(220, 214, 200)] * 4, 1)
    return c.outline()


# ---------- Конница ----------

GALLOP = [
    # передние ноги, задние ноги: концы копыт (dx, dy) от плеча и от бедра
    ((7, 9), (-6, 9), 0),
    ((3, 10), (-2, 10), -1),
    ((-2, 9), (4, 9), 0),
    ((5, 8), (-8, 8), -1),
]


def horse(c, f, body, mane, small=False, cloth=True):
    lift = GALLOP[f][2]
    y = 18 + lift
    x0, x1 = (10, 38) if not small else (12, 36)
    hh = 9 if not small else 8
    fr, bk, _ = GALLOP[f]
    # ноги
    for (sx, d) in ((x1 - 4, fr), (x1 - 8, (fr[0] - 3, fr[1])), (x0 + 4, bk), (x0 + 8, (bk[0] + 3, bk[1]))):
        c.line([(sx, y + hh - 2), (sx + d[0], y + hh - 2 + d[1] + (0 if not small else -1))], body, 3)
    # тело
    c.ell((x0, y, x1, y + hh + 2), body)
    # шея и голова
    c.poly([(x1 - 6, y + 3), (x1 + 2, y - 7), (x1 + 6, y - 7), (x1 + 3, y + 5)], body)
    c.poly([(x1 + 2, y - 9), (x1 + 11, y - 4), (x1 + 10, y - 1), (x1 + 2, y - 3)], body)
    c.dot(x1 + 5, y - 6, (20, 14, 10))
    # грива и хвост
    c.poly([(x1 - 4, y + 1), (x1 + 2, y - 9), (x1 + 3, y - 7), (x1 - 2, y + 3)], mane)
    c.poly([(x0 + 1, y + 2), (x0 - 6, y + 6 + (f % 2)), (x0 - 7, y + 11), (x0 + 1, y + 5)], mane)
    if cloth:
        c.poly([(x0 + 9, y - 1), (x0 + 19, y - 1), (x0 + 20, y + 8), (x0 + 8, y + 8)], "grey", MR)
    return y


def arab_cavalry(f):
    c = Can(54, 36)
    y = horse(c, f, "horse_w", "mane")
    cx = 27
    # всадник: кафтан цвета страны, тюрбан, копьё с вымпелом
    c.poly([(cx - 4, y - 12), (cx + 4, y - 12), (cx + 5, y + 1), (cx - 5, y + 1)], "grey", MR)
    c.line([(cx + 1, y + 1), (cx + 3, y + 7)], "white", 3)
    arab_head(c, cx + 1, y - 16, helmet=True)
    c.line([(cx - 14, y + 4), (cx + 24, y - 14)], "wood", 2)
    c.poly([(cx + 24, y - 14), (cx + 27, y - 16), (cx + 25, y - 12)], "steel")
    c.poly([(cx + 17, y - 11), (cx + 23, y - 11), (cx + 19, y - 7)], "grey", MG)
    return c.outline()


def nomad_cavalry(f):
    c = Can(54, 36)
    y = horse(c, f, "horse_b", "mane", small=True)
    cx = 26
    c.poly([(cx - 4, y - 12), (cx + 4, y - 12), (cx + 6, y + 1), (cx - 5, y + 1)], "grey", MR)
    c.line([(cx + 1, y + 1), (cx + 3, y + 7)], "leather", 3)
    nomad_head(c, cx + 1, y - 16, plume=True)
    # конный лучник: лук натянут вперёд
    c.line([(cx + 3, y - 8), (cx + 9, y - 9)], "skin", 2)
    c.shape(lambda d: d.arc((cx + 6, y - 22, cx + 14, y + 2), 290, 70, fill=255, width=2), "wood", edges=False)
    c.line([(cx + 12, y - 21), (cx + 12, y + 1)], [(220, 214, 200)] * 4, 1)
    # бунчук за спиной
    c.line([(cx - 5, y), (cx - 8, y - 22)], "wood", 1)
    c.poly([(cx - 8, y - 22), (cx - 3, y - 21), (cx - 4, y - 17), (cx - 8, y - 18)], "grey", MG)
    return c.outline()


# ---------- Ополчение вольных земель ----------
# Четыре разных бедняка: с дубиной, с вилами, с топором и щитом из досок, с пращой.
# Без доспехов, в мешковине с заплатами, обмотки вместо сапог, лохматые или в соломенной шляпе.

def peasant_body(c, cx, lift, f, coat="burlap", hat=None):
    b, a, _ = [(-2, 2, 0), (-2, 3, -1), (-3, 2, 0), (-2, 2, 0)][f]
    for dx in (b, a):
        c.line([(cx, 33 + lift), (cx + dx, 46)], "rag", 4)
        c.poly([(cx + dx - 2, 45), (cx + dx + 3, 45), (cx + dx + 4, 49), (cx + dx - 2, 49)], "rag")
    # рубаха-мешок с рваным подолом
    c.poly([(cx - 6, 20 + lift), (cx + 5, 20 + lift), (cx + 7, 35 + lift), (cx + 4, 37 + lift), (cx + 1, 35 + lift),
            (cx - 2, 38 + lift), (cx - 5, 35 + lift), (cx - 8, 36 + lift)], coat)
    c.rect((cx - 3, 25 + lift, cx, 28 + lift), "patch")
    c.line([(cx - 6, 29 + lift), (cx + 6, 29 + lift)], "wood", 1)  # верёвка вместо пояса
    # голова
    c.ell((cx - 4, 9 + lift, cx + 5, 19 + lift), "skin")
    c.dot(cx + 3, 13 + lift, (20, 14, 10))
    c.line([(cx + 1, 17 + lift), (cx + 4, 17 + lift)], "hair", 1)  # щетина
    if hat == "straw":
        c.poly([(cx - 8, 11 + lift), (cx + 8, 10 + lift), (cx + 4, 7 + lift), (cx + 2, 4 + lift), (cx - 3, 5 + lift), (cx - 4, 8 + lift)], "straw")
    elif hat == "hood":
        c.poly([(cx - 6, 18 + lift), (cx - 6, 9 + lift), (cx - 1, 5 + lift), (cx + 5, 8 + lift), (cx + 3, 11 + lift), (cx - 2, 11 + lift), (cx - 2, 18 + lift)], "patch")
    else:
        # лохматые волосы
        c.poly([(cx - 5, 13 + lift), (cx - 5, 8 + lift), (cx, 6 + lift), (cx + 5, 8 + lift), (cx + 4, 11 + lift), (cx, 10 + lift), (cx - 2, 14 + lift)], "hair")


def militia(f):
    c = Can(44, 51)
    cx = 22
    lift = [0, -1, 0, 1][f]
    if f == 0:
        # дубина с сучками
        peasant_body(c, cx, lift, 0, "burlap")
        c.line([(cx + 3, 25 + lift), (cx + 9, 21 + lift)], "skin", 3)
        c.line([(cx + 9, 23 + lift), (cx + 13, 4 + lift)], "wood", 3)
        c.ell((cx + 10, 1 + lift, cx + 17, 9 + lift), "bark" if "bark" in R else "wood")
        c.dot(cx + 17, 4 + lift, R["wood"][0])
    elif f == 1:
        # вилы
        peasant_body(c, cx, lift, 1, "rag", "straw")
        c.line([(cx + 2, 26 + lift), (cx + 8, 24 + lift)], "skin", 3)
        c.line([(cx + 7, 48), (cx + 10, 6 + lift)], "wood", 2)
        for k in (-3, 0, 3):
            c.line([(cx + 10 + k, 6 + lift), (cx + 10 + k, 0 + lift)], "iron", 1)
        c.line([(cx + 7, 6 + lift), (cx + 13, 6 + lift)], "iron", 1)
    elif f == 2:
        # топор и щит из досок
        peasant_body(c, cx, lift, 2, "patch", "hood")
        c.poly([(cx - 13, 21 + lift), (cx - 3, 20 + lift), (cx - 3, 35 + lift), (cx - 12, 36 + lift)], "wood")
        for x in (cx - 10, cx - 6):
            c.line([(x, 21 + lift), (x, 35 + lift)], "bark" if "bark" in R else "wood", 1)
        c.line([(cx - 12, 27 + lift), (cx - 4, 26 + lift)], "rag", 1)
        c.line([(cx + 3, 25 + lift), (cx + 9, 19 + lift)], "skin", 3)
        c.line([(cx + 8, 24 + lift), (cx + 12, 8 + lift)], "wood", 2)
        c.poly([(cx + 11, 7 + lift), (cx + 17, 6 + lift), (cx + 17, 13 + lift), (cx + 12, 12 + lift)], "iron")
    else:
        # праща и камень
        peasant_body(c, cx, lift, 3, "burlap")
        c.line([(cx + 3, 24 + lift), (cx + 8, 16 + lift)], "skin", 3)
        c.line([(cx + 8, 16 + lift), (cx + 12, 6 + lift)], "leather", 1)
        c.line([(cx + 8, 16 + lift), (cx + 15, 9 + lift)], "leather", 1)
        c.ell((cx + 11, 4 + lift, cx + 16, 9 + lift), "stone" if "stone" in R else "grey")
        c.poly([(cx - 9, 28 + lift), (cx - 5, 27 + lift), (cx - 5, 33 + lift), (cx - 9, 33 + lift)], "leather")
    return c.outline()


def rag_banner():
    # знамя ополчения: рваная шкура на кривой жерди, с черепом-рогами
    c = Can(20, 40)
    c.line([(5, 39), (7, 1)], "wood", 2)
    c.poly([(8, 3), (19, 4), (17, 9), (19, 13), (15, 15), (16, 19), (8, 18)], "hide")
    c.ell((10, 7, 15, 12), "white")
    c.dot(11, 9, (20, 14, 10))
    c.dot(13, 9, (20, 14, 10))
    c.line([(9, 7), (7, 4)], "white", 1)
    c.line([(16, 7), (18, 4)], "white", 1)
    c.poly([(4, 1), (6, 0), (8, 2), (6, 6)], "fur")
    return c.outline()


# ---------- Корабли ----------

def ship_arab(size):
    # 0 — лодка-сайя, 1 — торговая дау, 2 — боевая галера с косым парусом, 3 — большой багла
    W, H = [(30, 26), (46, 40), (54, 40), (64, 58)][size]
    c = Can(W, H)
    hull_y = H - 9
    c.poly([(1, hull_y - 2), (W - 1, hull_y - 5), (W - 6, H - 2), (6, H - 2)], "wood")
    c.line([(3, hull_y - 1), (W - 3, hull_y - 4)], "gold", 1)
    masts = [[W // 2], [W // 2 - 4], [W // 2 - 6, W // 2 + 10], [W // 2 - 12, W // 2 + 6]][size]
    for i, mx in enumerate(masts):
        top = 3 if i == 0 else 9
        c.line([(mx, hull_y - 2), (mx, top)], "wood", 2)
        # косой треугольный парус на длинной рее
        yard_a = (mx - (W // 3 if size else 9), top + 2)
        yard_b = (mx + (W // 4 if size else 8), hull_y - (H // 3))
        c.line([yard_a, (mx + 2, top + 1)], "wood", 1)
        c.poly([yard_a, (mx + 2, top + 2), (mx + 2, hull_y - 5)], "sail")
        if size >= 2:
            c.line([(yard_a[0] + 4, top + 6), (mx, hull_y - 8)], "red", 1)
    if size == 3:
        # высокая корма с резьбой и фонарём
        c.poly([(W - 16, hull_y - 12), (W - 2, hull_y - 12), (W - 2, hull_y - 4), (W - 16, hull_y - 4)], "wood")
        c.rect((W - 13, hull_y - 10, W - 5, hull_y - 8), "gold")
    if size == 2:
        for k in range(6):
            x = 8 + k * 6
            c.line([(x, hull_y + 1), (x - 4, H - 1)], "wood", 1)
    # вымпел
    c.poly([(masts[0], 3), (masts[0] + 6, 4), (masts[0], 6)], "teal")
    return c.outline()


def ship_nomad(size):
    # 0 — тростниковая лодка, 1 — плот с кожаным парусом, 2 — длинная ладья с вёслами, 3 — большая ладья
    W, H = [(28, 22), (44, 38), (56, 38), (64, 52)][size]
    c = Can(W, H)
    hull_y = H - 8
    hull = "reed" if size < 2 else "wood"
    c.poly([(0, hull_y - 5), (4, hull_y - 1), (W - 4, hull_y - 1), (W, hull_y - 5), (W - 3, H - 2), (3, H - 2)], hull)
    if size < 2:
        for x in range(3, W - 3, 3):
            c.dot(x, hull_y + 2, R["reed"][0])
    else:
        # круглые щиты вдоль борта
        for x in range(6, W - 6, 6):
            c.ell((x - 2, hull_y - 2, x + 2, hull_y + 2), "red" if (x // 6) % 2 else "hide")
    if size >= 2:
        # голова зверя на носу
        c.poly([(W - 3, hull_y - 4), (W + 0, hull_y - 12), (W - 6, hull_y - 13), (W - 5, hull_y - 4)], "wood")
        for k in range(5):
            x = 8 + k * 8
            c.line([(x, hull_y + 1), (x - 3, H - 1)], "wood", 1)
    mx = W // 2
    top = 2
    c.line([(mx, hull_y - 1), (mx, top)], "wood", 2)
    sw = [10, 16, 22, 26][size]
    sh = [10, 18, 18, 26][size]
    # прямой парус из шкур, полосатый
    c.poly([(mx - sw // 2, top + 2), (mx + sw // 2, top + 2), (mx + sw // 2 - 1, top + 2 + sh), (mx - sw // 2 + 1, top + 2 + sh)], "hide")
    for k in range(1, 4):
        yy = top + 2 + sh * k // 4
        c.line([(mx - sw // 2 + 1, yy), (mx + sw // 2 - 1, yy)], "leather", 1)
    # бунчук на мачте
    c.line([(mx, top), (mx - 3, top + 6)], "mane", 2)
    return c.outline()


def sheet(frames, name):
    w = frames[0].w
    h = frames[0].h
    im = Image.new("RGBA", (w * 4, h), (0, 0, 0, 0))
    mk = Image.new("RGBA", (w * 4, h), (0, 0, 0, 0))
    for i, c in enumerate(frames):
        im.alpha_composite(c.im, (i * w, 0))
        mk.alpha_composite(c.mask, (i * w, 0))
    # контур не перекрашивается
    mp = mk.load()
    ip = im.load()
    for y in range(h):
        for x in range(w * 4):
            if ip[x, y] == O:
                mp[x, y] = (0, 0, 0, 0)
    im.save(os.path.join(TROOPS, name + ".png"))
    mk.save(os.path.join(TROOPS, name + "_mask.png"))
    return im


def main():
    os.makedirs(TROOPS, exist_ok=True)
    made = []
    for nm, fn in [("infantry_arab", arab_infantry), ("archer_arab", arab_archer), ("cavalry_arab", arab_cavalry),
                   ("infantry_nomad", nomad_infantry), ("archer_nomad", nomad_archer), ("cavalry_nomad", nomad_cavalry)]:
        made.append(sheet([fn(f) for f in range(4)], nm))
    mil = sheet([militia(f) for f in range(4)], "militia")
    made.append(mil)
    rag_banner().im.save(os.path.join(TROOPS, "militia_banner.png"))
    ships = []
    for i in range(4):
        a = ship_arab(i).im
        a.save(os.path.join(ART, "ships_arab_%d.png" % i))
        n = ship_nomad(i).im
        n.save(os.path.join(ART, "ships_nomad_%d.png" % i))
        ships += [a, n]
    # лист для проверки глазами
    rows = made + ships
    W = max(r.width for r in made)
    Hh = sum(r.height + 4 for r in made) + max(s.height for s in ships) + 8
    prev = Image.new("RGBA", (max(W, sum(s.width + 4 for s in ships)), Hh), (70, 110, 140, 255))
    y = 0
    for r in made:
        prev.alpha_composite(r, (0, y))
        y += r.height + 4
    x = 0
    for s in ships:
        prev.alpha_composite(s, (x, y))
        x += s.width + 4
    prev = prev.resize((prev.width * 3, prev.height * 3), Image.NEAREST)
    prev.save(os.path.join(HERE, "cultures_preview.png"))
    print("готово: 6 листов войск, 8 кораблей")


if __name__ == "__main__":
    main()
