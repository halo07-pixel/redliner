"""Vẽ hoa văn cho phép "Vạn Pháp Trận" (đàn vòng phép bay trên trời) và "Thất Tinh Kết Giới" (bảy lớp vòng vàng).
Thiết kế gốc, vẽ hoàn toàn bằng code, dùng lại Canvas của make_spell_art.py (cùng quy ước kênh R sắc / G quầng gần / B quầng rộng).

Chạy:  python tools/make_barrage_art.py assets/spell
Ra: barrage_0..3.png (5, 6, 7, 8 cánh), barrage_grand.png (vòng lớn sau lưng) và ward_0..6.png (bảy hình của kết giới).
"""
import math
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from make_spell_art import Canvas  # noqa: E402

PETAL_COUNTS = (5, 6, 7, 8)


def _polar(r, deg):
    a = math.radians(deg)
    return r * math.cos(a), r * math.sin(a)


def petal(c, n_index, n, r_base, r_tip, half_deg, w):
    """Một cánh lá nhọn: hai cung nối gốc tới ngọn."""
    mid = 90.0 + 360.0 * n_index / n
    pts = []
    steps = 14
    for side in (-1, 1):
        for s in range(steps + 1):
            t = s / steps
            t = t if side == 1 else 1.0 - t
            r = r_base + (r_tip - r_base) * t
            spread = half_deg * math.sin(math.pi * t) ** 0.8 * (1.0 - 0.15 * t)
            pts.append(_polar(r, mid + side * spread))
    c.poly(pts, w, closed=True)
    # gân giữa cánh và hai chấm trang trí
    c.line(*_polar(r_base, mid), *_polar(r_tip * 0.96, mid), w * 0.6)
    c.ring(0.018, w * 0.8, *_polar(r_base + (r_tip - r_base) * 0.5, mid))


def draw_barrage(path, n, size=2048):
    c = Canvas(size)
    seed = 100 + n
    # vòng ngoài: răng cưa mảnh, đai chữ rune, thước chia
    c.ring(0.985, 0.006)
    c.dashed_ring(0.955, n * 24, 0.5, 0.012)
    c.ring(0.925, 0.004)
    c.glyph_ring(0.80, 0.915, n * 9, seed=seed)
    c.ring(0.785, 0.010)
    c.ticks(0.735, 0.775, n * 20, 0.0032, long_every=5, long_extra=0.02)
    c.ring(0.73, 0.005)
    # các cánh lớn và đa giác sao đan nhau
    c.spikes(0.72, 0.56, n * 2, 90, 0.006)
    c.ngon(0.70, n, 90, 0.007)
    c.ngon(0.70, n, 90 + 180.0 / n, 0.004)
    if n >= 5:
        c.star(0.66, n, 2, 90, 0.005)
    for i in range(n):
        petal(c, i, n, 0.20, 0.64, 180.0 / n * 0.92, 0.0065)
    # vòng vệ tinh nhỏ gắn ở ngọn cánh
    for i in range(n):
        x, y = _polar(0.795, 90.0 + 360.0 * i / n)
        c.ring(0.058, 0.007, x, y)
        c.ring(0.032, 0.005, x, y)
        c.disc(0.012, x, y)
    # giữa: đai chữ nhỏ, vòng đôi, ngôi sao tia
    c.ring(0.40, 0.012)
    c.glyph_ring(0.27, 0.37, n * 4, seed=seed + 7, w=0.0038)
    c.ring(0.25, 0.006)
    c.dashed_ring(0.215, n * 8, 0.55, 0.007)
    c.spikes(0.20, 0.08, n, 90, 0.008)
    c.ring(0.10, 0.007)
    c.ring(0.052, 0.005)
    c.disc(0.022)
    c.export(path)


