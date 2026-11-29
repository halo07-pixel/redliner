"""Thân LIỀN MẠCH cho bot (M44b): mỗi bot một lưới liền sinh từ đồ thị xương bằng Skin modifier + Subdivision (không còn khối rời, không kẽ hở ở vai/hông/gối/khuỷu),
gắn vào Armature 15 xương TRÙNG TÊN và đúng vị trí 15 khớp proxy của mannequin.gd (xương không xoay lúc nghỉ -> Godot chỉ cần chép biến đổi khớp sang xương).
Trọng số tính tay theo khoảng cách tới các đoạn xương (mềm ở khớp). Vật liệu theo VAI TRÒ (bd_skin/bd_cloth/bd_pants/bd_dark) như make_bots.py.
Ra: assets/characters/lowpoly/<kind>_body.glb.   REDLINER_BODY_OUT=<thư mục>   (chạy bằng bpy 5.x hoặc Blender của bạn)
Hình học viết theo toạ độ GODOT (x phải, y lên, -z phía trước); g() đổi sang Blender."""
import math
import os
import tempfile

import bpy  # nạp trước bmesh
import bmesh
from mathutils import Matrix, Vector

OUT_DIR = os.environ.get("REDLINER_BODY_OUT", tempfile.gettempdir())
SUBDIV = int(os.environ.get("REDLINER_BODY_SUBDIV", "3"))
# Sao chép Global.RIG (shoulder / bulk), test_m44 kiểm tra khớp.
RIG = {"swordsman": (1.1, 1.1), "gunner": (0.78, 0.8), "elite": (1.25, 1.3), "rusher": (0.82, 0.85), "bomber": (1.0, 1.25), "titan": (1.2, 1.2)}
ROLE_COLORS = {"bd_cloth": (0.85, 0.85, 0.9), "bd_pants": (0.6, 0.6, 0.63), "bd_dark": (0.42, 0.42, 0.45), "bd_skin": (0.84, 0.68, 0.57), "bd_glow": (0.95, 0.95, 1.0)}
ROLES = list(ROLE_COLORS)


def g(v):
    return Vector((v[0], -v[2], v[1]))


def lin(c):
    return tuple(x ** 2.2 for x in c)


def joint_positions(sw):
    """Vị trí TOÀN CỤC của 15 khớp lúc nghỉ (trùng mannequin.gd / make_bots.py / make_clips.py)."""
    hy = 1.04
    j = {"hips": (0.0, hy, 0.0), "spine": (0.0, hy, 0.0), "head": (0.0, hy + 0.56, 0.0)}
    for tag, s in (("l", -1), ("r", 1)):
        sh = (0.23 * sw * s, hy + 0.45, 0.0)
        el = (sh[0], sh[1] - 0.45, 0.0)
        hd = (sh[0], el[1] - 0.42, 0.0)
        hp = (0.12 * s, hy - 0.05, 0.0)
        kn = (hp[0], hp[1] - 0.52, 0.0)
        ak = (hp[0], kn[1] - 0.43, 0.0)
        j.update({"shoulder_" + tag: sh, "elbow_" + tag: el, "hand_" + tag: hd, "hip_" + tag: hp, "knee_" + tag: kn, "ankle_" + tag: ak})
    return j


PARENT = {"hips": None, "spine": "hips", "head": "spine"}
for _t in ("l", "r"):
    PARENT.update({"shoulder_" + _t: "spine", "elbow_" + _t: "shoulder_" + _t, "hand_" + _t: "elbow_" + _t,
                   "hip_" + _t: "hips", "knee_" + _t: "hip_" + _t, "ankle_" + _t: "knee_" + _t})


