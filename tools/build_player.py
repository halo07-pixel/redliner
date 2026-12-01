"""Dựng nhân vật mannequin (người mẫu khớp rời) bằng Blender và xuất ra .glb.

Chạy bằng Blender (không cần giao diện):
    blender -b --python tools/build_player.py -- assets/characters/player.glb
hoặc bằng module bpy:
    python tools/build_player.py assets/characters/player.glb

Quy ước:
- Đơn vị mét, cao 1.8 m, gốc tọa độ ở chân, nhân vật quay mặt về +Y (Blender).
  Khi xuất glTF (Y-up) mặt nhân vật quay về -Z, khớp với hướng "tiến" của Godot.
- Mỗi khối là một phần cứng gắn 100% vào một xương, nên khớp không bị méo.
"""
import math
import sys

import bpy  # phải import trước bmesh khi chạy bằng module bpy
import bmesh  # noqa: E402
from mathutils import Matrix, Vector

FPS = 30
SIDES_BODY = 20
SIDES_LIMB = 14
JOINT_SEGMENTS = 14
JOINT_RINGS = 8

COLOR_BODY = (0.80, 0.80, 0.82, 1.0)
COLOR_JOINT = (0.30, 0.31, 0.35, 1.0)

AX = 0.235  # độ lệch ngang của cánh tay
LX = 0.095  # độ lệch ngang của chân

# name: (parent, head, tail)
BONES = {
    "Root": (None, (0, 0, 0), (0, 0, 0.1)),
    "Hips": ("Root", (0, 0, 0.93), (0, 0, 1.05)),
    "Spine": ("Hips", (0, 0, 1.05), (0, 0, 1.20)),
    "Chest": ("Spine", (0, 0, 1.20), (0, 0, 1.48)),
    "Neck": ("Chest", (0, 0, 1.48), (0, 0, 1.60)),
    "Head": ("Neck", (0, 0, 1.60), (0, 0, 1.80)),
}
for _s, _k in (("L", 1), ("R", -1)):
    BONES[f"UpperArm_{_s}"] = ("Chest", (_k * AX, 0, 1.45), (_k * AX, 0, 1.18))
    BONES[f"LowerArm_{_s}"] = (f"UpperArm_{_s}", (_k * AX, 0, 1.18), (_k * AX, 0, 0.93))
    BONES[f"Hand_{_s}"] = (f"LowerArm_{_s}", (_k * AX, 0, 0.93), (_k * AX, 0, 0.76))
    BONES[f"UpperLeg_{_s}"] = ("Hips", (_k * LX, 0, 0.93), (_k * LX, 0, 0.50))
    BONES[f"LowerLeg_{_s}"] = (f"UpperLeg_{_s}", (_k * LX, 0, 0.50), (_k * LX, 0, 0.09))
    BONES[f"Foot_{_s}"] = (f"LowerLeg_{_s}", (_k * LX, 0, 0.09), (_k * LX, 0.16, 0.03))


# ---------------------------------------------------------------- mesh helpers
class MeshBuilder:
    def __init__(self):
        self.bm = bmesh.new()
        self.dvert = self.bm.verts.layers.deform.verify()
        self.group_index = {name: i for i, name in enumerate(BONES)}

    def _finish_part(self, verts, faces, bone, joint):
        for v in verts:
            v[self.dvert][self.group_index[bone]] = 1.0
        for f in faces:
            f.material_index = 1 if joint else 0
            f.smooth = True

    def loft(self, bone, rings, sides, cx=0.0, axis="Z", joint=False):
        """Khối tròn dọc theo một trục. rings: (vị trí, bán kính a, bán kính b, tâm ngang, tâm dọc)."""
        bm = self.bm
        ring_verts = []
        for pos, ra, rb, c1, c2 in rings:
            row = []
            for i in range(sides):
                a = 2.0 * math.pi * i / sides
                u, v = ra * math.cos(a), rb * math.sin(a)
                if axis == "Z":
                    co = (cx + c1 + u, c2 + v, pos)
                else:  # trục Y (bàn chân): c1 là lệch ngang, c2 là độ cao
                    co = (cx + c1 + u, pos, c2 + v)
                row.append(bm.verts.new(co))
            ring_verts.append(row)
        faces = []
        for r in range(len(ring_verts) - 1):
            for i in range(sides):
                j = (i + 1) % sides
                faces.append(bm.faces.new((ring_verts[r][i], ring_verts[r][j],
                                           ring_verts[r + 1][j], ring_verts[r + 1][i])))
        faces.append(bm.faces.new(ring_verts[0][::-1]))
        faces.append(bm.faces.new(ring_verts[-1]))
        self._finish_part([v for row in ring_verts for v in row], faces, bone, joint)

    def sphere(self, bone, center, radius, scale=(1, 1, 1), segments=16, rings=9, joint=False):
        bm = self.bm
        before_v = set(bm.verts)
        before_f = set(bm.faces)
        mat = Matrix.Translation(Vector(center)) @ Matrix.Diagonal((*scale, 1.0))
        bmesh.ops.create_uvsphere(bm, u_segments=segments, v_segments=rings,
                                  radius=radius, matrix=mat)
        verts = [v for v in bm.verts if v not in before_v]
        faces = [f for f in bm.faces if f not in before_f]
        self._finish_part(verts, faces, bone, joint)


