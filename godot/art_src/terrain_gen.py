"""Бесшовные текстуры местности для карты «Столетий».
Каждая текстура 512×512, повторяется без швов (шум строится через спектр, кроны деревьев
ставятся с переносом через край). Запуск: python3 art_src/terrain_gen.py
Результат: art/terrain/<имя>.png
"""
import os
import numpy as np
from PIL import Image

S = 512
OUT = os.path.join(os.path.dirname(__file__), "..", "art", "terrain")
rng = np.random.default_rng(1200)


def noise(beta=2.0, seed=None, lo=1.0):
    """Бесшовный шум 1/f^beta, значения 0..1"""
    r = np.random.default_rng(seed) if seed is not None else rng
    w = r.standard_normal((S, S))
    f = np.fft.fft2(w)
    fx = np.fft.fftfreq(S)[:, None]
    fy = np.fft.fftfreq(S)[None, :]
    k = np.sqrt(fx * fx + fy * fy) * S
    k[0, 0] = 1.0
    amp = 1.0 / np.maximum(k, lo) ** (beta / 2.0)
    amp[0, 0] = 0
    n = np.real(np.fft.ifft2(f * amp))
    n -= n.min()
    n /= n.max()
    return n


def band(beta, kmin, kmax, seed=None):
    """Шум только в полосе частот (для узоров заданного размера)"""
    r = np.random.default_rng(seed) if seed is not None else rng
    w = r.standard_normal((S, S))
    f = np.fft.fft2(w)
    fx = np.fft.fftfreq(S)[:, None]
    fy = np.fft.fftfreq(S)[None, :]
    k = np.sqrt(fx * fx + fy * fy) * S
    k[0, 0] = 1
    amp = np.where((k >= kmin) & (k <= kmax), 1.0 / k ** (beta / 2), 0)
    n = np.real(np.fft.ifft2(f * amp))
    n -= n.min()
    n /= n.max()
    return n


def lerp(a, b, t):
    t = t[..., None] if np.ndim(t) == 2 else t
    return a + (b - a) * t


def col(hexs):
    h = hexs.lstrip("#")
    return np.array([int(h[i:i + 2], 16) / 255.0 for i in (0, 2, 4)])


def ramp(t, stops):
    """Цветовая шкала: stops = [(t, '#rrggbb'), ...]"""
    t = np.clip(t, 0, 1)
    out = np.zeros(t.shape + (3,))
    ts = [s[0] for s in stops]
    cs = [col(s[1]) for s in stops]
    for i in range(len(stops) - 1):
        m = (t >= ts[i]) & (t <= ts[i + 1])
        u = (t[m] - ts[i]) / max(ts[i + 1] - ts[i], 1e-6)
        out[m] = cs[i] + (cs[i + 1] - cs[i]) * u[:, None]
    return out


def shade(h, strength=4.0):
    """Свет с северо-запада по карте высот h (бесшовно)"""
    dx = np.roll(h, -1, 1) - np.roll(h, 1, 1)
    dy = np.roll(h, -1, 0) - np.roll(h, 1, 0)
    nx, ny, nz = -dx * strength, -dy * strength, np.ones_like(h)
    ln = np.sqrt(nx * nx + ny * ny + nz * nz)
    L = np.array([-0.55, -0.55, 0.63])
    L /= np.linalg.norm(L)
    return (nx * L[0] + ny * L[1] + nz * L[2]) / ln


def save(name, rgb):
    rgb = np.clip(rgb, 0, 1)
    Image.fromarray((rgb * 255 + 0.5).astype(np.uint8), "RGB").save(os.path.join(OUT, name + ".png"))
    print("saved", name)


