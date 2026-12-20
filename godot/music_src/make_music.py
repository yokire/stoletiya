# Музыка «Столетий»: три фэнтези-пьесы, сочинённые и сыгранные этим кодом.
# Ничьих записей и сэмплов тут нет: арфа, флейта, хор, колокольчики, рог и барабаны
# собраны из синусов и шума. Запуск: python3 make_music.py (нужны numpy и ffmpeg).
import os
import subprocess
import wave

import numpy as np

SR = 32000
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "music")

NOTE = {"C": 0, "C#": 1, "D": 2, "D#": 3, "E": 4, "F": 5, "F#": 6, "G": 7, "G#": 8, "A": 9, "A#": 10, "B": 11}


def freq(midi):
    return 440.0 * 2 ** ((midi - 69) / 12.0)


def env_adsr(n, a, d, s, r):
    a, d, r = int(a * SR), int(d * SR), int(r * SR)
    e = np.full(n, s, dtype=np.float64)
    a = max(1, min(a, n))
    e[:a] = np.linspace(0, 1, a)
    dd = max(1, min(d, n - a))
    e[a:a + dd] = np.linspace(1, s, dd)
    rr = max(1, min(r, n))
    e[n - rr:] *= np.linspace(1, 0, rr)
    return e


def lowpass(x, k):
    # Простое сглаживание скользящим средним: тёплый тембр
    if k <= 1:
        return x
    ker = np.ones(k) / k
    return np.convolve(x, ker, mode="same")


# ---------- Инструменты ----------

def harp(f, dur, bright=0.55):
    n = int((dur + 2.5) * SR)
    t = np.arange(n) / SR
    out = np.zeros(n)
    for h in range(1, 14):
        fh = f * h * (1 + 0.0003 * h * h)
        if fh > SR * 0.42:
            break
        amp = (bright ** (h - 1)) / h ** 0.6
        dec = 1.1 + 0.55 * h * (f / 260.0) ** 0.5
        out += amp * np.sin(2 * np.pi * fh * t) * np.exp(-dec * t)
    att = int(0.004 * SR)
    out[:att] *= np.linspace(0, 1, att)
    return out * 0.32


def lute(f, dur):
    x = harp(f, dur, bright=0.72)
    n = len(x)
    t = np.arange(n) / SR
    return x * np.exp(-1.6 * t) * 1.2


def bell(f, dur):
    n = int((dur + 3.5) * SR)
    t = np.arange(n) / SR
    out = np.zeros(n)
    for ratio, amp, dec in [(1, 1, 0.9), (2.76, 0.45, 1.6), (5.4, 0.22, 2.6), (8.93, 0.1, 4.0)]:
        out += amp * np.sin(2 * np.pi * f * ratio * t) * np.exp(-dec * t)
    out[:64] *= np.linspace(0, 1, 64)
    return out * 0.12


def pad(fs, dur, bright=0.45):
    n = int((dur + 1.8) * SR)
    t = np.arange(n) / SR
    out = np.zeros(n)
    for f in fs:
        for det in (-0.004, 0.0, 0.0045):
            ph = np.random.rand() * 6.28
            for h in range(1, 7):
                amp = (bright ** (h - 1)) / h
                out += amp * np.sin(2 * np.pi * f * (1 + det) * h * t + ph * h)
    e = env_adsr(n, 1.1, 0.5, 0.85, 1.8)
    trem = 1 + 0.06 * np.sin(2 * np.pi * 0.23 * t + np.random.rand() * 6)
    return out * e * trem * 0.035 / max(1, len(fs))


def flute(f, dur):
    n = int((dur + 0.35) * SR)
    t = np.arange(n) / SR
    vib_depth = 0.006 * np.clip((t - 0.25) / 0.4, 0, 1)
    fi = f * (1 + vib_depth * np.sin(2 * np.pi * 5.2 * t))
    ph = 2 * np.pi * np.cumsum(fi) / SR
    tone = np.sin(ph) + 0.22 * np.sin(2 * ph) + 0.08 * np.sin(3 * ph) + 0.03 * np.sin(4 * ph)
    breath = lowpass(np.random.randn(n), 6) * 0.05
    e = env_adsr(n, 0.07, 0.15, 0.82, 0.28)
    return (tone + breath) * e * 0.16


def horn(f, dur):
    n = int((dur + 0.4) * SR)
    t = np.arange(n) / SR
    e = env_adsr(n, 0.12, 0.2, 0.8, 0.35)
    ph = 2 * np.pi * f * t
    soft = np.sin(ph) + 0.3 * np.sin(2 * ph)
    brassy = sum(np.sin(h * ph) / h for h in range(1, 9))
    return (soft * (1 - e * 0.5) + brassy * e * 0.5) * e * 0.12


