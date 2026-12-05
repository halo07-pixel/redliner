"""Ghép thử các lớp vòng phép theo phối cảnh (không cần Godot) để xem bố cục chiều sâu của ba trạng thái:
thi triển xong, nạp đầy, vừa bắn. Các số liệu (bán kính, độ sâu) phản chiếu scripts/spell/spell_rig.gd.

Chạy:  python tools/preview_spell.py assets/spell <thư mục ảnh ra>
"""
import math
import sys
from pathlib import Path

import numpy as np
from PIL import Image
from scipy.ndimage import map_coordinates, gaussian_filter

W, H = 1280, 720
TINT_MAIN = np.array([0.25, 1.0, 0.7])
TINT_FAR = np.array([1.0, 0.86, 0.5])
ACCENT = np.array([0.9, 1.0, 1.0])
CHEST = 1.3
FORWARD = 0.7


def load(path):
    a = np.asarray(Image.open(path).convert("RGB"), dtype=np.float32) / 255.0
    return a[..., 0] + 0.6 * a[..., 1] + 0.35 * a[..., 2]


def rot_z(deg):
    c, s = math.cos(math.radians(deg)), math.sin(math.radians(deg))
    return np.array([[c, -s, 0], [s, c, 0], [0, 0, 1]])


def rot_x(rad):
    c, s = math.cos(rad), math.sin(rad)
    return np.array([[1, 0, 0], [0, c, -s], [0, s, c]])


def rot_y(rad):
    c, s = math.cos(rad), math.sin(rad)
    return np.array([[c, 0, s], [0, 1, 0], [-s, 0, c]])


def camera_rays(cam_pos, target, fov_deg):
    forward = target - cam_pos
    forward /= np.linalg.norm(forward)
    right = np.cross(forward, np.array([0, 1.0, 0]))
    right /= np.linalg.norm(right)
    up = np.cross(right, forward)
    aspect = W / H
    tan = math.tan(math.radians(fov_deg) / 2)
    xs = (np.arange(W) + 0.5) / W * 2 - 1
    ys = 1 - (np.arange(H) + 0.5) / H * 2
    gx, gy = np.meshgrid(xs * tan * aspect, ys * tan)
    d = forward[None, None, :] + gx[..., None] * right + gy[..., None] * up
    d /= np.linalg.norm(d, axis=-1, keepdims=True)
    return d


def draw_plane(img, tex, rays, cam_pos, center, basis, radius, tint, intensity):
    """basis: 3x3, các cột = trục x, y, pháp tuyến của mặt phẳng (toạ độ thế giới)."""
    n = basis[:, 2]
    denom = rays @ n
    with np.errstate(divide="ignore", invalid="ignore"):
        t = ((center - cam_pos) @ n) / denom
    p = cam_pos[None, None, :] + t[..., None] * rays - center[None, None, :]
    x = (p @ basis[:, 0]) / radius
    y = (p @ basis[:, 1]) / radius
    ok = (t > 0) & (np.abs(x) <= 1) & (np.abs(y) <= 1)
    size = tex.shape[0]
    u = (x * 0.5 + 0.5) * (size - 1)
    v = (0.5 - y * 0.5) * (size - 1)
    sample = map_coordinates(tex, [np.where(ok, v, 0), np.where(ok, u, 0)], order=1)
    sample = np.where(ok, sample, 0.0)
    colour = np.clip(sample, 0, 1.5)[..., None] * (tint * 0.8 + ACCENT * 0.2)[None, None, :] * intensity
    img += colour


def beam(img, cam_pos, rays, length, radius, intensity=2.0):
    # tia là hình trụ dọc -Z từ gốc: xấp xỉ bằng khoảng cách từ tia nhìn tới đường trục
    u = np.array([0, 0, -1.0])
    w = cam_pos
    d = rays
    b = d @ u
    dd = d @ w
    e = u @ w
    denom = np.maximum(1.0 - b * b, 1e-6)
    s_axis = (e - b * dd) / denom
    cross = np.cross(d, u[None, None, :])
    dist = np.abs(cross @ w) / np.maximum(np.linalg.norm(cross, axis=-1), 1e-6)
    ok = (s_axis >= 0) & (s_axis <= length)
    s = np.where(ok, np.exp(-(dist / radius) ** 2), 0.0)
    img += (s[..., None] * (TINT_MAIN * 0.6 + ACCENT * 0.8)[None, None, :]) * intensity


