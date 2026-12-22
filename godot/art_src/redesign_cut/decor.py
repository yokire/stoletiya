import os
import numpy as np
from lib import *
img = load('/mnt/user-data/uploads/d4a30bff-image.png')
OUT='/tmp/rd/out/ui'
def cut(box, ins=6, thr=48, dist=30):
    x0,y0,x1,y1 = box
    t = key(img.crop((x0+ins, y0+ins, x1-ins, y1-ins)), thr=thr, dist=dist)
    return bbox_alpha(t, 30)
def up(t, k): return sharpen(t.resize((round(t.size[0]*k), round(t.size[1]*k)), Image.LANCZOS))
up(cut((25,1000,441,1105)), 1.4).save(OUT+'/v2_ribbon_crest.png')
up(cut((456,988,557,1139), ins=5), 1.6).save(OUT+'/v2_banner.png')
up(cut((575,995,737,1123)), 1.5).save(OUT+'/v2_compass.png')
up(cut((750,995,1051,1125), thr=70, dist=40), 1.5).save(OUT+'/v2_castles.png')
# облака: белое остаётся, небо уходит
t = img.crop((24,1164,440,1299)).convert("RGBA")
a = np.array(t).astype(float)
mn = a[..., :3].min(2)
blue = a[..., 2] - a[..., 0]
al = np.clip((mn - 150) / 70, 0, 1) * np.clip(1 - (blue - 25) / 60, 0, 1)
o = np.array(t); o[..., :3] = np.clip(a[..., :3] + (255 - a[..., :3]) * 0.4, 0, 255); o[..., 3] = (al*235).astype(np.uint8)
Image.fromarray(o).resize((832, 270), Image.LANCZOS).save(OUT+'/v2_clouds.png')
# замки: небо уходит заливкой сверху по плавному градиенту
box = (756,1001,1045,1119)
t0 = img.crop(box)
w, h = t0.size
seeds = [(0, x) for x in range(w)] + [(y, 0) for y in range(h//2)] + [(y, w-1) for y in range(h//2)]
t = key(t0, thr=140, dist=9, seeds=seeds)
up(t, 1.5).save(OUT+'/v2_castles.png')
# облака: края мягко гаснут
c = Image.open(OUT+'/v2_clouds.png')
a = np.array(c).astype(float)
H, W = a.shape[:2]
fx = np.clip(np.minimum(np.arange(W), W-1-np.arange(W)) / 90, 0, 1)
fy = np.clip(np.minimum(np.arange(H), H-1-np.arange(H)) / 50, 0, 1)
a[..., 3] *= fy[:, None] * fx[None, :]
Image.fromarray(a.astype(np.uint8)).save(OUT+'/v2_clouds.png')
