"""Xuất các model nhân vật và boss từ kịch bản Blender của Redliner sang .fbx chuẩn Unity 6 Humanoid.

Chạy bằng Blender 5.3 (không làm thay đổi các file .glb hiện tại của repo Godot):
    blender -b --python tools/export_unity_assets.py -- D:/nham/gugugaga/redliner-unity/Assets/_Project/Art/Characters

Lưu ý quy ước trục & trái/phải:
- Trong build_player.py, mặt hướng +Y, +Z lên, +X là bên PHẢI giải phẫu nhưng xương lại đặt hậu tố _L.
- Khi xuất FBX với axis_forward='Z', axis_up='Y' cho Unity (+Z tiến, +Y lên, +X phải):
  script này hoán đổi hậu tố _L <-> _R cho xương, vertex group và action fcurve để
  UpperArm_L thực sự nằm bên trái (-X) và UpperArm_R + Socket_HandRight nằm bên phải (+X),
  khớp tự động 100% với Unity Humanoid Avatar.
"""
import os
import re
import sys

import bpy

TOOLS_DIR = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, TOOLS_DIR)

import build_player as bp  # noqa: E402


_LR_PATTERN = re.compile(r'(["\']?)([A-Za-z0-9_]+)_(L|R)(["\']?)')


def _swap_lr_name(name: str) -> str:
    if name.endswith("_L"):
        return name[:-2] + "_R"
    if name.endswith("_R"):
        return name[:-2] + "_L"
    return name


def _iter_action_fcurves(action):
    # Blender 5.x dùng layered actions (layers -> strips -> channelbags -> fcurves);
    # giữ fallback action.fcurves nếu có ở bản cũ.
    if hasattr(action, "fcurves") and action.fcurves:
        for fc in action.fcurves:
            yield fc
    if hasattr(action, "layers"):
        for layer in action.layers:
            for strip in layer.strips:
                for bag in getattr(strip, "channelbags", []):
                    for fc in bag.fcurves:
                        yield fc


def _swap_lr_rig_and_actions(arm_obj, mesh_obj) -> None:
    # 1. Đổi tên bone tạm hai bước để tránh đụng tên.
    for bone in list(arm_obj.data.bones):
        if bone.name.endswith("_L"):
            bone.name = bone.name[:-2] + "__SWAP_R"
        elif bone.name.endswith("_R"):
            bone.name = bone.name[:-2] + "__SWAP_L"
    for bone in list(arm_obj.data.bones):
        if bone.name.endswith("__SWAP_R"):
            bone.name = bone.name[:-8] + "_R"
        elif bone.name.endswith("__SWAP_L"):
            bone.name = bone.name[:-8] + "_L"

    # 2. Đổi tên vertex groups của mesh.
    for vg in list(mesh_obj.vertex_groups):
        if vg.name.endswith("_L"):
            vg.name = vg.name[:-2] + "__SWAP_R"
        elif vg.name.endswith("_R"):
            vg.name = vg.name[:-2] + "__SWAP_L"
    for vg in list(mesh_obj.vertex_groups):
        if vg.name.endswith("__SWAP_R"):
            vg.name = vg.name[:-8] + "_R"
        elif vg.name.endswith("__SWAP_L"):
            vg.name = vg.name[:-8] + "_L"

    # 3. Đổi tên đường dẫn pose.bones["..."] trong mọi Action.
    def _repl(m):
        prefix, base, side, suffix = m.group(1), m.group(2), m.group(3), m.group(4)
        new_side = "R" if side == "L" else "L"
        return f"{prefix}{base}_{new_side}{suffix}"

    for action in bpy.data.actions:
        for fc in _iter_action_fcurves(action):
            if "pose.bones[" in fc.data_path:
                fc.data_path = _LR_PATTERN.sub(_repl, fc.data_path)


