"""Генератор спрайтов Neon Breaker (неоновый киберпанк).

Запуск из корня проекта:  python tools/gen_sprites.py
Зависимости: только numpy (PNG пишется стандартной библиотекой).

Фигуры строятся через поля расстояний (SDF): края сглажены по пикселю,
свечение — экспоненциальный спад от контура. Все размеры ниже — в логических
пикселях игры; текстуры рендерятся в S раз крупнее (запас чёткости для экранов
телефонов и полноэкранного режима, при уменьшении работают мип-карты).

Тонируемые спрайты (кирпич, искра) — белые: цвет задаётся в игре через modulate.
"""
import math
import os
import random
import struct
import sys
import zlib

import numpy as np

S = 2  # пикселей текстуры на логический пиксель
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "assets", "sprites")

WHITE = (1.0, 1.0, 1.0)
BLACK = (0.0, 0.0, 0.0)
CYAN = (0.0, 0.94, 1.0)
MAGENTA = (1.0, 0.17, 0.84)
LIME = (0.22, 1.0, 0.08)
GOLD = (1.0, 0.82, 0.25)


# --- Базовые инструменты ---------------------------------------------------

def save_png(path, rgb, alpha):
    img = np.concatenate([rgb, alpha[..., None]], axis=2)
    img = (np.clip(img, 0.0, 1.0) * 255.0 + 0.5).astype(np.uint8)
    h, w, _ = img.shape
    raw = b"".join(b"\x00" + img[y].tobytes() for y in range(h))

    def chunk(tag, data):
        return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", zlib.crc32(tag + data) & 0xFFFFFFFF)

    png = b"\x89PNG\r\n\x1a\n"
    png += chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 6, 0, 0, 0))
    png += chunk(b"IDAT", zlib.compress(raw, 9))
    png += chunk(b"IEND", b"")
    with open(path, "wb") as f:
        f.write(png)


class Canvas:
    """Холст в логических координатах; origin — логическая координата левого верхнего угла."""

    def __init__(self, w, h, origin=(0.0, 0.0), scale=S):
        self.scale = scale
        self.W = int(round(w * scale))
        self.H = int(round(h * scale))
        ys, xs = np.mgrid[0:self.H, 0:self.W].astype(np.float64)
        self.x = (xs + 0.5) / scale + origin[0]
        self.y = (ys + 0.5) / scale + origin[1]
        self.rgb = np.zeros((self.H, self.W, 3))
        self.a = np.zeros((self.H, self.W))

    def aa(self, d):
        """Покрытие фигуры по SDF (d < 0 внутри) со сглаживанием в один пиксель текстуры."""
        return np.clip(0.5 - d * self.scale, 0.0, 1.0)

    def over(self, color, alpha):
        """Наложение цвета (кортеж или массив HxWx3) с альфой (число или HxW) поверх холста."""
        alpha = np.clip(np.broadcast_to(alpha, self.a.shape), 0.0, 1.0)
        c = np.asarray(color, dtype=np.float64)
        if c.ndim == 1:
            c = np.broadcast_to(c, self.rgb.shape)
        out_a = alpha + self.a * (1.0 - alpha)
        num = c * alpha[..., None] + self.rgb * (self.a * (1.0 - alpha))[..., None]
        safe = np.maximum(out_a, 1e-6)[..., None]
        self.rgb = np.where(out_a[..., None] > 1e-6, num / safe, 0.0)
        self.a = out_a

    def save(self, name):
        save_png(os.path.join(OUT, name), self.rgb, self.a)
        print(f"  {name:28s} {self.W}x{self.H}")


def sd_round_box(x, y, cx, cy, hw, hh, r):
    qx = np.abs(x - cx) - hw + r
    qy = np.abs(y - cy) - hh + r
    return np.hypot(np.maximum(qx, 0), np.maximum(qy, 0)) + np.minimum(np.maximum(qx, qy), 0) - r


def sd_circle(x, y, cx, cy, r):
    return np.hypot(x - cx, y - cy) - r


def sd_segment(x, y, ax, ay, bx, by):
    px, py = x - ax, y - ay
    dx, dy = bx - ax, by - ay
    h = np.clip((px * dx + py * dy) / max(dx * dx + dy * dy, 1e-9), 0.0, 1.0)
    return np.hypot(px - dx * h, py - dy * h)


def glow(d, radius, strength, reach):
    """Свечение снаружи контура: экспоненциальный спад, плавно гаснет к reach."""
    t = np.maximum(d, 0.0)
    fade = np.clip(1.0 - t / reach, 0.0, 1.0) ** 2
    return strength * np.exp(-t / radius) * fade


def mix(a, b, k):
    return tuple(a[i] + (b[i] - a[i]) * k for i in range(3))


def lerp_colors(stops, v):
    """Градиент по точкам [(позиция, (r,g,b)), ...] для массива v ∈ [0, 1]."""
    out = np.zeros(v.shape + (3,))
    for ch in range(3):
        out[..., ch] = np.interp(v, [s[0] for s in stops], [s[1][ch] for s in stops])
    return out


# --- Кирпичи ---------------------------------------------------------------

BRICK_PAD = 10  # поле под свечение вокруг клетки 56x28 (в логических px)
BRICK_W, BRICK_H = 56 + 2 * BRICK_PAD, 28 + 2 * BRICK_PAD
B_CX, B_CY, B_HW, B_HH, B_R = BRICK_W / 2, BRICK_H / 2, 25.0, 11.0, 3.5