def canopy(n_trees, rmin, rmax, palette, conifer=False, ground="#2c3a1f", seed=0, gap_shadow=0.55):
    """Кроны деревьев сверху: шапки со светом сверху слева, нижние заслоняют верхние"""
    r = np.random.default_rng(seed)
    out = np.zeros((S, S, 3)) + col(ground)
    hmap = np.zeros((S, S))
    ys = r.uniform(0, S, n_trees)
    order = np.argsort(ys)
    xs = r.uniform(0, S, n_trees)[order]
    ys = ys[order]
    rad = r.uniform(rmin, rmax, n_trees)[order]
    tone = r.uniform(0, 1, n_trees)[order]
    L = np.array([-0.6, -0.6, 0.53])
    L /= np.linalg.norm(L)
    for x, y, R, t in zip(xs, ys, rad, tone):
        ri = int(np.ceil(R)) + 2
        yy, xx = np.mgrid[-ri:ri + 1, -ri:ri + 1]
        dx = xx - (x - np.floor(x))
        dy = yy - (y - np.floor(y))
        if conifer:
            # Ель сверху: звезда из лап, тёмная середина, светлые кончики
            ang = np.arctan2(dy, dx)
            rr = R * (0.72 + 0.28 * np.cos(ang * 7 + t * 6))
            d = np.sqrt(dx * dx + dy * dy) / rr
        else:
            wob = 1 + 0.12 * np.sin(np.arctan2(dy, dx) * 5 + t * 9)
            d = np.sqrt(dx * dx + dy * dy) / (R * wob)
        m = d < 1.0
        if not m.any():
            continue
        z = np.sqrt(np.clip(1 - d * d, 0, 1))
        nx = dx / R
        ny = dy / R
        lit = np.clip((nx * L[0] + ny * L[1] + z * L[2]), 0, 1)
        if conifer:
            lit = 0.35 + 0.65 * lit * (0.6 + 0.4 * d)
        base = lerp(col(palette[0]), col(palette[1]), np.array(t))
        c = base[None, None, :] * (0.55 + 0.75 * lit)[..., None]
        c = c + (col(palette[2]) - base)[None, None, :] * (np.clip(lit - 0.75, 0, 1) * 1.6)[..., None]
        iy = (int(np.floor(y)) + yy) % S
        ix = (int(np.floor(x)) + xx) % S
        h = z * R
        out[iy[m], ix[m]] = c[m]
        hmap[iy[m], ix[m]] = h[m]
    # тень между кронами
    occl = 1 - np.exp(-hmap / (rmax * 0.5))
    out *= (gap_shadow + (1 - gap_shadow) * occl)[..., None]
    # мелкая листва
    leaf = band(1.0, 60, 200, seed + 1)
    out *= (0.9 + 0.2 * leaf)[..., None]
    return out


