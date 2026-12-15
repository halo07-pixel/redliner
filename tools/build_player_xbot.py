"""Dựng model người chơi từ X Bot.fbx trên đúng khung 52 xương + 6 socket chuẩn của Redliner.

Chạy bằng Blender 5.3 (không cần giao diện):
    blender -b --python tools/build_player_xbot.py -- assets/characters/player.glb

Quy ước giữ nguyên 100% từ tools/build_player.py:
- Đơn vị mét, cao ~1.81 m, chân chạm z = 0, nhân vật quay mặt +Y Blender (-Z Godot).
- Hậu tố _L nằm ở +X (bên PHẢI giải phẫu của nhân vật), _R nằm ở -X (bên TRÁI giải phẫu).
- Do đó mixamorig:Right* -> *_L và mixamorig:Left* -> *_R.
- Vật liệu trên PlayerMesh: slot 0 = "Mannequin" (Beta_Surface), slot 1 = "Joint" (Beta_Joints).
- Không Decimate (giữ nguyên 49.112 tam giác gốc của X Bot.fbx), không Ponytail.
"""
import math
import os
import sys

import bpy
from mathutils import Matrix, Vector

TOOLS_DIR = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, TOOLS_DIR)
import build_player as bp  # noqa: E402

DEFAULT_XBOT_FBX = r"D:\nham\gugugaga\redliner-unity\Assets\_Project\Animations\Capoeira\X Bot.fbx"

# Góc gập cánh tay từ T-pose về rest pose xuôi tay (hơi xoè ~7° để tay không đụng hông).
SHOULDER_DROP_DEG = 4.0
ARM_DROP_DEG = 79.0  # tổng góc gập cánh tay = 83° => còn cách phương thẳng đứng 7°


def _iter_mesh_objects():
    return [o for o in bpy.data.objects if o.type == "MESH"]


def _import_xbot(fbx_path: str):
    if not os.path.exists(fbx_path):
        raise FileNotFoundError(f"Không tìm thấy X Bot.fbx tại: {fbx_path}")
    bpy.ops.import_scene.fbx(filepath=fbx_path)
    arms = [o for o in bpy.data.objects if o.type == "ARMATURE"]
    if not arms:
        raise RuntimeError("X Bot.fbx không có Armature.")
    arm_obj = arms[0]
    meshes = _iter_mesh_objects()
    if not meshes:
        raise RuntimeError("X Bot.fbx không có Mesh.")

    # Xoay cả hierarchy 180° quanh trục Z để nhân vật quay mặt +Y Blender (-Z Godot),
    # khớp hướng của tools/build_player.py (Right ở +X, Left ở -X).
    bpy.ops.object.select_all(action="DESELECT")
    arm_obj.select_set(True)
    for m in meshes:
        m.select_set(True)
    bpy.context.view_layer.objects.active = arm_obj
    arm_obj.rotation_euler = (
        arm_obj.rotation_euler.x,
        arm_obj.rotation_euler.y,
        arm_obj.rotation_euler.z + math.pi,
    )
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    bpy.context.view_layer.update()
    return arm_obj, meshes


def _apply_world_rotation_to_pose_bone(arm_obj, bone_name: str, delta_rot_world: Matrix) -> None:
    pb = arm_obj.pose.bones.get(bone_name)
    if pb is None:
        return
    mw = arm_obj.matrix_world
    mw_inv = mw.inverted()
    cur_world = mw @ pb.matrix
    head_world = cur_world.translation.copy()
    new_world = delta_rot_world @ cur_world.to_3x3().to_4x4()
    new_world.translation = head_world
    pb.matrix = mw_inv @ new_world
    bpy.context.view_layer.update()