def brick_canvas():
    c = Canvas(BRICK_W, BRICK_H)
    d = sd_round_box(c.x, c.y, B_CX, B_CY, B_HW, B_HH, B_R)
    return c, d


def gen_brick_base():
    """Белый тонируемый кирпич: свечение, полупрозрачная заливка с градиентом, контур-трубка."""
    c, d = brick_canvas()
    c.over(WHITE, glow(d, 3.0, 0.5, BRICK_PAD) * (d > 0))
    v = (c.y - (B_CY - B_HH)) / (2 * B_HH)
    c.over(WHITE, c.aa(d) * (0.46 - 0.26 * v))
    # Скос: тонкая светлая полоса под верхней кромкой.
    c.over(WHITE, c.aa(np.abs(d + 2.6) - 0.5) * 0.35 * (c.y < B_CY))
    c.over(WHITE, c.aa(np.abs(d) - 1.25))
    c.save("brick_base.png")


def gen_brick_core():
    """Белая сердцевина неоновой трубки и блик — рисуется поверх тонированного кирпича без тона."""
    c, d = brick_canvas()
    c.over(WHITE, c.aa(np.abs(d) - 0.45) * 0.95)
    hl = sd_segment(c.x, c.y, B_CX - B_HW + 6, B_CY - B_HH + 3.4, B_CX + B_HW - 14, B_CY - B_HH + 3.4)
    c.over(WHITE, c.aa(hl - 0.7) * 0.55)
    glint = sd_circle(c.x, c.y, B_CX + B_HW - 8, B_CY - B_HH + 3.4, 0.9)
    c.over(WHITE, c.aa(glint) * 0.8)
    c.save("brick_core.png")


def gen_brick_armor():
    """Внутренние рамки крепкого кирпича: armor_1 — одна, armor_2 — две (для прочности 3 и 4)."""
    for n in (1, 2):
        c, d = brick_canvas()
        for k in range(n):
            inset = 3.6 + k * 3.0
            c.over(WHITE, c.aa(np.abs(d + inset) - 0.55) * 0.75)
        c.save(f"brick_armor_{n}.png")


def gen_cracks():
    """Трещины трёх стадий; каждая следующая включает предыдущую."""
    rng = random.Random(20261205)
    ix, iy = B_CX + rng.uniform(-8, 8), B_CY + rng.uniform(-2, 2)
    segments = []  # (ax, ay, bx, by, stage)

    def grow(x, y, ang, length, stage, depth):
        pieces = rng.randint(3, 4)
        step = length / pieces
        for i in range(pieces):
            ang += rng.uniform(-0.45, 0.45)
            nx, ny = x + math.cos(ang) * step, y + math.sin(ang) * step
            seg_stage = stage if i < 2 else min(3, stage + 1)
            segments.append((x, y, nx, ny, seg_stage))
            if depth > 0 and rng.random() < 0.45:
                grow(nx, ny, ang + rng.choice((-1, 1)) * rng.uniform(0.7, 1.2), length * 0.45, min(3, seg_stage + 1), depth - 1)
            x, y = nx, ny

    rays = 6
    for k in range(rays):
        ang = k * 2 * math.pi / rays + rng.uniform(-0.3, 0.3)
        # Лучи вдоль длинной стороны кирпича длиннее.
        length = 30.0 if abs(math.cos(ang)) > 0.6 else 16.0
        stage = 1 if k in (0, 3) else (2 if k in (1, 4) else 3)
        grow(ix, iy, ang, length, stage, 1)

    for level in (1, 2, 3):
        c, d_brick = brick_canvas()
        inside = c.aa(d_brick + 1.2)
        dist = np.full(c.a.shape, 1e9)
        for ax, ay, bx, by, st in segments:
            if st <= level:
                dist = np.minimum(dist, sd_segment(c.x, c.y, ax, ay, bx, by))
        # Отколотый угол на последней стадии.
        if level == 3:
            chip = sd_round_box(c.x, c.y, B_CX + B_HW - 3, B_CY + B_HH - 2.5, 5.0, 3.5, 1.0)
            c.over((0.02, 0.0, 0.05), c.aa(chip) * inside * 0.9)
        c.over(WHITE, c.aa(dist - 1.45) * inside * 0.45)
        c.over((0.02, 0.0, 0.05), c.aa(dist - 0.75) * inside * 0.92)
        c.over((0.02, 0.0, 0.05), c.aa(sd_circle(c.x, c.y, ix, iy, 1.8)) * inside * 0.9)
        c.save(f"crack_{level}.png")


def gen_brick_gold():
    c, d = brick_canvas()
    c.over(GOLD, glow(d, 3.5, 0.65, BRICK_PAD) * (d > 0))
    v = (c.y - (B_CY - B_HH)) / (2 * B_HH)
    fill = lerp_colors([(0.0, (1.0, 0.95, 0.6)), (0.5, (1.0, 0.72, 0.12)), (1.0, (0.75, 0.38, 0.02))], v)
    c.over(fill, c.aa(d) * 0.9)
    # Диагональный блик.
    band = (c.x - B_CX) + (c.y - B_CY) * 1.2
    c.over(WHITE, c.aa(np.abs(band + 9) - 3.0) * c.aa(d + 1.5) * 0.45)
    c.over(WHITE, c.aa(np.abs(band + 1) - 1.0) * c.aa(d + 1.5) * 0.3)
    # Гравировка: внутренняя рамка и «чип» в центре.
    c.over((0.55, 0.28, 0.0), c.aa(np.abs(d + 3.4) - 0.45) * 0.6)
    chip = sd_round_box(c.x, c.y, B_CX, B_CY, 5.0, 3.5, 1.0)
    c.over((0.6, 0.3, 0.0), c.aa(np.abs(chip) - 0.6) * 0.8)
    c.over((1.0, 0.85, 0.3), c.aa(np.abs(d) - 1.25))
    c.over((1.0, 0.98, 0.85), c.aa(np.abs(d) - 0.45))
    c.save("brick_gold.png")