def build_geometry():
    mb = MeshBuilder()
    sb, sl = SIDES_BODY, SIDES_LIMB

    # --- thân
    mb.loft("Hips", [(0.85, .07, .06, 0, 0), (0.88, .14, .10, 0, 0), (0.93, .16, .115, 0, 0),
                     (0.98, .165, .115, 0, 0), (1.03, .15, .105, 0, 0), (1.07, .10, .075, 0, 0)], sb)
    mb.loft("Spine", [(1.05, .10, .075, 0, 0), (1.10, .125, .09, 0, 0),
                      (1.17, .12, .09, 0, 0), (1.22, .10, .075, 0, 0)], sb)
    mb.loft("Chest", [(1.20, .11, .08, 0, 0), (1.26, .17, .11, 0, 0), (1.33, .19, .12, 0, 0),
                      (1.40, .19, .125, 0, 0), (1.46, .175, .11, 0, 0), (1.51, .12, .08, 0, 0)], sb)
    mb.loft("Neck", [(1.49, .045, .045, 0, 0), (1.55, .04, .04, 0, 0), (1.62, .04, .04, 0, 0)], 12)
    mb.sphere("Head", (0, 0.005, 1.70), 1.0, scale=(0.095, 0.11, 0.115), segments=20, rings=12)

    for side, k in (("L", 1), ("R", -1)):
        ax, lx = k * AX, k * LX
        # --- tay
        mb.loft(f"UpperArm_{side}", [(1.44, .042, .042, 0, 0), (1.40, .052, .052, 0, 0),
                                     (1.32, .048, .048, 0, 0), (1.24, .042, .042, 0, 0),
                                     (1.19, .032, .032, 0, 0)], sl, cx=ax)
        mb.loft(f"LowerArm_{side}", [(1.17, .034, .034, 0, 0), (1.12, .045, .045, 0, 0),
                                     (1.04, .042, .042, 0, 0), (0.97, .03, .03, 0, 0),
                                     (0.935, .022, .022, 0, 0)], sl, cx=ax)
        mb.loft(f"Hand_{side}", [(0.92, .028, .016, 0, 0), (0.88, .04, .022, 0, 0),
                                 (0.83, .046, .022, 0, 0), (0.78, .034, .017, 0, 0),
                                 (0.755, .012, .008, 0, 0)], sl, cx=ax)
        # --- chân
        mb.loft(f"UpperLeg_{side}", [(0.93, .07, .07, 0, 0), (0.87, .082, .082, 0, 0),
                                     (0.75, .076, .076, 0, 0), (0.62, .06, .06, 0, 0),
                                     (0.52, .046, .046, 0, 0)], sb, cx=lx)
        mb.loft(f"LowerLeg_{side}", [(0.485, .046, .046, 0, 0), (0.44, .06, .056, 0, 0),
                                     (0.33, .05, .05, 0, 0), (0.19, .038, .038, 0, 0),
                                     (0.11, .03, .03, 0, 0)], sb, cx=lx)
        mb.loft(f"Foot_{side}", [(-0.07, .03, .035, 0, .035), (-0.03, .04, .04, 0, .04),
                                 (0.06, .045, .035, 0, .035), (0.14, .04, .025, 0, .025),
                                 (0.18, .025, .015, 0, .015)], sl, cx=lx, axis="Y")
        # --- khớp tròn
        js = dict(segments=JOINT_SEGMENTS, rings=JOINT_RINGS, joint=True)
        mb.sphere("Chest", (ax, 0, 1.45), .056, **js)
        mb.sphere("UpperArm_" + side, (ax, 0, 1.18), .046, **js)
        mb.sphere("LowerArm_" + side, (ax, 0, 0.93), .033, **js)
        mb.sphere("Hips", (lx, 0, 0.93), .066, **js)
        mb.sphere("UpperLeg_" + side, (lx, 0, 0.50), .056, **js)
        mb.sphere("LowerLeg_" + side, (lx, 0, 0.09), .04, **js)
    mb.sphere("Head", (0, 0, 1.60), .05, segments=JOINT_SEGMENTS, rings=JOINT_RINGS, joint=True)

    bm = mb.bm
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    bmesh.ops.triangulate(bm, faces=bm.faces[:])
    return bm