def render(state, tex, cam_pos, target):
    rays = camera_rays(cam_pos, target, 70)
    img = np.zeros((H, W, 3), dtype=np.float32)
    c = 1.0 if state == "charge" else 0.0
    fire = state == "release"
    def layer(art, radius, z, z_compact, z_tunnel, angle, intensity, far=0.0):
        if fire:
            r, zz = radius * 1.35, z_tunnel
        else:
            r, zz = radius * (1 - 0.26 * c), z + (z_compact - z) * c
        basis = rot_z(angle)
        tint = TINT_MAIN * (1 - far) + TINT_FAR * far
        draw_plane(img, tex[art], rays, cam_pos, np.array([0, 0, zz]), basis, r, tint, intensity)
    layer("core", 0.62, -0.30, -0.25, -0.55, 20, 1.0)
    layer("mid", 1.25, -0.85, -0.55, -1.50, 55, 0.85)
    layer("outer", 2.3, -1.70, -0.90, -3.00, 12, 0.8, 0.15)
    # mặt đất
    raise_ = 1.0 if fire else 0.2 * c
    gb = rot_x(-math.pi / 2 * (1 - raise_)) @ rot_z(25)
    gr = 2.9 * (1.35 if fire else (1 - 0.26 * c))
    gz = -4.4 if fire else FORWARD + (0.35 - FORWARD) * c
    draw_plane(img, tex["ground"], rays, cam_pos, np.array([0, (-CHEST + 0.04) * (1 - raise_), gz]), gb, gr, TINT_MAIN, 0.8)
    # vệ tinh
    rng = np.random.RandomState(20241204)
    sats = ["sat0", "sat1", "sat2", "sat3"]
    for i in range(6):
        radius = rng.uniform(0.26, 0.46)
        spin = rng.uniform(40, 90)
        tx, ty = rng.uniform(-0.5, 0.5), rng.uniform(-0.6, 0.6)
        orbit = (1.45 + 0.3 * (i % 3)) * ((1 - 0.35 * c) if not fire else 2.4)
        ang = math.radians(360 * i / 6 + (i * 37))
        z = -0.5 - 0.3 * i
        if fire:
            z -= 4.0
        basis = rot_y(ty) @ rot_x(tx) @ rot_z(spin * 0.7)
        draw_plane(img, tex[sats[i % 4]], rays, cam_pos, np.array([math.cos(ang) * orbit, math.sin(ang) * orbit, z]),
                   basis, radius, TINT_MAIN * (0.3 if i % 2 == 0 else 1.0) + TINT_FAR * (0.7 if i % 2 else 0.0), 1.0)
    if fire:
        beam(img, cam_pos, rays, 28.0, 0.35, 1.2)
    # người chơi: cột xám mờ cho biết tỉ lệ (cao 1.8 m, chân tại y = -1.3)
    bloom = gaussian_filter(img, sigma=(6, 6, 0)) * 0.35 + gaussian_filter(img, sigma=(18, 18, 0)) * 0.3
    out = 1 - np.exp(-(img + bloom) * 1.1)
    return (np.clip(out, 0, 1) * 255).astype(np.uint8)


def main():
    art = Path(sys.argv[1])
    out = Path(sys.argv[2])
    out.mkdir(parents=True, exist_ok=True)
    tex = {"core": load(art / "ring_core.png"), "mid": load(art / "ring_mid.png"),
           "outer": load(art / "ring_outer.png"), "ground": load(art / "ring_ground.png"),
           "sat0": load(art / "ring_sat_0.png"), "sat1": load(art / "ring_sat_1.png"),
           "sat2": load(art / "ring_sat_2.png"), "sat3": load(art / "ring_sat_3.png")}
    cam_pos = np.array([1.0, 1.5, 6.2])
    target = np.array([0.0, -0.3, -3.0])
    for state in ("cast", "charge", "release"):
        Image.fromarray(render(state, tex, cam_pos, target)).save(out / f"layout_{state}.png")
    print("ok")


if __name__ == "__main__":
    main()
