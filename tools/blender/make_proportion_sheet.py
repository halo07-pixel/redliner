"""Bảng so sánh tỉ lệ cơ thể (M44b): 4 bộ tỉ lệ khác hẳn nhau của cùng một nhân vật trơn, xếp cạnh nhau để người dùng CHỌN bằng mắt.
Không dùng trong game. Chạy: REDLINER_SHEET_OUT=<thư mục> python3 tools/blender/make_proportion_sheet.py  -> proportions.glb
Hình học viết theo toạ độ Godot (x phải, y lên, -z phía trước); g() đổi sang Blender."""
import math
import os
import tempfile

import bpy  # nạp trước bmesh
import bmesh
from mathutils import Matrix, Vector

OUT_DIR = os.environ.get("REDLINER_SHEET_OUT", tempfile.gettempdir())
COL = {"skin": (0.85, 0.68, 0.57), "shirt": (0.25, 0.45, 0.75), "pants": (0.2, 0.2, 0.25), "shoe": (0.1, 0.1, 0.1)}
ROLES = list(COL)
N = 24

# name, H (m), heads (số đầu), legs (tỉ lệ chân/H), shoulder half-width, waist half-width, hip half-width, limb thickness mul, arm/H, label
VARIANTS = [
    ("A_real", 1.85, 7.6, 0.54, 0.205, 0.15, 0.165, 1.0, 0.44),
    ("B_fps", 1.85, 7.0, 0.56, 0.235, 0.135, 0.155, 1.05, 0.44),
    ("C_toon3d", 1.70, 5.5, 0.46, 0.2, 0.16, 0.17, 1.35, 0.42),
    ("D_vinyl", 1.50, 4.0, 0.36, 0.19, 0.17, 0.17, 1.6, 0.36),
]


def g(v):
    return (v[0], -v[2], v[1])


def loft(bm, rings, role, origin, rot=(0.0, 0.0, 0.0)):
    """rings = [(y, rx, rz), ...] quanh trục y cục bộ; xoay quanh `origin` theo rot (độ, x rồi z)."""
    rm = Matrix.Rotation(math.radians(rot[2]), 3, "Z") @ Matrix.Rotation(math.radians(rot[0]), 3, "X")
    rs = []
    for y, rx, rz in rings:
        rs.append([bm.verts.new(g(Vector(origin) + rm @ Vector((rx * math.cos(2 * math.pi * i / N), y, rz * math.sin(2 * math.pi * i / N))))) for i in range(N)])
    for a, b in zip(rs[:-1], rs[1:]):
        for i in range(N):
            j = (i + 1) % N
            f = bm.faces.new([a[i], a[j], b[j], b[i]])
            f.material_index = ROLES.index(role)
    for cap in (list(reversed(rs[0])), rs[-1]):
        f = bm.faces.new(cap)
        f.material_index = ROLES.index(role)


def ball(bm, center, r, role, scale=(1.0, 1.0, 1.0)):
    sx, sy, sz = scale
    m = Matrix.Translation(Vector(g(center))) @ Matrix.Diagonal(Vector((sx, sz, sy, 1.0)))
    before = set(bm.faces)
    bmesh.ops.create_uvsphere(bm, u_segments=N, v_segments=14, radius=r, matrix=m)
    for f in set(bm.faces) - before:
        f.material_index = ROLES.index(role)