def gen_brick_metal():
    c, d = brick_canvas()
    c.over((0.75, 0.85, 1.0), glow(d, 2.5, 0.25, BRICK_PAD) * (d > 0))
    v = (c.y - (B_CY - B_HH)) / (2 * B_HH)
    chrome = lerp_colors([
        (0.0, (0.88, 0.92, 1.0)),
        (0.42, (0.5, 0.55, 0.68)),
        (0.52, (0.24, 0.26, 0.36)),
        (1.0, (0.58, 0.63, 0.78)),
    ], v)
    c.over(chrome, c.aa(d))
    # Шлифовка: тонкие диагональные штрихи.
    stripes = np.abs(((c.x * 0.8 + c.y * 1.6) % 7.0) - 3.5)
    c.over(WHITE, c.aa(stripes - 0.35) * c.aa(d + 1.0) * 0.08)
    # Фаска: светлая сверху, тёмная снизу.
    c.over(WHITE, c.aa(np.abs(d + 1.7) - 0.45) * 0.55 * (c.y < B_CY))
    c.over((0.08, 0.08, 0.14), c.aa(np.abs(d + 1.7) - 0.45) * 0.6 * (c.y >= B_CY))
    # Заклёпки.
    for sx in (-1, 1):
        for sy in (-1, 1):
            rx, ry = B_CX + sx * (B_HW - 4.2), B_CY + sy * (B_HH - 4.0)
            c.over((0.12, 0.12, 0.18), c.aa(sd_circle(c.x, c.y, rx, ry, 1.9)))
            c.over((0.85, 0.9, 1.0), c.aa(sd_circle(c.x, c.y, rx - 0.5, ry - 0.5, 0.8)))
    c.over((0.72, 0.8, 1.0), c.aa(np.abs(d) - 0.9))
    c.save("brick_metal.png")



def gen_brick_explosive():
    """Взрывной: стеклянный кирпич с градиентом от оранжевого (вверху) к красному (внизу).
    Стекло: полупрозрачная середина, плотнее к краям (френель), глянцевый блик сверху,
    косые отражения, светлый внутренний кант и отсвет у нижней кромки."""
    orange = (1.0, 0.55, 0.05)
    red = (0.95, 0.07, 0.05)
    c, d = brick_canvas()
    halo = mix(orange, red, 0.35)
    c.over(halo, glow(d, 6.0, 0.55, BRICK_PAD) * (d > 0))   # широкое мягкое гало
    c.over(halo, glow(d, 2.2, 0.75, BRICK_PAD) * (d > 0))   # плотное свечение у кромки
    # Градиент тела: сверху-слева оранжевый, снизу-справа красный.
    v = np.clip((c.y - (B_CY - B_HH)) / (2 * B_HH) * 0.8 + (c.x - (B_CX - B_HW)) / (2 * B_HW) * 0.2, 0.0, 1.0)
    body = lerp_colors([(0.0, (1.0, 0.62, 0.1)), (0.45, (1.0, 0.36, 0.04)), (1.0, (0.85, 0.04, 0.06))], v)
    # Френель: к краям стекло плотнее, в середине просвечивает.
    depth = np.clip(-d / B_HH, 0.0, 1.0)
    c.over(body, c.aa(d) * (0.88 - 0.38 * depth))
    # Внутренний тёмный ободок даёт толщину стекла.
    c.over((0.35, 0.0, 0.02), c.aa(np.abs(d + 3.0) - 0.9) * 0.35)
    # Глянцевый блик: светлая «линза» в верхней половине.
    gloss = sd_round_box(c.x, c.y, B_CX, B_CY - B_HH * 0.48, B_HW - 3.0, B_HH * 0.36, 3.0)
    gk = np.clip((B_CY - c.y) / B_HH, 0.0, 1.0)
    c.over(WHITE, c.aa(gloss) * (0.12 + 0.3 * gk))
    # Косые отражения.
    band = (c.x - B_CX) - (c.y - B_CY) * 1.4
    inner = c.aa(d + 2.0)
    c.over(WHITE, c.aa(np.abs(band + 12) - 2.6) * inner * 0.32)
    c.over(WHITE, c.aa(np.abs(band + 5) - 0.8) * inner * 0.22)
    c.over(WHITE, c.aa(np.abs(band - 15) - 1.2) * inner * 0.12)
    # Отсвет у нижней кромки (свет, прошедший сквозь стекло).
    c.over((1.0, 0.75, 0.3), c.aa(np.abs(d + 1.9) - 0.45) * 0.55 * (c.y > B_CY + 3))
    # Светлый кант сверху.
    c.over(WHITE, c.aa(np.abs(d + 1.8) - 0.4) * 0.6 * (c.y < B_CY - 3))
    # Неоновый контур.
    c.over(mix(orange, red, 0.3), c.aa(np.abs(d) - 1.5))
    c.over((1.0, 0.9, 0.7), c.aa(np.abs(d) - 0.55) * 0.95)
    c.save("brick_explosive.png")