def _fold_xbot_arms_to_rest(arm_obj) -> None:
    """Gập tay từ T-pose về tư thế xuôi tay tự nhiên (với khoảng hở nhẹ ngoài đùi)."""
    bpy.context.view_layer.objects.active = arm_obj
    bpy.ops.object.mode_set(mode="POSE")
    for pb in arm_obj.pose.bones:
        pb.rotation_mode = "QUATERNION"
        pb.rotation_quaternion = (1.0, 0.0, 0.0, 0.0)
        pb.location = (0.0, 0.0, 0.0)
    bpy.context.view_layer.update()

    # Right (+X, tương ứng *_L) xoay quanh +Y góc dương -> tay gập xuống (-Z) và lòng bàn tay quay vào (-X).
    # Left  (-X, tương ứng *_R) xoay quanh +Y góc âm   -> tay gập xuống (-Z) và lòng bàn tay quay vào (+X).
    for mix_side, sgn in (("Right", 1.0), ("Left", -1.0)):
        _apply_world_rotation_to_pose_bone(
            arm_obj,
            f"mixamorig:{mix_side}Shoulder",
            Matrix.Rotation(sgn * math.radians(SHOULDER_DROP_DEG), 4, "Y"),
        )
        _apply_world_rotation_to_pose_bone(
            arm_obj,
            f"mixamorig:{mix_side}Arm",
            Matrix.Rotation(sgn * math.radians(ARM_DROP_DEG), 4, "Y"),
        )
    bpy.ops.object.mode_set(mode="OBJECT")
    bpy.context.view_layer.update()


def _sample_mixamo_joints(arm_obj) -> dict:
    """Lấy tọa độ head/tail của xương Mixamo sau khi gập tay (trong không gian thế giới)."""
    mw = arm_obj.matrix_world
    joints = {}
    for pb in arm_obj.pose.bones:
        joints[pb.name] = ((mw @ pb.head).copy(), (mw @ pb.tail).copy())
    return joints


def _bake_meshes_and_merge(arm_obj, meshes):
    """Apply modifier Armature ở tư thế đã gập tay, đặt vật liệu chuẩn và gộp thành PlayerMesh."""
    surface_obj = None
    joint_obj = None
    for m in meshes:
        if "joint" in m.name.lower():
            joint_obj = m
        else:
            surface_obj = m
    if surface_obj is None or joint_obj is None:
        raise RuntimeError(f"Kỳ vọng 2 mesh Beta_Surface & Beta_Joints, nhận được: {[m.name for m in meshes]}")

    # Gán tên vật liệu chuẩn CharacterVariant mong đợi: "Mannequin" (0) và "Joint" (1).
    mat_body = bp.make_material("Mannequin", bp.COLOR_BODY, 0.55)
    mat_joint = bp.make_material("Joint", bp.COLOR_JOINT, 0.35, 0.45)

    for obj, mat in ((surface_obj, mat_body), (joint_obj, mat_joint)):
        bpy.ops.object.select_all(action="DESELECT")
        obj.select_set(True)
        bpy.context.view_layer.objects.active = obj
        # Apply Armature modifier để biến dạng lưới theo pose xuôi tay.
        for mod in list(obj.modifiers):
            if mod.type == "ARMATURE":
                bpy.ops.object.modifier_apply(modifier=mod.name)
        obj.data.materials.clear()
        obj.data.materials.append(mat)
        for poly in obj.data.polygons:
            poly.material_index = 0
            poly.use_smooth = True

    # Gộp Beta_Joints vào Beta_Surface -> surface_obj giữ slot 0 ("Mannequin"), slot 1 ("Joint").
    bpy.ops.object.select_all(action="DESELECT")
    surface_obj.select_set(True)
    joint_obj.select_set(True)
    bpy.context.view_layer.objects.active = surface_obj
    bpy.ops.object.join()

    merged = bpy.context.view_layer.objects.active
    merged.name = "PlayerMesh"
    merged.data.name = "PlayerMesh"
    merged.parent = None
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)

    # Bảo đảm slot 0 = Mannequin, slot 1 = Joint.
    if len(merged.data.materials) != 2 or merged.data.materials[0].name != "Mannequin" or merged.data.materials[1].name != "Joint":
        raise RuntimeError(f"Sai thứ tự vật liệu sau gộp: {[m.name for m in merged.data.materials]}")

    # Căn bàn chân thấp nhất về z = 0 chính xác.
    min_z = min(v.co.z for v in merged.data.vertices)
    if abs(min_z) > 1e-5:
        for v in merged.data.vertices:
            v.co.z -= min_z
        merged.data.update()

    # Xóa Armature Mixamo cũ và mọi action Mixamo nhập kèm để file glb chỉ chứa clip Redliner.
    bpy.data.objects.remove(arm_obj, do_unlink=True)
    for act in list(bpy.data.actions):
        bpy.data.actions.remove(act)
    return merged, min_z


