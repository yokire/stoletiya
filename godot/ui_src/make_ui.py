# Пиксельная фэнтези-рамка интерфейса «Столетий»: панели, кнопки, плитки, разделители.
# Всё рисуется этим кодом по пикселям (золото с объёмом, листья, шипы), чужих картинок нет.
# Запуск: python3 make_ui.py (нужен Pillow). Картинки ложатся в ../ui/ уже увеличенными в 2 раза.
import os
import random

from PIL import Image, ImageDraw

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "ui")
SCALE = 2

C = {
    "o": (18, 12, 7, 255),        # контур
    "bg0": (24, 19, 13, 244),     # камень тёмный
    "bg1": (30, 24, 16, 244),     # камень светлее
    "bg2": (40, 31, 20, 244),     # крапинка
    "sh": (12, 9, 5, 250),        # тень внутри рамки
    "g0": (92, 62, 16, 255),      # золото в тени
    "g1": (168, 120, 30, 255),    # золото
    "g2": (236, 190, 72, 255),    # золото на свету
    "g3": (255, 238, 160, 255),   # блик
    "l0": (22, 54, 22, 255),      # лист в тени
    "l1": (54, 110, 40, 255),     # лист
    "l2": (122, 180, 70, 255),    # лист на свету
    "t0": (46, 28, 16, 255),      # шип
    "t1": (120, 88, 58, 255),     # кончик шипа
    "r": (170, 30, 40, 255),      # ягода
    "r2": (240, 110, 110, 255),
    "x": (0, 0, 0, 0),
}


def px(im, x, y, c):
    if 0 <= x < im.width and 0 <= y < im.height:
        im.putpixel((x, y), C[c] if isinstance(c, str) else c)


def save(im, name):
    os.makedirs(OUT, exist_ok=True)
    im = im.resize((im.width * SCALE, im.height * SCALE), Image.NEAREST)
    im.save(os.path.join(OUT, name + ".png"))
    print("готово:", name, im.size)


def stone(im, x0, y0, x1, y1, seed, alpha=244, light=0):
    rnd = random.Random(seed)
    for y in range(y0, y1):
        for x in range(x0, x1):
            base = "bg1" if (x + y) % 2 == 0 else "bg0"
            c = list(C[base])
            if rnd.random() < 0.07:
                c = list(C["bg2"])
            c = [min(255, v + light) for v in c[:3]] + [alpha]
            px(im, x, y, tuple(c))


def bevel_frame(im, x0, y0, x1, y1, thick=3, inverted=False, rim=("g2", "g1", "g0")):
    """Объёмная золотая рамка: свет сверху слева, тень снизу справа."""
    hi, mid, lo = rim
    if inverted:
        hi, lo = lo, hi
    for i in range(thick + 2):
        for x in range(x0 + i, x1 - i):
            for y in (y0 + i, y1 - 1 - i):
                top = y == y0 + i
                if i == 0 or i == thick + 1:
                    c = "o"
                elif i == 1:
                    c = hi if top else lo
                elif i == thick:
                    c = lo if top else hi
                else:
                    c = mid
                px(im, x, y, c)
        for y in range(y0 + i, y1 - i):
            for x in (x0 + i, x1 - 1 - i):
                left = x == x0 + i
                if i == 0 or i == thick + 1:
                    c = "o"
                elif i == 1:
                    c = hi if left else lo
                elif i == thick:
                    c = lo if left else hi
                else:
                    c = mid
                px(im, x, y, c)


def leaf(im, cx, cy, dx, dy, length=7):
    """Листок от точки (cx, cy) в сторону (dx, dy): острый кончик, светлая жилка, тень с одной стороны."""
    widths = {4: [0, 1, 1, 0], 5: [0, 1, 1, 1, 0], 6: [0, 1, 2, 1, 1, 0], 7: [0, 1, 2, 2, 1, 1, 0]}.get(length, [0, 1, 2, 2, 1, 0])
    nx, ny = -dy, dx
    for k, w in enumerate(widths):
        x = cx + dx * k
        y = cy + dy * k
        for s in range(-w, w + 1):
            c = "l1"
            if s == -w and w > 0:
                c = "l2"
            if s == w and w > 0:
                c = "l0"
            px(im, x + nx * s, y + ny * s, c)
        if 0 < k < len(widths) - 1:
            px(im, x, y, "l2" if k < len(widths) - 2 else "l1")
    # черенок
    px(im, cx - dx, cy - dy, "l0")