def gen_brick_electric():
    """Электрический: тёмно-синяя «плазменная» колба, внутри тонкие разряды-нити,
    по краю холодное сине-фиолетовое свечение. Живые искры поверх рисует FieldRenderer."""
    blue = (0.32, 0.5, 1.0)
    violet = (0.55, 0.3, 1.0)
    c, d = brick_canvas()
    c.over(mix(blue, violet, 0.3), glow(d, 5.5, 0.5, BRICK_PAD) * (d > 0))
    c.over(blue, glow(d, 2.0, 0.7, BRICK_PAD) * (d > 0))
    v = np.clip((c.y - (B_CY - B_HH)) / (2 * B_HH), 0.0, 1.0)
    body = lerp_colors([(0.0, (0.16, 0.2, 0.55)), (0.5, (0.06, 0.07, 0.3)), (1.0, (0.14, 0.06, 0.4))], v)
    depth = np.clip(-d / B_HH, 0.0, 1.0)
    c.over(body, c.aa(d) * (0.95 - 0.15 * depth))
    # Нити разрядов: зигзаги от краёв колбы к сгустку плазмы в центре (как в плазменной лампе).
    rnd = np.random.default_rng(11)
    inner = c.aa(d + 2.2)
    starts = [(-1, -0.55), (-1, 0.5), (1, -0.4), (1, 0.6), (-0.35, -1), (0.4, 1)]
    for sx, sy in starts:
        x0 = B_CX + sx * (B_HW - 2.5)
        y0 = B_CY + sy * (B_HH - 2.5)
        x1 = B_CX + rnd.uniform(-1.5, 1.5)
        y1 = B_CY + rnd.uniform(-1.0, 1.0)
        dx, dy = x1 - x0, y1 - y0
        ln = max(np.hypot(dx, dy), 1e-6)
        nx, ny = -dy / ln, dx / ln
        steps = 7
        pts = [(x0, y0)]
        for i in range(1, steps):
            t = i / steps
            off = (1 if i % 2 else -1) * rnd.uniform(1.2, 2.6) * (1 - t * 0.6)
            pts.append((x0 + dx * t + nx * off, y0 + dy * t + ny * off))
        pts.append((x1, y1))
        # Расстояние до ломаной и положение вдоль неё (0 — у края колбы, 1 — в центре):
        # по нему нить сужается к краям.
        dist = np.full(c.x.shape, 1e9)
        along = np.zeros(c.x.shape)
        n_seg = len(pts) - 1
        for k, ((ax, ay), (bx, by)) in enumerate(zip(pts, pts[1:])):
            px, py = c.x - ax, c.y - ay
            sx_, sy_ = bx - ax, by - ay
            h = np.clip((px * sx_ + py * sy_) / max(sx_ * sx_ + sy_ * sy_, 1e-9), 0.0, 1.0)
            dk = np.hypot(px - sx_ * h, py - sy_ * h)
            closer = dk < dist
            dist = np.where(closer, dk, dist)
            along = np.where(closer, (k + h) / n_seg, along)
        width = 0.08 + 0.62 * along ** 1.3          # полуширина нити: волосок у края → толще у ядра
        strength = 0.25 + 0.75 * along
        c.over(mix(blue, violet, 0.45), glow(dist - width, 1.3, 0.55, 5.0) * strength * inner)
        c.over((0.8, 0.88, 1.0), c.aa(dist - width) * inner * (0.5 + 0.45 * along))
    # Сгусток плазмы в центре — мягкое пятно без контура (не иконка), крупнее, чем нити.
    r = np.hypot((c.x - B_CX) / 1.4, c.y - B_CY)
    c.over(mix(blue, violet, 0.4), np.exp(-r / 6.5) * 0.7 * inner)
    c.over((0.85, 0.9, 1.0), np.exp(-r / 3.2) * 0.75 * inner)
    c.over(WHITE, np.exp(-r / 1.7) * 0.9 * inner)
    # Стеклянный блик и кант.
    gloss = sd_round_box(c.x, c.y, B_CX, B_CY - B_HH * 0.55, B_HW - 3.0, B_HH * 0.3, 3.0)
    c.over(WHITE, c.aa(gloss) * 0.12)
    c.over(WHITE, c.aa(np.abs(d + 1.8) - 0.4) * 0.45 * (c.y < B_CY - 3))
    c.over(mix(blue, violet, 0.2), c.aa(np.abs(d) - 1.5))
    c.over((0.85, 0.92, 1.0), c.aa(np.abs(d) - 0.55) * 0.95)
    c.save("brick_electric.png")


def gen_brick_holo():
    """Проявленный невидимый кирпич: голограмма — прозрачное тело, строки развёртки, уголки-скобки."""
    teal = (0.3, 1.0, 0.82)
    c, d = brick_canvas()
    c.over(teal, glow(d, 3.0, 0.35, BRICK_PAD) * (d > 0))
    c.over(teal, c.aa(d) * 0.12)
    lines = np.abs(((c.y - (B_CY - B_HH)) % 3.0) - 1.5) - 0.45
    c.over(teal, c.aa(lines) * c.aa(d + 1.0) * 0.35)
    c.over(teal, c.aa(np.abs(d) - 0.55) * 0.55)
    # Яркие уголки.
    corner = (np.abs(c.x - B_CX) > B_HW - 7) & (np.abs(c.y - B_CY) > B_HH - 6)
    c.over(teal, c.aa(np.abs(d) - 1.2) * corner)
    c.over(WHITE, c.aa(np.abs(d) - 0.4) * corner * 0.9)
    c.save("brick_holo.png")