def _remap_vertex_weights(mesh_obj, joints: dict) -> None:
    """Chuyển vertex groups 65 xương Mixamo sang đúng 52 tên xương của build_player.py."""
    vg_names = [vg.name for vg in mesh_obj.vertex_groups]
    old_idx_to_name = {vg.index: vg.name for vg in mesh_obj.vertex_groups}

    # Tạo bản đồ trọng số mới theo từng đỉnh trước khi xóa nhóm cũ.
    new_weights = []  # list[dict[str, float]]
    direct_map = {
        "mixamorig:Hips": "Hips",
        "mixamorig:Spine": "Spine",
        "mixamorig:Spine1": "Chest",
        "mixamorig:Spine2": "Chest",
        "mixamorig:Neck": "Neck",
        "mixamorig:Head": "Head",
        "mixamorig:HeadTop_End": "Head",
    }
    for mix_side, rig_side in (("Right", "L"), ("Left", "R")):
        direct_map[f"mixamorig:{mix_side}Shoulder"] = f"Clavicle_{rig_side}"
        direct_map[f"mixamorig:{mix_side}Hand"] = f"Hand_{rig_side}"
        direct_map[f"mixamorig:{mix_side}UpLeg"] = f"UpperLeg_{rig_side}"
        direct_map[f"mixamorig:{mix_side}Leg"] = f"LowerLeg_{rig_side}"
        direct_map[f"mixamorig:{mix_side}Foot"] = f"Foot_{rig_side}"
        direct_map[f"mixamorig:{mix_side}ToeBase"] = f"Toe_{rig_side}"
        direct_map[f"mixamorig:{mix_side}Toe_End"] = f"Toe_{rig_side}"
        for finger in ("Thumb", "Index", "Middle", "Ring", "Pinky"):
            direct_map[f"mixamorig:{mix_side}Hand{finger}1"] = f"{finger}1_{rig_side}"
            direct_map[f"mixamorig:{mix_side}Hand{finger}2"] = f"{finger}2_{rig_side}"
            direct_map[f"mixamorig:{mix_side}Hand{finger}3"] = f"{finger}2_{rig_side}"
            direct_map[f"mixamorig:{mix_side}Hand{finger}4"] = f"{finger}2_{rig_side}"

    # Vector trục cho tách twist cánh tay & cẳng tay.
    arm_axes = {}
    for mix_side, rig_side in (("Right", "L"), ("Left", "R")):
        ua_h, ua_t = joints[f"mixamorig:{mix_side}Arm"]
        la_h, la_t = joints[f"mixamorig:{mix_side}ForeArm"]
        arm_axes[f"mixamorig:{mix_side}Arm"] = (rig_side, ua_h, ua_t - ua_h)
        arm_axes[f"mixamorig:{mix_side}ForeArm"] = (rig_side, la_h, la_t - la_h)

    for v in mesh_obj.data.vertices:
        wmap = {}
        for g in v.groups:
            src_name = old_idx_to_name.get(g.group)
            w = g.weight
            if w <= 1e-6 or src_name is None:
                continue
            if src_name in direct_map:
                dst = direct_map[src_name]
                wmap[dst] = wmap.get(dst, 0.0) + w
            elif src_name in arm_axes:
                rig_side, origin, axis = arm_axes[src_name]
                L2 = max(axis.length_squared, 1e-8)
                t = max(0.0, min(1.0, (v.co - origin).dot(axis) / L2))
                if src_name.endswith("ForeArm"):
                    # Gần cổ tay giữ ForearmTwist (như _lower_arm_weight trong build_player.py).
                    tw = 0.85 * bp.smoothstep((t - 0.15) / 0.75)
                    wmap[f"ForearmTwist_{rig_side}"] = wmap.get(f"ForearmTwist_{rig_side}", 0.0) + w * tw
                    wmap[f"LowerArm_{rig_side}"] = wmap.get(f"LowerArm_{rig_side}", 0.0) + w * (1.0 - tw)
                else:
                    # Gần vai giữ twist trên, càng xuống khuỷu chuyển sang UpperArm.
                    tw = 0.65 * bp.smoothstep(1.0 - t / 0.75) if t < 0.75 else 0.0
                    wmap[f"UpperArmTwist_{rig_side}"] = wmap.get(f"UpperArmTwist_{rig_side}", 0.0) + w * tw
                    wmap[f"UpperArm_{rig_side}"] = wmap.get(f"UpperArm_{rig_side}", 0.0) + w * (1.0 - tw)
            else:
                raise RuntimeError(f"Vertex group không có ánh xạ: {src_name}")

        # Giới hạn tối đa 4 xương/đỉnh và chuẩn hóa về 1.0 theo chuẩn glTF.
        top4 = sorted(((k, val) for k, val in wmap.items() if val > 1e-5), key=lambda kv: -kv[1])[:4]
        total = sum(val for _, val in top4)
        if total <= 1e-6:
            top4 = [("Hips", 1.0)]
            total = 1.0
        new_weights.append({k: val / total for k, val in top4})

    mesh_obj.vertex_groups.clear()
    for name in bp.BONES:
        mesh_obj.vertex_groups.new(name=name)
    vg_lookup = {vg.name: vg for vg in mesh_obj.vertex_groups}
    for idx, wmap in enumerate(new_weights):
        for bname, val in wmap.items():
            vg_lookup[bname].add([idx], val, "REPLACE")


