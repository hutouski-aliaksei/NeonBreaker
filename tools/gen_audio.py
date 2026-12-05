"""Генератор звуков и музыки Neon Breaker.

Всё синтезируется кодом (numpy): осцилляторы, огибающие, фильтры, эхо и реверберация.
Результат — WAV 44.1 кГц 16 бит в assets/audio/sfx (моно) и assets/audio/music (стерео).

Запуск:  python tools/gen_audio.py            — всё
         python tools/gen_audio.py sfx        — только эффекты
         python tools/gen_audio.py music      — только музыка и джинглы

Музыка: зацикленные треки рендерятся «дважды подряд», и берётся второй проход —
хвосты эха и реверберации из конца петли переходят в её начало, стык не слышен.
"""

import os
import sys
import wave

import numpy as np

SR = 44100
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT_SFX = os.path.join(ROOT, "assets", "audio", "sfx")
OUT_MUSIC = os.path.join(ROOT, "assets", "audio", "music")
TAU = 2.0 * np.pi

rng = np.random.default_rng(20261205)


# --- Основа ---------------------------------------------------------------

def secs(n):
    return np.arange(n) / SR


def samples(dur):
    return max(1, int(round(dur * SR)))


def midi(n):
    return 440.0 * 2.0 ** ((n - 69) / 12.0)


def osc(kind, freq, n):
    """Осциллятор. freq — число или массив длины n (свип частоты)."""
    f = np.full(n, float(freq)) if np.ndim(freq) == 0 else np.asarray(freq, float)
    ph = np.cumsum(f) / SR
    frac = ph % 1.0
    if kind == "sine":
        return np.sin(TAU * ph)
    if kind == "saw":
        return 2.0 * frac - 1.0
    if kind == "square":
        return np.where(frac < 0.5, 1.0, -1.0)
    if kind == "pulse":
        return np.where(frac < 0.25, 1.0, -1.0)
    if kind == "tri":
        return 2.0 * np.abs(2.0 * frac - 1.0) - 1.0
    raise ValueError(kind)


def noise(n):
    return rng.uniform(-1.0, 1.0, n)


def decay(n, tau):
    return np.exp(-secs(n) / tau)


def adsr(n, a=0.005, d=0.1, s=0.7, r=0.05):
    """Огибающая на n сэмплов; затухание (release) — последние r секунд."""
    t = secs(n)
    env = np.where(t < a, t / max(a, 1e-6), s + (1.0 - s) * np.exp(-(t - a) / max(d, 1e-6)))
    rn = min(samples(r), n)
    env[n - rn:] *= np.linspace(1.0, 0.0, rn)
    return env


def fade(x, fin=0.002, fout=0.01):
    x = x.copy()
    a, b = min(samples(fin), len(x)), min(samples(fout), len(x))
    x[:a] *= np.linspace(0, 1, a)
    x[len(x) - b:] *= np.linspace(1, 0, b)
    return x


def _fft_filter(x, response):
    n = len(x)
    size = 1 << int(np.ceil(np.log2(2 * n)))
    spec = np.fft.rfft(x, size)
    freqs = np.fft.rfftfreq(size, 1.0 / SR)
    return np.fft.irfft(spec * response(np.maximum(freqs, 1e-3)), size)[:n]


def lowpass(x, fc, order=2):
    return _fft_filter(x, lambda f: 1.0 / np.sqrt(1.0 + (f / fc) ** (2 * order)))


def highpass(x, fc, order=2):
    return _fft_filter(x, lambda f: 1.0 / np.sqrt(1.0 + (fc / f) ** (2 * order)))


def bandpass(x, lo, hi, order=2):
    return lowpass(highpass(x, lo, order), hi, order)


def lp_sweep(x, fc):
    """Двухполюсный ФНЧ с меняющейся частотой среза (массив fc). Для коротких звуков."""
    fc = np.full(len(x), float(fc)) if np.ndim(fc) == 0 else fc
    a = 1.0 - np.exp(-TAU * np.minimum(fc, SR * 0.45) / SR)
    y = np.empty_like(x)
    s1 = s2 = 0.0
    for i in range(len(x)):
        s1 += a[i] * (x[i] - s1)
        s2 += a[i] * (s1 - s2)
        y[i] = s2
    return y


