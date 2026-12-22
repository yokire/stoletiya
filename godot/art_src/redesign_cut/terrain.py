import json, os
import numpy as np
from lib import *
img = load('/mnt/user-data/uploads/adb80183-image.png')
m = json.load(open('/home/claude/stoletiya-repo/godot/art_src/atlas_map.json'))['Текстуры 2 Карта местность.png']
k = img.size[0] / m['size'][0]
OUT = '/tmp/rd/out/terrain'; os.makedirs(OUT, exist_ok=True)
for r in m['rects']:
    x0, y0 = r['x']*k+4, r['y']*k+4
    x1, y1 = (r['x']+r['w'])*k-4, (r['y']+r['h'])*k-4
    t = img.crop((round(x0), round(y0), round(x1), round(y1))).resize((512, 512), Image.LANCZOS)
    a = np.array(t).astype(float)
    # бесшовная плитка: смешать с копией, сдвинутой на полплитки
    s = np.roll(np.roll(a, 256, 0), 256, 1)
    u = np.sin(np.linspace(0, np.pi, 512))
    w = np.outer(u, u)[..., None] ** 0.7
    o = a*w + s*(1-w)
    Image.fromarray(np.clip(o, 0, 255).astype(np.uint8)).save(os.path.join(OUT, os.path.basename(r['file'])))
print(os.listdir(OUT))
