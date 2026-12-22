import os
from lib import *
P='/mnt/user-data/uploads/d4a30bff-image.png'
OUT='/tmp/rd/out/icons'; os.makedirs(OUT, exist_ok=True)
img = load(P)
ROWS = [
 ((55,105), ["alliance","army","army_tab","bloc","bread","build","caravan","cloth","clothes","coin_purity","coins","company","date","diamond"]),
 ((130,190), ["diplomacy","economy","emblem_army","emblem_army_group","emblem_army_one","emblem_build","emblem_diplomacy","emblem_economy","emblem_estates","emblem_finance"]),
 ((215,270), ["emblem_guilds","emblem_history","emblem_journal","emblem_market","emblem_menu","emblem_nation","emblem_news","emblem_province","emblem_realm"]),
 ((295,345), ["emblem_stats","est_artisans","est_clergy","est_merchants","est_nobles","est_peasants","est_scholars","finance","fish",None,"flour","furs","gift"]),
 ((365,412), ["gold","grain","grapes","guild","hides","horses","income","invest","iron","news","journal","leather","loan","marriage","menu"]),
 ((433,478), ["mode_political","monastery","mood","neighbor","order","ore","peace","people","planks","prices","realm","region","relation","revolt"]),
 ((500,543), ["route_barge",None,"route_camel","route_ship","routes","salt","ships","silk","silver","spices","spy","stats","stone","strategy"]),
 ((563,608), ["swords","tools","trade","tribute","university","war","warehouse","weapons","wine","wood","wool","world"]),
]
done=[]
for (y0,y1), names in ROWS:
    r = runs2(P, y0, y1, gap=8 if len(names)==9 else 2)
    assert len(r)==len(names), (names[0], len(r))
    boxes = [frame_box(img, x, w, y0-(2 if y0 < 60 else 8), y1+4, 0.3) for (x, w) in r]
    hs = sorted([b[1]-b[0] for b in boxes if b])
    med = hs[len(hs)//2]
    tops = sorted([b[0] for b in boxes if b and abs((b[1]-b[0])-med) < 5])
    mt = tops[len(tops)//2]
    for (x,w), nm, fb in zip(r, names, boxes):
        if nm is None: continue
        if fb is None or (fb[1]-fb[0]) < med*0.85:
            fb = (mt, mt+med)
        a, b = fb
        ins = max(4, (b-a)//9)
        ia, ib, ix0, ix1 = a+ins, b-ins, x+ins, x+w-ins
        side = min(ib-ia, ix1-ix0)
        cx = (ix0+ix1)//2; cy = (ia+ib)//2
        inner = img.crop((cx-side//2, cy-side//2, cx-side//2+side, cy-side//2+side)).convert("RGBA")
        orig = Image.open('/home/claude/stoletiya-repo/godot/icons/%s.png' % nm)
        S = 64 if orig.size[0] >= 40 else 48   # крупнее прежнего: рисунок мелкий, игра сама уменьшит
        badge(sharpen(inner), S).save(os.path.join(OUT, nm + ".png"))
        done.append(nm)
print(len(done))