def echo(x, delay, feedback, mix, taps=6):
    """Эхо: затухающие повторы; результат длиннее входа на хвост."""
    d = samples(delay)
    out = np.zeros(len(x) + d * taps)
    out[:len(x)] += x
    for k in range(1, taps + 1):
        out[k * d:k * d + len(x)] += x * (feedback ** k) * mix
    return out


def reverb(x, mix=0.25, size=1.0, damp=5000.0, tail=1.2):
    """Простая реверберация: сумма затухающих повторов на взаимно простых задержках."""
    delays = [1557, 1617, 1491, 1422, 1277, 1356, 1188, 1116]
    extra = samples(tail)
    wet = np.zeros(len(x) + extra)
    for d0 in delays:
        d = int(d0 * size)
        fb = 0.78
        k = 1
        while k * d < len(wet) and fb ** k > 0.02:
            seg = min(len(x), len(wet) - k * d)
            wet[k * d:k * d + seg] += x[:seg] * fb ** k
            k += 1
    wet = lowpass(wet, damp, 1) / len(delays)
    out = np.zeros(len(wet))
    out[:len(x)] += x
    return out + wet * mix


def normalize(x, peak=0.9):
    m = np.max(np.abs(x))
    return x if m < 1e-9 else x * (peak / m)


def save_wav(path, x):
    x = np.clip(x, -1.0, 1.0)
    data = (x * 32767.0).astype("<i2")
    channels = 1 if data.ndim == 1 else data.shape[1]
    with wave.open(path, "wb") as w:
        w.setnchannels(channels)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(data.tobytes())
    print(f"  {os.path.basename(path):28s} {len(x) / SR:6.2f} c")


def sfx(name, x, peak=0.9):
    save_wav(os.path.join(OUT_SFX, name + ".wav"), normalize(fade(x), peak))


# Резонансы осколков стекла (Гц) — по образцу.
GLASS_MODES = [1900, 2450, 2950, 3040, 3500, 3570, 4750, 6080, 7150]


def glass_grain(n_total, at, amp, r):
    """Один «дзинь» осколка: щелчок и 2–3 затухающих высоких резонанса."""
    x = np.zeros(n_total)
    st = samples(at)
    if st >= n_total:
        return x
    k = n_total - st
    t = secs(k)
    click = bandpass(r.uniform(-1, 1, k), 1800, 8000, 2) * np.exp(-t / 0.0008)
    ring = np.zeros(k)
    for fr in r.choice(GLASS_MODES, size=r.integers(2, 4), replace=False):
        fr *= r.uniform(0.96, 1.04)
        ring += np.sin(TAU * fr * t + r.uniform(0, TAU)) * np.exp(-t / r.uniform(0.012, 0.035)) * r.uniform(0.3, 0.7)
    x[st:] = (click * 0.8 + ring * 0.5) * amp
    return x


