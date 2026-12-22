import os, colorsys
import numpy as np
from lib import *
img = load('/mnt/user-data/uploads/4e703034-image.png')
G = '/home/claude/stoletiya-repo/godot/'
OUT = '/tmp/rd/out/art'; os.makedirs(OUT+'/settle', exist_ok=True); os.makedirs(OUT+'/peaks', exist_ok=True); os.makedirs(OUT+'/convoy', exist_ok=True); os.makedirs('/tmp/rd/out/troops', exist_ok=True)
S = ["capital_south","capital_west","capital_wood","city_south","city_west","city_wood","fortress_south","fortress_west","fortress_wood","port_south","port_west","port_wood","town_south","town_west","town_wood","village_south","village_west","village_wood"]
SB = [(15,42,206,160),(227,42,206,160),(439,41,205,161),(651,37,182,164),(840,37,197,164),
      (15,217,189,150),(214,217,186,151),(409,218,184,150),(602,218,184,149),(795,217,195,151),
      (13,384,186,158),(203,385,193,158),(403,384,149,139),(558,385,148,138),(712,388,116,133),(834,386,106,115),(945,386,100,114),
      (14,553,121,94)]
C = ["city_slav_0","city_slav_1","city_slav_2","city_west_0","city_west_1","city_west_2"]
CB = [(8,680,95,93),(111,686,96,87),(215,687,99,86),(324,689,107,85),(441,688,101,86),(552,689,103,86)]
PK = ["peak_0","peak_1","peak_2","peak_3","peak_5"]
PB = [(15,814,166,111),(192,814,165,111),(368,814,158,111),(534,814,172,110),(717,815,193,110)]
SH = ["ships_0","ships_1","ships_2","ships_3","ships_arab_0","ships_arab_1","ships_arab_2","ships_arab_3","ships_nomad_0","ships_nomad_1","ships_nomad_2","ships_nomad_3"]
SHB = [(18,955,82,96),(102,955,71,96),(178,955,70,96),(251,955,103,96),(357,955,89,96),(451,954,89,97),(545,954,116,96),(668,955,86,96),(759,954,78,97),(840,955,92,96),(937,955,93,96),(17,1057,108,74)]
CV = ["barge","camel","cart","cog"]
CVB = [(17,1164,104,88),(128,1164,126,88),(262,1164,102,88),(372,1164,99,89)]
TR = ["archer","archer_arab","archer_nomad","cavalry","cavalry_arab","cavalry_nomad","infantry","infantry_arab","infantry_nomad","militia","militia_banner"]
TB = [(15,1288,128,65),(152,1288,130,65),(291,1287,143,65),(443,1287,116,63),(568,1287,140,62),(716,1287,153,62),(879,1287,148,62),
      (14,1366,139,75),(163,1366,143,75),(315,1366,137,75),(461,1366,128,75)]

def art(b, pill=19, thr=62, dist=34):
    x, y, w, h = b
    t = img.crop((x+5, y+5, x+w-5, y+h-pill))
    t = key(t, thr=thr, dist=dist)
    # мелкие обрывки рамки по краям — прочь: оставить самое крупное пятно и то, что рядом
    return clean(bbox_alpha(t, 40))

def place(t, path, W, H, k=1.0):
    fit(sharpen(t), round(W*k), round(H*k), valign="bottom").save(path)

for nm, b in zip(S, SB):
    o = Image.open(G+'art/settle/%s.png' % nm).size
    place(art(b, thr=78 if nm == "capital_south" else 62, dist=46 if nm == "capital_south" else 34), OUT+'/settle/%s.png' % nm, *o)
for nm, b in zip(C, CB):
    o = Image.open(G+'art/%s.png' % nm).size
    place(art(b, 17), OUT+'/%s.png' % nm, o[0]*2, o[1]*2)
for nm, b in zip(PK, PB):
    place(art(b), OUT+'/peaks/%s.png' % nm, 200, 150)
# пятой горы на листе нет: возьмём третью, отражённую
Image.open(OUT+'/peaks/peak_2.png').transpose(Image.FLIP_LEFT_RIGHT).save(OUT+'/peaks/peak_4.png')
for nm, b in zip(SH, SHB):
    o = Image.open(G+'art/%s.png' % nm).size
    place(art(b, 15), OUT+'/%s.png' % nm, o[0]*2, o[1]*2)
for nm, b in zip(CV, CVB):
    o = Image.open(G+'art/convoy/%s.png' % nm).size
    place(art(b, 17), OUT+'/convoy/%s.png' % nm, *o)

# войска: четыре кадра в ряд, низ по одной линии
def frames(t, n=4):
    n_, lab, st, cen = comps(t)
    order = sorted(range(1, n_), key=lambda i: -st[i, 4])[:n]
    order.sort(key=lambda i: cen[i][0])
    if len(order) < n:
        W = t.size[0]
        return [bbox_alpha(t.crop((W*i//n, 0, W*(i+1)//n, t.size[1])), 40) for i in range(n)]
    cx = [cen[i][0] for i in order]
    a = np.array(t)
    outs = []
    grp = np.zeros(n_, int) - 1
    for i in range(1, n_):
        if st[i, 4] < 4: continue
        grp[i] = int(np.argmin([abs(cen[i][0]-c) for c in cx]))
    for g in range(n):
        b = a.copy()
        b[..., 3] = np.where(grp[lab] == g, a[..., 3], 0)
        outs.append(bbox_alpha(Image.fromarray(b), 40))
    return outs

def mask(sheet, name):
    a = np.array(sheet).astype(float)/255
    m = np.zeros(a.shape, np.uint8)
    for y in range(a.shape[0]):
        for x in range(a.shape[1]):
            r, g, b, al = a[y, x]
            if al < 0.2: continue
            hh, ss, vv = colorsys.rgb_to_hsv(r, g, b)
            deg = hh*360
            cloth = flag = False
            if 195 <= deg <= 255 and ss > 0.25 and vv > 0.15: cloth = True
            if name.startswith("archer") and 70 <= deg <= 170 and ss > 0.22 and vv > 0.15: cloth = True
            if name.startswith("infantry") and (deg < 15 or deg > 340) and ss > 0.45 and vv > 0.25: flag = True
            m[y, x] = (255 if cloth else 0, 255 if flag else 0, 0, 255)
    return Image.fromarray(m)

for nm, b in zip(TR, TB):
    W, H = Image.open(G+'troops/%s.png' % nm).size
    t = art(b, 16, thr=60, dist=30)
    if nm == "militia_banner":
        sh = fit(t, W, H, valign="bottom")
    else:
        fr = frames(t)
        fw = W // 4
        sh = Image.new("RGBA", (W, H), (0,0,0,0))
        for i, f in enumerate(fr):
            sh.alpha_composite(fit(f, fw, H, valign="bottom"), (i*fw, 0))
    sh.save('/tmp/rd/out/troops/%s.png' % nm)
    mask(sh, nm).save('/tmp/rd/out/troops/%s_mask.png' % nm)
print("ok")
