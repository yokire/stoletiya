# Готовит картинки из Canva для карты: убирает пурпурный фон (#FF00FF), делит лист на
# отдельные предметы по самим фигурам и сохраняет каждый в ../art/<лист>_<номер>.png.
# Запуск: python3 prep_art.py (нужен Pillow).
import os

from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "..", "art")

# лист: сколько предметов в ряду
SHEETS = {"city_west": 3, "city_slav": 3, "ships": 4}


def is_bg(c):
    r, g, b = c[:3]
    # пурпур и его смесь с краем фигуры
    if r > 150 and b > 150 and g < 120 and abs(r - b) < 90:
        return True
    return r > 110 and b > 90 and g < r * 0.62 and g < b * 0.7 and abs(r - b) < 70


def prep(name, n):
    src = Image.open(os.path.join(HERE, name + ".png")).convert("RGBA")
    w, h = src.size
    px = src.load()
    for y in range(h):
        for x in range(w):
            if is_bg(px[x, y]):
                px[x, y] = (0, 0, 0, 0)
    # столбцы, где нет ни одного пикселя, разделяют предметы
    cols = [any(px[x, y][3] for y in range(h)) for x in range(w)]
    runs = []
    x = 0
    while x < w:
        if cols[x]:
            x0 = x
            while x < w and cols[x]:
                x += 1
            runs.append([x0, x])
        else:
            x += 1
    # склеиваем мелкие куски с соседями, пока предметов не станет n
    while len(runs) > n:
        gaps = [runs[i + 1][0] - runs[i][1] for i in range(len(runs) - 1)]
        i = gaps.index(min(gaps))
        runs[i] = [runs[i][0], runs[i + 1][1]]
        del runs[i + 1]
    os.makedirs(OUT, exist_ok=True)
    for i, (x0, x1) in enumerate(runs):
        part = src.crop((x0, 0, x1, h))
        bb = part.getbbox()
        part = part.crop(bb)
        part.save(os.path.join(OUT, "%s_%d.png" % (name, i)))
        print(name, i, part.size)


if __name__ == "__main__":
    for k, v in SHEETS.items():
        if os.path.exists(os.path.join(HERE, k + ".png")):
            prep(k, v)
