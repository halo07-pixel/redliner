"""Dựng model boss từ cùng bộ xương và animation của mannequin (build_player.py).

Chạy:
    python tools/build_boss.py assets/characters/boss.glb
Boss dùng lại 54 xương và các clip có sẵn nên đi/đứng/ngã bằng đúng bộ clip của người chơi.
Khác mannequin: màu tối + đỏ sẫm, hai sừng, ngực dày, nắm đấm to, mắt phát sáng.
Kích thước to hơn (x1.6) đặt bằng scale của node Model trong boss.tscn, không đổi trong glb.
Giáp vai KHÔNG nằm trong glb: là scene riêng (scenes/enemy/boss_pad.tscn) gắn lên xương
UpperArm bằng BoneAttachment3D để tách ra rơi được ở giai đoạn 2.
"""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import build_player as bp  # noqa: E402  (import bpy trước bmesh nằm trong file này)
import bpy  # noqa: E402

COLOR_BODY = (0.17, 0.16, 0.18, 1.0)
COLOR_JOINT = (0.42, 0.07, 0.05, 1.0)
COLOR_EYE = (1.0, 0.25, 0.1, 1.0)
EYE_MATERIAL = 2

_original_geometry = bp.build_geometry
_original_character = bp.build_character


def build_boss_geometry():
    bm = _original_geometry()
    mb = bp.MeshBuilder()
    mb.bm = bm
    mb.dvert = bm.verts.layers.deform.verify()

    # Ngực dày và bụng to hơn, gắn vào xương Chest/Hips (cùng xương nên không lệch khi cử động).
    mb.sphere("Chest", (0, 0.0, 1.33), 1.0, scale=(0.215, 0.135, 0.15), segments=20, rings=12, joint=False)

    # Hai sừng cong ra ngoài, gắn xương Head.
    for k in (1, -1):
        rings = [(1.76, 0.045, 0.045, 0.0, 0.0), (1.84, 0.036, 0.036, 0.03, 0.0),
                 (1.93, 0.022, 0.022, 0.08, 0.0), (2.02, 0.004, 0.004, 0.14, 0.0)]
        rings = [(p, a, b, k * c1, c2) for p, a, b, c1, c2 in rings]
        mb.loft("Head", rings, 10, cx=k * 0.06, refine_level=1)

    # Nắm đấm to: bao quanh bàn tay.
    for side in ("L", "R"):
        k = 1 if side == "L" else -1
        mb.sphere(f"Hand_{side}", (k * bp.AX, 0.0, 0.86), 1.0, scale=(0.055, 0.07, 0.07),
                  segments=14, rings=10, joint=True)

    # Mắt phát sáng: hai mặt cầu nhỏ phía trước đầu, vật liệu riêng (index 2).
    before = set(bm.faces)
    for k in (1, -1):
        mb.sphere("Head", (k * 0.042, 0.108, 1.72), 0.02, segments=8, rings=6, joint=False)
    for f in bm.faces:
        if f not in before:
            f.material_index = EYE_MATERIAL

    bp.bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    bp.bmesh.ops.triangulate(bm, faces=bm.faces[:])
    return bm


def build_boss_character(collection):
    obj, arm_obj, tri_count = _original_character(collection)
    obj.name = "BossMesh"
    arm_obj.name = "BossArmature"
    mat = bp.make_material("BossEye", COLOR_EYE, 0.3)
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Emission Color"].default_value = COLOR_EYE
    bsdf.inputs["Emission Strength"].default_value = 4.0
    obj.data.materials.append(mat)
    return obj, arm_obj, tri_count


bp.COLOR_BODY = COLOR_BODY
bp.COLOR_JOINT = COLOR_JOINT
bp.build_geometry = build_boss_geometry
bp.build_character = build_boss_character

if __name__ == "__main__":
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else sys.argv[1:]
    print(bp.build(clean=True, export_path=args[0] if args else None))
