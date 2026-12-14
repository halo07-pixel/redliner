"""Sinh 2 model Boss biến thể (Băng Vệ & Thiên Khôi) kế thừa tools/build_boss.py bằng Blender 5.3.

Chạy:
    "C:\\Program Files\\Blender Foundation\\Blender 5.3\\blender.exe" -b --python tools/build_boss_variants.py -- assets/characters/

Giữ nguyên 54 xương gốc + các clip chuẩn (tương thích boss_pad.tscn và animation di chuyển/cận chiến cũ),
đồng thời thêm tạo hình, vật liệu PBR riêng, xương cánh Wing_L/Wing_R (Thiên Khôi) và các clip mới:
- boss_frost.glb: cast_frost
- boss_sky.glb: sky_hover, sky_dive (cùng Wing_L, Wing_R con của Chest)
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import build_boss as bb  # noqa: E402
import build_player as bp  # noqa: E402
import bpy  # noqa: E402
from mathutils import Vector  # noqa: E402

BASE_BONES = dict(bp.BONES)
EXTRA_MATERIAL = 3

FROST_COLORS = {
    "body": (0.12, 0.24, 0.38, 1.0),
    "joint": (0.34, 0.78, 0.96, 1.0),
    "eye": (0.45, 0.96, 1.0, 1.0),
    "accent_base": (0.58, 0.92, 1.0, 1.0),
    "accent_emit": (0.28, 0.80, 1.0, 1.0),
    "accent_strength": 1.8,
}

SKY_COLORS = {
    "body": (0.78, 0.81, 0.86, 1.0),
    "joint": (0.86, 0.66, 0.22, 1.0),
    "eye": (1.0, 0.78, 0.18, 1.0),
    "accent_base": (1.0, 0.74, 0.22, 1.0),
    "accent_emit": (1.0, 0.68, 0.16, 1.0),
    "accent_strength": 2.4,
}


def _ortho_basis(direction):
    z_dir = Vector(direction).normalized()
    ref = Vector((0.0, 0.0, 1.0)) if abs(z_dir.z) < 0.9 else Vector((1.0, 0.0, 0.0))
    x_dir = ref.cross(z_dir).normalized()
    y_dir = z_dir.cross(x_dir).normalized()
    return x_dir, y_dir, z_dir


def add_prism(mb, bone, p0, p1, r0, r1=0.004, sides=6, mat_idx=EXTRA_MATERIAL):
    """Tạo khối lăng trụ vát nhọn (tinh thể / gai / thanh giáp) gắn cứng vào `bone`."""
    v0, v1 = Vector(p0), Vector(p1)
    x_dir, y_dir, _ = _ortho_basis(v1 - v0)
    rings_spec = [(v0, r0, r0), (v0.lerp(v1, 0.25), r0 * 1.08, r0 * 1.08), (v1, r1, r1)]
    _loft_rings_3d(mb, bone, rings_spec, x_dir, y_dir, sides, mat_idx, smooth=False)


def add_wing_blade(mb, bone, p0, p1, width, thickness, mat_idx=EXTRA_MATERIAL):
    """Tạo lá cánh dẹt đối xứng gắn vào `bone`."""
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


def _make_emissive_material(name, base_color, emit_color, strength, roughness=0.18, metallic=0.25):
    mat = bp.make_material(name, base_color, roughness, metallic)
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Emission Color"].default_value = emit_color
    bsdf.inputs["Emission Strength"].default_value = strength
    return mat


def _apply_variant_colors(colors):
    bp.COLOR_BODY = colors["body"]
    bp.COLOR_JOINT = colors["joint"]
    bb.COLOR_BODY = colors["body"]
    bb.COLOR_JOINT = colors["joint"]
    bb.COLOR_EYE = colors["eye"]


# ------------------------------------------------------------------ Băng Vệ
def build_frost_geometry():
    bm = bb.build_boss_geometry()
    mb = bp.MeshBuilder()
    mb.bm = bm
    mb.dvert = bm.verts.layers.deform.verify()

    # Vương miện tinh thể 5 đỉnh trên Head
    crown_angles = (-0.62, -0.30, 0.0, 0.30, 0.62)
    for idx, ang in enumerate(crown_angles):
        height = 0.27 if idx == 2 else (0.21 if idx in (1, 3) else 0.16)
        rad = 0.024 if idx == 2 else 0.018
        bx = math.sin(ang) * 0.085
        by = 0.055 + math.cos(ang) * 0.025
        base = (bx, by, 1.77)
        tip = (bx * 1.45, by - 0.02, 1.77 + height)
        add_prism(mb, "Head", base, tip, rad, 0.003, sides=6, mat_idx=EXTRA_MATERIAL)

    # Gai băng nhọn trên vai/ngực (Chest)
    for k in (1, -1):
        add_prism(mb, "Chest", (k * 0.22, -0.02, 1.46), (k * 0.40, -0.08, 1.74), 0.045, 0.004, sides=6)
        add_prism(mb, "Chest", (k * 0.17, -0.04, 1.48), (k * 0.28, -0.10, 1.66), 0.032, 0.004, sides=6)
        add_prism(mb, "Chest", (k * 0.10, 0.09, 1.36), (k * 0.16, 0.21, 1.45), 0.026, 0.003, sides=5)
        # Gai băng dọc cẳng tay LowerArm_*
        cx = k * bp.AX
        add_prism(mb, f"LowerArm_{'L' if k > 0 else 'R'}",
                  (cx + k * 0.06, -0.02, 1.12), (cx + k * 0.15, -0.14, 0.90), 0.030, 0.003, sides=5)
        add_prism(mb, f"LowerArm_{'L' if k > 0 else 'R'}",
                  (cx + k * 0.06, -0.02, 1.02), (cx + k * 0.13, -0.15, 0.82), 0.024, 0.003, sides=5)

    bp.bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    bp.bmesh.ops.triangulate(bm, faces=bm.faces[:])
    return bm


def build_frost_character(collection):
    obj, arm_obj, _ = bb.build_boss_character(collection)
    mat = _make_emissive_material(
        "FrostCrystal",
        FROST_COLORS["accent_base"],
        FROST_COLORS["accent_emit"],
        FROST_COLORS["accent_strength"],
        roughness=0.14,
        metallic=0.2,
    )
    obj.data.materials.append(mat)
    return obj, arm_obj, len(obj.data.polygons)


def frost_actions(arm_obj):
    stand = bp.idle_pose(0.0)
    arms = bp.arms_up

    def P(over):
        return {**stand, **bb.FIST, **over}

    gather = P({**arms(1.05, -0.12, 1.30), "Chest": (0.14, 0.0, 0.0), "Spine": (0.05, 0.0, 0.0)})
    pull = P({**arms(0.85, 0.55, 1.15), "Chest": (0.24, 0.0, 0.0), "Head": (0.10, 0.0, 0.0)})
    cast = P({**arms(1.62, 0.06, 0.06), "Chest": (-0.24, 0.0, 0.0), "Spine": (-0.10, 0.0, 0.0),
              "Head": (0.12, 0.0, 0.0), "loc:Hips": (0.0, -0.05, 0.0)})
    return [bp.key_poses(arm_obj, "cast_frost", [
        (1, stand), (9, gather), (16, pull), (20, cast), (37, cast), (55, stand),
    ])]


def build_frost_animations(arm_obj):
    actions = bb.build_boss_animations(arm_obj)
    actions += frost_actions(arm_obj)
    arm_obj.animation_data.action = actions[0]
    return actions


# ------------------------------------------------------------------ Thiên Khôi
def _sky_bones():
    bones = dict(BASE_BONES)
    bones["Wing_L"] = ("Chest", (0.14, -0.11, 1.40), (0.95, -0.26, 1.62))
    bones["Wing_R"] = ("Chest", (-0.14, -0.11, 1.40), (-0.95, -0.26, 1.62))
    return bones


def build_sky_geometry():
    bm = bb.build_boss_geometry()
    mb = bp.MeshBuilder()
    mb.bm = bm
    mb.dvert = bm.verts.layers.deform.verify()

    # Mào mũ giáp vàng trên Head + vòng hào quang nhỏ sau gáy
    add_prism(mb, "Head", (0.0, 0.06, 1.78), (0.0, -0.10, 2.08), 0.032, 0.004, sides=4, mat_idx=1)
    add_prism(mb, "Head", (0.0, -0.02, 1.84), (0.0, -0.18, 2.02), 0.024, 0.004, sides=4, mat_idx=EXTRA_MATERIAL)
    for k in (1, -1):
        add_prism(mb, "Head", (k * 0.09, 0.0, 1.74), (k * 0.16, -0.11, 1.89), 0.018, 0.003, sides=4, mat_idx=1)

    # Đôi cánh cơ khí (khung vàng mat 1) + 5 phiến năng lượng phát sáng (mat 3) gắn vào Wing_L / Wing_R
    for side, k in (("L", 1), ("R", -1)):
        bone = f"Wing_{side}"
        root_pt = (k * 0.14, -0.11, 1.40)
        mid_pt = (k * 0.56, -0.20, 1.56)
        tip_pt = (k * 0.96, -0.27, 1.64)
        add_prism(mb, bone, root_pt, mid_pt, 0.036, 0.026, sides=6, mat_idx=1)
        add_prism(mb, bone, mid_pt, tip_pt, 0.026, 0.010, sides=6, mat_idx=1)
        feathers = [
            ((k * 0.24, -0.13, 1.44), (k * 0.52, -0.28, 1.05), 0.085, 0.012),
            ((k * 0.40, -0.16, 1.50), (k * 0.78, -0.32, 1.15), 0.095, 0.012),
            ((k * 0.56, -0.20, 1.56), (k * 1.06, -0.35, 1.32), 0.105, 0.013),
            ((k * 0.74, -0.23, 1.60), (k * 1.28, -0.36, 1.52), 0.100, 0.012),
            ((k * 0.90, -0.26, 1.63), (k * 1.44, -0.34, 1.74), 0.082, 0.010),
        ]
        for p0, p1, w, th in feathers:
            add_wing_blade(mb, bone, p0, p1, w, th, mat_idx=EXTRA_MATERIAL)

    bp.bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    bp.bmesh.ops.triangulate(bm, faces=bm.faces[:])
    return bm


def build_sky_character(collection):
    obj, arm_obj, _ = bb.build_boss_character(collection)
    bpy.context.view_layer.objects.active = arm_obj
    bpy.ops.object.mode_set(mode="EDIT")
    for name in ("Wing_L", "Wing_R"):
        eb = arm_obj.data.edit_bones.get(name)
        if eb:
            eb.align_roll((0.0, 1.0, 0.0))
    bpy.ops.object.mode_set(mode="OBJECT")

    mat = _make_emissive_material(
        "SkyEnergy",
        SKY_COLORS["accent_base"],
        SKY_COLORS["accent_emit"],
        SKY_COLORS["accent_strength"],
        roughness=0.18,
        metallic=0.5,
    )
    obj.data.materials.append(mat)
    return obj, arm_obj, len(obj.data.polygons)


def sky_actions(arm_obj):
    stand = bp.idle_pose(0.0)
    crouch = bp.crouch_idle(0.0)
    arms = bp.arms_up

    def P(base, over):
        return {**base, **bb.FIST, **over}

    def hover_pose(t):
        flap = -0.22 + 0.16 * bp.sin(t)
        return P(stand, {
            "loc:Hips": (0.0, 0.06 * bp.sin(t), 0.0),
            **arms(0.75, 0.80 + 0.08 * bp.sin(t), 0.25),
            "Chest": (-0.08, 0.0, 0.0),
            "UpperLeg_L": (0.28, 0.0, 0.0), "LowerLeg_L": (-0.65, 0.0, 0.0),
            "UpperLeg_R": (0.42, 0.0, 0.0), "LowerLeg_R": (-0.85, 0.0, 0.0),
            "Wing_L": (0.0, 0.0, flap),
            "Wing_R": (0.0, 0.0, -flap),
        })

    hover_a = bp.key_cycle(arm_obj, "sky_hover", 60, hover_pose)

    squat = P(crouch, {
        **arms(-0.8, 0.3, 0.35), "Chest": (-0.32, 0.0, 0.0),
        "Wing_L": (0.0, 0.25, 0.15), "Wing_R": (0.0, -0.25, -0.15),
    })
    dive_air = P(stand, {
        **arms(2.8, 0.4, 0.2), "Chest": (0.25, 0.0, 0.0),
        **bp.sym(both={"UpperLeg": (0.65, 0.0, 0.0), "LowerLeg": (-1.1, 0.0, 0.0)}),
        "Wing_L": (0.0, 0.45, -0.35), "Wing_R": (0.0, -0.45, 0.35),
    })
    dive_land = P(crouch, {
        **arms(0.5, 0.2, 0.1), "Chest": (-0.6, 0.0, 0.0), "Spine": (-0.4, 0.0, 0.0),
        "Wing_L": (0.0, -0.20, -0.45), "Wing_R": (0.0, 0.20, 0.45),
    })
    dive_a = bp.key_poses(arm_obj, "sky_dive", [
        (1, P(stand, {})),
        (11, squat),
        (17, dive_air),
        (56, dive_air),
        (60, dive_land),
        (73, dive_land),
        (90, P(stand, {})),
    ])
    return [hover_a, dive_a]


def build_sky_animations(arm_obj):
    actions = bb.build_boss_animations(arm_obj)
    actions += sky_actions(arm_obj)
    arm_obj.animation_data.action = actions[0]
    return actions


# ------------------------------------------------------------------ Runner
def export_variants(out_dir):
    os.makedirs(out_dir, exist_ok=True)
    results = {}

    # 1. Boss 2: Frost Warden (54 xương gốc)
    bp.BONES = dict(BASE_BONES)
    _apply_variant_colors(FROST_COLORS)
    bp.build_geometry = build_frost_geometry
    bp.build_character = build_frost_character
    bp.build_animations = build_frost_animations
    frost_path = os.path.join(out_dir, "boss_frost.glb")
    results["boss_frost"] = bp.build(clean=True, export_path=frost_path)

    # 2. Boss 3: Sky Sovereign (54 xương gốc + Wing_L, Wing_R)
    bp.BONES = _sky_bones()
    _apply_variant_colors(SKY_COLORS)
    bp.build_geometry = build_sky_geometry
    bp.build_character = build_sky_character
    bp.build_animations = build_sky_animations
    sky_path = os.path.join(out_dir, "boss_sky.glb")
    results["boss_sky"] = bp.build(clean=True, export_path=sky_path)

    bp.BONES = dict(BASE_BONES)
    return results


if __name__ == "__main__":
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else sys.argv[1:]
    out = args[0] if args else "assets/characters"
    print(export_variants(out))