def _build_52_bone_spec_from_xbot(joints: dict, z_shift: float, mesh_obj) -> dict:
    """Tính tọa độ đầu/đuôi 52 xương + 6 socket khớp hình khối X Bot nhưng giữ chuẩn trục cục bộ."""
    def J(name: str):
        h, t = joints[name]
        return Vector((h.x, h.y, h.z - z_shift)), Vector((t.x, t.y, t.z - z_shift))

    hips_h, _ = J("mixamorig:Hips")
    spine_h, _ = J("mixamorig:Spine")
    chest_h, _ = J("mixamorig:Spine1")
    neck_h, _ = J("mixamorig:Neck")
    head_h, _ = J("mixamorig:Head")
    head_max_z = max(v.co.z for v in mesh_obj.data.vertices)

    # Giữ trục thẳng đứng (+Z) cho thân & đầu để bảo toàn 100% ma trận rest trục X/Y/Z của build_player.py.
    cx = 0.0
    cy = 0.0
    bones = {
        "Root": (None, (0.0, 0.0, 0.0), (0.0, 0.0, 0.1)),
        "Hips": ("Root", (cx, hips_h.y, hips_h.z), (cx, spine_h.y, spine_h.z)),
        "Spine": ("Hips", (cx, spine_h.y, spine_h.z), (cx, chest_h.y, chest_h.z)),
        "Chest": ("Spine", (cx, chest_h.y, chest_h.z), (cx, neck_h.y, neck_h.z)),
        "Neck": ("Chest", (cx, neck_h.y, neck_h.z), (cx, head_h.y, head_h.z)),
        "Head": ("Neck", (cx, head_h.y, head_h.z), (cx, head_h.y, head_max_z)),
    }

    # Đo bề lưng tại vùng ngực để đặt Socket_Back bám sát lưng X Bot.
    back_verts = [v.co.y for v in mesh_obj.data.vertices if chest_h.z + 0.05 <= v.co.z <= neck_h.z - 0.05 and abs(v.co.x) < 0.08]
    back_y = min(back_verts) if back_verts else -0.135
    hip_x_outer = max(abs(v.co.x) for v in mesh_obj.data.vertices if hips_h.z - 0.15 <= v.co.z <= hips_h.z + 0.05)

    for mix_side, rig_side, k in (("Right", "L", 1.0), ("Left", "R", -1.0)):
        cl_h, cl_t = J(f"mixamorig:{mix_side}Shoulder")
        ua_h, ua_t = J(f"mixamorig:{mix_side}Arm")
        la_h, la_t = J(f"mixamorig:{mix_side}ForeArm")
        hd_h, hd_t = J(f"mixamorig:{mix_side}Hand")
        mid_ua = (ua_h + ua_t) * 0.5
        mid_la = (la_h + la_t) * 0.5

        bones[f"Clavicle_{rig_side}"] = ("Chest", tuple(cl_h), tuple(ua_h))
        bones[f"UpperArm_{rig_side}"] = (f"Clavicle_{rig_side}", tuple(ua_h), tuple(ua_t))
        bones[f"UpperArmTwist_{rig_side}"] = (f"UpperArm_{rig_side}", tuple(ua_h), tuple(mid_ua))
        bones[f"LowerArm_{rig_side}"] = (f"UpperArm_{rig_side}", tuple(la_h), tuple(la_t))
        bones[f"ForearmTwist_{rig_side}"] = (f"LowerArm_{rig_side}", tuple(mid_la), tuple(la_t))
        bones[f"Hand_{rig_side}"] = (f"LowerArm_{rig_side}", tuple(hd_h), tuple(hd_t))

        # 5 ngón × 2 đốt (gộp đốt 2-4 Mixamo thành đốt 2 đến đầu ngón).
        for finger in ("Index", "Middle", "Ring", "Pinky", "Thumb"):
            f1_h, f1_t = J(f"mixamorig:{mix_side}Hand{finger}1")
            f2_h, _ = J(f"mixamorig:{mix_side}Hand{finger}2")
            _, f3_t = J(f"mixamorig:{mix_side}Hand{finger}3")
            bones[f"{finger}1_{rig_side}"] = (f"Hand_{rig_side}", tuple(f1_h), tuple(f1_t))
            bones[f"{finger}2_{rig_side}"] = (f"{finger}1_{rig_side}", tuple(f2_h), tuple(f3_t))

        ul_h, ul_t = J(f"mixamorig:{mix_side}UpLeg")
        ll_h, ll_t = J(f"mixamorig:{mix_side}Leg")
        ft_h, ft_t = J(f"mixamorig:{mix_side}Foot")
        to_h, to_t = J(f"mixamorig:{mix_side}ToeBase")
        bones[f"UpperLeg_{rig_side}"] = ("Hips", tuple(ul_h), tuple(ul_t))
        bones[f"LowerLeg_{rig_side}"] = (f"UpperLeg_{rig_side}", tuple(ll_h), tuple(ll_t))
        bones[f"Foot_{rig_side}"] = (f"LowerLeg_{rig_side}", tuple(ft_h), tuple(ft_t))
        bones[f"Toe_{rig_side}"] = (f"Foot_{rig_side}", tuple(to_h), tuple(to_t))

    # 6 Socket chuẩn (bám khít đầu, lưng, hông và lòng bàn tay X Bot).
    hand_r_h, hand_r_t = J("mixamorig:RightHand")  # -> Hand_L (+X)
    hand_l_h, hand_l_t = J("mixamorig:LeftHand")   # -> Hand_R (-X)
    grip_r = (hand_r_h + hand_r_t) * 0.5 + Vector((-0.022, 0.0, 0.0))
    grip_l = (hand_l_h + hand_l_t) * 0.5 + Vector((0.022, 0.0, 0.0))
    bones["Socket_Head"] = ("Head", (0.0, head_h.y, head_max_z - 0.015), (0.0, head_h.y, head_max_z + 0.085))
    bones["Socket_Back"] = ("Chest", (0.0, back_y - 0.005, 1.30), (0.0, back_y - 0.005, 1.40))
    bones["Socket_HandRight"] = ("Hand_L", (grip_r.x, grip_r.y - 0.01, grip_r.z), (grip_r.x, grip_r.y + 0.07, grip_r.z))
    bones["Socket_HandLeft"] = ("Hand_R", (grip_l.x, grip_l.y - 0.01, grip_l.z), (grip_l.x, grip_l.y + 0.07, grip_l.z))
    bones["Socket_HipRight"] = ("Hips", (hip_x_outer - 0.01, 0.0, hips_h.z - 0.05), (hip_x_outer - 0.01, 0.0, hips_h.z + 0.03))
    bones["Socket_HipLeft"] = ("Hips", (-hip_x_outer + 0.01, 0.0, hips_h.z - 0.05), (-hip_x_outer + 0.01, 0.0, hips_h.z + 0.03))
    return bones


