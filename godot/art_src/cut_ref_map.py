"""Рисунки поселений и гор для карты из картинки игрока (вид карты, который он прислал).
Вырезаем куски, траву вокруг делаем прозрачной, края плавно гасим, текст и знамя убираем.
Запуск: python3 art_src/cut_ref_map.py <картинка> (из папки godot). Сама картинка в репозиторий не кладётся."""
import os, sys
import numpy as np
from PIL import Image, ImageFilter

SRC = sys.argv[1]
OUT = os.path.join(os.path.dirname(__file__), "..", "art", "map2d")
im = Image.open(SRC).convert("RGB")
A = np.asarray(im).astype(float) / 255.0


def grass_mask(rgb, soft=False):
    r, g, b = rgb[..., 0], rgb[..., 1], rgb[..., 2]
    mx = rgb.max(-1); mn = rgb.min(-1)
    sat = np.where(mx > 0, (mx - mn) / np.maximum(mx, 1e-6), 0)
    # оттенок
    h = np.zeros_like(mx)
    d = np.maximum(mx - mn, 1e-6)
    h = np.where(mx == r, ((g - b) / d) % 6, h)
    h = np.where(mx == g, (b - r) / d + 2, h)
    h = np.where(mx == b, (r - g) / d + 4, h)
    h = h * 60
    if soft:
        # постройки и поля: убираем только зелёную траву, жёлтое поле и светлые шатры не трогаем
        return (h > 62) & (h < 115) & (sat > 0.2) & (mx > 0.3)
    grass = (h > 42) & (h < 115) & (sat > 0.22) & (mx > 0.42)
    # светлые тропы и песок тоже фон
    path = (h > 25) & (h < 60) & (sat < 0.38) & (mx > 0.6)
    return grass | path


def cut(box, size, erase=(), name="", feather=0.22, soft=False):
    x0, y0, x1, y1 = box
    rgb = A[y0:y1, x0:x1]
    hh, ww = rgb.shape[:2]
    gm = grass_mask(rgb, soft).astype(float)
    # трава уходит, но не дырами: размываем маску
    gm_img = Image.fromarray((gm * 255).astype(np.uint8)).filter(ImageFilter.MinFilter(3)).filter(ImageFilter.GaussianBlur(1.2))
    gm = np.asarray(gm_img).astype(float) / 255.0
    alpha = 1.0 - gm * 0.97
    # плавный овал по краям
    yy, xx = np.mgrid[0:hh, 0:ww]
    ex = (xx - ww / 2) / (ww / 2); ey = (yy - hh / 2) / (hh / 2)
    rr = np.sqrt(ex ** 2 + ey ** 2)
    edge = np.clip((1.0 - rr) / feather, 0, 1)
    alpha *= edge
    for ex0, ey0, ex1, ey1 in erase:
        alpha[max(0, ey0 - y0):max(0, ey1 - y0), max(0, ex0 - x0):max(0, ex1 - x0)] = 0
    a_img = Image.fromarray((np.clip(alpha, 0, 1) * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(0.8))
    rgba = Image.fromarray((rgb * 255).astype(np.uint8)).convert("RGBA")
    rgba.putalpha(a_img)
    # вписываем в нужный размер, низ по нижнему краю
    tw, th = size
    k = min(tw / ww, th / hh)
    sm = rgba.resize((max(1, int(ww * k)), max(1, int(hh * k))), Image.LANCZOS)
    canvas = Image.new("RGBA", size, (0, 0, 0, 0))
    canvas.alpha_composite(sm, ((tw - sm.width) // 2, th - sm.height))
    path = os.path.join(OUT, name)
    os.makedirs(os.path.dirname(path), exist_ok=True)
    canvas.save(path)


BANNER = [(585, 95, 890, 195)]  # знамя и подпись «Валдория (город)»
for st in ["west", "wood", "south"]:
    cut((372, 112, 958, 568), (300, 260), BANNER, "settle/capital_%s.png" % st, 0.18)
    cut((560, 175, 958, 560), (260, 220), BANNER, "settle/city_%s.png" % st)
    cut((416, 138, 598, 348), (260, 220), BANNER, "settle/fortress_%s.png" % st)
    cut((700, 392, 1064, 588), (300, 220), (), "settle/port_%s.png" % st)
cut((76, 36, 262, 152), (180, 152), (), "settle/town_west.png")
cut((0, 276, 162, 412), (180, 152), [(18, 300, 62, 352)], "settle/town_wood.png")
cut((118, 616, 322, 734), (180, 152), (), "settle/town_south.png")
cut((1056, 26, 1232, 122), (144, 112), (), "settle/village_west.png")
cut((1178, 536, 1312, 672), (144, 112), [(1222, 540, 1268, 610)], "settle/village_wood.png")
cut((126, 626, 240, 712), (144, 112), (), "settle/village_south.png")
# горы
for i, box in enumerate([(0, 182, 112, 268), (0, 586, 150, 690), (0, 640, 150, 744), (10, 590, 120, 700), (0, 190, 90, 262), (20, 630, 150, 740)]):
    cut(box, (200, 150), (), "peaks/peak_%d.png" % i, 0.3)
# постройки у поселений: мельница, церковь, рынок, поля, сад, лес, лодка, пристань, ворота, замок, башня, дома, мост, хутор
BLD = {"mill": (845, 172, 898, 230), "church": (745, 285, 810, 348), "stalls": (598, 358, 728, 404),
    "wheat": (832, 583, 922, 637), "plow": (298, 408, 362, 452), "orchard": (262, 452, 352, 520),
    "forest": (330, 55, 410, 135), "boat": (992, 410, 1052, 462), "docks": (915, 450, 975, 485),
    "gate": (782, 258, 835, 308), "keep": (478, 150, 662, 335), "tower": (362, 325, 402, 410),
    "houses": (488, 345, 565, 408), "timber": (672, 278, 742, 342), "house": (524, 552, 562, 588),
    "hut": (696, 243, 732, 278), "bridge": (336, 172, 394, 208), "farmstead": (92, 92, 170, 142),
    "barn": (1010, 480, 1052, 518), "houses2": (745, 370, 830, 440), "houses3": (400, 395, 470, 450),
    "rocks": (0, 182, 112, 268)}
for k, box in BLD.items():
    er = [(585, 150, 645, 190)] if k == "keep" else ()
    cut(box, (96, 96), er, "bld/%s.png" % k, 0.3, soft=(k != "rocks"))
print("ok")
