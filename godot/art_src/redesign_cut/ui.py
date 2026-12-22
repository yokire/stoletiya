import os
import numpy as np
from lib import *
P='/mnt/user-data/uploads/d4a30bff-image.png'
OUT='/tmp/rd/out/ui'; os.makedirs(OUT, exist_ok=True)
img = load(P)

def tight(t):
    return bbox_alpha(t, 30)

def _plain_col(arr, c0, c1):
    """Самая «обычная» колонка в промежутке: ближе всех к средней"""
    seg = arr[:, c0:c1].astype(float)
    med = np.median(seg, axis=1, keepdims=True)
    d = np.abs(seg - med).sum(axis=(0, 2))
    return c0 + int(np.argmin(d))

def nine(im, W, H, c):
    """Растянуть рамку до W×H: углы c×c как есть; края и середина — из самой ровной
    колонки и строки, чтобы узоры с середины краёв не размножались"""
    w, h = im.size
    cx, cy = min(c, w//2-3, W//2), min(c, h//2-3, H//2)
    a = np.array(im.convert("RGBA"))
    px = _plain_col(a, cx, w-cx)
    py = _plain_col(a.transpose(1, 0, 2), cy, h-cy)
    xs = list(range(cx)) + [px]*(W-2*cx) + list(range(w-cx, w))
    ys = list(range(cy)) + [py]*(H-2*cy) + list(range(h-cy, h))
    # середина по вертикали внутри средней колонки — исходные строки, растянутые
    out = a[np.ix_(ys, xs)]
    mid = a[cy:h-cy, px:px+1]
    midr = np.array(Image.fromarray(mid).resize((1, H-2*cy), Image.LANCZOS))
    out[cy:H-cy, cx:W-cx] = np.repeat(midr, W-2*cx, axis=1)
    return Image.fromarray(out)

def skin(name, box, W, H, c, scale=1.0):
    t = key(img.crop(box), thr=40, dist=26)
    t = tight(t)
    # чуть крупнее исходника, затем растянуть края до нужного размера
    t = t.resize((round(t.size[0]*scale), round(t.size[1]*scale)), Image.LANCZOS)
    nine(sharpen(t), W, H, round(c*scale)).save(os.path.join(OUT, name + ".png"))
    return round(c*scale)

M = {}
# имя: (рамка на листе, итоговый размер, угол на листе)
SK = {
 "v2_bottombar": ((13,690,120,738), 160, 64, 12),
 "v2_btn_disabled": ((134,690,240,738), 160, 64, 12),
 "v2_btn_hover": ((253,690,359,738), 160, 64, 12),
 "v2_btn_normal": ((371,690,477,738), 160, 64, 12),
 "v2_btn_notif": ((488,690,592,738), 160, 64, 12),
 "v2_btn_pressed": ((601,690,707,738), 160, 64, 12),
 "v2_btn_primary": ((714,690,820,738), 160, 64, 12),
 "v2_btn_primary_hover": ((833,690,972,738), 160, 64, 12),
 "v2_card": ((989,687,1057,748), 96, 96, 12),
 "v2_panel": ((13,858,125,927), 160, 160, 20),
 "v2_topbar": ((684,864,869,910), 200, 64, 13),
 "v2_nav_active": ((1075,776,1152,817), 140, 56, 11),
 "v2_title": ((593,860,670,907), 120, 64, 11),
}
for nm, (box, W, H, c) in SK.items():
    M[nm] = skin(nm, box, W, H, c, 1.2 if nm in ("v2_panel", "v2_card") else 1.0)

# разделитель: тянется только по ширине
t = tight(key(img.crop((1071,697,1153,729)), thr=40, dist=26))
t = t.resize((round(t.size[0]*1.6), round(t.size[1]*1.6)), Image.LANCZOS)
nine(t, 200, t.size[1], round(14*1.6)).save(os.path.join(OUT, "v2_divider.png"))

# круглые: маска круга
def disc(name, box, ell=False, S=96):
    t = img.crop(box).convert("RGBA")
    w, h = t.size
    k = 4
    m = Image.new("L", (w*k, h*k), 0)
    d = ImageDraw.Draw(m)
    if ell:
        d.rounded_rectangle((k*2, k*2, w*k-k*2, h*k-k*2), (h*k-4*k)//2, fill=255)
    else:
        r = min(w, h)*k*0.47
        d.ellipse((w*k/2-r, h*k/2-r, w*k/2+r, h*k/2+r), fill=255)
    t.putalpha(m.resize((w, h), Image.LANCZOS))
    t = tight(t)
    if ell:
        k2 = 30 / t.size[1]
        t = t.resize((round(t.size[0]*k2), 30), Image.LANCZOS)
        nine(sharpen(t), max(48, t.size[0]), 30, 14).save(os.path.join(OUT, name + ".png"))
    else:
        fit(sharpen(t), S, S).save(os.path.join(OUT, name + ".png"))
disc("v2_round", (311,860,369,916))
disc("v2_round_red", (401,860,462,916))
disc("v2_pill", (143,866,207,902), True)
disc("v2_pill_on", (230,864,288,904), True)

# значки: белый или золотой рисунок без плашки
def glyph(name, box):
    t = img.crop(box).convert("RGBA")
    a = np.array(t).astype(float)
    lum = a[..., :3].max(2)
    sat = a[..., :3].max(2) - a[..., :3].min(2)
    al = np.clip((lum - 95) / 60, 0, 1)
    out = np.array(t); out[..., 3] = (al*255).astype(np.uint8)
    t = Image.fromarray(out)
    t = tight(t)
    fit(t, 64, 64).save(os.path.join(OUT, "v2_ic_" + name + ".png"))
GL = {"bell": (23,782,74,822), "crown": (116,782,168,822), "exit": (209,782,260,822), "ff": (302,782,350,822),
      "full": (390,782,436,822), "gear": (477,782,524,822), "note": (568,782,622,822), "pause": (671,782,727,822),
      "play": (769,782,820,822), "speaker": (864,782,913,822), "speaker_mute": (960,782,1040,822)}
for k, b in GL.items():
    glyph(k, b)

# щит: целиком
t = tight(key(img.crop((500,858,564,928)), thr=40, dist=26))
fit(sharpen(t.resize((t.size[0]*2, t.size[1]*2), Image.LANCZOS)), 96, 108).save(os.path.join(OUT, "v2_shield.png"))

import json
json.dump(M, open("/tmp/rd/out/ui_margins.json", "w"))
print(M)