def _build_armature_from_spec(collection, mesh_obj, bone_spec: dict):
    arm_data = bpy.data.armatures.new("PlayerArmature")
    arm_obj = bpy.data.objects.new("PlayerArmature", arm_data)
    collection.objects.link(arm_obj)
    bpy.context.view_layer.objects.active = arm_obj
    arm_obj.select_set(True)
    bpy.ops.object.mode_set(mode="EDIT")

    # Bảo toàn đúng quy ước trục cục bộ của build_player.py cho mọi xương để animation/ragdoll/flight khớp trục.
    for name, (parent, head, tail) in bone_spec.items():
        eb = arm_data.edit_bones.new(name)
        eb.head, eb.tail = Vector(head), Vector(tail)
        if name.startswith("Clavicle_"):
            eb.align_roll((0.0, 1.0, 0.0))
        elif name in ("Socket_HandRight", "Socket_HandLeft"):
            eb.align_roll((0.0, 0.0, 1.0))
        elif name in ("Root", "Hips", "Spine", "Chest", "Neck", "Head", "Socket_Head", "Socket_Back",
                      "Socket_HipRight", "Socket_HipLeft"):
            eb.align_roll((0.0, -1.0, 0.0))
        elif name.startswith(("Foot_", "Toe_")):
            eb.align_roll((0.0, 0.0, 1.0))
        else:
            # Xương tay, ngón tay, chân: chỉ xuống (-Z), trục Z cục bộ hướng ra trước (+Y), X cục bộ = +X.
            eb.align_roll((0.0, 1.0, 0.0))
        if parent:
            eb.parent = arm_data.edit_bones[parent]

    bpy.ops.object.mode_set(mode="OBJECT")
    mesh_obj.parent = arm_obj
    mod = mesh_obj.modifiers.new("Armature", "ARMATURE")
    mod.object = arm_obj
    return arm_obj