# ---------------------------------------------------------------- Thất Tinh Kết Giới: bảy hình, từ nhỏ/dưới lên lớn/trên
def draw_ward(path, index, size=1536):
    c = Canvas(size)
    c.ring(0.985, 0.008)
    if index == 0:  # lục giác sao trong vòng chấm
        c.dashed_ring(0.94, 96, 0.5, 0.012)
        c.star(0.86, 6, 2, 90, 0.012)
        c.ngon(0.86, 6, 90, 0.007)
        c.ngon(0.50, 6, 30, 0.007)
        c.ring(0.50, 0.005)
        c.disc(0.035)
    elif index == 1:  # ngũ giác sao
        c.ring(0.92, 0.006)
        c.ticks(0.86, 0.91, 120, 0.004, long_every=6, long_extra=0.03)
        c.star(0.82, 5, 2, 90, 0.014)
        c.ngon(0.82, 5, 90, 0.006)
        c.ngon(0.32, 5, 270, 0.008)
        c.ring(0.64, 0.005)
        for i in range(5):
            c.ring(0.06, 0.006, *_polar(0.82, 90 + 72 * i))
    elif index == 2:  # bát giác sao {8/3}
        c.dashed_ring(0.94, 64, 0.6, 0.01)
        c.star(0.84, 8, 3, 90, 0.011)
        c.ngon(0.84, 8, 90 + 22.5, 0.006)
        c.ring(0.40, 0.009)
        c.ring(0.30, 0.005)
    elif index == 3:  # hai hình vuông xoay + chữ
        c.glyph_ring(0.80, 0.93, 36, seed=31, w=0.005)
        c.ring(0.78, 0.008)
        c.ngon(0.74, 4, 90, 0.014)
        c.ngon(0.74, 4, 45, 0.014)
        c.ring(0.52, 0.008)
        c.ngon(0.37, 4, 90, 0.008)
    elif index == 4:  # tam giác kép
        c.ring(0.93, 0.012)
        c.ticks(0.84, 0.90, 144, 0.0035, long_every=12, long_extra=0.04)
        c.ngon(0.82, 3, 90, 0.014)
        c.ngon(0.82, 3, 270, 0.014)
        for i in range(6):
            c.ring(0.05, 0.007, *_polar(0.82, 90 + 60 * i))
        c.ring(0.41, 0.008)
        c.disc(0.03)
    elif index == 5:  # vòng cung ngoặc và chữ thập
        for i in range(4):
            c.arc(0.90, 90 * i + 10, 90 * i + 80, 0.024)
        c.dashed_ring(0.78, 72, 0.5, 0.008)
        for ang in (0, 90, 180, 270):
            c.line(*_polar(0.70, ang), *_polar(0.20, ang), 0.007)
        c.ring(0.62, 0.007)
        c.star(0.58, 6, 2, 30, 0.007)
        c.ring(0.14, 0.009)
    else:  # lớp cuối: bảy vệ tinh bao quanh (bảy ngôi sao)
        c.ring(0.95, 0.012)
        c.glyph_ring(0.78, 0.90, 42, seed=61, w=0.0045)
        c.ring(0.76, 0.006)
        c.star(0.70, 7, 3, 90, 0.011)
        c.ngon(0.70, 7, 90, 0.006)
        for i in range(7):
            x, y = _polar(0.70, 90 + 360.0 * i / 7)
            c.ring(0.07, 0.007, x, y)
            c.disc(0.016, x, y)
        c.ring(0.30, 0.008)
        c.disc(0.025)
    c.export(path)


# ---------------------------------------------------------------- vòng lớn sau lưng
def draw_grand(path, size=2048):
    """Dải vòng phép khổng lồ. Chỉ vẽ trong dải 0,70..1,0 bán kính, tâm để trống: rig xếp vài bản thu nhỏ lồng vào nhau
    (xoay ngược chiều, lệch theo trục sâu) nên mỗi bản chỉ là một vành, các vành không đè nhau thành khối trắng."""
    c = Canvas(size)
    seed = 700
    # đai ngoài cùng: vòng đôi, chấm, thước chia
    c.ring(0.990, 0.007)
    c.ring(0.968, 0.003)
    c.dashed_ring(0.945, 120, 0.55, 0.010)
    c.ring(0.915, 0.004)
    # đai chữ rune dày
    c.glyph_ring(0.800, 0.905, 72, seed=seed, w=0.0042)
    c.ring(0.790, 0.009)
    c.ticks(0.745, 0.782, 144, 0.0028, long_every=6, long_extra=0.02)
    c.ring(0.735, 0.005)
    # vương miện gai và đa giác đan nhau ngay sát mép trong của dải
    c.spikes(0.730, 0.700, 36, 90, 0.004)
    c.ngon(0.728, 12, 90, 0.005)
    c.ngon(0.728, 12, 105, 0.003)
    # mười hai vòng vệ tinh nhỏ gắn trên đai
    for i in range(12):
        x, y = _polar(0.858, 90.0 + 30.0 * i)
        c.ring(0.040, 0.005, x, y)
        c.disc(0.011, x, y)
    c.ring(0.702, 0.008)
    c.export(path)


def main():
    out = Path(sys.argv[1] if len(sys.argv) > 1 else "assets/spell")
    out.mkdir(parents=True, exist_ok=True)
    for i, n in enumerate(PETAL_COUNTS):
        draw_barrage(out / f"barrage_{i}.png", n)
    draw_grand(out / "barrage_grand.png")
    for i in range(7):
        draw_ward(out / f"ward_{i}.png", i)
    print("ok")


if __name__ == "__main__":
    main()
