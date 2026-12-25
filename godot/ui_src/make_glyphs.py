# Значки для окна настроек в том же виде, что и v2_ic_*: белый силуэт с лёгким объёмом, 64×64.
# Рисуем в 8 раз крупнее и уменьшаем — края получаются гладкими.
import os
from PIL import Image, ImageDraw, ImageFilter, ImageChops

S = 64
K = 8
OUT = os.path.join(os.path.dirname(__file__), "..", "ui")

def canvas():
    return Image.new("L", (S * K, S * K), 0)

def finish(mask, name):
    m = mask.resize((S, S), Image.LANCZOS)
    # объём: сверху светлее, снизу чуть серее, как у присланных значков
    grad = Image.new("L", (S, S))
    for y in range(S):
        v = int(255 - 40 * (y / S))
        for x in range(S):
            grad.putpixel((x, y), v)
    rgb = Image.merge("RGB", (grad, grad, ImageChops.multiply(grad, Image.new("L", (S, S), 245))))
    img = Image.new("RGBA", (S, S))
    img.paste(rgb, (0, 0))
    img.putalpha(m)
    img.save(os.path.join(OUT, "v2_ic_%s.png" % name))

def p(v):
    return int(v * K)

# Экран: монитор на подставке
m = canvas(); d = ImageDraw.Draw(m)
d.rounded_rectangle((p(6), p(10), p(58), p(44)), p(4), fill=255)
d.rounded_rectangle((p(11), p(15), p(53), p(39)), p(2), fill=0)
d.polygon([(p(27), p(44)), (p(37), p(44)), (p(40), p(52)), (p(24), p(52))], fill=255)
d.rounded_rectangle((p(17), p(51), p(47), p(56)), p(2), fill=255)
# блик на экране
d.polygon([(p(14), p(36)), (p(30), p(18)), (p(36), p(18)), (p(20), p(36))], fill=110)
finish(m, "screen")

# Карта: сложенный лист с отметкой
m = canvas(); d = ImageDraw.Draw(m)
d.polygon([(p(6), p(14)), (p(22), p(8)), (p(42), p(14)), (p(58), p(8)), (p(58), p(50)), (p(42), p(56)), (p(22), p(50)), (p(6), p(56))], fill=255)
d.line([(p(22), p(9)), (p(22), p(50))], fill=120, width=p(2))
d.line([(p(42), p(15)), (p(42), p(55))], fill=120, width=p(2))
d.ellipse((p(27), p(22), p(37), p(32)), fill=0)
d.polygon([(p(28), p(30)), (p(36), p(30)), (p(32), p(40))], fill=0)
d.ellipse((p(30), p(25), p(34), p(29)), fill=255)
finish(m, "map")

# Интерфейс: три ползунка
m = canvas(); d = ImageDraw.Draw(m)
for i, x in enumerate((20, 40, 30)):
    y = p(14 + i * 18)
    d.rounded_rectangle((p(6), y - p(2.5), p(58), y + p(2.5)), p(2), fill=255)
    d.ellipse((p(x - 7), y - p(7), p(x + 7), y + p(7)), fill=255)
    d.ellipse((p(x - 3), y - p(3), p(x + 3), y + p(3)), fill=110)
finish(m, "sliders")

# Игра: песочные часы
m = canvas(); d = ImageDraw.Draw(m)
d.rounded_rectangle((p(14), p(5), p(50), p(11)), p(2), fill=255)
d.rounded_rectangle((p(14), p(53), p(50), p(59)), p(2), fill=255)
d.polygon([(p(18), p(11)), (p(46), p(11)), (p(35), p(31)), (p(35), p(33)), (p(46), p(53)), (p(18), p(53)), (p(29), p(33)), (p(29), p(31))], fill=255)
d.polygon([(p(22), p(14)), (p(42), p(14)), (p(33), p(29)), (p(31), p(29))], fill=0)
d.polygon([(p(32), p(36)), (p(42), p(50)), (p(22), p(50))], fill=0)
d.polygon([(p(26), p(17)), (p(38), p(17)), (p(32), p(26))], fill=160)
d.polygon([(p(32), p(42)), (p(39), p(50)), (p(25), p(50))], fill=160)
finish(m, "hourglass")

# Управление: клавиатура
m = canvas(); d = ImageDraw.Draw(m)
d.rounded_rectangle((p(3), p(16), p(61), p(50)), p(5), fill=255)
for r in range(3):
    for c in range(7 if r < 2 else 1):
        if r < 2:
            x0 = 8 + c * 7.4 + (3 if r == 1 else 0)
            if x0 + 5 > 57:
                continue
            d.rounded_rectangle((p(x0), p(21 + r * 8), p(x0 + 5), p(26 + r * 8)), p(1), fill=0)
d.rounded_rectangle((p(17), p(38), p(47), p(44)), p(1), fill=0)
finish(m, "keys")
print("ok")

# Переключатели для CheckButton: дорожка-«таблетка» и золотая пуговица, 56×30
def nine_h(src, W, H, c):
    """растянуть «таблетку» по ширине: края как есть, середина тянется"""
    s = src.resize((round(src.width * H / src.height), H), Image.LANCZOS)
    c = round(c * H / src.height)
    mid = s.crop((c, 0, s.width - c, H)).resize((W - 2 * c, H), Image.LANCZOS)
    out = Image.new("RGBA", (W, H))
    out.paste(s.crop((0, 0, c, H)), (0, 0))
    out.paste(mid, (c, 0))
    out.paste(s.crop((s.width - c, 0, s.width, H)), (W - c, 0))
    return out

for on in (False, True):
    for dis in (False, True):
        W, H = 56, 30
        track = nine_h(Image.open(os.path.join(OUT, "v2_pill_on.png" if on else "v2_pill.png")).convert("RGBA"), W, H, 14)
        knob = Image.open(os.path.join(OUT, "v2_round.png")).convert("RGBA").resize((H + 2, H + 2), Image.LANCZOS)
        img = Image.new("RGBA", (W, H + 2))
        img.alpha_composite(track, (0, 1))
        shadow = Image.new("RGBA", knob.size, (0, 0, 0, 0))
        sm = knob.split()[3].point(lambda a: int(a * 0.4))
        shadow.putalpha(sm)
        x = W - H - 1 if on else -1
        img.alpha_composite(shadow, (x, 2))
        img.alpha_composite(knob, (x, 0))
        if dis:
            a = img.split()[3].point(lambda v: int(v * 0.45))
            img.putalpha(a)
        img.save(os.path.join(OUT, "v2_check_%s%s.png" % ("on" if on else "off", "_dis" if dis else "")))
print("switches ok")