def _build_idle_hold_action(arm_obj):
    """Clip idle đứng thẳng tự nhiên trên rest pose xuôi tay của X Bot (không thở trong clip)."""
    stand = {
        "loc:Hips": (0.0, -0.004, 0.0),
        "Hips": (0.0, 0.0, 0.0),
        # X Bot rest có độ ngả lưng ~8°; bù nhẹ để chậu trung tính & lưng thẳng tự nhiên (~1.8°).
        "Spine": (-0.088, 0.0, 0.0),
        "Chest": (-0.048, 0.0, 0.0),
        "Neck": (0.10, 0.0, 0.0),
        "Head": (0.025, 0.0, 0.0),
        # Vai thả lỏng, cánh tay xuôi ngoài đùi có khoảng hở, khuỷu gập nhẹ, lòng bàn tay hướng vào đùi.
        "Clavicle_L": (0.02, 0.0, -0.04),
        "Clavicle_R": (0.02, 0.0, 0.04),
        "UpperArm_L": (0.04, 0.0, -0.03),
        "UpperArm_R": (0.04, 0.0, 0.03),
        "LowerArm_L": (0.16, 0.0, 0.0),
        "LowerArm_R": (0.16, 0.0, 0.0),
        "Hand_L": (0.0, 0.0, 0.03),
        "Hand_R": (0.0, 0.0, -0.03),
        # Chân mở rộng bằng vai (~0.305 m), gối duỗi tự nhiên (~171.5°), bàn chân chạm sàn phẳng xoè ~9.5°.
        "UpperLeg_L": (0.045, 0.130, -0.085),
        "UpperLeg_R": (0.045, -0.130, 0.085),
        "LowerLeg_L": (-0.075, 0.0, 0.0),
        "LowerLeg_R": (-0.075, 0.0, 0.0),
        "Foot_L": (0.03, 0.0, 0.0),
        "Foot_R": (0.03, 0.0, 0.0),
        "Toe_L": (0.0, 0.0, 0.0),
        "Toe_R": (0.0, 0.0, 0.0),
        "fist_L": 0.0,
        "fist_R": 0.0,
    }
    return bp.key_poses(arm_obj, "idle", [(1, stand), (31, stand)])