def figure(name, H, heads, legs, shw, wsw, hpw, limb, armh, x0):
    bm = bmesh.new()
    hh = H / heads
    leg_len = legs * H
    ankle = 0.045 * H
    hip_y = leg_len
    neck = 0.035 * H + hh * 0.18
    sh_y = H - hh - neck + 0.02      # đường vai
    torso = sh_y - hip_y
    t = limb
    # đầu + cổ
    ball(bm, (x0, H - hh * 0.5, 0.0), hh * 0.5, "skin", (0.82, 1.0, 0.92))
    loft(bm, [(0.0, 0.05 * t * hh / 0.25, 0.05 * t * hh / 0.25), (neck + 0.03, 0.045 * t * hh / 0.25, 0.045 * t * hh / 0.25)], "skin", (x0, sh_y - 0.03, 0.0))
    # thân: hình thang ngược (vai rộng, eo thon, hông)
    loft(bm, [(0.0, hpw, hpw * 0.62), (torso * 0.35, wsw, wsw * 0.62), (torso * 0.75, shw * 0.95, shw * 0.55), (torso + 0.02, shw * 0.8, shw * 0.45)], "shirt", (x0, hip_y, 0.0))
    # xương chậu
    loft(bm, [(-leg_len * 0.1, hpw * 0.95, hpw * 0.6), (0.0, hpw, hpw * 0.62)], "pants", (x0, hip_y, 0.0))
    for side in (-1, 1):
        # chân: đùi, cẳng, giày
        thigh = leg_len * 0.5
        shin = leg_len - thigh - ankle
        hx = x0 + side * hpw * 0.5
        r = 0.075 * t * (H / 1.85) ** 0.5
        loft(bm, [(0.0, r * 1.5, r * 1.5), (-thigh * 0.4, r * 1.55, r * 1.5), (-thigh, r * 1.05, r * 1.05)], "pants", (hx, hip_y, 0.0))
        loft(bm, [(0.0, r * 1.05, r * 1.05), (-shin * 0.3, r * 1.15, r * 1.15), (-shin, r * 0.75, r * 0.75)], "pants", (hx, hip_y - thigh, 0.0))
        fl = 0.13 * H
        loft(bm, [(0.0, r * 0.8, r * 0.8), (ankle * 0.9, r * 0.8, r * 0.8)], "shoe", (hx, ankle, 0.0))
        loft(bm, [(0.0, r * 0.95, fl * 0.5), (ankle * 0.9, r * 0.9, fl * 0.5)], "shoe", (hx, 0.0, -fl * 0.25))
        # tay: vai → khuỷu → cổ tay → bàn tay
        al = armh * H
        up, lo = al * 0.46, al * 0.4
        ax = x0 + side * (shw * 0.98 + 0.03)
        ar = 0.05 * t * (H / 1.85) ** 0.5
        ay = sh_y - 0.03
        ang = -side * 5.0
        loft(bm, [(0.0, ar * 1.4, ar * 1.4), (-up * 0.4, ar * 1.5, ar * 1.5), (-up, ar * 1.0, ar * 1.0)], "shirt", (ax, ay, 0.0), (0, 0, ang))
        ex = ax + math.sin(math.radians(-ang)) * up * -1 * -1
        ex = ax - math.sin(math.radians(ang)) * up
        ey = ay - math.cos(math.radians(ang)) * up
        loft(bm, [(0.0, ar * 1.0, ar * 1.0), (-lo * 0.3, ar * 1.05, ar * 1.05), (-lo, ar * 0.7, ar * 0.7)], "skin", (ex, ey, 0.0), (0, 0, ang))
        wx = ex - math.sin(math.radians(ang)) * lo
        wy = ey - math.cos(math.radians(ang)) * lo
        ball(bm, (wx, wy - ar * 0.9, 0.0), ar * 1.1, "skin", (0.8, 1.2, 0.8))
    return bm


def main():
    bpy.ops.wipe_all = None
    for o in list(bpy.data.objects):
        bpy.data.objects.remove(o, do_unlink=True)
    mats = {}
    for k, c in COL.items():
        m = bpy.data.materials.new("pr_" + k)
        m.use_nodes = True
        bsdf = m.node_tree.nodes["Principled BSDF"]
        bsdf.inputs["Base Color"].default_value = (*[x ** 2.2 for x in c], 1.0)
        bsdf.inputs["Roughness"].default_value = 0.8
        mats[k] = m
    res = []
    for i, (name, H, heads, legs, shw, wsw, hpw, limb, armh) in enumerate(VARIANTS):
        bm = figure(name, H, heads, legs, shw, wsw, hpw, limb, armh, 0.0)
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        me = bpy.data.meshes.new(name)
        bm.to_mesh(me)
        bm.free()
        for k in ROLES:
            me.materials.append(mats[k])
        ob = bpy.data.objects.new(name, me)
        bpy.context.scene.collection.objects.link(ob)
        ob.location = g((2.4 - i * 1.6, 0.0, 0.0))      # xếp ngang trục x Godot
        res.append((name, len(me.polygons)))
    path = os.path.join(OUT_DIR, "proportions.glb")
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", export_apply=True, export_yup=True)
    print({"out": path, "figures": res})


main()
