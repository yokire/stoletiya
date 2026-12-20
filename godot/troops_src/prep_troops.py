# Готовит пиксельных солдат из картинок Canva (troops_src/*.png, 4 кадра в ряд, 200×100):
# убирает фон, режет на кадры, рисует маску для перекраски под цвет страны.
# Маска: красный канал — одежда и попона (перекрашиваются в цвет страны),
# зелёный — знамя (цвет флага). Запуск: python3 prep_troops.py (нужен Pillow).
import colorsys
import os

from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "..", "troops")
FRAMES = 4


def key_out(im, tol):
    """Фон сплошной: заливка от краёв по похожим пикселям становится прозрачной."""
    w, h = im.size
    px = im.load()
    bg = [px[x, y][:3] for x, y in [(0, 0), (w - 1, 0), (0, h - 1), (w - 1, h - 1), (w // 2, 0), (w // 2, h - 1)]]
    def near(c):
        return min(sum(abs(c[i] - b[i]) for i in range(3)) for b in bg) <= tol
    seen = set()
    stack = [(x, 0) for x in range(w)] + [(x, h - 1) for x in range(w)] + [(0, y) for y in range(h)] + [(w - 1, y) for y in range(h)]
    while stack:
        x, y = stack.pop()
        if (x, y) in seen or not (0 <= x < w and 0 <= y < h):
            continue
        seen.add((x, y))
        if not near(px[x, y][:3]):
            continue
        px[x, y] = (0, 0, 0, 0)
        stack += [(x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)]
    # Отдельные пятна фона внутри (между ногами) — тоже прочь
    for y in range(h):
        for x in range(w):
            c = px[x, y]
            if c[3] and sum(abs(c[i] - bg[0][i]) for i in range(3)) <= tol // 2:
                px[x, y] = (0, 0, 0, 0)


def despeckle(im):
    """Одинокие пиксели фона по краю фигуры убираем."""
    w, h = im.size
    px = im.load()
    kill = []
    for y in range(h):
        for x in range(w):
            if not px[x, y][3]:
                continue
            nb = 0
            for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                xx, yy = x + dx, y + dy
                if 0 <= xx < w and 0 <= yy < h and px[xx, yy][3]:
                    nb += 1
            if nb <= 1:
                kill.append((x, y))
    for p in kill:
        px[p] = (0, 0, 0, 0)


def masks(im, name):
    w, h = im.size
    px = im.load()
    m = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    mp = m.load()
    for y in range(h):
        for x in range(w):
            r, g, b, a = px[x, y]
            if not a:
                continue
            hh, ss, vv = colorsys.rgb_to_hsv(r / 255, g / 255, b / 255)
            deg = hh * 360
            cloth = False
            flag = False
            if name in ("infantry", "cavalry") and 195 <= deg <= 255 and ss > 0.2 and vv > 0.12:
                cloth = True
            if name == "archer" and 70 <= deg <= 170 and ss > 0.18 and vv > 0.12:
                cloth = True
            if name == "infantry" and (deg < 15 or deg > 340) and ss > 0.45 and vv > 0.25:
                flag = True
            mp[x, y] = (255 if cloth else 0, 255 if flag else 0, 0, 255)
    return m


def run(name, tol):
    src = Image.open(os.path.join(HERE, name + ".png")).convert("RGBA")
    key_out(src, tol)
    despeckle(src)
    despeckle(src)
    fw = src.width // FRAMES
    # общая рамка для всех кадров, чтобы фигура не прыгала
    boxes = [src.crop((i * fw, 0, (i + 1) * fw, src.height)).getbbox() for i in range(FRAMES)]
    boxes = [b for b in boxes if b]
    x0 = min(b[0] for b in boxes)
    y0 = min(b[1] for b in boxes)
    x1 = max(b[2] for b in boxes)
    y1 = max(b[3] for b in boxes)
    cw, ch = x1 - x0, y1 - y0
    sheet = Image.new("RGBA", (cw * FRAMES, ch), (0, 0, 0, 0))
    for i in range(FRAMES):
        sheet.alpha_composite(src.crop((i * fw + x0, y0, i * fw + x1, y1)), (i * cw, 0))
    os.makedirs(OUT, exist_ok=True)
    sheet.save(os.path.join(OUT, name + ".png"))
    masks(sheet, name).save(os.path.join(OUT, name + "_mask.png"))
    print("готово:", name, "кадр", cw, "×", ch)


if __name__ == "__main__":
    run("infantry", 30)
    run("cavalry", 26)
    run("archer", 30)