def thorn(im, x, y, dx, dy, n=4):
    """Шип: широкое тёмное основание, острый светлый кончик. Растёт из (x, y) в сторону (dx, dy)."""
    nx, ny = -dy, dx
    for k in range(n):
        w = 1 if k < n // 2 else 0
        cx, cy = x + dx * k, y + dy * k
        for s in range(-w, w + 1):
            px(im, cx + nx * s, cy + ny * s, "t0")
        if k >= n - 2:
            px(im, cx, cy, "t1")
    if dx and dy:
        # косой шип: подровнять основание
        px(im, x + dx, y, "t0")
        px(im, x, y + dy, "t0")


def rosette(im, cx, cy):
    """Золотая розетка с красным камнем в середине — украшение угла."""
    for y in range(-5, 6):
        for x in range(-5, 6):
            d = x * x + y * y
            if d <= 26:
                c = "g1"
                if d >= 20:
                    c = "o"
                elif x + y <= -3:
                    c = "g2"
                elif x + y >= 4:
                    c = "g0"
                # четыре лепестка-зубца
                if d >= 14 and abs(x) > 1 and abs(y) > 1:
                    c = "o" if d >= 17 else c
                px(im, cx + x, cy + y, c)
    px(im, cx - 2, cy - 3, "g3")
    px(im, cx - 3, cy - 2, "g3")
    for (x, y, c) in [(0, 0, "r"), (-1, 0, "r"), (0, -1, "r2"), (-1, -1, "r2"), (1, 0, "r"), (0, 1, "r"), (1, 1, "r"), (-1, 1, "r"), (1, -1, "r")]:
        px(im, cx + x, cy + y, c)
    for (x, y) in [(-2, -1), (-2, 0), (-2, 1), (2, -1), (2, 0), (2, 1), (-1, -2), (0, -2), (1, -2), (-1, 2), (0, 2), (1, 2)]:
        px(im, cx + x, cy + y, "o")


def corners(im, art):
    """Нарисованный левый верхний угол отражается в остальные три."""
    w, h = im.size
    a = art
    im.alpha_composite(a, (0, 0))
    im.alpha_composite(a.transpose(Image.FLIP_LEFT_RIGHT), (w - a.width, 0))
    im.alpha_composite(a.transpose(Image.FLIP_TOP_BOTTOM), (0, h - a.height))
    im.alpha_composite(a.transpose(Image.ROTATE_180), (w - a.width, h - a.height))


# ---------- Большая панель: окна, боковая панель, меню ----------

def make_panel():
    W = 56
    M = 22
    im = Image.new("RGBA", (W, W), C["x"])
    stone(im, 7, 7, W - 7, W - 7, 7)
    # внутренняя тень у рамки
    for i in range(W):
        for j in (8, 9):
            pass
    bevel_frame(im, 5, 5, W - 5, W - 5, thick=3)
    for x in range(10, W - 10):
        px(im, x, 10, "sh")
    for y in range(10, W - 10):
        px(im, 10, y, "sh")
    # Шипы по краям: на каждом отрезке края шип наружу
    mid = W // 2
    thorn(im, mid, 4, 0, -1, 4)
    thorn(im, mid, W - 5, 0, 1, 4)
    thorn(im, 4, mid, -1, 0, 4)
    thorn(im, W - 5, mid, 1, 0, 4)
    # Угол: розетка, листья вдоль краёв, большой шип наружу
    art = Image.new("RGBA", (M, M), C["x"])
    leaf(art, 12, 3, 1, 0, 7)
    leaf(art, 3, 12, 0, 1, 7)
    thorn(art, 15, 4, 0, -1, 4)
    thorn(art, 4, 15, -1, 0, 4)
    thorn(art, 3, 3, -1, -1, 4)
    rosette(art, 7, 7)
    px(art, 7, 7, "r2")
    corners(im, art)
    save(im, "panel")
    return W, M


# ---------- Кнопки ----------

def make_button(name, state):
    W, H = 24, 18
    im = Image.new("RGBA", (W, H), C["x"])
    light = {"normal": 0, "hover": 14, "pressed": -6, "disabled": -4, "primary": 6, "primary_hover": 18}[state]
    stone(im, 4, 4, W - 4, H - 4, 11, 236, max(-10, light))
    # верх светлее: объём
    for x in range(4, W - 4):
        c = list(im.getpixel((x, 4)))
        im.putpixel((x, 4), tuple([min(255, v + 18) for v in c[:3]] + [c[3]]))
    rim = ("g2", "g1", "g0")
    if state == "hover" or state == "primary_hover":
        rim = ("g3", "g2", "g1")
    if state == "disabled":
        rim = ((96, 86, 66, 255), (70, 62, 48, 255), (46, 40, 30, 255))
    bevel_frame(im, 2, 2, W - 2, H - 2, thick=2, inverted=state == "pressed", rim=rim)
    # Колючки на углах
    for (x, y, dx, dy) in [(1, 1, -1, -1), (W - 2, 1, 1, -1), (1, H - 2, -1, 1), (W - 2, H - 2, 1, 1)]:
        px(im, x, y, "t0")
        px(im, x + dx, y + dy, "t1")
    if state.startswith("primary"):
        # Главная кнопка: зелёные листья по краям
        art = Image.new("RGBA", (8, 6), C["x"])
        leaf(art, 1, 2, 1, 0, 6)
        im.alpha_composite(art, (3, 0))
        im.alpha_composite(art.transpose(Image.ROTATE_180), (W - 11, H - 6))
    save(im, "btn_" + state)