def _export_active_fbx(filepath: str, mesh_obj, arm_obj) -> None:
    _swap_lr_rig_and_actions(arm_obj, mesh_obj)
    bpy.ops.object.select_all(action="DESELECT")
    mesh_obj.select_set(True)
    arm_obj.select_set(True)
    bpy.context.view_layer.objects.active = arm_obj
    bpy.ops.export_scene.fbx(
        filepath=filepath,
        use_selection=True,
        object_types={"ARMATURE", "MESH"},
        apply_scale_options="FBX_SCALE_UNITS",
        axis_forward="Z",
        axis_up="Y",
        use_mesh_modifiers=True,
        add_leaf_bones=False,
        bake_anim=True,
        bake_anim_use_all_actions=True,
        bake_anim_use_nla_strips=False,
        bake_anim_simplify_factor=0.0,
        path_mode="COPY",
        embed_textures=False,
    )


def _current_mesh_and_arm():
    arms = [o for o in bpy.data.objects if o.type == "ARMATURE"]
    meshes = [o for o in bpy.data.objects if o.type == "MESH"]
    return meshes[0], arms[0]


def export_all(out_dir: str) -> dict:
    os.makedirs(out_dir, exist_ok=True)
    results = {}

    # 1. Player (52 xương kèm Clavicle + Twist từ Gói 1C)
    bp.build(clean=True, export_path=None)
    mesh_obj, arm_obj = _current_mesh_and_arm()
    player_fbx = os.path.join(out_dir, "player.fbx")
    _export_active_fbx(player_fbx, mesh_obj, arm_obj)
    results["player"] = {"path": player_fbx, "bytes": os.path.getsize(player_fbx)}

    # 2. Boss 1: Thiết Khôi (build_boss sửa các hàm toàn cục trên module bp, nên import sau khi xong player)
    import build_boss as bb  # noqa: E402
    bp.build(clean=True, export_path=None)
    mesh_obj, arm_obj = _current_mesh_and_arm()
    boss_fbx = os.path.join(out_dir, "boss.fbx")
    _export_active_fbx(boss_fbx, mesh_obj, arm_obj)
    results["boss"] = {"path": boss_fbx, "bytes": os.path.getsize(boss_fbx)}

    # 3. Boss 2 & 3: Băng Vệ & Thiên Khôi
    import build_boss_variants as bv  # noqa: E402
    bp.BONES = dict(bv.BASE_BONES)
    bv._apply_variant_colors(bv.FROST_COLORS)
    bp.build_geometry = bv.build_frost_geometry
    bp.build_character = bv.build_frost_character
    bp.build_animations = bv.build_frost_animations
    bp.build(clean=True, export_path=None)
    mesh_obj, arm_obj = _current_mesh_and_arm()
    frost_fbx = os.path.join(out_dir, "boss_frost.fbx")
    _export_active_fbx(frost_fbx, mesh_obj, arm_obj)
    results["boss_frost"] = {"path": frost_fbx, "bytes": os.path.getsize(frost_fbx)}

    bp.BONES = bv._sky_bones()
    bv._apply_variant_colors(bv.SKY_COLORS)
    bp.build_geometry = bv.build_sky_geometry
    bp.build_character = bv.build_sky_character
    bp.build_animations = bv.build_sky_animations
    bp.build(clean=True, export_path=None)
    mesh_obj, arm_obj = _current_mesh_and_arm()
    sky_fbx = os.path.join(out_dir, "boss_sky.fbx")
    _export_active_fbx(sky_fbx, mesh_obj, arm_obj)
    results["boss_sky"] = {"path": sky_fbx, "bytes": os.path.getsize(sky_fbx)}

    return results


if __name__ == "__main__":
    argv = sys.argv
    args = argv[argv.index("--") + 1:] if "--" in argv else argv[1:]
    target_dir = args[0] if args else r"D:\nham\gugugaga\redliner-unity\Assets\_Project\Art\Characters"
    print(export_all(target_dir))