def choir(fs, dur):
    # «А-а» хора: гласная из полос вокруг формант
    n = int((dur + 2.0) * SR)
    t = np.arange(n) / SR
    out = np.zeros(n)
    for f in fs:
        for det in (-0.006, 0.0, 0.005):
            vib = 1 + 0.004 * np.sin(2 * np.pi * (4.6 + det * 100) * t)
            ph = 2 * np.pi * np.cumsum(f * (1 + det) * vib) / SR
            for h in range(1, 16):
                fh = f * h
                form = np.exp(-((fh - 700) / 260) ** 2) + 0.6 * np.exp(-((fh - 1150) / 300) ** 2) + 0.25 * np.exp(-((fh - 2600) / 500) ** 2)
                if form < 0.01:
                    continue
                out += form * np.sin(h * ph)
    e = env_adsr(n, 1.4, 0.6, 0.9, 2.0)
    return out * e * 0.03 / max(1, len(fs))


def drum(dur=0.6, low=55.0, amp=1.0):
    n = int(1.2 * SR)
    t = np.arange(n) / SR
    fi = low + 70 * np.exp(-t * 22)
    ph = 2 * np.pi * np.cumsum(fi) / SR
    body = np.sin(ph) * np.exp(-t * 5.5)
    skin = lowpass(np.random.randn(n), 3) * np.exp(-t * 40) * 0.35
    return (body + skin) * 0.45 * amp


def shaker(amp=1.0):
    n = int(0.12 * SR)
    t = np.arange(n) / SR
    x = np.random.randn(n) - lowpass(np.random.randn(n), 4)
    return x * np.exp(-t * 45) * 0.05 * amp


# ---------- Сцена: дорожки, панорама, отражения зала ----------

class Mix:
    def __init__(self, seconds):
        self.n = int(seconds * SR)
        self.L = np.zeros(self.n + 8 * SR)
        self.R = np.zeros(self.n + 8 * SR)

    def add(self, x, at, pan=0.0, vol=1.0):
        i = int(at * SR)
        j = min(i + len(x), len(self.L))
        x = x[: j - i] * vol
        # Мягкий конец каждого звука: без щелчков
        k = min(len(x), int(0.3 * SR))
        if k > 1:
            x = x.copy()
            x[-k:] *= np.linspace(1, 0, k) ** 2
        self.L[i:j] += x * np.cos((pan + 1) * np.pi / 4)
        self.R[i:j] += x * np.sin((pan + 1) * np.pi / 4)

    def render(self, verb=0.32, rt=2.4):
        m = len(self.L)
        ir_n = int(rt * SR)
        t = np.arange(ir_n) / SR
        dec = np.exp(-6.9 * t / rt)
        outs = []
        for ch, sig in enumerate((self.L, self.R)):
            ir = lowpass(np.random.randn(ir_n), 5) * dec
            ir[: int(0.012 * SR)] = 0
            ir /= np.sqrt(np.sum(ir ** 2))
            size = 1 << int(np.ceil(np.log2(m + ir_n)))
            wet = np.fft.irfft(np.fft.rfft(sig, size) * np.fft.rfft(ir, size), size)[: m + ir_n]
            full = np.zeros(m + ir_n)
            full[:m] = sig
            outs.append(full * (1 - verb * 0.5) + wet * verb)
        L, R = outs
        # Склейка в петлю: хвост конца ложится на начало, шва не слышно
        def loop(x):
            y = x[: self.n].copy()
            tail = x[self.n:]
            k = min(len(tail), self.n)
            y[:k] += tail[:k]
            return y
        L, R = loop(L), loop(R)
        peak = max(np.max(np.abs(L)), np.max(np.abs(R)), 1e-9)
        L, R = np.tanh(L / peak * 1.1) * 0.85, np.tanh(R / peak * 1.1) * 0.85
        return L, R


def save(name, L, R):
    os.makedirs(OUT, exist_ok=True)
    wav = os.path.join(OUT, name + ".wav")
    data = np.empty(len(L) * 2, dtype=np.int16)
    data[0::2] = np.clip(L * 32767, -32768, 32767).astype(np.int16)
    data[1::2] = np.clip(R * 32767, -32768, 32767).astype(np.int16)
    with wave.open(wav, "wb") as w:
        w.setnchannels(2)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(data.tobytes())
    ogg = os.path.join(OUT, name + ".ogg")
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", wav, "-c:a", "libvorbis", "-q:a", "4", ogg], check=True)
    os.remove(wav)
    print("готово:", ogg, round(len(L) / SR, 1), "с")


# ---------- Сочинитель мелодий ----------