# ---------- Плитки, карточки, верхняя полоса, разделитель ----------

def make_card():
    W = 18
    im = Image.new("RGBA", (W, W), C["x"])
    stone(im, 1, 1, W - 1, W - 1, 21, 120, 8)
    for x in range(W):
        px(im, x, 0, "g0")
        px(im, x, W - 1, "o")
    for y in range(W):
        px(im, 0, y, "g1")
        px(im, W - 1, y, "o")
    art = Image.new("RGBA", (8, 6), C["x"])
    leaf(art, 1, 2, 1, 0, 6)
    im.alpha_composite(art, (0, 0))
    save(im, "card")


def make_tile():
    W = 14
    im = Image.new("RGBA", (W, W), C["x"])
    stone(im, 2, 2, W - 2, W - 2, 31, 150, -4)
    bevel_frame(im, 0, 0, W, W, thick=1, inverted=True, rim=("g1", "g0", (60, 40, 12, 255)))
    save(im, "tile")


def wood(im, x0, y0, x1, y1, seed, alpha=244):
    """Тёмное дерево: доски с волокнами, сучками и щелями между досками."""
    rnd = random.Random(seed)
    base = [(34, 22, 13), (42, 28, 16), (50, 33, 19)]
    for y in range(y0, y1):
        band = (y - y0) % 5
        for x in range(x0, x1):
            if band == 4:
                c = (18, 11, 6)
            else:
                k = (x * 3 + y * 7 + rnd.randint(0, 2)) % 9
                c = base[0] if k < 3 else (base[1] if k < 7 else base[2])
                if band == 0:
                    c = tuple(min(255, v + 10) for v in c)
            px(im, x, y, c + (alpha,))
    for _ in range((x1 - x0) // 16):
        kx = rnd.randint(x0 + 2, x1 - 3)
        ky = y0 + rnd.randint(0, (y1 - y0) // 5 - 1) * 5 + 2
        px(im, kx, ky, (20, 12, 6, alpha))
        px(im, kx + 1, ky, (62, 42, 24, alpha))


def make_topbar():
    W, H = 48, 22
    im = Image.new("RGBA", (W, H), C["x"])
    wood(im, 0, 0, W, 13, 41, 244)
    for x in range(W):
        px(im, x, 12, "g2")
        px(im, x, 13, "g1")
        px(im, x, 14, "g1" if x % 4 else "g2")
        px(im, x, 15, "g0")
        px(im, x, 16, "o")
    # заклёпки на золотой полосе
    for x in (6, 30):
        px(im, x, 13, "g3")
        px(im, x + 1, 13, "g2")
        px(im, x, 14, "g0")
    # колючая лоза свисает вниз
    thorn(im, 5, 17, 0, 1, 4)
    leaf(im, 11, 18, 1, 0, 6)
    thorn(im, 27, 17, 0, 1, 3)
    leaf(im, 37, 18, -1, 0, 4)
    thorn(im, 44, 17, 0, 1, 2)
    save(im, "topbar")


def make_divider():
    W, H = 16, 3
    im = Image.new("RGBA", (W, H), C["x"])
    for x in range(W):
        px(im, x, 1, "g0" if x % 2 else "g1")
    # ромбик и листок на каждом отрезке
    px(im, 4, 0, "g2")
    px(im, 3, 1, "g2")
    px(im, 4, 1, "g3")
    px(im, 5, 1, "g1")
    px(im, 4, 2, "g0")
    px(im, 11, 0, "l2")
    px(im, 12, 1, "l1")
    px(im, 11, 1, "l1")
    save(im, "divider")


if __name__ == "__main__":
    make_panel()
    for s in ["normal", "hover", "pressed", "disabled", "primary", "primary_hover"]:
        make_button("btn", s)
    make_card()
    make_tile()
    make_topbar()
    make_divider()
