"""Đại tu model 3 Boss (Thiết Khôi, Băng Vệ, Thiên Khôi) bằng Blender 5.3.

Chạy:
    "C:\\Program Files\\Blender Foundation\\Blender 5.3\\blender.exe" -b --python tools/build_boss_roster.py -- assets/characters/

Giữ nguyên 54 xương gốc + các clip chuẩn/chiến đấu cũ (tương thích boss_pad.tscn và animation hiện có),
nâng cấp toàn bộ tạo hình giáp hard-surface, mũ trụ, lõi phát sáng, vũ khí cầm tay đặc trưng,
xương mở rộng (Weapon_R, Weapon_L, Halo_Back, Wing_L/WingTip_L, Wing_R/WingTip_R) và các clip chiến thuật mới:
- Chung 3 Boss: backstep, guard, stagger, summon
- Thiết Khôi (boss.glb): Đại Chùy/Cự Phủ + lõi lò phản ứng + sừng gãy + clip throw_boulder
- Băng Vệ (boss_frost.glb): Trượng Băng Tinh + vòng cổ ngữ sau lưng + áo choàng giáp + clip cast_frost, frost_rain, frost_dash
- Thiên Khôi (boss_sky.glb): Song Kiếm Quang Năng + đôi cánh cơ khí 2 khớp + clip sky_hover, sky_dive, sky_idle, sky_slash, sky_dash
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import build_boss as bb  # noqa: E402
import build_player as bp  # noqa: E402
import bpy  # noqa: E402
import bmesh  # noqa: E402
from mathutils import Euler, Matrix, Vector  # noqa: E402

bp.use_legacy_rig()
BASE_BONES = dict(bp.BONES)
_BASE_GEOMETRY = bb._original_geometry

MAT_BODY = 0
MAT_JOINT = 1
MAT_EYE = 2
MAT_ACCENT = 3
MAT_WEAPON = 4

IRON_COLORS = {
    "body": (0.20, 0.20, 0.23, 1.0),
    "joint": (0.36, 0.14, 0.09, 1.0),
    "eye": (1.0, 0.30, 0.08, 1.0),
    "accent_base": (0.88, 0.42, 0.14, 1.0),
    "accent_emit": (1.0, 0.32, 0.06, 1.0),
    "accent_strength": 0.72,
    "weapon_base": (0.28, 0.29, 0.34, 1.0),
    "weapon_metal": 0.85,
    "weapon_rough": 0.28,
}

FROST_COLORS = {
    "body": (0.11, 0.22, 0.36, 1.0),
    "joint": (0.24, 0.62, 0.84, 1.0),
    "eye": (0.45, 0.96, 1.0, 1.0),
    "accent_base": (0.62, 0.94, 1.0, 1.0),
    "accent_emit": (0.30, 0.86, 1.0, 1.0),
    "accent_strength": 0.65,
    "weapon_base": (0.20, 0.45, 0.68, 1.0),
    "weapon_metal": 0.45,
    "weapon_rough": 0.16,
}

SKY_COLORS = {
    "body": (0.82, 0.84, 0.89, 1.0),
    "joint": (0.84, 0.64, 0.20, 1.0),
    "eye": (1.0, 0.80, 0.20, 1.0),
    "accent_base": (1.0, 0.78, 0.22, 1.0),
    "accent_emit": (1.0, 0.68, 0.14, 1.0),
    "accent_strength": 0.72,
    "weapon_base": (0.94, 0.88, 0.65, 1.0),
    "weapon_metal": 0.88,
    "weapon_rough": 0.20,
}

GRIP_R = (bp.AX - bp.HAND_GRIP_IN, bp.HAND_GRIP_Y, bp.HAND_GRIP_Z)
GRIP_L = (-bp.AX + bp.HAND_GRIP_IN, bp.HAND_GRIP_Y, bp.HAND_GRIP_Z)


# ------------------------------------------------------------------ Helpers hình học hard-surface
def _ortho_basis(direction):
    z_dir = Vector(direction).normalized()
    ref = Vector((0.0, 0.0, 1.0)) if abs(z_dir.z) < 0.9 else Vector((1.0, 0.0, 0.0))
    x_dir = ref.cross(z_dir).normalized()
    y_dir = z_dir.cross(x_dir).normalized()
    return x_dir, y_dir, z_dir


def add_bevel_box(mb, bone, center, size, rot_deg=(0.0, 0.0, 0.0), bevel=0.015, mat_idx=MAT_BODY):
    """Tạo tấm giáp hộp vát cạnh sắc nét gắn cứng vào xương `bone`."""
    bm = mb.bm
    g_idx = mb.group_index[bone]
    rot = Euler(tuple(math.radians(a) for a in rot_deg), "XYZ").to_matrix().to_4x4()
    mat = Matrix.Translation(Vector(center)) @ rot @ Matrix.Diagonal((size[0], size[1], size[2], 1.0))
    ret = bmesh.ops.create_cube(bm, size=1.0, matrix=mat)
    verts = ret["verts"]
    for v in verts:
        v[mb.dvert][g_idx] = 1.0
    if bevel > 0.0:
        edges = list({e for v in verts for e in v.link_edges})
        bev = bmesh.ops.bevel(bm, geom=edges, offset=bevel, segments=2, affect="EDGES", clamp_overlap=True)
        for v in bev.get("verts", []):
            v[mb.dvert][g_idx] = 1.0
        all_verts = set(verts) | set(bev.get("verts", []))
    else:
        all_verts = set(verts)
    for f in bm.faces:
        if all(v in all_verts for v in f.verts):
            f.material_index = mat_idx
            f.smooth = False


def add_prism(mb, bone, p0, p1, r0, r1=0.004, sides=6, mat_idx=MAT_ACCENT, smooth=False):
    v0, v1 = Vector(p0), Vector(p1)
    x_dir, y_dir, _ = _ortho_basis(v1 - v0)
    rings_spec = [(v0, r0, r0), (v0.lerp(v1, 0.25), r0 * 1.06, r0 * 1.06), (v1, r1, r1)]
    _loft_rings_3d(mb, bone, rings_spec, x_dir, y_dir, sides, mat_idx, smooth=smooth)


def add_wing_blade(mb, bone, p0, p1, width, thickness, mat_idx=MAT_ACCENT):
    v0, v1 = Vector(p0), Vector(p1)
    _, y_dir, z_dir = _ortho_basis(v1 - v0)
    x_dir = y_dir.cross(z_dir).normalized()
    rings_spec = [
        (v0, width * 0.45, thickness * 0.6),
        (v0.lerp(v1, 0.30), width, thickness),
        (v0.lerp(v1, 0.78), width * 0.65, thickness * 0.65),
        (v1, 0.006, 0.004),
    ]
    _loft_rings_3d(mb, bone, rings_spec, x_dir, y_dir, 4, mat_idx, smooth=False)


def _loft_rings_3d(mb, bone, rings_spec, x_dir, y_dir, sides, mat_idx, smooth=False):
    bm = mb.bm
    g_idx = mb.group_index[bone]
    ring_verts = []
    for center, rx, ry in rings_spec:
        row = []
        for i in range(sides):
            a = 2.0 * math.pi * i / sides
            co = center + x_dir * (rx * math.cos(a)) + y_dir * (ry * math.sin(a))
            vert = bm.verts.new(co)
            vert[mb.dvert][g_idx] = 1.0
            row.append(vert)
        ring_verts.append(row)
    faces = []
    for r in range(len(ring_verts) - 1):
        for i in range(sides):
            j = (i + 1) % sides
            faces.append(bm.faces.new((ring_verts[r][i], ring_verts[r][j],
                                       ring_verts[r + 1][j], ring_verts[r + 1][i])))
    faces.append(bm.faces.new(ring_verts[0][::-1]))
    faces.append(bm.faces.new(ring_verts[-1]))
    for f in faces:
        f.material_index = mat_idx
        f.smooth = smooth


def add_glow_eyes(mb, y_fwd=0.112, z_eye=1.745, sep=0.044):
    """Hai dải mắt phát sáng sắc nét (MAT_EYE)."""
    for k in (1, -1):
        add_bevel_box(mb, "Head", (k * sep, y_fwd, z_eye), (0.046, 0.022, 0.016),
                      rot_deg=(0.0, 0.0, -k * 12.0), bevel=0.004, mat_idx=MAT_EYE)


def _make_emissive_mat(name, base_color, emit_color, strength, roughness=0.2, metallic=0.3):
    mat = bp.make_material(name, base_color, roughness, metallic)
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Emission Color"].default_value = emit_color
    bsdf.inputs["Emission Strength"].default_value = strength
    return mat


def _apply_colors(cfg):
    bp.COLOR_BODY = cfg["body"]
    bp.COLOR_JOINT = cfg["joint"]
    bb.COLOR_BODY = cfg["body"]
    bb.COLOR_JOINT = cfg["joint"]
    bb.COLOR_EYE = cfg["eye"]


def _setup_materials(obj, cfg, body_metal=0.45, body_rough=0.35):
    obj.name = "BossMesh"
    if len(obj.data.materials) >= 2:
        for idx, rough, metal in ((MAT_BODY, body_rough, body_metal), (MAT_JOINT, 0.36, 0.55)):
            bsdf = obj.data.materials[idx].node_tree.nodes.get("Principled BSDF")
            if bsdf:
                bsdf.inputs["Roughness"].default_value = rough
                bsdf.inputs["Metallic"].default_value = metal
    eye_mat = _make_emissive_mat("BossEye", cfg["eye"], cfg["eye"], 4.2, 0.15, 0.1)
    acc_mat = _make_emissive_mat("BossAccent", cfg["accent_base"], cfg["accent_emit"],
                                 cfg["accent_strength"], 0.18, 0.35)
    wpn_mat = bp.make_material("BossWeapon", cfg["weapon_base"], cfg["weapon_rough"], cfg["weapon_metal"])
    obj.data.materials.append(eye_mat)
    obj.data.materials.append(acc_mat)
    obj.data.materials.append(wpn_mat)


# ------------------------------------------------------------------ 1. Thiết Khôi (Khổng lồ + Đại Chùy)
def _iron_bones():
    bones = dict(BASE_BONES)
    bones["Weapon_R"] = ("Hand_L", GRIP_R, (GRIP_R[0], GRIP_R[1] + 0.55, GRIP_R[2]))
    return bones


def build_iron_geometry():
    bm = _BASE_GEOMETRY()
    mb = bp.MeshBuilder()
    mb.bm = bm
    mb.dvert = bm.verts.layers.deform.verify()

    # Mũ trụ hạng nặng với khe mắt & 1 sừng nguyên + 1 sừng gãy.
    add_bevel_box(mb, "Head", (0.0, 0.01, 1.75), (0.21, 0.24, 0.22), bevel=0.025, mat_idx=MAT_BODY)
    add_bevel_box(mb, "Head", (0.0, 0.08, 1.69), (0.16, 0.10, 0.10), bevel=0.014, mat_idx=MAT_JOINT)
    add_bevel_box(mb, "Head", (0.0, 0.03, 1.85), (0.06, 0.24, 0.08), bevel=0.012, mat_idx=MAT_JOINT)
    # Sừng trái (+X = phải giải phẫu) dài nguyên; sừng phải gãy cụt tạo dấu ấn chiến trận.
    add_prism(mb, "Head", (0.08, 0.02, 1.82), (0.22, 0.06, 2.08), 0.036, 0.005, sides=6, mat_idx=MAT_WEAPON)
    add_prism(mb, "Head", (-0.08, 0.02, 1.82), (-0.15, 0.04, 1.94), 0.036, 0.022, sides=6, mat_idx=MAT_WEAPON)
    add_glow_eyes(mb, y_fwd=0.125, z_eye=1.755, sep=0.048)

    # Giáp ngực hạng nặng + Lõi lò phản ứng phát sáng trước ngực (CoreHurtbox đích!).
    add_bevel_box(mb, "Chest", (0.0, 0.02, 1.37), (0.48, 0.30, 0.30), bevel=0.03, mat_idx=MAT_BODY)
    add_bevel_box(mb, "Chest", (0.0, -0.04, 1.48), (0.56, 0.22, 0.14), bevel=0.022, mat_idx=MAT_JOINT)
    add_bevel_box(mb, "Chest", (0.0, 0.165, 1.38), (0.18, 0.05, 0.18), bevel=0.016, mat_idx=MAT_JOINT)
    add_prism(mb, "Chest", (0.0, 0.17, 1.38), (0.0, 0.205, 1.38), 0.072, 0.056, sides=8, mat_idx=MAT_ACCENT)
    # Ống tản nhiệt/gai sau lưng.
    for k in (1, -1):
        add_bevel_box(mb, "Chest", (k * 0.12, -0.17, 1.42), (0.08, 0.10, 0.22),
                      rot_deg=(-18.0, 0.0, k * 10.0), bevel=0.012, mat_idx=MAT_JOINT)
        add_prism(mb, "Chest", (k * 0.12, -0.20, 1.50), (k * 0.14, -0.26, 1.62), 0.022, 0.012, sides=6, mat_idx=MAT_ACCENT)

    # Đai hông, tấm giáp đùi & ống chân nặng.
    add_bevel_box(mb, "Hips", (0.0, 0.0, 0.99), (0.38, 0.25, 0.12), bevel=0.018, mat_idx=MAT_JOINT)
    add_bevel_box(mb, "Hips", (0.0, 0.12, 0.87), (0.16, 0.05, 0.22), rot_deg=(-8.0, 0.0, 0.0), bevel=0.01, mat_idx=MAT_BODY)
    for side, k in (("L", 1), ("R", -1)):
        cx, lx = k * bp.AX, k * bp.LX
        add_bevel_box(mb, f"UpperArm_{side}", (cx, 0.0, 1.33), (0.16, 0.16, 0.22), bevel=0.018, mat_idx=MAT_BODY)
        add_bevel_box(mb, f"LowerArm_{side}", (cx, 0.01, 1.02), (0.16, 0.17, 0.26), bevel=0.02, mat_idx=MAT_BODY)
        add_bevel_box(mb, f"LowerArm_{side}", (cx + k * 0.06, -0.02, 1.03), (0.06, 0.14, 0.22), bevel=0.012, mat_idx=MAT_JOINT)
        add_bevel_box(mb, f"UpperLeg_{side}", (lx, 0.01, 0.72), (0.17, 0.19, 0.30), bevel=0.02, mat_idx=MAT_BODY)
        add_bevel_box(mb, f"LowerLeg_{side}", (lx, 0.02, 0.30), (0.16, 0.18, 0.34), bevel=0.02, mat_idx=MAT_BODY)
        add_bevel_box(mb, f"Foot_{side}", (lx, 0.06, 0.055), (0.14, 0.26, 0.10), bevel=0.015, mat_idx=MAT_JOINT)

    # Vũ khí: Đại Chùy / Cự Phủ Runed Greathammer ở tay phải (Weapon_R, hướng +Y).
    wx, wy, wz = GRIP_R
    add_prism(mb, "Weapon_R", (wx, wy - 0.30, wz), (wx, wy + 1.12, wz), 0.025, 0.028, sides=8, mat_idx=MAT_WEAPON)
    add_bevel_box(mb, "Weapon_R", (wx, wy + 1.06, wz), (0.38, 0.26, 0.24), bevel=0.025, mat_idx=MAT_WEAPON)
    add_bevel_box(mb, "Weapon_R", (wx, wy + 1.06, wz), (0.40, 0.05, 0.05), bevel=0.008, mat_idx=MAT_ACCENT)
    add_prism(mb, "Weapon_R", (wx, wy + 1.18, wz), (wx, wy + 1.32, wz), 0.05, 0.006, sides=4, mat_idx=MAT_WEAPON)

    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    bmesh.ops.triangulate(bm, faces=bm.faces[:])
    return bm


def build_iron_character(collection):
    obj, arm_obj, _ = bb.build_boss_character(collection)
    arm_obj.name = "BossArmature"
    while len(obj.data.materials) > 2:
        obj.data.materials.pop()
    _setup_materials(obj, IRON_COLORS, body_metal=0.62, body_rough=0.34)
    return obj, arm_obj, len(obj.data.polygons)


# ------------------------------------------------------------------ 2. Băng Vệ (Pháp sư + Trượng + Halo)
def _frost_bones():
    bones = dict(BASE_BONES)
    bones["Weapon_R"] = ("Hand_L", GRIP_R, (GRIP_R[0], GRIP_R[1] + 0.55, GRIP_R[2]))
    bones["Halo_Back"] = ("Chest", (0.0, -0.22, 1.46), (0.0, -0.22, 1.72))
    return bones


def build_frost_geometry():
    bm = _BASE_GEOMETRY()
    mb = bp.MeshBuilder()
    mb.bm = bm
    mb.dvert = bm.verts.layers.deform.verify()

    # Mũ giáp thanh mảnh + Vương miện 5 tinh thể băng.
    add_bevel_box(mb, "Head", (0.0, 0.0, 1.74), (0.17, 0.20, 0.20), bevel=0.02, mat_idx=MAT_BODY)
    add_glow_eyes(mb, y_fwd=0.102, z_eye=1.745, sep=0.040)
    for idx, ang in enumerate((-0.62, -0.30, 0.0, 0.30, 0.62)):
        h = 0.30 if idx == 2 else (0.22 if idx in (1, 3) else 0.16)
        r = 0.024 if idx == 2 else 0.018
        bx = math.sin(ang) * 0.082
        by = 0.05 + math.cos(ang) * 0.025
        add_prism(mb, "Head", (bx, by, 1.78), (bx * 1.45, by - 0.03, 1.78 + h), r, 0.003, sides=6, mat_idx=MAT_ACCENT)

    # Giáp ngực pháp sư + lõi băng + tà áo choàng phân mảnh sau lưng.
    add_bevel_box(mb, "Chest", (0.0, 0.01, 1.36), (0.38, 0.24, 0.28), bevel=0.024, mat_idx=MAT_BODY)
    add_prism(mb, "Chest", (0.0, 0.13, 1.38), (0.0, 0.165, 1.38), 0.052, 0.02, sides=6, mat_idx=MAT_ACCENT)
    add_bevel_box(mb, "Hips", (0.0, 0.0, 0.98), (0.32, 0.22, 0.11), bevel=0.015, mat_idx=MAT_JOINT)
    # Tà áo giáp 3 dải gắn Hips & UpperLeg.
    add_bevel_box(mb, "Hips", (0.0, -0.14, 0.72), (0.24, 0.04, 0.44), rot_deg=(12.0, 0.0, 0.0), bevel=0.008, mat_idx=MAT_BODY)
    for side, k in (("L", 1), ("R", -1)):
        cx, lx = k * bp.AX, k * bp.LX
        add_bevel_box(mb, f"UpperLeg_{side}", (lx + k * 0.04, -0.05, 0.70), (0.14, 0.20, 0.36),
                      rot_deg=(6.0, 0.0, -k * 8.0), bevel=0.012, mat_idx=MAT_BODY)
        add_bevel_box(mb, f"LowerLeg_{side}", (lx, 0.01, 0.28), (0.12, 0.14, 0.32), bevel=0.014, mat_idx=MAT_BODY)
        add_bevel_box(mb, f"LowerArm_{side}", (cx, 0.0, 1.02), (0.12, 0.13, 0.24), bevel=0.014, mat_idx=MAT_BODY)
        add_prism(mb, "Chest", (k * 0.20, -0.02, 1.46), (k * 0.38, -0.08, 1.72), 0.040, 0.004, sides=6, mat_idx=MAT_ACCENT)
        add_prism(mb, f"LowerArm_{side}", (cx + k * 0.05, -0.02, 1.06), (cx + k * 0.13, -0.13, 0.84), 0.024, 0.003, sides=5, mat_idx=MAT_ACCENT)

    # Vòng Cổ Ngữ Băng lơ lửng sau lưng (Halo_Back).
    halo_r = 0.48
    for i in range(8):
        a = TAU_STEP(i, 8)
        px = math.cos(a) * halo_r
        pz = 1.48 + math.sin(a) * halo_r
        add_prism(mb, "Halo_Back", (px * 0.9, -0.24, 1.48 + (pz - 1.48) * 0.9),
                  (px * 1.15, -0.24, 1.48 + (pz - 1.48) * 1.15), 0.022, 0.004, sides=4, mat_idx=MAT_ACCENT)

    # Trượng Băng Tinh (Weapon_R, dọc +Y).
    wx, wy, wz = GRIP_R
    add_prism(mb, "Weapon_R", (wx, wy - 0.55, wz), (wx, wy + 1.25, wz), 0.018, 0.020, sides=6, mat_idx=MAT_WEAPON)
    add_prism(mb, "Weapon_R", (wx, wy + 1.24, wz), (wx, wy + 1.54, wz), 0.065, 0.005, sides=6, mat_idx=MAT_ACCENT)
    for k in (1, -1):
        add_prism(mb, "Weapon_R", (wx, wy + 1.18, wz), (wx + k * 0.09, wy + 1.40, wz), 0.022, 0.003, sides=5, mat_idx=MAT_WEAPON)

    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    bmesh.ops.triangulate(bm, faces=bm.faces[:])
    return bm


def TAU_STEP(i, n):
    return 2.0 * math.pi * float(i) / float(n)


def build_frost_character(collection):
    obj, arm_obj, _ = bb.build_boss_character(collection)
    arm_obj.name = "BossArmature"
    while len(obj.data.materials) > 2:
        obj.data.materials.pop()
    _setup_materials(obj, FROST_COLORS, body_metal=0.28, body_rough=0.24)
    return obj, arm_obj, len(obj.data.polygons)


# ------------------------------------------------------------------ 3. Thiên Khôi (Song Kiếm + Cánh 2 khớp)
def _sky_bones():
    bones = dict(BASE_BONES)
    bones["Weapon_R"] = ("Hand_L", GRIP_R, (GRIP_R[0], GRIP_R[1] + 0.55, GRIP_R[2]))
    bones["Weapon_L"] = ("Hand_R", GRIP_L, (GRIP_L[0], GRIP_L[1] + 0.55, GRIP_L[2]))
    bones["Wing_L"] = ("Chest", (0.14, -0.11, 1.40), (0.66, -0.22, 1.56))
    bones["WingTip_L"] = ("Wing_L", (0.66, -0.22, 1.56), (1.35, -0.34, 1.72))
    bones["Wing_R"] = ("Chest", (-0.14, -0.11, 1.40), (-0.66, -0.22, 1.56))
    bones["WingTip_R"] = ("Wing_R", (-0.66, -0.22, 1.56), (-1.35, -0.34, 1.72))
    return bones


def build_sky_geometry():
    bm = _BASE_GEOMETRY()
    mb = bp.MeshBuilder()
    mb.bm = bm
    mb.dvert = bm.verts.layers.deform.verify()

    # Mũ giáp thiên sứ có mào vàng & cánh mũ.
    add_bevel_box(mb, "Head", (0.0, 0.0, 1.74), (0.17, 0.21, 0.20), bevel=0.02, mat_idx=MAT_BODY)
    add_prism(mb, "Head", (0.0, 0.06, 1.79), (0.0, -0.12, 2.12), 0.030, 0.004, sides=4, mat_idx=MAT_JOINT)
    add_glow_eyes(mb, y_fwd=0.105, z_eye=1.745, sep=0.042)
    for k in (1, -1):
        add_wing_blade(mb, "Head", (k * 0.08, 0.0, 1.76), (k * 0.22, -0.16, 1.96), 0.036, 0.008, mat_idx=MAT_ACCENT)

    # Giáp thân mảnh trắng-vàng cơ động.
    add_bevel_box(mb, "Chest", (0.0, 0.01, 1.37), (0.40, 0.24, 0.28), bevel=0.022, mat_idx=MAT_BODY)
    add_bevel_box(mb, "Chest", (0.0, 0.13, 1.39), (0.18, 0.04, 0.16), bevel=0.012, mat_idx=MAT_JOINT)
    add_prism(mb, "Chest", (0.0, 0.14, 1.39), (0.0, 0.17, 1.39), 0.042, 0.020, sides=6, mat_idx=MAT_ACCENT)
    add_bevel_box(mb, "Hips", (0.0, 0.0, 0.99), (0.31, 0.21, 0.10), bevel=0.014, mat_idx=MAT_JOINT)
    for side, k in (("L", 1), ("R", -1)):
        cx, lx = k * bp.AX, k * bp.LX
        add_bevel_box(mb, f"UpperArm_{side}", (cx, 0.0, 1.33), (0.12, 0.12, 0.20), bevel=0.014, mat_idx=MAT_BODY)
        add_bevel_box(mb, f"LowerArm_{side}", (cx, 0.0, 1.02), (0.12, 0.13, 0.24), bevel=0.014, mat_idx=MAT_BODY)
        add_bevel_box(mb, f"UpperLeg_{side}", (lx, 0.01, 0.72), (0.14, 0.15, 0.28), bevel=0.014, mat_idx=MAT_BODY)
        add_bevel_box(mb, f"LowerLeg_{side}", (lx, 0.02, 0.29), (0.12, 0.13, 0.32), bevel=0.014, mat_idx=MAT_BODY)

    # Song Kiếm Quang Năng (Weapon_R và Weapon_L).
    for bone, (wx, wy, wz) in (("Weapon_R", GRIP_R), ("Weapon_L", GRIP_L)):
        add_prism(mb, bone, (wx, wy - 0.22, wz), (wx, wy + 0.18, wz), 0.018, 0.018, sides=6, mat_idx=MAT_JOINT)
        add_bevel_box(mb, bone, (wx, wy + 0.19, wz), (0.14, 0.04, 0.05), bevel=0.008, mat_idx=MAT_JOINT)
        add_wing_blade(mb, bone, (wx, wy + 0.21, wz), (wx, wy + 1.24, wz), 0.052, 0.012, mat_idx=MAT_ACCENT)

    # Đôi cánh cơ khí 2 khớp mỗi bên (Wing_* và WingTip_*).
    for side, k in (("L", 1), ("R", -1)):
        b1, b2 = f"Wing_{side}", f"WingTip_{side}"
        p0 = (k * 0.14, -0.11, 1.40)
        p1 = (k * 0.66, -0.22, 1.56)
        p2 = (k * 1.35, -0.34, 1.72)
        add_prism(mb, b1, p0, p1, 0.036, 0.026, sides=6, mat_idx=MAT_JOINT)
        add_prism(mb, b2, p1, p2, 0.026, 0.010, sides=6, mat_idx=MAT_JOINT)
        # 3 lông cánh trong gắn Wing_*
        for fx, fz, tx, tz, w in (
            (0.26, 1.44, 0.56, 0.96, 0.088),
            (0.42, 1.49, 0.84, 1.06, 0.098),
            (0.58, 1.54, 1.12, 1.20, 0.104),
        ):
            add_wing_blade(mb, b1, (k * fx, -0.14, fz), (k * tx, -0.32, tz), w, 0.012, mat_idx=MAT_ACCENT)
        # 4 lông cánh ngoài gắn WingTip_*
        for fx, fz, tx, tz, w in (
            (0.76, 1.58, 1.34, 1.34, 0.104),
            (0.94, 1.62, 1.56, 1.50, 0.098),
            (1.12, 1.67, 1.74, 1.66, 0.088),
            (1.30, 1.71, 1.90, 1.84, 0.072),
        ):
            add_wing_blade(mb, b2, (k * fx, -0.24, fz), (k * tx, -0.38, tz), w, 0.010, mat_idx=MAT_ACCENT)

    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    bmesh.ops.triangulate(bm, faces=bm.faces[:])
    return bm


def build_sky_character(collection):
    obj, arm_obj, _ = bb.build_boss_character(collection)
    arm_obj.name = "BossArmature"
    bpy.context.view_layer.objects.active = arm_obj
    bpy.ops.object.mode_set(mode="EDIT")
    for name in ("Wing_L", "WingTip_L", "Wing_R", "WingTip_R"):
        eb = arm_obj.data.edit_bones.get(name)
        if eb:
            eb.align_roll((0.0, 1.0, 0.0))
    bpy.ops.object.mode_set(mode="OBJECT")
    while len(obj.data.materials) > 2:
        obj.data.materials.pop()
    _setup_materials(obj, SKY_COLORS, body_metal=0.50, body_rough=0.22)
    return obj, arm_obj, len(obj.data.polygons)


# ------------------------------------------------------------------ Animation Clips mới
def tactical_common_actions(arm_obj):
    """Clip chiến thuật dùng chung cho cả 3 Boss: backstep, guard, stagger, summon."""
    stand = bp.idle_pose(0.0)
    crouch = bp.crouch_idle(0.0)
    arms = bp.arms_up

    def P(base, over):
        return {**base, **bb.FIST, **over}

    # Backstep: nhún gối bật người lùi nhanh.
    prep = P(crouch, {**arms(0.6, 0.25, 0.9), "Chest": (-0.18, 0.0, 0.0)})
    hop = P(stand, {
        "loc:Hips": (0.0, 0.14, 0.0),
        "Chest": (0.16, 0.0, 0.0),
        **arms(0.85, 0.45, 0.8),
        **bp.sym(both={"UpperLeg": (0.45, 0.0, 0.0), "LowerLeg": (-0.85, 0.0, 0.0)}),
    })
    backstep_a = bp.key_poses(arm_obj, "backstep", [
        (1, P(stand, {})), (5, prep), (11, hop), (16, prep), (22, P(stand, {})),
    ])

    # Guard: đưa tay phải/vũ khí chắn ngang trước ngực.
    brace = P(crouch, {
        "loc:Hips": (0.0, -0.10, 0.0),
        "UpperArm_L": (1.25, 0.55, 0.45), "LowerArm_L": (1.35, 0.0, 0.0),
        "UpperArm_R": (0.85, -0.35, -0.30), "LowerArm_R": (1.10, 0.0, 0.0),
        "Chest": (-0.12, 0.28, 0.0), "Head": (0.14, -0.20, 0.0),
    })
    guard_a = bp.key_poses(arm_obj, "guard", [
        (1, P(stand, {})), (7, brace), (30, brace), (38, P(stand, {})),
    ])

    # Stagger: khuỵu gối, tay buông mở toang ngực.
    kneel = P(crouch, {
        "loc:Hips": (0.0, -0.26, 0.0),
        "Spine": (0.15, 0.0, 0.0), "Chest": (0.28, 0.0, 0.0), "Head": (-0.35, 0.0, 0.0),
        "UpperArm_L": (-0.25, 0.0, -0.75), "LowerArm_L": (0.40, 0.0, 0.0),
        "UpperArm_R": (-0.25, 0.0, 0.75), "LowerArm_R": (0.40, 0.0, 0.0),
    })
    stagger_a = bp.key_poses(arm_obj, "stagger", [
        (1, P(stand, {})), (8, kneel), (30, kneel), (40, P(stand, {})),
    ])

    # Summon: giơ cao tay tụ ấn rồi ấn xuống sân.
    chan = P(stand, {**arms(2.4, 0.45, 0.35), "Chest": (0.22, 0.0, 0.0), "Head": (0.25, 0.0, 0.0)})
    press = P(crouch, {**arms(1.1, 0.25, 0.15), "Chest": (-0.28, 0.0, 0.0)})
    summon_a = bp.key_poses(arm_obj, "summon", [
        (1, P(stand, {})), (12, chan), (24, chan), (30, press), (42, P(stand, {})),
    ])
    return [backstep_a, guard_a, stagger_a, summon_a]


def iron_extra_actions(arm_obj):
    stand = bp.idle_pose(0.0)
    crouch = bp.crouch_idle(0.0)
    arms = bp.arms_up

    def P(base, over):
        return {**base, **bb.FIST, **over}

    scoop = P(crouch, {**arms(1.0, 0.15, 0.4), "Chest": (-0.42, 0.0, 0.0)})
    hurl = P(stand, {**arms(2.35, 0.25, 0.1), "Chest": (0.34, 0.0, 0.0), "Head": (0.30, 0.0, 0.0)})
    throw_a = bp.key_poses(arm_obj, "throw_boulder", [
        (1, P(stand, {})), (12, scoop), (22, hurl), (33, hurl), (44, P(stand, {})),
    ])
    return [throw_a]


def frost_extra_actions(arm_obj):
    stand = bp.idle_pose(0.0)
    arms = bp.arms_up

    def P(over):
        return {**stand, **bb.FIST, **over}

    rain_up = P({**arms(2.75, 0.30, 0.2), "Chest": (0.24, 0.0, 0.0), "Head": (0.28, 0.0, 0.0)})
    rain_a = bp.key_poses(arm_obj, "frost_rain", [
        (1, P({})), (12, rain_up), (26, rain_up), (42, P({})),
    ])
    dash_pose = P({
        "loc:Hips": (0.0, -0.06, 0.0),
        "UpperArm_L": (1.45, 0.0, -0.15), "LowerArm_L": (0.10, 0.0, 0.0),
        "UpperArm_R": (-0.45, 0.0, 0.30), "LowerArm_R": (0.60, 0.0, 0.0),
        "Chest": (0.18, -0.25, 0.0),
    })
    dash_a = bp.key_poses(arm_obj, "frost_dash", [
        (1, P({})), (7, dash_pose), (20, dash_pose), (28, P({})),
    ])
    return [rain_a, dash_a]


def sky_extra_actions(arm_obj):
    stand = bp.idle_pose(0.0)
    arms = bp.arms_up

    def P(over):
        return {**stand, **bb.FIST, **over}

    def sky_idle_pose(t):
        flap = -0.18 + 0.18 * bp.sin(t)
        tip = -0.10 + 0.22 * bp.sin(t - 0.25)
        return P({
            "loc:Hips": (0.0, 0.08 * bp.sin(t), 0.0),
            "UpperArm_L": (0.55, 0.0, -0.55 - 0.06 * bp.sin(t)),
            "LowerArm_L": (0.65, 0.0, 0.0),
            "UpperArm_R": (0.55, 0.0, 0.55 + 0.06 * bp.sin(t)),
            "LowerArm_R": (0.65, 0.0, 0.0),
            "UpperLeg_L": (0.22, 0.0, 0.0), "LowerLeg_L": (-0.45, 0.0, 0.0),
            "UpperLeg_R": (0.36, 0.0, 0.0), "LowerLeg_R": (-0.70, 0.0, 0.0),
            "Wing_L": (0.0, 0.0, flap), "WingTip_L": (0.0, 0.0, tip),
            "Wing_R": (0.0, 0.0, -flap), "WingTip_R": (0.0, 0.0, -tip),
        })

    idle_a = bp.key_cycle(arm_obj, "sky_idle", 60, sky_idle_pose)

    slash_wind = P({
        "UpperArm_L": (1.20, 0.90, -0.75), "LowerArm_L": (0.35, 0.0, 0.0),
        "UpperArm_R": (1.20, -0.90, 0.75), "LowerArm_R": (0.35, 0.0, 0.0),
        "Chest": (0.22, 0.0, 0.0),
        "Wing_L": (0.0, 0.25, -0.25), "WingTip_L": (0.0, 0.15, -0.20),
        "Wing_R": (0.0, -0.25, 0.25), "WingTip_R": (0.0, -0.15, 0.20),
    })
    slash_cross = P({
        "UpperArm_L": (1.50, -0.70, 0.40), "LowerArm_L": (0.15, 0.0, 0.0),
        "UpperArm_R": (1.50, 0.70, -0.40), "LowerArm_R": (0.15, 0.0, 0.0),
        "Chest": (-0.28, 0.0, 0.0),
        "Wing_L": (0.0, -0.35, 0.15), "Wing_R": (0.0, 0.35, -0.15),
    })
    slash_a = bp.key_poses(arm_obj, "sky_slash", [
        (1, P({})), (12, slash_wind), (19, slash_wind), (24, slash_cross), (32, slash_cross), (41, P({})),
    ])

    dash_pose = P({
        "Root": (-0.42, 0.0, 0.0),
        **arms(-0.65, 0.45, 0.15),
        "Wing_L": (0.0, 0.45, -0.40), "WingTip_L": (0.0, 0.35, -0.30),
        "Wing_R": (0.0, -0.45, 0.40), "WingTip_R": (0.0, -0.35, 0.30),
    })
    dash_a = bp.key_poses(arm_obj, "sky_dash", [
        (1, P({})), (6, dash_pose), (19, dash_pose), (26, P({})),
    ])
    return [idle_a, slash_a, dash_a]


def export_roster(out_dir):
    os.makedirs(out_dir, exist_ok=True)
    results = {}

    # 1. Thiết Khôi -> assets/characters/boss.glb
    bp.BONES = _iron_bones()
    _apply_colors(IRON_COLORS)
    bp.build_geometry = build_iron_geometry
    bp.build_character = build_iron_character
    bp.build_animations = lambda arm: (
        bb.build_boss_animations(arm) + tactical_common_actions(arm) + iron_extra_actions(arm)
    )
    results["boss"] = bp.build(clean=True, export_path=os.path.join(out_dir, "boss.glb"))

    # 2. Băng Vệ -> assets/characters/boss_frost.glb
    bp.BONES = _frost_bones()
    _apply_colors(FROST_COLORS)
    bp.build_geometry = build_frost_geometry
    bp.build_character = build_frost_character
    bp.build_animations = lambda arm: (
        bb.build_boss_animations(arm)
        + bv_frost_actions(arm)
        + tactical_common_actions(arm)
        + frost_extra_actions(arm)
    )
    results["boss_frost"] = bp.build(clean=True, export_path=os.path.join(out_dir, "boss_frost.glb"))

    # 3. Thiên Khôi -> assets/characters/boss_sky.glb
    bp.BONES = _sky_bones()
    _apply_colors(SKY_COLORS)
    bp.build_geometry = build_sky_geometry
    bp.build_character = build_sky_character
    bp.build_animations = lambda arm: (
        bb.build_boss_animations(arm)
        + bv_sky_actions(arm)
        + tactical_common_actions(arm)
        + sky_extra_actions(arm)
    )
    results["boss_sky"] = bp.build(clean=True, export_path=os.path.join(out_dir, "boss_sky.glb"))

    bp.BONES = dict(BASE_BONES)
    return results


def bv_frost_actions(arm):
    import build_boss_variants as bv
    return bv.frost_actions(arm)


def bv_sky_actions(arm):
    import build_boss_variants as bv
    return bv.sky_actions(arm)


if __name__ == "__main__":
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else sys.argv[1:]
    out = args[0] if args else "assets/characters"
    print(export_roster(out))