def scale_notes(root, mode):
    steps = {"dorian": [0, 2, 3, 5, 7, 9, 10], "aeolian": [0, 2, 3, 5, 7, 8, 10],
             "mixolydian": [0, 2, 4, 5, 7, 9, 10], "harmonic": [0, 2, 3, 5, 7, 8, 11]}[mode]
    out = []
    for octv in range(-2, 4):
        for s in steps:
            out.append(root + 12 * octv + s)
    return sorted(out)


RHYTHMS = [[2, 1, 1], [1, 1, 2], [1.5, 0.5, 2], [3, 1], [1, 1, 1, 1], [2, 2], [0.5, 0.5, 1, 2], [1, 0.5, 0.5, 2]]


def melody(rng, chords, scale, lo, hi, beats_per_bar=4, cadence=True):
    """Мелодия по аккордам: на сильных долях звуки аккорда, между ними шаги по ладу."""
    notes = []
    sc = [n for n in scale if lo <= n <= hi]
    cur = rng.choice([n for n in sc if n % 12 in [c % 12 for c in chords[0]]])
    t = 0.0
    for bi, ch in enumerate(chords):
        last = bi == len(chords) - 1
        rh = [4] if (last and cadence) else RHYTHMS[rng.integers(len(RHYTHMS))]
        pos = 0.0
        for k, d in enumerate(rh):
            strong = pos == 0 or pos == 2
            if strong or last:
                cand = [n for n in sc if n % 12 in [c % 12 for c in ch] and abs(n - cur) <= 7]
                if last and cadence:
                    cand = [n for n in sc if n % 12 == ch[0] % 12 and abs(n - cur) <= 9] or cand
                if cand:
                    cur = cand[rng.integers(len(cand))]
            else:
                i = sc.index(min(sc, key=lambda n: abs(n - cur)))
                i = int(np.clip(i + rng.choice([-2, -1, -1, 1, 1, 2]), 0, len(sc) - 1))
                cur = sc[i]
            notes.append((t + pos, d, cur))
            pos += d
        t += beats_per_bar
    return notes


def chord(root, mode_scale, deg):
    # Трезвучие на ступени лада
    sc = [n for n in mode_scale if root - 1 < n < root + 30]
    i = deg
    return [sc[i], sc[i + 2], sc[i + 4]]


# ---------- Пьесы ----------

def piece_peace():
    """«Мирное королевство»: ре дорийский, арфа, хор, флейта, колокольчики."""
    rng = np.random.default_rng(1200)
    np.random.seed(1200)
    bpm = 76
    beat = 60.0 / bpm
    bars = 32
    root = 50  # D3
    sc = scale_notes(root, "dorian")
    prog = [0, 6, 3, 0, 2, 6, 4, 0]  # Dm C G Dm F C Am Dm
    chords = [chord(root, sc, d) for d in prog]
    mix = Mix(bars * 4 * beat)
    for b in range(bars):
        ch = chords[b % 8]
        t0 = b * 4 * beat
        # Хор и мягкий фон держат аккорд
        mix.add(pad([freq(n - 12) for n in ch], 4 * beat), t0, 0.0, 1.0)
        if b >= 4:
            mix.add(choir([freq(n) for n in ch[:2]], 4 * beat), t0, -0.2, 0.9)
        mix.add(harp(freq(ch[0] - 24), 4 * beat, 0.4), t0, -0.1, 0.9)
        # Арфа перебирает аккорд восьмыми
        arp = [ch[0], ch[1], ch[2], ch[0] + 12, ch[2], ch[1] + 12, ch[2] + 12, ch[1] + 12]
        for k, nn in enumerate(arp):
            if b < 2 and k % 2 == 1:
                continue
            mix.add(harp(freq(nn), beat * 0.5), t0 + k * beat * 0.5 + rng.random() * 0.008, 0.35, 0.8 + 0.2 * (k == 0))
    # Флейта: вступление без неё, потом A A' B A
    sections = [(4, 8, 62, 77), (12, 8, 62, 77), (20, 4, 67, 81), (24, 8, 62, 79)]
    a_mel = None
    for (start, length, lo, hi) in sections:
        chs = [chords[(start + i) % 8] for i in range(length)]
        if start == 12 and a_mel is not None:
            # Повтор темы, но с другим концом
            tail = [(t + 24, d, n) for (t, d, n) in melody(rng, chs[6:], sc, lo, hi)]
            mel = [(t, d, n) for (t, d, n) in a_mel if t < 24] + tail
        else:
            mel = melody(rng, chs, sc, lo, hi)
            if start == 4:
                a_mel = mel
        for (t, d, n) in mel:
            mix.add(flute(freq(n), d * beat * 0.95), start * 4 * beat + t * beat, -0.25, 1.0)
    # Колокольчики в среднем разделе
    for b in range(20, 24):
        for k in (0, 1.5, 3):
            nn = chords[b % 8][int(rng.integers(3))] + 24
            mix.add(bell(freq(nn), 1.0), (b * 4 + k) * beat, 0.5, 0.8)
    return mix.render(0.38, 2.8)


