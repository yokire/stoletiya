import numpy as np
from PIL import Image
def runs(path, y0, y1, x0=0, x1=None, thr=70, gap=3, minw=12):
    im = np.array(Image.open(path).convert("RGB")).astype(int)
    band = im[y0:y1, x0:x1]
    R,G,B = band[...,0],band[...,1],band[...,2]
    gold = (R>110)&(G>70)&(R-B>50)
    col = gold.sum(0)
    on = col > (y1-y0)*0.25
    res=[]; i=0; n=len(on)
    while i<n:
        if on[i]:
            j=i
            while j<n and (on[j] or (j+gap<n and on[j:j+gap].any())): j+=1
            if j-i>=minw: res.append((x0+i, j-i))
            i=j
        else: i+=1
    return res
def vruns(path, x0, x1, y0, y1, gap=3, minh=10):
    im = np.array(Image.open(path).convert("RGB")).astype(int)
    band = im[y0:y1, x0:x1]
    R,G,B = band[...,0],band[...,1],band[...,2]
    gold = (R>110)&(G>70)&(R-B>50)
    row = gold.sum(1)
    on = row > (x1-x0)*0.5
    return [y0+i for i in np.nonzero(on)[0]]
def runs2(path, y0, y1, x0=0, x1=None, thr=75, frac=0.06, gap=2, minw=14):
    im = np.array(Image.open(path).convert("RGB")).astype(int)
    band = im[y0:y1, x0:x1]
    lum = band.max(2)
    on = (lum>thr).sum(0) > (y1-y0)*frac
    res=[]; i=0; n=len(on)
    while i<n:
        if on[i]:
            j=i
            while j<n and (on[j] or on[j:j+gap+1].any()): j+=1
            if j-i>=minw: res.append((x0+i, j-i))
            i=j
        else: i+=1
    return res
