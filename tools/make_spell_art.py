"""Vẽ bộ hoa văn vòng phép (texture) cho kỹ năng phép của gậy, hoàn toàn bằng code (không dùng ảnh có sẵn).

Chạy:  python tools/make_spell_art.py assets/spell
Mỗi ảnh là PNG RGB (nền đen), các kênh:
    R = nét vẽ sắc, G = quầng sáng gần (nhòe nhẹ), B = quầng sáng rộng (nhòe nhiều).
Shader (shaders/spell_circle.gdshader) tô màu và trộn ba kênh này, nên màu/độ sáng đổi được trong game.
Vẽ ở độ phân giải gấp đôi rồi thu nhỏ để nét mịn.
Ảnh xem trước ghép chồng lớp: python tools/preview_spell.py assets/spell <thư mục ảnh ra>
"""
import math
import random
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw
from scipy.ndimage import gaussian_filter

SS = 2  # hệ số vẽ siêu mẫu


class Canvas:
    """Vẽ theo toạ độ chuẩn hoá: tâm (0, 0), bán kính 1, y hướng lên."""

    def __init__(self, size):
        self.size = size
        self.px = size * SS
        self.img = Image.new("L", (self.px, self.px), 0)
        self.d = ImageDraw.Draw(self.img)
        self.half = self.px / 2.0

    # --- đổi toạ độ
    def _p(self, x, y):
        return (self.half + x * self.half * 0.98, self.half - y * self.half * 0.98)

    def _w(self, w):
        return max(1, int(round(w * self.half * 0.98)))

    def _box(self, r, cx=0.0, cy=0.0):
        x, y = self._p(cx, cy)
        rr = r * self.half * 0.98
        return [x - rr, y - rr, x + rr, y + rr]

    # --- hình cơ bản
    def ring(self, r, w=0.008, cx=0.0, cy=0.0):
        self.d.ellipse(self._box(r, cx, cy), outline=255, width=self._w(w))

    def disc(self, r, cx=0.0, cy=0.0):
        self.d.ellipse(self._box(r, cx, cy), fill=255)

    def arc(self, r, a0, a1, w=0.008, cx=0.0, cy=0.0):
        # PIL: góc tính theo chiều kim đồng hồ từ trục +x, y hướng xuống; đổi dấu để quay ngược chiều kim đồng hồ.
        self.d.arc(self._box(r, cx, cy), -a1, -a0, fill=255, width=self._w(w))

    def dashed_ring(self, r, n, duty=0.55, w=0.008, phase=0.0, cx=0.0, cy=0.0):
        step = 360.0 / n
        for i in range(n):
            a0 = phase + i * step
            self.arc(r, a0, a0 + step * duty, w, cx, cy)

    def line(self, x0, y0, x1, y1, w=0.006):
        self.d.line([self._p(x0, y0), self._p(x1, y1)], fill=255, width=self._w(w))

    def poly(self, pts, w=0.008, closed=True):
        pp = [self._p(x, y) for x, y in pts]
        if closed:
            pp.append(pp[0])
        self.d.line(pp, fill=255, width=self._w(w), joint="curve")

    def ticks(self, r0, r1, n, w=0.004, long_every=0, long_extra=0.0, phase=0.0):
        for i in range(n):
            a = math.radians(phase + 360.0 * i / n)
            r_end = r1 + (long_extra if long_every and i % long_every == 0 else 0.0)
            self.line(r0 * math.cos(a), r0 * math.sin(a), r_end * math.cos(a), r_end * math.sin(a), w)

    def ngon(self, r, n, rot=90.0, w=0.008):
        pts = [(r * math.cos(math.radians(rot + 360.0 * i / n)),
                r * math.sin(math.radians(rot + 360.0 * i / n))) for i in range(n)]
        self.poly(pts, w)
        return pts

    def star(self, r, n, step, rot=90.0, w=0.007):
        """Đa giác sao {n/step}."""
        pts = [(r * math.cos(math.radians(rot + 360.0 * i / n)),
                r * math.sin(math.radians(rot + 360.0 * i / n))) for i in range(n)]
        if math.gcd(n, step) == 1:
            order = [(i * step) % n for i in range(n)]
            self.poly([pts[i] for i in order], w)
        else:  # nhiều thành phần (vd {6/2} = hai tam giác)
            g = math.gcd(n, step)
            for start in range(g):
                order = [(start + i * step) % n for i in range(n // g)]
                self.poly([pts[i] for i in order], w)
        return pts

    def spikes(self, r_out, r_in, n, rot=90.0, w=0.008):
        """Sao nhiều cánh nhọn (đường viền lõm)."""
        pts = []
        for i in range(n * 2):
            rr = r_out if i % 2 == 0 else r_in
            a = math.radians(rot + 180.0 * i / n)
            pts.append((rr * math.cos(a), rr * math.sin(a)))
        self.poly(pts, w)

    def arrow(self, angle, r_tip, r_base, half_width, w=0.008):
        a = math.radians(angle)
        ca, sa = math.cos(a), math.sin(a)
        tip = (r_tip * ca, r_tip * sa)
        bx, by = r_base * ca, r_base * sa
        left = (bx - half_width * sa, by + half_width * ca)
        right = (bx + half_width * sa, by - half_width * ca)
        self.poly([tip, left, right], w)

    # --- chữ cổ giả: nét thẳng ngẫu nhiên trên lưới 3x5
    def glyph(self, cx, cy, size, angle, rng, w=0.005):
        nodes = [(c / 2.0 - 0.5, r / 4.0 - 0.5) for c in range(3) for r in range(5)]
        strokes = rng.randint(3, 5)
        cur = rng.choice(nodes)
        path = []
        for _ in range(strokes):
            nxt = rng.choice(nodes)
            while nxt == cur:
                nxt = rng.choice(nodes)
            path.append((cur, nxt))
            cur = nxt if rng.random() < 0.7 else rng.choice(nodes)
        ca, sa = math.cos(math.radians(angle)), math.sin(math.radians(angle))

        def tr(p):
            x, y = p[0] * size * 0.62, p[1] * size
            return (cx + x * ca - y * sa, cy + x * sa + y * ca)

        for a, b in path:
            pa, pb = tr(a), tr(b)
            self.line(pa[0], pa[1], pb[0], pb[1], w)
        if rng.random() < 0.55:  # chấm nhỏ trang trí
            p = tr((rng.choice([-0.5, 0.5]), rng.choice([-0.6, 0.6])))
            self.disc(size * 0.07, p[0], p[1])

    def glyph_ring(self, r_in, r_out, n, seed, w=0.0045, borders=True):
        rng = random.Random(seed)
        mid, size = (r_in + r_out) / 2.0, (r_out - r_in) * 0.72
        for i in range(n):
            a = 360.0 * i / n
            ar = math.radians(a)
            self.glyph(mid * math.cos(ar), mid * math.sin(ar), size, a - 90.0, rng, w)
        if borders:
            self.ring(r_in, w * 1.4)
            self.ring(r_out, w * 1.4)

    # --- xuất ảnh: R sắc, G quầng gần, B quầng rộng
    def export(self, path):
        small = self.img.resize((self.size, self.size), Image.LANCZOS)
        sharp = np.asarray(small, dtype=np.float32) / 255.0
        glow_near = np.clip(gaussian_filter(sharp, self.size * 0.006) * 5.0, 0.0, 1.0)
        glow_far = np.clip(gaussian_filter(sharp, self.size * 0.022) * 7.0, 0.0, 1.0)
        rgb = np.stack([sharp, glow_near, glow_far], axis=-1)
        Image.fromarray((rgb * 255.0 + 0.5).astype(np.uint8), "RGB").save(path, optimize=True)


# ---------------------------------------------------------------- các lớp
def draw_outer(path, size=2048):
    c = Canvas(size)
    c.dashed_ring(0.985, 120, 0.55, 0.011)
    c.ring(0.93, 0.005)
    c.ticks(0.875, 0.915, 144, 0.0035, long_every=6, long_extra=0.025)
    c.ring(0.865, 0.015)
    c.glyph_ring(0.745, 0.845, 54, seed=11)
    c.ngon(0.725, 12, 90, 0.007)
    c.star(0.725, 12, 5, 90, 0.005)
    c.ring(0.62, 0.012)
    c.dashed_ring(0.575, 72, 0.5, 0.006)
    for ang in (0, 90, 180, 270):
        c.arrow(ang, 1.0, 0.915, 0.035, 0.009)
    for ang in range(45, 360, 90):
        c.arrow(ang, 0.955, 0.915, 0.018, 0.006)
    hexagon = c.star(0.50, 6, 2, 90, 0.007)
    c.ngon(0.50, 6, 90, 0.005)
    for x, y in hexagon:
        c.ring(0.075, 0.006, x, y)
        c.disc(0.018, x, y)
    for i in range(8):  # vệ tinh nhỏ gắn trên vòng 0.62
        a = math.radians(22.5 + 45 * i)
        c.ring(0.035, 0.005, 0.62 * math.cos(a), 0.62 * math.sin(a))
    c.ring(0.31, 0.012)
    c.dashed_ring(0.25, 36, 0.6, 0.006)
    c.ring(0.12, 0.006)
    c.disc(0.025)
    c.export(path)


def draw_mid(path, size=2048):
    c = Canvas(size)
    c.ring(0.985, 0.006)
    c.ring(0.955, 0.014)
    c.glyph_ring(0.80, 0.93, 40, seed=29)
    c.ring(0.78, 0.008)
    c.spikes(0.76, 0.60, 16, 90, 0.006)
    c.star(0.745, 8, 3, 90, 0.006)
    c.ngon(0.745, 8, 90 + 22.5, 0.005)
    c.ring(0.52, 0.014)
    c.ticks(0.45, 0.51, 96, 0.0035, long_every=8, long_extra=0.02)
    c.star(0.46, 6, 2, 90, 0.008)
    c.star(0.46, 6, 2, 30, 0.005)
    for i in range(6):
        a = math.radians(90 + 60 * i)
        c.ring(0.05, 0.006, 0.46 * math.cos(a), 0.46 * math.sin(a))
    c.dashed_ring(0.30, 48, 0.55, 0.008)
    c.glyph_ring(0.16, 0.255, 18, seed=5, w=0.004)
    c.ring(0.10, 0.008)
    c.arc(0.075, 20, 160, 0.01)
    c.arc(0.075, 200, 340, 0.01)
    c.disc(0.02)
    c.export(path)


def draw_core(path, size=1536):
    c = Canvas(size)
    c.ring(0.97, 0.016)
    c.ring(0.90, 0.005)
    for i in range(4):  # cung ngoặc quay quanh
        c.arc(0.82, 90 * i + 8, 90 * i + 62, 0.022)
    c.dashed_ring(0.74, 60, 0.45, 0.007)
    c.ring(0.66, 0.008)
    for ang in (0, 90, 180, 270):  # chữ thập ngắm
        a = math.radians(ang)
        c.line(1.0 * math.cos(a), 1.0 * math.sin(a), 0.92 * math.cos(a), 0.92 * math.sin(a), 0.014)
        c.line(0.66 * math.cos(a), 0.66 * math.sin(a), 0.36 * math.cos(a), 0.36 * math.sin(a), 0.006)
    c.spikes(0.60, 0.16, 4, 90, 0.012)
    c.spikes(0.42, 0.14, 4, 45, 0.007)
    c.glyph_ring(0.24, 0.34, 16, seed=3, w=0.005)
    c.ring(0.14, 0.012)
    c.ring(0.075, 0.008)
    c.disc(0.03)
    c.export(path)


def draw_ground(path, size=2048):
    c = Canvas(size)
    c.dashed_ring(0.99, 180, 0.5, 0.008)
    c.ring(0.95, 0.012)
    c.ticks(0.90, 0.94, 180, 0.003, long_every=5, long_extra=0.02)
    c.ring(0.89, 0.006)
    c.glyph_ring(0.77, 0.87, 60, seed=47)
    c.star(0.75, 12, 5, 90, 0.005)
    for i in range(6):  # tia toả ra
        a = math.radians(60 * i)
        c.line(0.30 * math.cos(a), 0.30 * math.sin(a), 0.76 * math.cos(a), 0.76 * math.sin(a), 0.005)
    c.ngon(0.62, 6, 90, 0.009)
    c.ngon(0.62, 6, 30, 0.009)
    c.ring(0.62, 0.006)
    c.ring(0.46, 0.012)
    c.dashed_ring(0.40, 48, 0.6, 0.008)
    for i in range(3):
        a = math.radians(90 + 120 * i)
        c.ring(0.12, 0.006, 0.46 * math.cos(a), 0.46 * math.sin(a))
    c.ngon(0.46, 3, 90, 0.008)
    c.ngon(0.46, 3, 270, 0.008)
    c.ring(0.22, 0.01)
    c.ring(0.08, 0.008)
    c.export(path)


def draw_satellite(path, kind, size=1024):
    c = Canvas(size)
    if kind == 0:
        c.ring(0.97, 0.02)
        c.ring(0.80, 0.008)
        c.ticks(0.62, 0.78, 72, 0.007, long_every=6, long_extra=0.08)
        c.ring(0.58, 0.016)
        c.star(0.55, 5, 2, 90, 0.02)
        c.disc(0.07)
    elif kind == 1:
        c.dashed_ring(0.96, 36, 0.55, 0.025)
        c.ring(0.84, 0.012)
        c.ngon(0.78, 3, 90, 0.03)
        c.ngon(0.78, 3, 270, 0.03)
        c.ring(0.40, 0.025)
        c.disc(0.10)
    elif kind == 2:
        c.ring(0.97, 0.014)
        c.glyph_ring(0.66, 0.90, 20, seed=71, w=0.01)
        c.ngon(0.60, 6, 90, 0.025)
        c.ring(0.30, 0.02)
        c.arc(0.16, 30, 150, 0.03)
    else:
        c.ring(0.95, 0.03)
        for i in range(4):
            c.arc(0.78, 90 * i + 12, 90 * i + 70, 0.04)
        c.dashed_ring(0.60, 24, 0.5, 0.02)
        for ang in (0, 90, 180, 270):
            a = math.radians(ang)
            c.line(0.55 * math.cos(a), 0.55 * math.sin(a), 0.15 * math.cos(a), 0.15 * math.sin(a), 0.016)
        c.ring(0.12, 0.03)
    c.export(path)


def main():
    out = Path(sys.argv[1] if len(sys.argv) > 1 else "assets/spell")
    out.mkdir(parents=True, exist_ok=True)
    draw_outer(out / "ring_outer.png")
    draw_mid(out / "ring_mid.png")
    draw_core(out / "ring_core.png")
    draw_ground(out / "ring_ground.png")
    for kind in range(4):
        draw_satellite(out / f"ring_sat_{kind}.png", kind)
    print("ok", sorted(p.name for p in out.glob("*.png")))


if __name__ == "__main__":
    main()