def glass_crack(dur, impact=1.0, shards=5, seed=0):
    """Стекло трескается: всплеск удара из множества микрощелчков + осколки, затихающие к концу."""
    r = np.random.default_rng(1000 + seed)
    n = samples(dur)
    t = secs(n)
    # Удар: окрашенный шум с огибающей «2 мс атака — 20 мс плато — спад».
    env = np.minimum(t / 0.002, 1.0) * np.where(t < 0.03, 1.0, np.exp(-(t - 0.03) / 0.035))
    burst = bandpass(r.uniform(-1, 1, n), 1000, 6500, 2) * env
    # Зернистость: плотные микрощелчки в первые ~60 мс (трещина «бежит» по стеклу).
    grains = np.zeros(n)
    for _ in range(70):
        at = r.exponential(0.018)
        st = samples(at)
        if st >= n - 40:
            continue
        g = samples(r.uniform(0.0003, 0.0012))
        grains[st:st + g] += r.uniform(-1, 1, g) * np.exp(-at / 0.03)
    grains = bandpass(grains, 1500, 8000, 2)
    # Звон стекла от самого удара.
    ring = np.zeros(n)
    for fr in GLASS_MODES[:6]:
        fr *= r.uniform(0.97, 1.03)
        ring += np.sin(TAU * fr * t + r.uniform(0, TAU)) * np.exp(-t / r.uniform(0.03, 0.09)) * r.uniform(0.15, 0.4)
    # Лёгкий глухой «тук» удара снизу.
    thump = osc("sine", 180 * (1 + np.exp(-t / 0.01)), n) * np.exp(-t / 0.02) * 0.25
    x = lowpass(burst * 1.0 + grains * 0.6 + ring * 0.35 + thump, 10000, 2) * impact
    # Осыпающиеся осколки — всё реже и тише.
    for i in range(int(shards)):
        at = 0.05 + (dur - 0.12) * (i + r.uniform(0.2, 0.9)) / max(int(shards), 1)
        x += glass_grain(n, at, 0.45 * np.exp(-at / 0.18) * r.uniform(0.6, 1.0), r)
    return x


# --- Звуковые эффекты ----------------------------------------------------