# ---------------------------------------------------------------- scene objects
def make_material(name, color, roughness):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = color
    bsdf.inputs["Roughness"].default_value = roughness
    mat.diffuse_color = color
    return mat


def build_character(collection):
    bm = build_geometry()
    mesh = bpy.data.meshes.new("PlayerMesh")
    bm.to_mesh(mesh)
    tri_count = len(mesh.polygons)
    bm.free()
    mesh.materials.append(make_material("Mannequin", COLOR_BODY, 0.55))
    mesh.materials.append(make_material("Joint", COLOR_JOINT, 0.45))

    obj = bpy.data.objects.new("PlayerMesh", mesh)
    collection.objects.link(obj)
    for name in BONES:
        obj.vertex_groups.new(name=name)

    arm_data = bpy.data.armatures.new("PlayerArmature")
    arm_obj = bpy.data.objects.new("PlayerArmature", arm_data)
    collection.objects.link(arm_obj)
    bpy.context.view_layer.objects.active = arm_obj
    arm_obj.select_set(True)
    bpy.ops.object.mode_set(mode="EDIT")
    for name, (parent, head, tail) in BONES.items():
        eb = arm_data.edit_bones.new(name)
        eb.head, eb.tail = head, tail
        if parent:
            eb.parent = arm_data.edit_bones[parent]
    bpy.ops.object.mode_set(mode="OBJECT")

    obj.parent = arm_obj
    mod = obj.modifiers.new("Armature", "ARMATURE")
    mod.object = arm_obj
    return obj, arm_obj, tri_count


# ---------------------------------------------------------------- animation
def sin(t):
    return math.sin(2.0 * math.pi * t)


def cos(t):
    return math.cos(2.0 * math.pi * t)


def pose(arm_obj, values, frame):
    """values: {bone: (rot_x, rot_y, rot_z)} cộng thêm 'loc:<bone>': (x,y,z)."""
    for pb in arm_obj.pose.bones:
        pb.rotation_mode = "XYZ"
        rot = values.get(pb.name, (0.0, 0.0, 0.0))
        pb.rotation_euler = rot
        pb.keyframe_insert("rotation_euler", frame=frame)
        if pb.name == "Hips":
            pb.location = values.get("loc:Hips", (0.0, 0.0, 0.0))
            pb.keyframe_insert("location", frame=frame)


def new_action(arm_obj, name):
    action = bpy.data.actions.new(name)
    if arm_obj.animation_data is None:
        arm_obj.animation_data_create()
    arm_obj.animation_data.action = action
    return action


def gait(t, swing, knee, arm, elbow, lean, bob):
    """Một chu kỳ chạy/đi bộ. t trong [0,1)."""
    th = t
    hips_y = bob * (cos(2 * th) - 1.0) / 2.0  # trục Y cục bộ của Hips là trục Z thế giới
    flex_l = knee * max(0.0, cos(th)) + 0.05
    flex_r = knee * max(0.0, -cos(th)) + 0.05
    return {
        "loc:Hips": (0.0, hips_y, 0.0),
        "Hips": (0.0, 0.10 * sin(th) * (swing / 0.65), 0.0),
        "Spine": (-lean, -0.07 * sin(th) * (swing / 0.65), 0.0),
        "Chest": (-lean * 0.5, -0.05 * sin(th) * (swing / 0.65), 0.0),
        "Head": (lean * 1.2, 0.0, 0.0),
        "UpperLeg_L": (swing * sin(th), 0.0, 0.0),
        "UpperLeg_R": (-swing * sin(th), 0.0, 0.0),
        "LowerLeg_L": (-flex_l, 0.0, 0.0),
        "LowerLeg_R": (-flex_r, 0.0, 0.0),
        "Foot_L": (0.25 * flex_l, 0.0, 0.0),
        "Foot_R": (0.25 * flex_r, 0.0, 0.0),
        "UpperArm_L": (-arm * sin(th), 0.0, 0.0),
        "UpperArm_R": (arm * sin(th), 0.0, 0.0),
        "LowerArm_L": (elbow + 0.15 * max(0.0, sin(th)), 0.0, 0.0),
        "LowerArm_R": (elbow + 0.15 * max(0.0, -sin(th)), 0.0, 0.0),
    }


def key_cycle(arm_obj, name, frames, fn):
    action = new_action(arm_obj, name)
    for f in range(frames + 1):
        pose(arm_obj, fn(f / frames), f + 1)
    return action


