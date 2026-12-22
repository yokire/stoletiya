import json, os
from lib import *
img = load('/mnt/user-data/uploads/29cabbce-image.png')
names = [d["name"] for d in json.load(open('/tmp/atlas/portraits.json'))]
XS = [(13,260),(277,509),(526,761),(778,1014),(1030,1266),(1283,1520)]
YS = [(9,269),(348,602),(682,938)]
OUT = '/tmp/rd/out/portraits'; os.makedirs(OUT, exist_ok=True)
i = 0
for y0, y1 in YS:
    for x0, x1 in XS:
        if i >= len(names): break
        a, b = y0+5, y1-6
        hgt = b - a
        wd = round(hgt*5/6)
        cx = (x0+x1)//2
        t = img.crop((cx-wd//2, a, cx-wd//2+wd, b))
        sharpen(t.resize((250, 300), Image.LANCZOS)).save(os.path.join(OUT, names[i] + ".png"))
        i += 1
print(i, names)
