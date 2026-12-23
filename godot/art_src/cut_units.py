"""Рисунки войск, флота и караванов с листа игрока (карточки «Рыцари», «Арабы», «Кочевники»,
«Вольные земли», «Караваны»). Фон карточки убираем заливкой от краёв, подписи и цифры не берём.
Пишет в art/units (в репозиторий не кладётся). Запуск из папки godot:
python3 -I art_src/cut_units.py <лист>"""
import os, sys
from collections import deque
import numpy as np
from PIL import Image, ImageFilter

SRC = sys.argv[1]
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "art", "units")
im = Image.open(SRC).convert("RGB")
A = np.asarray(im).astype(float) / 255.0

COLS = [(28, 216), (232, 407), (424, 626), (641, 819), (836, 1018), (1034, 1215), (1231, 1415)]
ROWS = {"": (57, 196), "_arab": (295, 425), "_nomad": (526, 652)}


def comps(mask):
    h, w = mask.shape
    lab = np.zeros((h, w), int)
    sizes = [0]
    cur = 0
    for y in range(h):
        for x in range(w):
            if mask[y, x] and not lab[y, x]:
                cur += 1
                q = deque([(y, x)]); lab[y, x] = cur; n = 0
                while q:
                    cy, cx = q.popleft(); n += 1
                    for dy in (-1, 0, 1):
                        for dx in (-1, 0, 1):
                            ny, nx = cy + dy, cx + dx
                            if 0 <= ny < h and 0 <= nx < w and mask[ny, nx] and not lab[ny, nx]:
                                lab[ny, nx] = cur; q.append((ny, nx))
                sizes.append(n)
    return lab, sizes