def build(export_path=None, fbx_path=DEFAULT_XBOT_FBX):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.render.fps = bp.FPS

    mix_arm, meshes = _import_xbot(fbx_path)
    _fold_xbot_arms_to_rest(mix_arm)
    joints = _sample_mixamo_joints(mix_arm)
    mesh_obj, z_shift = _bake_meshes_and_merge(mix_arm, meshes)
    _remap_vertex_weights(mesh_obj, joints)

    coll = bpy.data.collections.get("Mannequin")
    if coll is None:
        coll = bpy.data.collections.new("Mannequin")
        scene.collection.children.link(coll)
    if mesh_obj.name not in coll.objects:
        coll.objects.link(mesh_obj)
    if mesh_obj.name in scene.collection.objects:
        scene.collection.objects.unlink(mesh_obj)

    bone_spec = _build_52_bone_spec_from_xbot(joints, z_shift, mesh_obj)
    arm_obj = _build_armature_from_spec(coll, mesh_obj, bone_spec)

    # Dùng lại bộ sinh animation của build_player.py rồi thay thế clip idle đứng thẳng (không thở trong clip).
    actions = bp.build_animations(arm_obj)
    old_idle = next((a for a in actions if a.name == "idle"), None)
    if old_idle is not None:
        idx = actions.index(old_idle)
        bpy.data.actions.remove(old_idle)
        actions[idx] = _build_idle_hold_action(arm_obj)
    else:
        actions.insert(0, _build_idle_hold_action(arm_obj))
    arm_obj.animation_data.action = actions[0]
    scene.frame_start, scene.frame_end = 1, 91

    bpy.context.view_layer.objects.active = mesh_obj
    tri_count = sum(max(0, len(p.vertices) - 2) for p in mesh_obj.data.polygons)

    if export_path:
        bpy.ops.object.select_all(action="DESELECT")
        mesh_obj.select_set(True)
        arm_obj.select_set(True)
        bpy.context.view_layer.objects.active = arm_obj
        bpy.ops.export_scene.gltf(
            filepath=export_path, export_format="GLB", use_selection=True,
            export_yup=True, export_apply=False, export_animations=True,
            export_animation_mode="ACTIONS", export_skins=True,
            export_materials="EXPORT", export_cameras=False, export_lights=False,
            export_optimize_animation_size=True,
        )
    return {
        "triangles": tri_count,
        "bones": len(arm_obj.data.bones),
        "materials": [m.name for m in mesh_obj.data.materials],
        "actions": [a.name for a in actions],
    }


if __name__ == "__main__":
    argv = sys.argv
    args = argv[argv.index("--") + 1:] if "--" in argv else argv[1:]
    out = args[0] if args else None
    fbx = args[1] if len(args) > 1 else DEFAULT_XBOT_FBX
    print(build(export_path=out, fbx_path=fbx))