# --- Капсулы бонусов -------------------------------------------------------

CAP_PAD = 10
CAP_W, CAP_H = 52 + 2 * CAP_PAD, 24 + 2 * CAP_PAD
CAP_HW, CAP_HH = 26.0, 12.0


def capsule_canvas():
    c = Canvas(CAP_W, CAP_H)
    d = sd_round_box(c.x, c.y, CAP_W / 2, CAP_H / 2, CAP_HW, CAP_HH, CAP_HH)
    return c, d


def gen_capsule():
    """Тонируемая стеклянная капсула: свечение, тело плотнее к краям (френель) и темнее книзу,
    тёмный внутренний ободок (толщина стекла), яркий кант. Серые тона при тонировке дают
    более тёмные оттенки цвета капсулы."""
    c, d = capsule_canvas()
    cy = CAP_H / 2
    c.over(WHITE, glow(d, 4.0, 0.75, CAP_PAD) * (d > 0))
    v = np.clip((c.y - (cy - CAP_HH)) / (2 * CAP_HH), 0.0, 1.0)
    depth = np.clip(-d / CAP_HH, 0.0, 1.0)
    body = lerp_colors([(0.0, (1.0, 1.0, 1.0)), (0.55, (0.62, 0.62, 0.62)), (1.0, (0.45, 0.45, 0.45))], v)
    c.over(body, c.aa(d) * (0.82 - 0.56 * depth ** 0.7))
    c.over((0.3, 0.3, 0.3), c.aa(np.abs(d + 3.4) - 1.0) * 0.45)
    c.over(WHITE, c.aa(np.abs(d) - 1.5))
    c.save("capsule.png")


def gen_capsule_core():
    """Белые блики стекла поверх тонированной капсулы: сердцевина канта, глянцевая «линза» сверху,
    косые отражения, отсвет у нижней кромки и искорка-блик."""
    c, d = capsule_canvas()
    cx, cy = CAP_W / 2, CAP_H / 2
    inner = c.aa(d + 2.0)
    c.over(WHITE, c.aa(np.abs(d) - 0.5) * 0.9)
    gloss = sd_round_box(c.x, c.y, cx, cy - CAP_HH * 0.48, CAP_HW - 7, CAP_HH * 0.32, CAP_HH * 0.32)
    gk = np.clip((cy - c.y) / CAP_HH, 0.0, 1.0)
    c.over(WHITE, c.aa(gloss) * (0.18 + 0.42 * gk))
    band = (c.x - cx) - (c.y - cy) * 1.3
    c.over(WHITE, c.aa(np.abs(band + 15) - 2.4) * inner * 0.3)
    c.over(WHITE, c.aa(np.abs(band + 8) - 0.7) * inner * 0.22)
    c.over(WHITE, c.aa(np.abs(band - 17) - 1.0) * inner * 0.14)
    c.over(WHITE, c.aa(np.abs(d + 2.1) - 0.5) * (c.y > cy + 4) * 0.55)
    c.over(WHITE, c.aa(sd_circle(c.x, c.y, cx - CAP_HW + 9, cy - CAP_HH + 5, 1.4)) * 0.95)
    c.save("capsule_core.png")


def gen_ring():
    """Белое кольцо со свечением для ударных волн (тонируется, масштабируется)."""
    size = 64
    c = Canvas(size, size)
    d = np.abs(sd_circle(c.x, c.y, size / 2, size / 2, 24.0)) - 1.6
    c.over(WHITE, glow(d, 2.5, 0.7, 7.0) * (d > 0))
    c.over(WHITE, c.aa(d))
    c.save("ring.png")


# --- Планка, шарик, искры ----------------------------------------------------

PADDLE_PAD = 12
PADDLE_BODY_W = 64  # в текстуре: торцы по 22 + центральная растягиваемая часть 20
PADDLE_H = 20


def gen_paddle():
    """Планка для 3-фрагментной растяжки: [поле+левый торец 34][центр 20][правый торец+поле 34]."""
    w, h = PADDLE_BODY_W + 2 * PADDLE_PAD, PADDLE_H + 2 * PADDLE_PAD
    c = Canvas(w, h)
    cx, cy = w / 2, h / 2
    d = sd_round_box(c.x, c.y, cx, cy, PADDLE_BODY_W / 2, PADDLE_H / 2, PADDLE_H / 2)
    # Насколько точка близка к торцу (0 — центр, 1 — край торца).
    end = np.clip((np.abs(c.x - cx) - (PADDLE_BODY_W / 2 - 18)) / 14.0, 0.0, 1.0)
    edge_col = lerp_colors([(0.0, CYAN), (1.0, MAGENTA)], end)

    c.over(edge_col, glow(d, 4.0, 0.6, PADDLE_PAD) * (d > 0))
    v = (c.y - (cy - PADDLE_H / 2)) / PADDLE_H
    glass = lerp_colors([(0.0, (0.1, 0.25, 0.35)), (0.5, (0.02, 0.06, 0.1)), (1.0, (0.05, 0.12, 0.2))], v)
    c.over(glass, c.aa(d) * 0.92)
    # Энергетические торцы.
    c.over(MAGENTA, c.aa(d) * end * 0.65)
    # Центральная энергетическая линия.
    line = np.abs(c.y - cy) - 1.3
    c.over(CYAN, c.aa(line) * c.aa(d + 3.0) * (1.0 - end) * 0.75)
    c.over(CYAN, glow(line, 1.5, 0.35, 5.0) * c.aa(d + 3.0) * (1.0 - end))
    # Блик сверху.
    c.over(WHITE, c.aa(np.abs(c.y - (cy - PADDLE_H / 2 + 3.2)) - 0.6) * c.aa(d + 4.0) * 0.45)
    c.over(edge_col, c.aa(np.abs(d) - 1.3))
    c.over(WHITE, c.aa(np.abs(d) - 0.45) * 0.9)
    c.save("paddle.png")


