"""Dựng model boss từ cùng bộ xương và animation của mannequin (build_player.py).

Chạy:
    python tools/build_boss.py assets/characters/boss.glb
Boss dùng lại 54 xương và các clip có sẵn nên đi/đứng/ngã bằng đúng bộ clip của người chơi.
Khác mannequin: màu tối + đỏ sẫm, hai sừng, ngực dày, nắm đấm to, mắt phát sáng.
Kích thước to hơn (x1.6) đặt bằng scale của node Model trong boss.tscn, không đổi trong glb.
Thêm các clip đòn đánh riêng cho boss (xem boss_actions). Giáp vai KHÔNG nằm trong glb: là scene riêng (scenes/enemy/boss_pad.tscn) gắn lên xương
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

bp.use_legacy_rig()  # Boss giữ nguyên bộ xương 54 gốc (tương thích boss_pad.tscn và boss_profile_test.gd)
bp.OUTFIT = False  # boss không mặc trang phục pháp sư của người chơi
bp.ANATOMY = False  # boss có hình học riêng, không điêu khắc cơ của người chơi
bp.JOINT_DARK = True  # boss giữ khớp màu đỏ sẫm
_original_geometry = bp.build_geometry
_original_character = bp.build_character
_original_animations = bp.build_animations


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

    # --- Thiết kế lại: bóng dáng nặng nề, vai rộng, giáp đỏ sẫm (tất cả gắn vào xương có sẵn).
    # Cầu vai/cổ áo rộng: vai trông to hơn nhiều so với hông, bóng dáng hình tam giác ngược.
    mb.sphere("Chest", (0, -0.01, 1.46), 1.0, scale=(0.30, 0.12, 0.085), segments=20, rings=10, joint=False)
    # Giáp ngực đỏ sẫm nhô ra phía trước, và tấm lưng.
    mb.sphere("Chest", (0, 0.075, 1.34), 1.0, scale=(0.17, 0.065, 0.15), segments=18, rings=10, joint=True)
    mb.sphere("Chest", (0, -0.085, 1.36), 1.0, scale=(0.19, 0.06, 0.15), segments=18, rings=10, joint=False)
    # Bụng thắt lại, đai hông và tấm khố trước.
    mb.sphere("Hips", (0, 0.0, 0.99), 1.0, scale=(0.20, 0.13, 0.055), segments=18, rings=8, joint=True)
    mb.sphere("Hips", (0, 0.095, 0.88), 1.0, scale=(0.085, 0.03, 0.15), segments=12, rings=8, joint=True)
    # Gai sống lưng: bốn gai nhọn chạy dọc lưng.
    for z, h in ((1.38, 0.10), (1.28, 0.09), (1.18, 0.075), (1.08, 0.06)):
        bone = "Chest" if z > 1.2 else "Spine"
        mb.loft(bone, [(z - 0.03, 0.026, 0.026, 0.0, -0.12), (z, 0.016, 0.016, 0.0, -0.12 - h * 0.4),
                       (z + 0.04, 0.003, 0.003, 0.0, -0.12 - h)], 8, axis="Z", refine_level=0)
    # Găng tay giáp ở cẳng tay và ống chân.
    for side in ("L", "R"):
        k = 1 if side == "L" else -1
        mb.loft(f"LowerArm_{side}", [(1.14, 0.060, 0.060, 0.0, 0.0), (1.04, 0.088, 0.088, 0.0, 0.0),
                                      (0.94, 0.098, 0.098, 0.0, 0.0), (0.88, 0.075, 0.075, 0.0, 0.0)],
                14, cx=k * bp.AX, refine_level=1)
        mb.loft(f"LowerLeg_{side}", [(0.46, 0.065, 0.065, 0.0, 0.0), (0.34, 0.088, 0.088, 0.0, 0.012),
                                      (0.20, 0.080, 0.080, 0.0, 0.012), (0.12, 0.060, 0.060, 0.0, 0.0)],
                14, cx=k * bp.LX, refine_level=1)
    # Gờ lông mày giận dữ trên mắt.
    for k in (1, -1):
        mb.sphere("Head", (k * 0.05, 0.095, 1.765), 1.0, scale=(0.045, 0.02, 0.014),
                  segments=10, rings=6, joint=True)

    # Mắt phát sáng: hai mặt cầu nhỏ phía trước đầu, vật liệu riêng (index 2).
    before = set(bm.faces)
    for k in (1, -1):
        mb.sphere("Head", (k * 0.045, 0.106, 1.73), 0.03, segments=8, rings=6, joint=False)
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


FIST = {"fist_L": 1.0, "fist_R": 1.0}


def boss_actions(arm_obj):
    """Clip đòn đánh. Thời gian khớp BossAttack trong data/boss/*.tres (frame = 1 + 30 * giây).
    Quy ước: UpperArm x dương = vung ra trước (1.57 ngang, ~2.9 giơ cao qua đầu); xương _L là
    tay phải giải phẫu; Chest y = xoay thân quanh trục dọc; Root x âm = đổ người về phía trước."""
    stand = bp.idle_pose(0.0)
    crouch = bp.crouch_idle(0.0)
    arms = bp.arms_up

    def P(base, over):
        return {**base, **FIST, **over}

    # --- Đập hai tay: giơ cao, ngả người ra sau, rồi đập mạnh xuống.
    raise_half = P(stand, {**arms(1.5, 0.35, 0.5), "Chest": (0.12, 0, 0)})
    raised = P(stand, {**arms(2.9, 0.3, 0.35), "Chest": (0.35, 0, 0), "Spine": (0.15, 0, 0),
                       "Head": (0.2, 0, 0)})
    slam = P(crouch, {**arms(0.7, 0.15, 0.1), "Chest": (-0.5, 0, 0), "Spine": (-0.45, 0, 0),
                      "Head": (0.3, 0, 0)})
    slam_a = bp.key_poses(arm_obj, "slam", [
        (1, stand), (9, raise_half), (27, raised), (31, slam), (44, slam), (62, stand)])

    # --- Quét ngang: dang hai tay, vặn thân ra sau rồi quét ngang qua trước mặt.
    wide = {**arms(0.0, 1.45, 0.1)}
    sweep_wind = P(stand, {**wide, "Chest": (0.0, 1.0, 0.0), "Spine": (0.0, 0.25, 0.0),
                           "Hips": (0.0, 0.15, 0.0), "loc:Hips": (0, -0.08, 0)})
    sweep_pull = P(stand, {**wide, "Chest": (0.0, 1.15, 0.0), "Spine": (0.0, 0.3, 0.0),
                           "Hips": (0.0, 0.2, 0.0), "loc:Hips": (0, -0.1, 0)})
    sweep_end = P(stand, {**wide, "Chest": (0.0, -1.0, 0.0), "Spine": (0.0, -0.25, 0.0),
                          "Hips": (0.0, -0.15, 0.0), "loc:Hips": (0, -0.08, 0)})
    sweep_a = bp.key_poses(arm_obj, "sweep", [
        (1, stand), (12, sweep_wind), (22, sweep_pull), (27, sweep_end), (50, sweep_end), (68, stand)])

    # --- Lao tới: cúi thấp kéo tay ra sau, rồi lao thẳng người về phía trước.
    crouch_low = P(crouch, {**arms(-0.8, 0.25, 0.4), "Chest": (-0.5, 0, 0)})
    dash = P(stand, {
        "Root": (-0.55, 0, 0), **arms(1.45, 0.15, 0.05),
        **bp.sym(left={"UpperLeg": (0.8, 0, 0), "LowerLeg": (-0.3, 0, 0)},
                 right={"UpperLeg": (-0.45, 0, 0), "LowerLeg": (-0.4, 0, 0)}),
        "Head": (0.5, 0, 0),
    })
    lunge_a = bp.key_poses(arm_obj, "lunge", [
        (1, stand), (10, crouch_low), (24, crouch_low), (27, dash), (42, dash), (52, crouch), (72, stand)])

    # --- Combo ba đòn: hai cú đấm nhanh rồi một đòn đập nặng đến chậm.
    guard = P(stand, {**arms(0.95, 0.35, 1.9), "Chest": (-0.12, 0, 0), "loc:Hips": (0, -0.05, 0)})
    cock_r = P(guard, {"UpperArm_L": (0.2, 0, -0.35), "LowerArm_L": (1.9, 0, 0), "Chest": (-0.1, 0.4, 0)})
    punch_r = P(guard, {"UpperArm_L": (1.5, 0, -0.12), "LowerArm_L": (0.05, 0, 0), "Chest": (-0.2, -0.45, 0)})
    cock_l = P(guard, {"UpperArm_R": (0.2, 0, 0.35), "LowerArm_R": (1.9, 0, 0), "Chest": (-0.1, -0.4, 0)})
    punch_l = P(guard, {"UpperArm_R": (1.5, 0, 0.12), "LowerArm_R": (0.05, 0, 0), "Chest": (-0.2, 0.45, 0)})
    combo_a = bp.key_poses(arm_obj, "combo", [
        (1, stand), (6, guard), (11, cock_r), (14, punch_r), (19, guard), (24, cock_l), (27, punch_l),
        (33, guard), (40, raised), (53, raised), (55, slam), (74, slam), (92, stand)])

    # --- Nhảy đập: ngồi thấp, bật lên giơ cao hai tay, đáp xuống đập đất (đáp ~ frame 43).
    squat = P(crouch, {**arms(-0.9, 0.3, 0.3), "Chest": (-0.35, 0, 0)})
    air = P(stand, {**arms(2.9, 0.3, 0.3), "Chest": (0.3, 0, 0),
                    **bp.sym(both={"UpperLeg": (0.6, 0, 0), "LowerLeg": (-1.0, 0, 0)})})
    land = P(crouch, {**arms(0.5, 0.15, 0.1), "Chest": (-0.6, 0, 0), "Spine": (-0.4, 0, 0)})
    jump_a = bp.key_poses(arm_obj, "jump_slam", [
        (1, stand), (10, squat), (16, air), (40, air), (43, land), (62, land), (84, stand)])

    # --- Gầm: dang tay, ngửa đầu, rung nhẹ (chuyển giai đoạn).
    roar = P(stand, {**arms(0.5, 1.15, 0.5), "Chest": (0.5, 0, 0), "Spine": (0.2, 0, 0), "Head": (0.6, 0, 0)})
    roar_shake = P(roar, {"Chest": (0.58, 0, 0), "Head": (0.7, 0, 0), **arms(0.65, 1.2, 0.4)})
    roar_a = bp.key_poses(arm_obj, "roar", [
        (1, stand), (14, roar), (20, roar_shake), (26, roar), (32, roar_shake), (38, roar),
        (44, roar_shake), (50, roar), (62, stand)])
    return [slam_a, sweep_a, lunge_a, combo_a, jump_a, roar_a]


def build_boss_animations(arm_obj):
    actions = _original_animations(arm_obj)
    actions += boss_actions(arm_obj)
    arm_obj.animation_data.action = actions[0]
    return actions


bp.COLOR_BODY = COLOR_BODY
bp.COLOR_JOINT = COLOR_JOINT
bp.build_geometry = build_boss_geometry
bp.build_character = build_boss_character
bp.build_animations = build_boss_animations

if __name__ == "__main__":
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else sys.argv[1:]
    print(bp.build(clean=True, export_path=args[0] if args else None))