def main():
    os.makedirs(OUT, exist_ok=True)
    big = noise(2.6, 1)
    mid = noise(2.0, 2)
    fine = band(1.0, 70, 256, 3)

    # 0 Трава: луг пятнами, светлые и тёмные куртины, мелкие стебли
    t = big * 0.55 + mid * 0.35 + fine * 0.1
    g = ramp(t, [(0.0, "#4f6b2c"), (0.35, "#647f35"), (0.6, "#7a8f3f"), (0.8, "#8d9a4b"), (1.0, "#9fa35a")])
    clumps = band(1.6, 12, 60, 6)
    g *= (0.82 + 0.3 * clumps)[..., None]
    blades = band(0.5, 120, 256, 4)
    g *= (0.88 + 0.24 * blades)[..., None]
    g = lerp(g, col("#a29a5c"), np.clip((noise(2.2, 5) - 0.72) * 3, 0, 1) * 0.5)
    save("grass", g)

    # 1 Лиственный лес
    save("forest", canopy(2600, 7, 13, ["#3f5d22", "#5d7a2c", "#9cae5a"], ground="#1f2b14", seed=10))

    # 2 Хвойный лес (тайга)
    save("conifer", canopy(3600, 6, 10, ["#203a2c", "#35523a", "#6f8f6a"], conifer=True, ground="#162119", seed=20, gap_shadow=0.45))

    # 3 Камень: слоистые скалы, трещины, светлые грани
    rid = 1 - np.abs(2 * noise(3.0, 30) - 1)
    rid2 = 1 - np.abs(2 * noise(2.6, 31) - 1)
    h = rid ** 2 * 0.6 + rid2 ** 2 * 0.3 + noise(2.2, 32) * 0.1
    strata = 0.5 + 0.5 * np.sin((np.arange(S)[:, None] / S * 2 * np.pi * 22) + noise(2.4, 33) * 14)
    h = h + strata * 0.06
    sh = shade(h, 9.0)
    rc = ramp(noise(2.4, 34) * 0.7 + h * 0.3, [(0, "#6c6258"), (0.4, "#857a6c"), (0.7, "#9a8f7f"), (1, "#b3a996")])
    rc *= (0.45 + 0.85 * np.clip(sh, 0, 1))[..., None]
    crack = band(1.0, 30, 90, 35)
    rc *= (1 - np.clip((0.12 - np.abs(crack - 0.5)) * 6, 0, 1) * 0.35)[..., None]
    save("rock", rc)

    # 4 Песок: барханы и рябь
    y = np.arange(S)[:, None] / S
    x = np.arange(S)[None, :] / S
    warp = noise(2.6, 40)
    dunes = 0.5 + 0.5 * np.sin(2 * np.pi * (x * 3 + y * 2 + warp * 2.0))
    rip = 0.5 + 0.5 * np.sin(2 * np.pi * (x * 40 - y * 22 + warp * 6))
    h = dunes * 0.8 + rip * 0.04 + noise(3.0, 41) * 0.15
    sh = shade(h, 6.0)
    sc = ramp(noise(2.5, 42), [(0, "#c9a66b"), (0.5, "#dcbc80"), (1, "#e8cf98")])
    sc *= (0.7 + 0.45 * np.clip(sh, 0, 1))[..., None]
    sc *= (0.96 + 0.08 * band(0.5, 150, 256, 43))[..., None]
    save("sand", sc)

    # 5 Снег: синеватые тени сугробов, искры
    h = noise(3.0, 50) * 0.85 + noise(2.4, 51) * 0.15
    sh = shade(h, 7.0)
    sn = lerp(col("#9fb0c6"), col("#f4f6fa"), np.clip(sh * 1.1, 0, 1))
    sn += (band(0.3, 200, 256, 52) > 0.93)[..., None] * 0.06
    save("snow", sn)

    # 6 Степь: сухая трава полосами по ветру
    st = np.clip(noise(2.6, 60) * 0.5 + band(1.0, 8, 40, 61) * 0.5, 0, 1)
    sg = ramp(st, [(0, "#8c8446"), (0.4, "#a59b55"), (0.7, "#b9a964"), (1, "#c8b878")])
    streak = band(0.3, 60, 256, 62)
    streak = np.roll(streak, 0, 0)
    sg *= (0.9 + 0.2 * streak)[..., None]
    sg = lerp(sg, col("#7a7a3e"), np.clip((noise(2.2, 63) - 0.7) * 3, 0, 1) * 0.6)
    save("steppe", sg)

    # 7 Болото: мох, кочки и тёмные окна воды
    m = noise(2.2, 70)
    mc = ramp(noise(2.0, 71) * 0.6 + m * 0.4, [(0, "#3d4a25"), (0.5, "#56602f"), (1, "#7a7a44")])
    hum = band(1.4, 20, 80, 72)
    mc *= (0.75 + 0.45 * hum)[..., None]
    water = np.clip((m - 0.62) * 9, 0, 1)
    wc = lerp(col("#24332f"), col("#3b5450"), noise(2.0, 73))
    mc = lerp(mc, wc, water)
    mc = lerp(mc, col("#2e3820"), np.clip((m - 0.56) * 9, 0, 1) * (1 - water) * 0.6)
    save("marsh", mc)

    # 8 Тундра: мох, лишайник, камни
    tn = ramp(noise(2.3, 80), [(0, "#6b7258"), (0.5, "#8a8f74"), (1, "#a8a88f")])
    lich = np.clip((band(1.2, 25, 90, 81) - 0.6) * 5, 0, 1)
    tn = lerp(tn, col("#b8a46e"), lich * 0.45)
    stones = np.clip((band(1.0, 40, 120, 82) - 0.78) * 8, 0, 1)
    tn = lerp(tn, col("#8d8a84"), stones * 0.7)
    tn *= (0.92 + 0.16 * fine)[..., None]
    save("tundra", tn)

    # 9 Джунгли: крупные сочные кроны
    save("jungle", canopy(1500, 10, 18, ["#2f5a1e", "#4f7f2a", "#9dbb55"], ground="#12200c", seed=90, gap_shadow=0.4))

    # 10 Пашни: полосы полей разного цвета (видны вокруг поселений)
    fl = np.zeros((S, S, 3))
    cells = 8
    r = np.random.default_rng(100)
    cs = ["#a69a52", "#8a9a44", "#c2aa5e", "#7d8c3c", "#b59f58", "#94883f"]
    cw = S // cells
    for cy in range(cells):
        for cx in range(cells):
            c0 = col(cs[r.integers(len(cs))])
            ang = r.choice([0, 1])
            yy, xx = np.mgrid[0:cw, 0:cw]
            stripes = 0.5 + 0.5 * np.sin((xx if ang else yy) * 2 * np.pi / r.integers(5, 9))
            tile = c0[None, None, :] * (0.9 + 0.12 * stripes)[..., None]
            tile[:2, :] *= 0.75
            tile[:, :2] *= 0.75
            fl[cy * cw:(cy + 1) * cw, cx * cw:(cx + 1) * cw] = tile
    fl *= (0.92 + 0.12 * fine)[..., None]
    save("fields", fl)


if __name__ == "__main__":
    main()