BALL_R = 15.0  # текстура рассчитана на большой шарик, меньшие рисуются уменьшенными
BALL_PAD = 14


def gen_ball(name, core_in, core_out, glow_col, ring=False):
    size = 2 * (BALL_R + BALL_PAD)
    c = Canvas(size, size)
    cx = cy = size / 2
    d = sd_circle(c.x, c.y, cx, cy, BALL_R)
    c.over(glow_col, glow(d, 4.5 if not ring else 6.0, 0.75, BALL_PAD) * (d > 0))
    if ring:
        rd = np.abs(sd_circle(c.x, c.y, cx, cy, BALL_R + 4.5)) - 0.9
        c.over(glow_col, c.aa(rd) * 0.85)
    r = np.clip(np.hypot(c.x - (cx - 4), c.y - (cy - 4)) / (BALL_R * 1.6), 0.0, 1.0)
    c.over(lerp_colors([(0.0, core_in), (1.0, core_out)], r), c.aa(d))
    c.over(WHITE, c.aa(sd_circle(c.x, c.y, cx - 5, cy - 5, 3.5)) * 0.85)
    c.save(name)


def gen_spark():
    """Мягкая белая точка для искр и следа (тонируется)."""
    c = Canvas(16, 16)
    r = np.hypot(c.x - 8, c.y - 8)
    c.over(WHITE, np.exp(-(r / 2.6) ** 2) + 0.25 * np.exp(-r / 2.5) * np.clip(1 - r / 8, 0, 1))
    c.save("spark.png")


def gen_life():
    """Иконка жизни: неоновый ромб-кристалл."""
    c = Canvas(28, 28)
    cx = cy = 14
    d = (np.abs(c.x - cx) + np.abs(c.y - cy)) / math.sqrt(2) - 5.5
    c.over(LIME, glow(d, 2.5, 0.6, 8.0) * (d > 0))
    c.over(mix(LIME, BLACK, 0.55), c.aa(d) * 0.9)
    c.over(LIME, c.aa(np.abs(d) - 1.0))
    c.over(WHITE, c.aa(np.abs(d) - 0.35) * 0.9)
    c.over(WHITE, c.aa(sd_circle(c.x, c.y, cx - 1.5, cy - 1.5, 1.2)) * 0.9)
    c.save("life.png")


# --- Рамка поля --------------------------------------------------------------

FIELD_W, HUD_H, WALL = 720, 80, 24
FRAME_PAD = 16


def frame_canvas(x0, y0, x1, y1):
    """Кусок рамки поля в координатах поля: тёмная панель стены + неоновая трубка по внутренней кромке."""
    c = Canvas(x1 - x0, y1 - y0, origin=(x0, y0))
    bottom = 1280 + 400  # снизу рамка уходит за экран
    d_play = sd_round_box(c.x, c.y, FIELD_W / 2, (HUD_H + WALL + bottom) / 2,
                          FIELD_W / 2 - WALL, (bottom - HUD_H - WALL) / 2, 12.0)
    d_outer = sd_round_box(c.x, c.y, FIELD_W / 2, (HUD_H + bottom) / 2,
                           FIELD_W / 2, (bottom - HUD_H) / 2, 14.0)
    panel = c.aa(d_outer) * c.aa(-d_play)
    v = np.clip(-d_play / WALL, 0.0, 1.0)  # 0 у трубки, 1 у внешнего края
    panel_col = lerp_colors([(0.0, (0.09, 0.07, 0.17)), (1.0, (0.04, 0.035, 0.09))], v)
    c.over(panel_col, panel * 0.97)
    # Технические канавки вдоль стены.
    c.over((0.35, 0.3, 0.6), c.aa(np.abs(d_play + 9.0) - 0.45) * panel * 0.35)
    c.over((0.35, 0.3, 0.6), c.aa(np.abs(d_play + 15.0) - 0.45) * panel * 0.2)
    # Внешняя кромка — тонкая маджента.
    c.over(MAGENTA, glow(d_outer, 2.0, 0.35, 8.0) * (d_outer > 0))
    c.over(MAGENTA, c.aa(np.abs(d_outer + 0.8) - 0.5) * 0.75)
    # Неоновая трубка.
    t = np.abs(d_play) - 1.5
    c.over(CYAN, glow(t, 4.0, 0.6, FRAME_PAD) * (t > 0))
    c.over(CYAN, c.aa(t))
    c.over((0.85, 1.0, 1.0), c.aa(np.abs(d_play) - 0.5))
    return c


