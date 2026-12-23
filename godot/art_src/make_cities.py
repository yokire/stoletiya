"""Города по культурам из рисунков игрока (вид сверху, 1024×1024, подпись-свиток внизу).
Из каждого рисунка: столица (весь город в стенах), город (крепость и ближние кварталы),
крепость (только цитадель), порт, посёлок (квартал), деревня (хутор с полями за стенами).
Края мягко гаснут, свиток с подписью не попадает. Запуск: python3 art_src/make_cities.py <папка с рисунками>
"""
import os, sys
import numpy as np
from PIL import Image, ImageFilter

SRC = sys.argv[1] if len(sys.argv) > 1 else "/home/claude/city_art"
OUT = os.path.join(os.path.dirname(__file__), "..", "art", "cities")
CULT = ["west", "highland", "north", "tsar", "steppe", "sultan", "priest_south", "ashur", "jungle"]
# вид: (центр x, центр y, радиус, размер картинки)
CUTS = {
    "capital": (512, 512, 470, 320),
    "city": (512, 512, 300, 288),
    "fortress": (512, 512, 205, 256),
    "port": (512, 512, 300, 288),
    "town": (300, 300, 135, 224),
    "village": (125, 880, 118, 192),
}
# свои места для порта: где на рисунке вода с пристанями
PORT = {"north": (700, 560, 300), "priest_south": (330, 560, 280)}
# у кого деревня лучше в другом углу (в левом нижнем лес или горы)
VILLAGE = {"north": (250, 640, 115), "highland": (900, 140, 118), "jungle": (175, 115, 110),
           "steppe": (190, 880, 100), "priest_south": (900, 880, 110)}


def cut(img, cx, cy, r, size, seed):
    box = (cx - r, cy - r, cx + r, cy + r)
    t = img.crop(box).resize((size, size), Image.LANCZOS)
    a = np.array(t.convert("RGBA")).astype(np.float32)
    yy, xx = np.mgrid[0:size, 0:size]
    c = (size - 1) / 2.0
    ang = np.arctan2(yy - c, xx - c)
    rng = np.random.default_rng(seed)
    # неровный край: несколько синусов по кругу
    wob = np.zeros_like(ang)
    for k in (3, 5, 7, 11):
        wob += rng.uniform(0.008, 0.02) * np.sin(k * ang + rng.uniform(0, 6.28))
    d = np.sqrt((xx - c) ** 2 + (yy - c) ** 2) / c - wob
    alpha = np.clip((1.0 - d) / 0.2, 0.0, 1.0)
    alpha = alpha * alpha * (3 - 2 * alpha)
    a[..., 3] *= alpha
    out = Image.fromarray(a.astype(np.uint8))
    return out.filter(ImageFilter.UnsharpMask(radius=1.0, percent=50, threshold=2))


def main():
    os.makedirs(OUT, exist_ok=True)
    files = sorted(f for f in os.listdir(SRC) if f[:2].isdigit())
    for i, f in enumerate(files):
        cul = CULT[int(f[:2]) - 1]
        img = Image.open(os.path.join(SRC, f)).convert("RGB")
        if img.size != (1024, 1024):
            img = img.resize((1024, 1024), Image.LANCZOS)
        for kind, (cx, cy, r, size) in CUTS.items():
            if kind == "port" and cul in PORT:
                cx, cy, r = PORT[cul]
            if kind == "village" and cul in VILLAGE:
                cx, cy, r = VILLAGE[cul]
            cut(img, cx, cy, r, size, i * 31 + len(kind)).save(os.path.join(OUT, "%s_%s.png" % (kind, cul)))
        print(cul)


if __name__ == "__main__":
    main()