def piece_journey():
    """«Дорога через степь»: ля эолийский, лютня, бубен, флейта и рог."""
    rng = np.random.default_rng(1300)
    np.random.seed(1300)
    bpm = 92
    beat = 60.0 / bpm
    bars = 32
    root = 45  # A2
    sc = scale_notes(root, "aeolian")
    prog = [0, 5, 2, 6, 0, 5, 3, 4]  # Am F C G Am F Dm Em
    chords = [chord(root + 12, sc, d) for d in prog]
    mix = Mix(bars * 4 * beat)
    for b in range(bars):
        ch = chords[b % 8]
        t0 = b * 4 * beat
        mix.add(pad([freq(n - 12) for n in ch], 4 * beat, 0.5), t0, 0.0, 0.9)
        # Лютня: «скачущий» перебор
        pat = [(0, ch[0] - 12), (1, ch[2]), (1.5, ch[1] + 12), (2, ch[0]), (3, ch[2]), (3.5, ch[1] + 12)]
        for (pos, nn) in pat:
            mix.add(lute(freq(nn), beat * 0.6), t0 + pos * beat + rng.random() * 0.01, 0.3, 0.9)
        if b >= 2:
            mix.add(drum(low=70, amp=0.55), t0, -0.1)
            mix.add(drum(low=90, amp=0.3), t0 + 2.5 * beat, 0.1)
            for k in range(8):
                mix.add(shaker(1.0 if k % 2 else 0.6), t0 + k * beat * 0.5, 0.4)
    sections = [(4, 8, 64, 79, flute), (12, 8, 57, 72, horn), (20, 8, 64, 81, flute), (28, 4, 57, 72, horn)]
    for (start, length, lo, hi, inst) in sections:
        chs = [chords[(start + i) % 8] for i in range(length)]
        for (t, d, n) in melody(rng, chs, sc, lo, hi):
            mix.add(inst(freq(n), d * beat * 0.92), start * 4 * beat + t * beat, -0.3, 1.0 if inst is flute else 1.2)
    return mix.render(0.3, 2.2)


def piece_war():
    """«Знамёна»: ми гармонический минор, барабаны, низкие струны, рог и хор."""
    rng = np.random.default_rng(1400)
    np.random.seed(1400)
    bpm = 108
    beat = 60.0 / bpm
    bars = 32
    root = 40  # E2
    sc = scale_notes(root, "harmonic")
    prog = [0, 5, 0, 4, 0, 5, 3, 4]  # Em C Em B Em C Am B
    chords = [chord(root + 12, sc, d) for d in prog]
    mix = Mix(bars * 4 * beat)
    for b in range(bars):
        ch = chords[b % 8]
        t0 = b * 4 * beat
        mix.add(pad([freq(n - 12) for n in ch], 4 * beat, 0.6), t0, 0.0, 1.1)
        if b >= 8:
            mix.add(choir([freq(n) for n in ch], 4 * beat), t0, 0.1, 1.0)
        # Остинато низких струн восьмыми
        for k in range(8):
            nn = ch[0] - 12 if k % 4 != 3 else ch[1] - 12
            mix.add(lute(freq(nn), beat * 0.45) * 0.8, t0 + k * beat * 0.5, -0.35, 0.9)
        # Боевые барабаны
        for pos, low, amp in [(0, 45, 1.0), (1.5, 60, 0.5), (2, 45, 0.9), (3, 70, 0.45), (3.5, 70, 0.55)]:
            if b < 2 and pos > 0:
                continue
            mix.add(drum(low=low, amp=amp), t0 + pos * beat, rng.uniform(-0.3, 0.3))
    sections = [(4, 8, 52, 67), (12, 8, 52, 67), (20, 8, 59, 74), (28, 4, 52, 69)]
    for (start, length, lo, hi) in sections:
        chs = [chords[(start + i) % 8] for i in range(length)]
        for (t, d, n) in melody(rng, chs, sc, lo, hi):
            mix.add(horn(freq(n), d * beat * 0.9), start * 4 * beat + t * beat, 0.25, 1.3)
    return mix.render(0.34, 2.6)


if __name__ == "__main__":
    save("peace", *piece_peace())
    save("journey", *piece_journey())
    save("war", *piece_war())
