import json, os
from lib import *
img = load('/mnt/user-data/uploads/f104b4ee-image.png')
names = [d["nation"] for d in json.load(open('/tmp/atlas/flags.json'))]
XS = [(14,219),(237,431),(447,650),(668,870),(889,1089),(1110,1310),(1329,1520)]
YS = [(22,272),(356,604),(686,932)]
OUT = '/tmp/rd/out/flags'; os.makedirs(OUT, exist_ok=True)
i = 0
for y0, y1 in YS:
    for x0, x1 in XS:
        if i >= len(names): break
        t = img.crop((x0+7, y0+8, x1-7, y1-6))
        sharpen(t.resize((192, round(192*t.size[1]/t.size[0])), Image.LANCZOS)).save(os.path.join(OUT, names[i] + ".png"))
        i += 1
print(i)