def graph(sw, b):
    """Đồ thị xương cho Skin modifier: nút -> (vị trí Godot, bán kính). Cạnh nối theo tên."""
    j = joint_positions(sw)
    hy = j["hips"][1]
    bt = b                       # thân dùng bulk đầy đủ; tay chân giới hạn ~1.12 để Titan (đã phóng 1,5x trong game) không phồng
    b = min(b, 1.12)
    N = {}
    N["pelvis"] = ((0, hy - 0.02, 0.0), (0.15 * sw, 0.115 * bt))
    N["waist"] = ((0, hy + 0.17, 0.0), (0.135 * sw, 0.105 * bt))
    N["chest"] = ((0, hy + 0.34, 0.0), (0.2 * sw, 0.145 * bt))
    N["shcen"] = ((0, hy + 0.45, 0.0), (0.13 * sw, 0.1 * bt))
    N["neck"] = ((0, hy + 0.54, 0.0), (0.055, 0.055))
    N["head"] = ((0, hy + 0.69, 0.0), (0.108, 0.12))
    N["crown"] = ((0, hy + 0.78, 0.0), (0.06, 0.07))
    E = [("pelvis", "waist"), ("waist", "chest"), ("chest", "shcen"), ("shcen", "neck"), ("neck", "head"), ("head", "crown")]
    for tag in ("l", "r"):
        sh, el, hd = j["shoulder_" + tag], j["elbow_" + tag], j["hand_" + tag]
        hp, kn, ak = j["hip_" + tag], j["knee_" + tag], j["ankle_" + tag]
        N["sh_" + tag] = (sh, (0.062 * b, 0.062 * b))
        N["el_" + tag] = (el, (0.048 * b, 0.048 * b))
        N["wr_" + tag] = ((hd[0], hd[1] + 0.02, 0.0), (0.036 * b, 0.034 * b))
        N["ha_" + tag] = ((hd[0], hd[1] - 0.06, 0.0), (0.04 * b, 0.022 * b))
        N["hp_" + tag] = (hp, (0.093 * b, 0.095 * b))
        N["kn_" + tag] = (kn, (0.064 * b, 0.066 * b))
        N["ak_" + tag] = ((ak[0], ak[1] + 0.02, 0.0), (0.045 * b, 0.048 * b))
        N["to_" + tag] = ((ak[0], ak[1] - 0.005, -0.15), (0.048 * b, 0.034))
        N["he_" + tag] = ((ak[0], ak[1] - 0.005, 0.03), (0.046 * b, 0.04))
        # đường cong cơ: bắp tay, bắp cẳng tay, đùi, bắp chân; ngón cái
        N["bi_" + tag] = ((sh[0], sh[1] - 0.17, 0.0), (0.068 * b, 0.07 * b))
        N["fo_" + tag] = ((el[0], el[1] - 0.1, 0.0), (0.05 * b, 0.05 * b))
        N["th_" + tag] = ((hp[0], hp[1] - 0.2, 0.0), (0.098 * b, 0.1 * b))
        N["ca_" + tag] = ((kn[0], kn[1] - 0.11, 0.012), (0.066 * b, 0.075 * b))
        N["tb_" + tag] = ((hd[0] - (-1 if tag == "l" else 1) * 0.045, hd[1] - 0.012, -0.018), (0.014 * b, 0.014 * b))
        E += [("shcen", "sh_" + tag), ("sh_" + tag, "bi_" + tag), ("bi_" + tag, "el_" + tag), ("el_" + tag, "fo_" + tag), ("fo_" + tag, "wr_" + tag), ("wr_" + tag, "ha_" + tag), ("wr_" + tag, "tb_" + tag),
              ("pelvis", "hp_" + tag), ("hp_" + tag, "th_" + tag), ("th_" + tag, "kn_" + tag), ("kn_" + tag, "ca_" + tag), ("ca_" + tag, "ak_" + tag), ("ak_" + tag, "to_" + tag), ("ak_" + tag, "he_" + tag)]
    return j, N, E


def bone_segments(j):
    """Đoạn xương dùng tính trọng số: tên xương -> (đầu, đuôi) (toạ độ Godot)."""
    hy = j["hips"][1]
    seg = {"hips": ((0, hy - 0.12, 0), (0, hy + 0.12, 0)), "spine": ((0, hy + 0.12, 0), (0, hy + 0.55, 0)), "head": ((0, hy + 0.58, 0), (0, hy + 0.8, 0))}
    for tag in ("l", "r"):
        seg["shoulder_" + tag] = (j["shoulder_" + tag], j["elbow_" + tag])
        seg["elbow_" + tag] = (j["elbow_" + tag], j["hand_" + tag])
        h = j["hand_" + tag]
        seg["hand_" + tag] = (h, (h[0], h[1] - 0.1, 0))
        seg["hip_" + tag] = (j["hip_" + tag], j["knee_" + tag])
        seg["knee_" + tag] = (j["knee_" + tag], j["ankle_" + tag])
        a = j["ankle_" + tag]
        seg["ankle_" + tag] = (a, (a[0], a[1] - 0.0, -0.15))
    return seg


def seg_dist(p, a, b):
    p, a, b = Vector(p), Vector(a), Vector(b)
    ab = b - a
    t = 0.0 if ab.length_squared < 1e-9 else max(0.0, min(1.0, (p - a).dot(ab) / ab.length_squared))
    return (p - (a + ab * t)).length