def gen_frame():
    y0, y1 = HUD_H - FRAME_PAD, HUD_H + WALL + 48  # 64 … 152
    xl0, xl1 = -FRAME_PAD, WALL + 48               # -16 … 72
    frame_canvas(xl0, y0, xl1, y1).save("frame_corner_tl.png")
    frame_canvas(FIELD_W - xl1, y0, FIELD_W - xl0, y1).save("frame_corner_tr.png")
    frame_canvas(358, y0, 362, y1).save("frame_top.png")
    frame_canvas(xl0, 600, xl1, 604).save("frame_left.png")
    frame_canvas(FIELD_W - xl1, 600, FIELD_W - xl0, 604).save("frame_right.png")


# --- Фон: силуэт неонового города -----------------------------------------------

def gen_skyline():
    """Силуэт города (тайлится по горизонтали). Масштаб 1: логический пиксель = пиксель текстуры."""
    W, H = 2048, 420
    c = Canvas(W, H, scale=1)
    rng = random.Random(77)

    def rect(x, y, w, h, color, alpha):
        """Прямоугольник с переносом через правый/левый край."""
        x, y, w, h = int(x), int(y), int(w), int(h)
        for off in (-W, 0, W):
            x0, x1 = max(0, x + off), min(W, x + off + w)
            y0, y1 = max(0, y), min(H, y + h)
            if x0 >= x1 or y0 >= y1:
                continue
            sub_a = c.a[y0:y1, x0:x1]
            sub_rgb = c.rgb[y0:y1, x0:x1]
            out_a = alpha + sub_a * (1.0 - alpha)
            num = np.asarray(color) * alpha + sub_rgb * (sub_a * (1.0 - alpha))[..., None]
            c.rgb[y0:y1, x0:x1] = num / np.maximum(out_a, 1e-6)[..., None]
            c.a[y0:y1, x0:x1] = out_a

    # Свечение у горизонта.
    v = c.y / H
    c.over(MAGENTA, 0.35 * np.clip((v - 0.55) / 0.45, 0, 1) ** 2)

    # Дальний слой.
    far = (0.17, 0.07, 0.3)
    x = 0
    while x < W:
        w = rng.randint(40, 110)
        top = H - rng.randint(90, 260)
        rect(x, top, w, H - top, far, 1.0)
        if rng.random() < 0.3:
            ah = rng.randint(20, 50)
            rect(x + w // 2, top - ah, 2, ah, far, 1.0)
        x += w + rng.randint(-10, 6)

    # Ближний слой с окнами, вывесками и антеннами.
    near = (0.035, 0.02, 0.08)
    palette = [CYAN, MAGENTA, (1.0, 0.9, 0.3), (0.6, 0.4, 1.0)]
    lights = []
    x = 0
    while x < W:
        w = rng.randint(50, 140)
        top = H - rng.randint(60, 340)
        rect(x, top, w, H - top, near, 1.0)
        rect(x, top, w, 2, mix(MAGENTA, CYAN, rng.random()), 0.8)
        for wy in range(top + 8, H - 6, 9):
            for wx in range(x + 5, x + w - 6, 8):
                if rng.random() < 0.18:
                    rect(wx, wy, 3, 4, palette[rng.randrange(len(palette))], rng.uniform(0.25, 0.7))
        if rng.random() < 0.35 and w > 70:
            sw = rng.randint(24, w - 20)
            sx = x + rng.randint(8, w - sw - 4)
            sy = top + rng.randint(15, 60)
            col = palette[rng.randrange(2)]
            rect(sx - 2, sy - 2, sw + 4, 10, col, 0.25)
            rect(sx, sy, sw, 6, col, 0.9)
            rect(sx + 2, sy + 2, sw - 4, 2, WHITE, 0.6)
        if rng.random() < 0.4:
            ax = x + rng.randint(6, w - 6)
            ah = rng.randint(15, 45)
            rect(ax, top - ah, 2, ah, near, 1.0)
            lights.append((ax + 1, top - ah))
        x += w + rng.randint(-14, 4)

    # Красные огни на антеннах.
    for lx, ly in lights:
        for off in (-W, 0, W):
            c.over((1.0, 0.2, 0.3), np.exp(-np.hypot(c.x - (lx + off), c.y - ly) / 2.0) * 0.9)

    c.save("skyline.png")


# --- Значок приложения ------------------------------------------------------

def icon_canvas(px, zoom=1.0):
    """Значок: 256 логических единиц, отрисовка в px × px. zoom < 1 — содержимое мельче (по центру)."""
    span = 256.0 / zoom
    org = 128.0 - span / 2
    return Canvas(span, span, origin=(org, org), scale=px / span)


def draw_icon(px, background=True, zoom=1.0):
    """Значок. background=False — только содержимое на прозрачном (передний план адаптивного значка Android)."""
    c = icon_canvas(px, zoom)
    # Без фона: квадрат «бесконечный», рамки нет, обрезки по скруглению нет.
    d_bg = sd_round_box(c.x, c.y, 128, 128, 120, 120, 44) if background else np.full(c.x.shape, -1000.0)
    # Фон: тёмный скруглённый квадрат с лёгким фиолетовым градиентом и неоновой рамкой.
    if background:
        v = np.clip(c.y / 256.0, 0, 1)
        bg = lerp_colors([(0.0, (0.09, 0.05, 0.18)), (1.0, (0.02, 0.02, 0.06))], v)
        c.over(bg, c.aa(d_bg))
        c.over((0.0, 0.94, 1.0), c.aa(np.abs(d_bg + 5) - 2.2) * 0.85)
        c.over((0.0, 0.94, 1.0), glow(d_bg + 5, 5.0, 0.35, 16) * (d_bg + 5 > 0) * (d_bg < 0))
    # Три ряда кирпичей.
    colors = [(1.0, 0.17, 0.84), (1.0, 0.48, 0.0), (1.0, 0.9, 0.0)]
    for row, col in enumerate(colors):
        for i in range(4):
            cx = 58 + i * 46.7
            cy = 66 + row * 30
            db = sd_round_box(c.x, c.y, cx, cy, 19, 10, 3.5)
            c.over(col, glow(db, 3.0, 0.5, 10) * (db > 0) * (d_bg < -8))
            c.over(col, c.aa(db) * 0.45)
            c.over(col, c.aa(np.abs(db) - 1.6))
            c.over((1, 1, 1), c.aa(np.abs(db) - 0.6) * 0.7)
    # Шарик со свечением.
    dball = sd_circle(c.x, c.y, 150, 165, 11)
    c.over((0.35, 0.9, 1.0), glow(dball, 7.0, 0.9, 30) * (dball > 0) * (d_bg < -8))
    c.over((0.75, 0.95, 1.0), c.aa(dball))
    c.over((1, 1, 1), c.aa(sd_circle(c.x, c.y, 146, 161, 4.5)))
    # Планка.
    dp = sd_round_box(c.x, c.y, 128, 204, 54, 9, 9)
    c.over((1.0, 0.17, 0.84), glow(dp, 5.0, 0.7, 18) * (dp > 0) * (d_bg < -8))
    c.over((0.0, 0.94, 1.0), c.aa(dp) * 0.5)
    c.over((0.0, 0.94, 1.0), c.aa(np.abs(dp) - 2.0))
    c.over((1, 1, 1), c.aa(np.abs(dp) - 0.7) * 0.8)
    # Вне скруглённого квадрата — прозрачно.
    if background:
        c.a = c.a * c.aa(d_bg + 0.5)
    return c


def gen_android_icons():
    """Значки Android: обычный 192 и адаптивный 432 (фон + передний план в безопасной зоне 66 %)."""
    out = os.path.join(ROOT, "assets", "android")
    os.makedirs(out, exist_ok=True)
    main = draw_icon(192)
    save_png(os.path.join(out, "icon_192.png"), main.rgb, main.a)
    fg = draw_icon(432, background=False, zoom=0.62)
    save_png(os.path.join(out, "icon_foreground_432.png"), fg.rgb, fg.a)
    bg = Canvas(432, 432, scale=1.0)
    v = np.clip(bg.y / 432.0, 0, 1)
    bg.over(lerp_colors([(0.0, (0.09, 0.05, 0.18)), (1.0, (0.02, 0.02, 0.06))], v), np.ones(bg.x.shape))
    # Неоновая рамка по краю безопасной зоны — видна на квадратных и круглых масках лаунчеров.
    d = sd_round_box(bg.x, bg.y, 216, 216, 150, 150, 52)
    bg.over((0.0, 0.94, 1.0), bg.aa(np.abs(d) - 3.0) * 0.8)
    bg.over((0.0, 0.94, 1.0), glow(d, 8.0, 0.3, 30) * (d > 0))
    save_png(os.path.join(out, "icon_background_432.png"), bg.rgb, bg.a)
    print("  android: icon_192, icon_foreground_432, icon_background_432")


def gen_icon():
    """icon.png (512) для Godot и icon.ico (16…256, PNG внутри) для exe под Windows."""
    big = draw_icon(512)
    save_png(os.path.join(ROOT, "icon.png"), big.rgb, big.a)
    print("  icon.png                     512x512")
    entries = []
    for size in (16, 24, 32, 48, 64, 128, 256):
        cv = draw_icon(size)
        tmp = os.path.join(ROOT, f".icon_{size}.png")
        save_png(tmp, cv.rgb, cv.a)
        with open(tmp, "rb") as f:
            entries.append((size, f.read()))
        os.remove(tmp)
    header = struct.pack("<HHH", 0, 1, len(entries))
    offset = 6 + 16 * len(entries)
    dir_bytes = b""
    data = b""
    for size, png in entries:
        s = 0 if size >= 256 else size
        dir_bytes += struct.pack("<BBBBHHII", s, s, 0, 0, 1, 32, len(png), offset + len(data))
        data += png
    with open(os.path.join(ROOT, "icon.ico"), "wb") as f:
        f.write(header + dir_bytes + data)
    print("  icon.ico                     16…256")


def main():
    if hasattr(sys.stdout, "reconfigure"):
        sys.stdout.reconfigure(encoding="utf-8")
    os.makedirs(OUT, exist_ok=True)
    print("Генерация спрайтов:", OUT)
    gen_brick_base()
    gen_brick_core()
    gen_brick_armor()
    gen_cracks()
    gen_brick_gold()
    gen_brick_metal()
    gen_brick_explosive()
    gen_brick_electric()
    gen_brick_holo()
    gen_ring()
    gen_capsule()
    gen_capsule_core()
    gen_paddle()
    gen_ball("ball.png", (1.0, 1.0, 1.0), (0.7, 0.93, 1.0), (0.35, 0.9, 1.0))
    gen_ball("ball_pierce.png", (1.0, 0.97, 0.75), (1.0, 0.45, 0.08), (1.0, 0.35, 0.05), ring=True)
    gen_spark()
    gen_life()
    gen_frame()
    gen_skyline()
    gen_icon()
    gen_android_icons()
    print("Готово.")


if __name__ == "__main__":
    sys.exit(main())
