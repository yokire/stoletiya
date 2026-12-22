import numpy as np
from PIL import Image, ImageFilter
from collections import deque
from runs import runs2
def load(p): return Image.open(p).convert("RGB")
def vext(img, x, w, y0, y1, thr=75, frac=0.06):
    a = np.array(img.crop((x, y0, x+w, y1))).max(2)
    on = (a>thr).sum(1) > w*frac
    idx = np.nonzero(on)[0]
    return y0+idx[0], y0+idx[-1]+1
def key(im, thr=48, dist=38, seeds=None, feather=True):
    """Убрать тёмный фон заливкой от краёв: пиксели темнее thr и близкие по цвету к фону"""
    a = np.array(im.convert("RGBA")).astype(int)
    h, w = a.shape[:2]
    rgb = a[..., :3]
    lum = rgb.max(2)
    vis = np.zeros((h, w), bool)
    q = deque()
    pts = seeds or ([(0, x) for x in range(w)] + [(h-1, x) for x in range(w)] + [(y, 0) for y in range(h)] + [(y, w-1) for y in range(h)])
    for p in pts:
        if lum[p] < thr: vis[p] = True; q.append(p)
    while q:
        y, x = q.popleft()
        c = rgb[y, x]
        for dy, dx in ((1,0),(-1,0),(0,1),(0,-1)):
            ny, nx = y+dy, x+dx
            if 0<=ny<h and 0<=nx<w and not vis[ny, nx]:
                if lum[ny, nx] < thr and np.abs(rgb[ny, nx]-c).sum() < dist:
                    vis[ny, nx] = True; q.append((ny, nx))
    al = np.where(vis, 0, 255).astype(np.uint8)
    m = Image.fromarray(al)
    if feather:
        m = m.filter(ImageFilter.MinFilter(3)).filter(ImageFilter.GaussianBlur(0.8))
    out = im.convert("RGBA"); out.putalpha(m)
    return out
def bbox_alpha(im, t=20):
    a = np.array(im)[..., 3]
    ys, xs = np.nonzero(a > t)
    return im.crop((xs.min(), ys.min(), xs.max()+1, ys.max()+1))
def fit(im, W, H, valign="center"):
    """Вписать с сохранением пропорций в W×H, прозрачные поля"""
    w, h = im.size
    k = min(W/w, H/h)
    nw, nh = max(1, round(w*k)), max(1, round(h*k))
    r = im.resize((nw, nh), Image.LANCZOS)
    out = Image.new("RGBA", (W, H), (0,0,0,0))
    oy = (H-nh)//2 if valign=="center" else H-nh
    out.alpha_composite(r, ((W-nw)//2, oy))
    return out
def sharpen(im):
    return im.filter(ImageFilter.UnsharpMask(radius=1.2, percent=60, threshold=2))
def goldmask(a):
    R,G,B = a[...,0].astype(int),a[...,1].astype(int),a[...,2].astype(int)
    return (R>105)&(G>65)&(R-B>45)
def frame_box(img, x, w, y0, y1, k=0.45):
    a = np.array(img.crop((x, y0, x+w, y1)))
    g = goldmask(a)
    rows = np.nonzero(g.sum(1) > w*k)[0]
    if len(rows) < 2:
        return None
    return y0+rows[0], y0+rows[-1]+1
from PIL import ImageDraw
def badge(inner, S):
    """Значок на тёмно-синей плашке в золотой рамке, одинаковой для всех"""
    big = S * 4
    out = Image.new("RGBA", (big, big), (0,0,0,0))
    d = ImageDraw.Draw(out)
    r = big // 7
    d.rounded_rectangle((2, 2, big-3, big-3), r, fill=(10, 18, 34, 255))
    pad = big // 9
    g = inner.resize((big-2*pad, big-2*pad), Image.LANCZOS)
    mask = Image.new("L", (big, big), 0)
    ImageDraw.Draw(mask).rounded_rectangle((pad, pad, big-pad, big-pad), r//2, fill=255)
    layer = Image.new("RGBA", (big, big), (0,0,0,0)); layer.paste(g, (pad, pad))
    out = Image.composite(layer, out, mask)
    d = ImageDraw.Draw(out)
    w = max(4, big // 22)
    d.rounded_rectangle((2, 2, big-3, big-3), r, outline=(70, 42, 10, 255), width=w+4)
    d.rounded_rectangle((4, 4, big-5, big-5), r, outline=(226, 176, 80, 255), width=w)
    d.rounded_rectangle((4+w, 4+w, big-5-w, big-5-w), r-w, outline=(255, 232, 160, 120), width=max(1, w//3))
    return out.resize((S, S), Image.LANCZOS)
import cv2
def comps(t, thr=40):
    a = (np.array(t)[..., 3] > thr).astype(np.uint8)
    n, lab, st, cen = cv2.connectedComponentsWithStats(a, 8)
    return n, lab, st, cen
def clean(t, k=0.03, minh=5):
    n, lab, st, cen = comps(t)
    if n <= 1: return t
    big = st[1:, 4].max()
    keep = np.zeros(n, bool)
    for i in range(1, n):
        x, y, w, h, ar = st[i]
        if ar >= big*k and h >= minh and not (h <= 6 and w > 8*h):
            keep[i] = True
    a = np.array(t)
    a[..., 3] = np.where(keep[lab], a[..., 3], 0)
    return bbox_alpha(Image.fromarray(a), 40)