def build(kind):
    sw, b = RIG[kind]
    j, N, E = graph(sw, b)
    for o in list(bpy.data.objects):
        bpy.data.objects.remove(o, do_unlink=True)
    for m in list(bpy.data.meshes):
        bpy.data.meshes.remove(m)
    for m in list(bpy.data.materials):
        bpy.data.materials.remove(m)
    for a in list(bpy.data.armatures):
        bpy.data.armatures.remove(a)
    names = list(N)
    me = bpy.data.meshes.new(kind + "Body")
    me.from_pydata([tuple(g(N[n][0])) for n in names], [(names.index(a), names.index(c)) for a, c in E], [])
    ob = bpy.data.objects.new(kind + "_body", me)
    bpy.context.scene.collection.objects.link(ob)
    bpy.context.view_layer.objects.active = ob
    ob.select_set(True)
    bpy.ops.mesh.customdata_skin_add()
    for i, n in enumerate(names):
        sv = me.skin_vertices[0].data[i]
        sv.radius = (N[n][1][0], N[n][1][1])
        sv.use_root = n == "pelvis"
    sk = ob.modifiers.new("Skin", "SKIN")
    sk.use_smooth_shade = False
    sk.branch_smoothing = 0.6
    ob.modifiers.new("Sub", "SUBSURF").levels = SUBDIV
    ob.modifiers["Sub"].render_levels = SUBDIV
    dg = bpy.context.evaluated_depsgraph_get()
    ev = ob.evaluated_get(dg)
    me2 = bpy.data.meshes.new_from_object(ev)
    bpy.data.objects.remove(ob, do_unlink=True)
    ob = bpy.data.objects.new(kind + "_body", me2)
    bpy.context.scene.collection.objects.link(ob)
    for r in ROLES:
        m = bpy.data.materials.new(r)
        m.use_nodes = True
        bs = m.node_tree.nodes["Principled BSDF"]
        bs.inputs["Base Color"].default_value = (*lin(ROLE_COLORS[r]), 1.0)
        bs.inputs["Roughness"].default_value = 0.8
        m.diffuse_color = (*lin(ROLE_COLORS[r]), 1.0)
        me2.materials.append(m)
    hy = j["hips"][1]
    seg = bone_segments(j)
    # vai trò theo XƯƠNG gần nhất: đầu/cổ/bàn tay = da; bàn chân = tối; chân = quần; thân + tay = áo
    seg0 = bone_segments(j)
    for poly in me2.polygons:
        c = poly.center
        gp = (c.x, c.z, -c.y)                  # Blender -> Godot
        near = min(seg0, key=lambda jn: seg_dist(gp, *seg0[jn]))
        if near == "head" or gp[1] > hy + 0.52:
            role = "bd_skin"
        elif near.startswith("hand_"):
            role = "bd_skin"
        elif near.startswith("ankle_") or gp[1] < j["ankle_l"][1] + 0.07:
            role = "bd_dark"
        elif near.startswith(("shoulder_", "elbow_")):
            role = "bd_cloth"
        elif gp[1] < hy - 0.03:                 # đường quần thẳng ngang (không theo xương nên không răng cưa)
            role = "bd_pants"
        else:
            role = "bd_cloth"
        poly.material_index = ROLES.index(role)
        poly.use_smooth = True
    # armature 15 xương: không xoay lúc nghỉ (matrix chỉ tịnh tiến), cha-con như mannequin.gd
    bpy.ops.object.select_all(action="DESELECT")
    arm = bpy.data.armatures.new(kind + "Arm")
    ao = bpy.data.objects.new("Armature", arm)
    bpy.context.scene.collection.objects.link(ao)
    bpy.context.view_layer.objects.active = ao
    bpy.ops.object.mode_set(mode="EDIT")
    for jn, pos in j.items():
        eb = arm.edit_bones.new(jn)
        eb.head = g(pos)
        eb.tail = g(pos) + Vector((0.0, 0.05, 0.0))
        eb.roll = 0.0
    for jn, par in PARENT.items():
        if par:
            arm.edit_bones[jn].parent = arm.edit_bones[par]
    bpy.ops.object.mode_set(mode="OBJECT")
    # trọng số: 1/d^4 tới đoạn xương, giữ 3 xương gần nhất
    for jn in j:
        ob.vertex_groups.new(name=jn)
    for v in me2.vertices:
        gp = (v.co.x, v.co.z, -v.co.y)
        ds = sorted(((seg_dist(gp, *seg[jn]), jn) for jn in seg))[:3]
        ws = [1.0 / (d + 0.012) ** 6 for d, _ in ds]
        tot = sum(ws)
        for (d, jn), w in zip(ds, ws):
            ob.vertex_groups[jn].add([v.index], w / tot, "REPLACE")
    ob.parent = ao
    mod = ob.modifiers.new("Armature", "ARMATURE")
    mod.object = ao
    bpy.ops.object.select_all(action="DESELECT")
    ob.select_set(True)
    ao.select_set(True)
    bpy.context.view_layer.objects.active = ao
    path = os.path.join(OUT_DIR, kind + "_body.glb")
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True, export_apply=False, export_yup=True,
                              export_materials="EXPORT", export_skins=True, export_animations=False, export_cameras=False, export_lights=False,
                              export_extras=False, export_texcoords=False, export_normals=True)
    return {"kind": kind, "tris": sum(len(p.vertices) - 2 for p in me2.polygons), "out": path}


result = [build(k) for k in RIG]
if __name__ == "__main__":
    print(result)