def build_animations(arm_obj):
    actions = []

    def idle(t):
        return {
            "loc:Hips": (0.0, -0.004 * (1 - cos(t)) / 2.0, 0.0),
            "Chest": (-0.025 * sin(t), 0.0, 0.0),
            "Head": (0.015 * sin(t), 0.02 * sin(t), 0.0),
            "UpperArm_L": (0.0, 0.0, -0.06 - 0.01 * sin(t)),
            "UpperArm_R": (0.0, 0.0, 0.06 + 0.01 * sin(t)),
            "LowerArm_L": (0.10, 0.0, 0.0),
            "LowerArm_R": (0.10, 0.0, 0.0),
        }

    actions.append(key_cycle(arm_obj, "idle", 90, idle))
    actions.append(key_cycle(arm_obj, "walk", 20, lambda t: gait(
        t, swing=0.65, knee=0.75, arm=0.45, elbow=0.25, lean=0.04, bob=0.025)))
    actions.append(key_cycle(arm_obj, "run", 16, lambda t: gait(
        t, swing=1.0, knee=1.35, arm=0.9, elbow=1.15, lean=0.22, bob=0.06)))

    # nhảy (không lặp): chuẩn bị -> bật -> co chân trên không -> duỗi chân chuẩn bị đáp
    def jump_pose(stage):
        poses = {
            "stand": {},
            "crouch": {"loc:Hips": (0.0, -0.10, 0.0), "UpperLeg_L": (0.5, 0, 0), "UpperLeg_R": (0.5, 0, 0),
                       "LowerLeg_L": (-0.9, 0, 0), "LowerLeg_R": (-0.9, 0, 0),
                       "Spine": (-0.25, 0, 0), "UpperArm_L": (-0.5, 0, 0), "UpperArm_R": (-0.5, 0, 0)},
            "tuck": {"UpperLeg_L": (0.75, 0, 0), "UpperLeg_R": (0.2, 0, 0),
                     "LowerLeg_L": (-1.1, 0, 0), "LowerLeg_R": (-0.5, 0, 0),
                     "UpperArm_L": (0.9, 0, -0.25), "UpperArm_R": (0.9, 0, 0.25),
                     "LowerArm_L": (0.5, 0, 0), "LowerArm_R": (0.5, 0, 0), "Spine": (-0.05, 0, 0)},
            "reach": {"UpperLeg_L": (0.35, 0, 0), "UpperLeg_R": (0.1, 0, 0),
                      "LowerLeg_L": (-0.35, 0, 0), "LowerLeg_R": (-0.15, 0, 0),
                      "UpperArm_L": (0.5, 0, -0.35), "UpperArm_R": (0.5, 0, 0.35),
                      "LowerArm_L": (0.3, 0, 0), "LowerArm_R": (0.3, 0, 0)},
        }
        return poses[stage]

    action = new_action(arm_obj, "jump")
    for frame, stage in ((1, "stand"), (5, "crouch"), (10, "tuck"), (22, "tuck"), (30, "reach")):
        pose(arm_obj, jump_pose(stage), frame)
    actions.append(action)

    # trả về tư thế gốc
    arm_obj.animation_data.action = actions[0]
    return actions


# ---------------------------------------------------------------- main
def build(clean=True, export_path=None):
    scene = bpy.context.scene
    scene.render.fps = FPS
    if clean:
        bpy.ops.wm.read_factory_settings(use_empty=True)
        scene = bpy.context.scene
        scene.render.fps = FPS
    coll = bpy.data.collections.get("Mannequin")
    if coll is None:
        coll = bpy.data.collections.new("Mannequin")
        scene.collection.children.link(coll)

    obj, arm_obj, tri_count = build_character(coll)
    actions = build_animations(arm_obj)
    scene.frame_start, scene.frame_end = 1, 91

    if export_path:
        bpy.ops.object.select_all(action="DESELECT")
        obj.select_set(True)
        arm_obj.select_set(True)
        bpy.context.view_layer.objects.active = arm_obj
        bpy.ops.export_scene.gltf(
            filepath=export_path, export_format="GLB", use_selection=True,
            export_yup=True, export_apply=False, export_animations=True,
            export_animation_mode="ACTIONS", export_skins=True,
            export_materials="EXPORT", export_cameras=False, export_lights=False,
            export_optimize_animation_size=True)
    return {"triangles": tri_count, "actions": [a.name for a in actions]}


if __name__ == "__main__":
    argv = sys.argv
    args = argv[argv.index("--") + 1:] if "--" in argv else argv[1:]
    out = args[0] if args else None
    print(build(clean=True, export_path=out))