def cut(box, tol=0.17, holes=False):
    x0, y0, x1, y1 = box
    x0 += 3; y0 += 3; x1 -= 3; y1 -= 3
    rgb = A[y0:y1, x0:x1]
    h, w = rgb.shape[:2]
    ring = np.concatenate([rgb[2:5, 70:].reshape(-1, 3), rgb[-5:-2].reshape(-1, 3), rgb[45:, 2:5].reshape(-1, 3), rgb[:, -5:-2].reshape(-1, 3)])
    bg = np.median(ring, 0)
    # фон светлеет и темнеет к краям карточки: сравниваем и с местным оттенком
    d = np.sqrt(((rgb - bg) ** 2).sum(-1))
    mx = rgb.max(-1); mn = rgb.min(-1)
    sat = (mx - mn) / np.maximum(mx, 1e-6)
    cand0 = (d < tol) & (sat < 0.32) & (mx > bg.max() - 0.2)
    # второй проход: сравниваем с местным цветом бумаги (размытым по уже найденному фону)
    wgt = Image.fromarray((cand0 * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(14))
    wv = np.asarray(wgt).astype(float) / 255.0
    loc = np.zeros_like(rgb)
    for ch in range(3):
        num = Image.fromarray((rgb[..., ch] * cand0 * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(14))
        loc[..., ch] = np.asarray(num).astype(float) / 255.0 / np.maximum(wv, 1e-3)
    loc = np.where(wv[..., None] > 0.02, loc, bg)
    dl = np.sqrt(((rgb - loc) ** 2).sum(-1))
    cand = ((dl < 0.11) | cand0) & (sat < 0.34)
    bgm = np.zeros((h, w), bool)
    q = deque()
    for y in range(h):
        for x in (0, w - 1):
            if cand[y, x]: bgm[y, x] = True; q.append((y, x))
    for x in range(w):
        for y in (0, h - 1):
            if cand[y, x] and not bgm[y, x]: bgm[y, x] = True; q.append((y, x))
    while q:
        cy, cx = q.popleft()
        for dy, dx in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            ny, nx = cy + dy, cx + dx
            if 0 <= ny < h and 0 <= nx < w and cand[ny, nx] and not bgm[ny, nx]:
                bgm[ny, nx] = True; q.append((ny, nx))
    if holes:
        # бумага, зажатая между луком и тетивой или ногами коня: крупные замкнутые пятна тоже фон
        hl = cand & ~bgm & (dl < 0.09)
        hlab, hs = comps(hl)
        for i, n in enumerate(hs):
            if i and n >= 25:
                bgm |= hlab == i
    fg = ~bgm
    # значок культуры в левом верхнем углу карточки не берём
    fg[:40, :60] = False
    lab, sizes = comps(fg)
    big = max(sizes)
    keep = np.isin(lab, [i for i, s in enumerate(sizes) if i and s >= big * 0.06])
    alpha = Image.fromarray((keep * 255).astype(np.uint8)).filter(ImageFilter.MinFilter(3)).filter(ImageFilter.GaussianBlur(0.7))
    rgba = Image.fromarray((rgb * 255).astype(np.uint8)).convert("RGBA")
    rgba.putalpha(alpha)
    return rgba.crop(rgba.getbbox())


def fit(img, size):
    tw, th = size
    k = min(tw / img.width, th / img.height)
    sm = img.resize((max(1, round(img.width * k)), max(1, round(img.height * k))), Image.LANCZOS)
    c = Image.new("RGBA", size, (0, 0, 0, 0))
    c.alpha_composite(sm, ((tw - sm.width) // 2, th - sm.height))
    return c


def sheet(img, fw, fh, name, mask_blue=False):
    """Лист из 4 кадров шага: фигура чуть приподнимается на 2-м и 4-м кадре"""
    fr = fit(img, (fw, fh - 2))
    s = Image.new("RGBA", (fw * 4, fh), (0, 0, 0, 0))
    for i in range(4):
        s.alpha_composite(fr, (i * fw, 2 - (1 if i % 2 else 0) - 1 + 1))
    s.save(os.path.join(OUT, name + ".png"))
    # маска перекраски: синяя ткань рыцарей — в цвет страны
    a = np.asarray(s).astype(float) / 255.0
    rgb = a[..., :3]
    mx = rgb.max(-1); mn = rgb.min(-1)
    sat = (mx - mn) / np.maximum(mx, 1e-6)
    blue = (rgb[..., 2] > rgb[..., 0] + 0.08) & (rgb[..., 2] >= rgb[..., 1]) & (sat > 0.25) & (a[..., 3] > 0.5)
    m = np.zeros(a.shape, np.uint8); m[..., 3] = 255
    if mask_blue:
        m[blue, 0] = 255
    Image.fromarray(m).save(os.path.join(OUT, name + "_mask.png"))


os.makedirs(os.path.join(OUT, "convoy"), exist_ok=True)
SHIP = {"": [(54, 48), (74, 72), (98, 70), (124, 118)], "_arab": [(60, 52), (92, 80), (108, 80), (128, 116)],
    "_nomad": [(56, 44), (88, 76), (112, 76), (128, 104)]}
for sfx, (ya, yb) in ROWS.items():
    box = lambda c: (COLS[c][0], ya, COLS[c][1], yb)
    sheet(cut(box(0), holes=True), 72, 96, "infantry" + sfx, sfx == "")
    sheet(cut(box(1), holes=True), 80, 96, "archer" + sfx, sfx == "")
    sheet(cut(box(2), holes=True), 128, 104, "cavalry" + sfx, sfx == "")
    for i in range(4):
        # корабли крупнее прежних в 2 раза: рисуются в долю размера картинки
        w, h = SHIP[sfx][i]
        fit(cut(box(3 + i)), (w * 2, h * 2)).save(os.path.join(OUT, "ships%s_%d.png" % (sfx, i)))
# вольные земли: ополченец (4 одинаковых кадра) и рваное знамя
mil = cut((28, 748, 214, 838), holes=True)
fr = fit(mil, (52, 70))
s = Image.new("RGBA", (52 * 4, 72), (0, 0, 0, 0))
for i in range(4):
    s.alpha_composite(fr, (i * 52, 1 + (i % 2)))
s.save(os.path.join(OUT, "militia.png"))
fit(cut((231, 748, 416, 838)), (60, 80)).save(os.path.join(OUT, "militia_banner.png"))
# караваны
for nm, c in [("cart", (28, 216)), ("camel", (233, 421)), ("barge", (437, 621)), ("cog", (637, 825))]:
    fit(cut((c[0], 940, c[1], 1028), holes=nm not in ("cog", "cart")), (288, 200)).save(os.path.join(OUT, "convoy", nm + ".png"))
print("ok")