def gen_sfx():
    os.makedirs(OUT_SFX, exist_ok=True)
    print("Эффекты:", OUT_SFX)

    # Отскок от планки: резиновый «тумп» — мягкий удар по упругой мембране с провалом высоты,
    # без звонких верхов; в игре звучит тише остальных.
    n = samples(0.16)
    t = secs(n)
    f = 230 + 170 * np.exp(-t / 0.018)                 # высота быстро «проседает», как у резины
    body = osc("sine", f, n) * decay(n, 0.045)
    membrane = osc("sine", f * 1.59, n) * decay(n, 0.028) * 0.45   # второй тон круглой мембраны
    membrane += osc("sine", f * 2.14, n) * decay(n, 0.016) * 0.25  # третий — слышен и на динамиках ноутбука
    wobble = 1.0 + 0.25 * np.sin(TAU * 32 * t) * np.exp(-t / 0.04)  # лёгкое «пружинящее» дрожание
    thump = bandpass(noise(n), 200, 1200) * decay(n, 0.006) * 0.5
    x = lowpass((body + membrane) * wobble + thump, 1800, 2)
    sfx("paddle", x, 0.55)

    # Стена: короткий сухой щелчок.
    n = samples(0.05)
    x = osc("tri", 1250, n) * decay(n, 0.008) + bandpass(noise(n), 2000, 6000) * decay(n, 0.004) * 0.5
    sfx("wall", x, 0.5)

    # Кирпичи — звон стекла (по образцу «window small crack, medium impact, bright»):
    # плотный яркий всплеск удара (1–10 кГц, центр около 6 кГц) и осыпающиеся осколки
    # с резонансами 3–7 кГц. Разбитый — три варианта (в игре выбираются случайно).
    for v in range(1, 4):
        sfx("brick_break_%d" % v, glass_crack(0.42, impact=1.0, shards=rng.integers(4, 7), seed=v), 0.75)
    # Удар по крепкому (не разбит): только короткий треск — по стеклу пошла трещина.
    sfx("brick_hit", glass_crack(0.16, impact=0.7, shards=1, seed=11), 0.6)

    # Металл: лязг — негармонические обертоны.
    n = samples(0.4)
    parts = [(523, 1.0, 0.22), (1347, 0.6, 0.15), (2213, 0.45, 0.1), (3170, 0.3, 0.07), (4410, 0.2, 0.05)]
    x = sum(osc("sine", fr, n) * amp * decay(n, tau) for fr, amp, tau in parts)
    x += highpass(noise(n), 3000) * decay(n, 0.006) * 0.8
    sfx("metal", x, 0.7)

    # Золотой кирпич: переливчатый звон (быстрое арпеджио вверх).
    n = samples(0.7)
    x = np.zeros(n)
    for i, m in enumerate([84, 88, 91, 96, 100]):
        st = samples(i * 0.045)
        k = n - st
        x[st:] += (osc("sine", midi(m), k) + 0.3 * osc("sine", midi(m) * 3, k)) * decay(k, 0.18) * 0.5
    sfx("gold", reverb(x, 0.3, 0.8, 7000, 0.5), 0.75)

    # Взрыв: удар суббаса и шумовой «бум» с закрывающимся фильтром.
    n = samples(1.1)
    t = secs(n)
    sub = osc("sine", 30 + 70 * np.exp(-t / 0.08), n) * decay(n, 0.35)
    boom = lp_sweep(noise(n), 200 + 4500 * np.exp(-t / 0.09)) * decay(n, 0.3) * 1.6
    crack = highpass(noise(n), 2500) * decay(n, 0.015) * 0.5
    sfx("explosion", sub * 0.9 + boom + crack, 0.95)

    # Электрический разряд: рваный квадратный тон с дрожащей частотой и треск.
    n = samples(0.6)
    jitter = np.repeat(rng.uniform(70, 420, n // 220 + 1), 220)[:n]
    buzz = osc("square", jitter, n) * 0.5
    gate = np.repeat(rng.random(n // 300 + 1) < 0.65, 300)[:n].astype(float)
    crackle = highpass(noise(n), 3500) * gate
    x = (buzz + crackle * 0.8) * decay(n, 0.2)
    x = highpass(x, 180)
    sfx("discharge", x, 0.8)

    # Проявление невидимого: «глитч» — быстрые случайные ноты с понижением разрядности.
    n = samples(0.24)
    seg = samples(0.03)
    notes = rng.choice([76, 79, 83, 86, 88, 91], n // seg + 1)
    f = np.repeat([midi(m) for m in notes], seg)[:n]
    x = osc("square", f, n) * decay(n, 0.1)
    x = np.round(x * 4) / 4
    sfx("reveal", lowpass(x, 5000), 0.55)

    # Запуск шарика: восходящий свист.
    n = samples(0.28)
    f = 280 + 700 * (secs(n) / 0.28) ** 0.7
    x = osc("sine", f, n) * adsr(n, 0.01, 0.2, 0.6, 0.08) + bandpass(noise(n), 1500, 5000) * decay(n, 0.05) * 0.2
    sfx("launch", x, 0.6)

    # Шарик упал: короткий нисходящий тон.
    n = samples(0.35)
    f = 620 * np.exp(-secs(n) / 0.18) + 120
    sfx("ball_lost", lowpass(osc("square", f, n), 2500) * decay(n, 0.15), 0.5)

    # Потеря жизни: два низких нисходящих тона и шум.
    n = samples(1.0)
    x = np.zeros(n)
    for i, (m0, m1) in enumerate([(64, 57), (57, 45)]):
        st = samples(i * 0.22)
        k = n - st
        f = midi(m0) * (midi(m1) / midi(m0)) ** np.minimum(secs(k) / 0.35, 1.0)
        x[st:] += lowpass(osc("saw", f, k) + osc("saw", f * 1.007, k), 1800) * adsr(k, 0.005, 0.25, 0.5, 0.3) * 0.5
    x += lowpass(noise(n), 600) * decay(n, 0.25) * 0.4
    sfx("life_lost", reverb(x, 0.25, 1.0, 4000, 0.5), 0.85)

    # Капсула появилась: тихий звоночек.
    n = samples(0.18)
    sfx("capsule", osc("sine", 1568, n) * decay(n, 0.05) + osc("sine", 3136, n) * decay(n, 0.02) * 0.3, 0.35)

    # Пойман бонус: восходящее мажорное арпеджио.
    n = samples(0.45)
    x = np.zeros(n)
    for i, m in enumerate([72, 76, 79, 84]):
        st = samples(i * 0.06)
        k = n - st
        x[st:] += lowpass(osc("square", midi(m), k), 3500) * adsr(k, 0.003, 0.08, 0.3, 0.1) * 0.4
    sfx("bonus_good", echo(x, 0.09, 0.35, 0.6, 3), 0.7)

    # Пойман штраф: нисходящий диссонанс (тритон) с жужжанием.
    n = samples(0.5)
    x = np.zeros(n)
    for i, m in enumerate([70, 64]):
        st = samples(i * 0.12)
        k = n - st
        f = midi(m) * (1.0 - 0.15 * secs(k))
        x[st:] += lowpass(osc("saw", f, k) + osc("saw", f * 1.414, k) * 0.6, 2200) * adsr(k, 0.003, 0.15, 0.5, 0.12) * 0.4
    sfx("bonus_bad", x, 0.65)

    # Лазер: «пиу» — быстрый спад частоты.
    n = samples(0.13)
    f = 1900 * np.exp(-secs(n) / 0.04) + 300
    sfx("laser", lowpass(osc("square", f, n), 6000) * decay(n, 0.05), 0.4)

    # Луч попал: короткое шипение.
    n = samples(0.06)
    sfx("laser_hit", bandpass(noise(n), 2500, 8000) * decay(n, 0.012), 0.35)

    # Сетка спасла шарик: «бойнг» с вибрато.
    n = samples(0.4)
    t = secs(n)
    f = (300 + 300 * (1 - np.exp(-t / 0.05))) * (1 + 0.08 * np.sin(TAU * 18 * t) * np.exp(-t / 0.2))
    sfx("net", osc("sine", f, n) * decay(n, 0.15) + osc("tri", f * 2, n) * decay(n, 0.06) * 0.3, 0.7)

    # Варп: нарастающий шумовой «вжух» и свист вверх.
    n = samples(1.0)
    t = secs(n)
    k = t / 1.0
    sweep = osc("sine", 180 + 2200 * k ** 2, n) * np.sin(np.pi * k) * 0.5
    wh = lp_sweep(noise(n), 400 + 7000 * k ** 2) * np.sin(np.pi * k) ** 2
    sfx("warp", reverb(sweep + wh, 0.3, 1.2, 6000, 0.6), 0.8)

    # Обвал: низкий грохот.
    n = samples(0.7)
    x = lowpass(noise(n), 250, 3) * decay(n, 0.25) * 2.0 + osc("sine", 48, n) * decay(n, 0.3) * 0.6
    sfx("drop", x, 0.85)

    # Мультишар: три быстрых восходящих блипа.
    n = samples(0.3)
    x = np.zeros(n)
    for i, m in enumerate([79, 84, 88]):
        st = samples(i * 0.07)
        k = n - st
        x[st:] += osc("square", midi(m), k) * decay(k, 0.04) * 0.4
    sfx("multi", lowpass(x, 4000), 0.6)

    # +1 жизнь: классическая мелодия «1UP».
    n = samples(0.8)
    x = np.zeros(n)
    for i, m in enumerate([76, 79, 88, 84, 86, 91]):
        st = samples(i * 0.085)
        k = min(samples(0.12), n - st)
        x[st:st + k] += osc("square", midi(m), k) * adsr(k, 0.002, 0.05, 0.6, 0.02) * 0.4
    sfx("extra_life", echo(lowpass(x, 5000), 0.12, 0.3, 0.5, 3), 0.7)

    # Эффект закончился: мягкий короткий спад.
    n = samples(0.14)
    f = 900 * np.exp(-secs(n) / 0.06) + 300
    sfx("bonus_end", osc("tri", f, n) * decay(n, 0.05), 0.35)

    # Клик интерфейса (для меню, этап 8).
    n = samples(0.05)
    sfx("ui_click", osc("square", 1320, n) * decay(n, 0.012) * 0.5 + osc("sine", 660, n) * decay(n, 0.02), 0.45)


# --- Музыка ---------------------------------------------------------------

class Track:
    """Буфер на две петли (стерео); события ставятся в обе, на выходе — вторая."""

    def __init__(self, bpm, bars):
        self.beat = 60.0 / bpm
        self.loop = bars * 4 * self.beat
        self.n_loop = samples(self.loop)
        self.buf = np.zeros((self.n_loop * 2 + samples(4.0), 2))

    def add(self, t, x, pan=0.0, gain=1.0):
        """Положить моно-звук x в момент t (с) в обе петли; pan −1…1."""
        if x.ndim == 1:
            lg = np.cos((pan + 1) * np.pi / 4) * np.sqrt(2)
            rg = np.sin((pan + 1) * np.pi / 4) * np.sqrt(2)
            x = np.stack([x * lg, x * rg], axis=1)
        for rep in (0, 1):
            st = samples(t + rep * self.loop)
            end = min(st + len(x), len(self.buf))
            self.buf[st:end] += x[:end - st] * gain

    def bus(self):
        return np.zeros_like(self.buf)

    def result(self):
        return self.buf[self.n_loop:self.n_loop * 2]


def kick():
    n = samples(0.42)
    t = secs(n)
    body = osc("sine", 44 + 120 * np.exp(-t / 0.03), n) * decay(n, 0.22)
    click = bandpass(noise(n), 1500, 5000) * decay(n, 0.003) * 0.15
    return body + click


def snare():
    n = samples(0.32)
    tone = osc("sine", 190 * (1 + 0.3 * np.exp(-secs(n) / 0.01)), n) * decay(n, 0.07) * 0.6
    sn = bandpass(noise(n), 1200, 6500) * decay(n, 0.12)
    return tone + sn


def hat(open_=False):
    n = samples(0.3 if open_ else 0.06)
    return highpass(noise(n), 7500, 3) * decay(n, 0.12 if open_ else 0.018)


def bass_note(m, dur):
    n = samples(dur)
    f = midi(m)
    t = secs(n)
    x = osc("saw", f, n) + osc("saw", f * 1.006, n) * 0.7 + osc("sine", f / 2, n) * 0.5
    x = lp_sweep(x, 180 + 1300 * np.exp(-t / 0.07))
    return x * adsr(n, 0.004, 0.12, 0.75, 0.03)


def pad_chord(notes, dur):
    """Тянущийся аккорд: по три расстроенных пилы на ноту, разные в левом и правом канале."""
    n = samples(dur + 0.6)
    out = np.zeros((n, 2))
    for ch, det in enumerate([(-0.11, 0.0, 0.09), (-0.07, 0.03, 0.12)]):
        x = np.zeros(n)
        for m in notes:
            for c in det:
                x += osc("saw", midi(m + c), n)
        out[:, ch] = lowpass(x, 1400, 2)
    env = adsr(n, 0.35, 0.8, 0.8, 0.6)
    return out * env[:, None] / (len(notes) * 3)


def arp_note(m, dur):
    n = samples(dur)
    t = secs(n)
    x = osc("pulse", midi(m), n) * 0.6 + osc("saw", midi(m) * 1.004, n) * 0.4
    x = lp_sweep(x, 700 + 3800 * np.exp(-t / 0.045))
    return x * adsr(n, 0.002, 0.08, 0.35, 0.02)


def lead_note(m, dur):
    n = samples(dur)
    t = secs(n)
    vib = 1.0 + 0.006 * np.sin(TAU * 5.5 * t) * np.clip((t - 0.15) / 0.2, 0, 1)
    f = midi(m) * vib
    x = osc("saw", f, n) * 0.5 + osc("square", f * 1.003, n) * 0.35 + osc("saw", f * 0.997, n) * 0.4
    return lowpass(x, 2600, 2) * adsr(n, 0.02, 0.3, 0.7, 0.12)


def render_song(bpm, bars, chords, bass_pattern, arp_from, lead=None, drums_from=2, hats_from=2, name="song"):
    tr = Track(bpm, bars)
    b = tr.beat
    s16 = b / 4
    drum_bus = tr.bus()
    arp_bus = tr.bus()
    lead_bus = tr.bus()
    k, sn, hc, ho = kick(), snare(), hat(), hat(True)

    def put(bus, t, x, pan=0.0, gain=1.0):
        if x.ndim == 1:
            lg = np.cos((pan + 1) * np.pi / 4) * np.sqrt(2)
            rg = np.sin((pan + 1) * np.pi / 4) * np.sqrt(2)
            x = np.stack([x * lg, x * rg], axis=1)
        for rep in (0, 1):
            st = samples(t + rep * tr.loop)
            end = min(st + len(x), len(bus))
            bus[st:end] += x[:end - st] * gain

    for bar in range(bars):
        root, tones = chords[(bar // 2) % len(chords)]
        t0 = bar * 4 * b
        # Ударные.
        if bar >= drums_from:
            for beat in range(4):
                put(drum_bus, t0 + beat * b, k, 0.0, 0.9)
                if beat in (1, 3):
                    put(drum_bus, t0 + beat * b, sn, 0.05, 0.55)
        if bar >= hats_from:
            for i in range(8):
                put(drum_bus, t0 + i * b / 2, ho if i % 2 == 1 and bar % 4 == 3 and i == 7 else hc, 0.3, 0.16 if i % 2 else 0.1)
        # Бас.
        for i, (step, octave) in enumerate(bass_pattern):
            put(tr.buf, t0 + step * s16, bass_note(root - 12 + octave, s16 * 1.8), 0.0, 0.42)
        # Пэд — один аккорд на два такта.
        if bar % 2 == 0:
            tr.add(t0, pad_chord(tones, 8 * b), gain=0.55)
        # Арпеджио шестнадцатыми.
        if bar >= arp_from:
            seq = [tones[0] + 12, tones[1] + 12, tones[2] + 12, tones[0] + 24, tones[2] + 12, tones[1] + 12, tones[0] + 12, tones[1] + 12]
            for i in range(16):
                put(arp_bus, t0 + i * s16, arp_note(seq[i % len(seq)], s16 * 0.9), -0.45 if i % 2 else 0.45, 0.22)

    if lead:
        for t_beats, m, dur_beats in lead:
            put(lead_bus, t_beats * b, lead_note(m, dur_beats * b), 0.0, 0.2)

    # Эхо на арпеджио (пунктирная восьмая), реверберация на ударных и мелодии.
    for ch in range(2):
        e = echo(arp_bus[:, ch], b * 0.75, 0.4, 0.55, 5)[:len(arp_bus)]
        tr.buf[:, ch] += e
        tr.buf[:, ch] += reverb(drum_bus[:, ch], 0.18, 1.0, 6000, 0.8)[:len(drum_bus)]
        le = echo(lead_bus[:, ch], b * 0.5, 0.3, 0.4, 4)[:len(lead_bus)]
        tr.buf[:, ch] += reverb(le, 0.35, 1.3, 5000, 1.0)[:len(lead_bus)]
    out = tr.result()
    # Убрать постоянную составляющую (у импульсной волны она есть) и смягчить самый верх.
    for ch in range(2):
        out[:, ch] = lowpass(highpass(out[:, ch], 30.0, 2), 12000.0, 1)
    # Мягкое ограничение и нормализация.
    out = np.tanh(out * 1.2) / np.tanh(1.2)
    save_wav(os.path.join(OUT_MUSIC, name + ".wav"), normalize(out, 0.85))


def gen_music():
    os.makedirs(OUT_MUSIC, exist_ok=True)
    print("Музыка:", OUT_MUSIC)

    # «Неоновый драйв»: ля минор, 110 уд/мин, Am – F – C – G.
    chords_a = [(45, [57, 60, 64]), (41, [57, 60, 65]), (48, [55, 60, 64]), (43, [55, 59, 62])]
    bass_a = [(0, 0), (2, 0), (4, 12), (6, 0), (8, 0), (10, 0), (12, 12), (14, 0)]
    lead_a = []
    melody = [(76, 2), (74, 1), (72, 1), (69, 4), (72, 2), (74, 2), (76, 4), (79, 2), (77, 2), (76, 4), (74, 2), (71, 2), (74, 4)]
    beat = 8 * 4  # мелодия с 9-го такта
    for m, d in melody:
        lead_a.append((beat, m, d * 0.95))
        beat += d
    render_song(110, 16, chords_a, bass_a, arp_from=4, lead=lead_a, name="neon_drive")

    # «Бег по сетке»: ре минор, 124 уд/мин, Dm – Bb – F – C, бас шестнадцатыми с октавой.
    chords_b = [(50, [62, 65, 69]), (46, [62, 65, 70]), (41, [60, 65, 69]), (48, [60, 64, 67])]
    bass_b = [(i, 12 if i % 4 == 2 else 0) for i in range(0, 16, 2)] + [(15, 12)]
    lead_b = []
    melody_b = [(74, 1.5), (77, 0.5), (76, 1), (74, 1), (72, 2), (69, 2), (70, 1.5), (72, 0.5), (74, 2), (77, 4),
                (81, 2), (79, 1), (77, 1), (76, 2), (72, 2), (74, 8)]
    beat = 4 * 4
    for m, d in melody_b:
        lead_b.append((beat, m, d * 0.95))
        beat += d
    render_song(124, 16, chords_b, bass_b, arp_from=2, lead=lead_b, drums_from=0, hats_from=1, name="grid_runner")

    # Джинглы (без петли).
    gen_jingles()


def gen_jingles():
    # Уровень пройден: быстрый взлёт арпеджио и сияющий аккорд.
    n = samples(2.6)
    x = np.zeros((n, 2))
    for i, m in enumerate([60, 64, 67, 72, 76, 79, 84]):
        st = samples(i * 0.07)
        k = samples(0.25)
        note = lowpass(osc("square", midi(m), k) * 0.5 + osc("saw", midi(m) * 1.004, k) * 0.4, 4500)
        note *= adsr(k, 0.002, 0.1, 0.4, 0.05)
        x[st:st + k, 0] += note * (0.7 if i % 2 else 1.0)
        x[st:st + k, 1] += note * (1.0 if i % 2 else 0.7)
    chord = pad_chord([72, 76, 79, 84], 1.6)
    st = samples(0.5)
    x[st:st + len(chord)] += chord[:n - st] * 2.2
    for ch in range(2):
        x[:, ch] = reverb(x[:, ch], 0.3, 1.2, 6000, 0.1)[:n]
    x = np.stack([fade(x[:, 0], 0.002, 0.3), fade(x[:, 1], 0.002, 0.3)], axis=1)
    save_wav(os.path.join(OUT_MUSIC, "level_clear.wav"), normalize(x, 0.85))

    # Конец игры: медленное нисходящее движение в миноре, глухой фильтр.
    n = samples(3.4)
    x = np.zeros(n)
    for i, m in enumerate([69, 65, 62, 57]):
        st = samples(i * 0.55)
        k = n - st
        note = osc("saw", midi(m), k) + osc("saw", midi(m) * 1.006, k) + osc("sine", midi(m - 12), k)
        x[st:] += lp_sweep(note, 1800 * np.exp(-secs(k) / 0.6) + 200) * adsr(k, 0.02, 0.5, 0.35, 0.5) * 0.35
    y = reverb(x, 0.4, 1.4, 3500, 0.3)[:n]
    save_wav(os.path.join(OUT_MUSIC, "game_over.wav"), normalize(fade(y, 0.002, 0.3), 0.8))


def main():
    if hasattr(sys.stdout, "reconfigure"):
        sys.stdout.reconfigure(encoding="utf-8")
    what = sys.argv[1] if len(sys.argv) > 1 else "all"
    if what in ("all", "sfx"):
        gen_sfx()
    if what in ("all", "music"):
        gen_music()
    print("Готово.")


if __name__ == "__main__":
    main()
