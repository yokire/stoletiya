# Вырезает кадры войск из листов игрока (4 фигуры на листе, прозрачный фон, свиток внизу)
# и делает перекрашенные войска для стран без листов. Итог: art/units/n/<страна>/<лист>.png —
# полоса из 4 кадров одной ширины, ноги на нижнем краю, туловище по центру клетки.
import sys, os, json, colorsys
import numpy as np, cv2
from PIL import Image

SRC = sys.argv[1]          # папка с листами: <страна>/<лист>.png
OUT = sys.argv[2]          # godot/art/troops
H_OUT = 200                # высота самой высокой фигуры листа после уменьшения

# Кадры, которые у игрока вышли не как остальные: заменяем соседним по шагу
BAD = {("tarsia", "archer"): {3: 1}, ("velesgrad", "infantry"): {1: 3},
       ("velesgrad", "archer"): {3: 1}, ("ostmark", "archer"): {2: 0},
       ("liorna", "infantry"): {0: 1, 1: 3, 2: 1, 3: 3}}

def figures(path):
    im = np.array(Image.open(path).convert("RGBA"))
    a = im[:, :, 3]
    n, lab, st, cen = cv2.connectedComponentsWithStats((a > 30).astype(np.uint8), 8)
    big = [i for i in range(1, n) if st[i, 4] > 3000 and st[i, 3] > 200]
    big.sort(key=lambda i: st[i, 0])
    if len(big) != 4:
        raise SystemExit("%s: %d фигур" % (path, len(big)))
    own = {i: [i] for i in big}
    for i in range(1, n):
        if i in big or st[i, 4] < 6:
            continue
        cy = cen[i][1]
        if cy > 650 and st[i, 2] > 150:   # свиток
            continue
        if st[i, 1] > 650 and st[i, 3] < 80 and st[i, 4] > 2000:
            continue
        cx = cen[i][0]
        best = min(big, key=lambda b: 0 if st[b, 0] <= cx <= st[b, 0] + st[b, 2] else min(abs(cx - st[b, 0]), abs(cx - st[b, 0] - st[b, 2])))
        # цифры кадров над фигурой не берём
        if st[i, 4] < 1500 and st[i, 1] + st[i, 3] < st[best, 1] + 4:
            continue
        own[best].append(i)
    out = []
    for b in big:
        m = np.isin(lab, own[b])
        ys, xs = np.where(m)
        y0, y1, x0, x1 = ys.min(), ys.max() + 1, xs.min(), xs.max() + 1
        fig = im[y0:y1, x0:x1].copy()
        fig[~m[y0:y1, x0:x1]] = 0
        # опора по горизонтали: середина туловища (средняя треть высоты)
        hh = y1 - y0
        band = m[y0 + hh // 3: y0 + 2 * hh // 3, x0:x1]
        bx = np.where(band)[1]
        anchor = float(np.median(bx)) if bx.size else (x1 - x0) / 2
        out.append((fig, anchor))
    return out

def strip(figs, order=(0, 1, 2, 3)):
    hmax = max(f.shape[0] for f, _ in figs)
    k = H_OUT / hmax
    sc = []
    for f, an in figs:
        w = max(1, int(round(f.shape[1] * k))); h = max(1, int(round(f.shape[0] * k)))
        # уменьшение с учётом прозрачности: премультипликация, чтобы края не темнели
        fp = f.astype(np.float32); fp[:, :, :3] *= fp[:, :, 3:4] / 255.0
        r = cv2.resize(fp, (w, h), interpolation=cv2.INTER_AREA)
        al = np.maximum(r[:, :, 3:4], 1e-3)
        r[:, :, :3] = np.clip(r[:, :, :3] * 255.0 / al, 0, 255)
        sc.append((np.clip(r, 0, 255).astype(np.uint8), an * k))
    left = max(an for f, an in sc); right = max(f.shape[1] - an for f, an in sc)
    cw = int(np.ceil(left + right)) + 4; ch = int(np.ceil(H_OUT)) + 2
    img = np.zeros((ch, cw * 4, 4), np.uint8)
    for slot, src in enumerate(order):
        f, an = sc[src]
        x = int(round(slot * cw + 2 + left - an)); y = ch - 1 - f.shape[0]
        img[y:y + f.shape[0], x:x + f.shape[1]] = f
    return img

def dom_hue(img, near, span=0.09):
    rgb = img[:, :, :3].reshape(-1, 3) / 255.0; a = img[:, :, 3].reshape(-1)
    hsv = cv2.cvtColor((rgb.reshape(-1, 1, 3) * 255).astype(np.uint8), cv2.COLOR_RGB2HSV_FULL).reshape(-1, 3) / 255.0
    sel = (a > 200) & (hsv[:, 1] > 0.3) & (hsv[:, 2] > 0.2)
    d = np.abs(((hsv[:, 0] - near + 0.5) % 1.0) - 0.5)
    sel &= d < span
    if sel.sum() < 50:
        return near, 0.5, 0.5
    h = hsv[sel, 0]
    hist, e = np.histogram(((h - near + 0.5) % 1.0), bins=60, range=(0, 1))
    pk = (e[hist.argmax()] + e[hist.argmax() + 1]) / 2 + near - 0.5
    return pk % 1.0, float(np.median(hsv[sel, 1])), float(np.median(hsv[sel, 2]))

def recolor(img, src_h, src_s, src_v, tgt, width=0.07, min_s=0.28):
    th, ts, tv = colorsys.rgb_to_hsv(*[int(tgt[i:i + 2], 16) / 255 for i in (0, 2, 4)])
    ts = min(max(ts, 0.4), 0.62); tv = min(max(tv, 0.5), 0.74)
    rgb = img[:, :, :3]
    hsv = cv2.cvtColor(rgb, cv2.COLOR_RGB2HSV_FULL).astype(np.float32) / 255.0
    d = np.abs(((hsv[:, :, 0] - src_h + 0.5) % 1.0) - 0.5)
    w = np.clip(1.0 - (d - width) / 0.03, 0, 1) * np.clip((hsv[:, :, 1] - min_s) / 0.1, 0, 1)
    nh = (hsv[:, :, 0] - src_h + th) % 1.0
    ns = np.clip(hsv[:, :, 1] * ts / max(src_s, 0.05), 0, 1)
    nv = np.clip(hsv[:, :, 2] * tv / max(src_v, 0.05), 0, 1)
    new = np.stack([nh, ns, nv], -1)
    # оттенок по кругу: смешиваем только там, где маска полная, иначе берём новый оттенок с весом
    out = hsv.copy()
    out[:, :, 0] = np.where(w > 0, nh, hsv[:, :, 0])
    out[:, :, 1] = hsv[:, :, 1] * (1 - w) + ns * w
    out[:, :, 2] = hsv[:, :, 2] * (1 - w) + nv * w
    res = cv2.cvtColor((np.clip(out, 0, 1) * 255).astype(np.uint8), cv2.COLOR_HSV2RGB_FULL)
    o = img.copy(); o[:, :, :3] = res
    return o

def hue_of(hexs):
    return colorsys.rgb_to_hsv(*[int(hexs[i:i + 2], 16) / 255 for i in (0, 2, 4)])[0]

if __name__ == "__main__":
    nat = json.load(open(sys.argv[3]))
    slugs = {"valdoria": "Валдория", "kern": "Кэрн", "liorna": "Лиорна", "ober": "Обер", "korven": "Корвен",
             "tarsia": "Тарсия", "hladia": "Хладия", "velesgrad": "Велесград", "urgai": "Ургай",
             "ostmark": "Остмарк", "belogorie": "Белогорье"}
    made = {}
    for slug in sorted(os.listdir(SRC)):
        d = os.path.join(SRC, slug)
        if not os.path.isdir(d):
            continue
        os.makedirs(os.path.join(OUT, slug), exist_ok=True)
        made[slug] = {}
        for f in sorted(os.listdir(d)):
            if not f.endswith(".png"):
                continue
            sheet = f[:-4]
            order = [0, 1, 2, 3]
            for k, v in BAD.get((slug, sheet), {}).items():
                order[k] = v
            img = strip(figures(os.path.join(d, f)), order)
            made[slug][sheet] = img
            Image.fromarray(img).save(os.path.join(OUT, slug, sheet + ".png"))
            print(slug, sheet, img.shape)
    # Страны без листов: войска похожей страны в своих цветах
    FROM = {"shaar": ("tarsia", "Шаар"), "ashur": ("ostmark", "Ашур"), "zein": ("velesgrad", "Зейн"),
            "kemet": ("belogorie", "Кемет"), "mbari": ("korven", "Мбари"), "tamir": ("valdoria", "Тамир")}
    for slug, (src, base) in FROM.items():
        os.makedirs(os.path.join(OUT, slug), exist_ok=True)
        near = hue_of(nat[slugs[src]]["color"])
        if src == "belogorie": near = 0.58
        if src == "ostmark": near = 0.74
        for sheet, img in made[src].items():
            h, s, v = dom_hue(img, near)
            if src == "ostmark": h = 0.74
            o = recolor(img, h, s, v, nat[base]["color"], width=0.035 if src == "tarsia" else (0.1 if src == "ostmark" else 0.08),
                        min_s=0.55 if src == "tarsia" else 0.25)
            Image.fromarray(o).save(os.path.join(OUT, slug, sheet + ".png"))
            print(slug, "<-", src, sheet, "hue %.3f" % h)
