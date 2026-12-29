"""Dựng model Đại kiếm kiểu Demon-Slayer (Asta - Black Clover) chuẩn socket hand_right (+Y dọc lưỡi, +Z lên)."""
import math
import sys
import bpy
import bmesh
from mathutils import Matrix


def clear_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def make_mat(name, color, metallic=0.85, roughness=0.45):
    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    if bsdf:
        bsdf.inputs["Base Color"].default_value = (*color, 1.0)
        bsdf.inputs["Metallic"].default_value = metallic
        bsdf.inputs["Roughness"].default_value = roughness
    return mat


def add_mesh_obj(name, bm, mat):
    mesh = bpy.data.meshes.new(name)
    bm.normal_update()
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new(name, mesh)
    obj.data.materials.append(mat)
    bpy.context.collection.objects.link(obj)
    return obj


def _blade_profile(y, hw, ht, ew, notch_r=0.0, notch_l=0.0):
    """Mặt cắt 10 điểm: sống giữa có rãnh fuller lõm nhẹ, hai mép lưỡi dày dặn kèm vết mẻ chiến trận."""
    iw = max(hw - ew, 0.004)
    hr = hw - notch_r
    hl = hw - notch_l
    fuller_d = ht * (0.62 if 0.22 <= y <= 1.24 else 1.0)
    return [
        (0.0, y, fuller_d),              # 0: sống giữa trước (fuller)
        (iw * 0.45, y, ht),              # 1: gờ sống phải trước
        (iw, y, ht * 0.72),              # 2: vai lưỡi phải trước
        (hr, y, 0.0),                    # 3: mép sắc phải (có vết mẻ)
        (iw, y, -ht * 0.72),             # 4: vai lưỡi phải sau
        (iw * 0.45, y, -ht),             # 5: gờ sống phải sau
        (0.0, y, -fuller_d),             # 6: sống giữa sau (fuller)
        (-iw * 0.45, y, -ht),            # 7: gờ sống trái sau
        (-iw, y, -ht * 0.72),            # 8: vai lưỡi trái sau
        (-hl, y, 0.0),                   # 9: mép sắc trái (có vết mẻ)
        (-iw, y, ht * 0.72),             # 10: vai lưỡi trái trước
        (-iw * 0.45, y, ht),             # 11: gờ sống trái trước
    ]


def build_blade(mat_core, mat_edge):
    bm = bmesh.new()
    uv_layer = bm.loops.layers.uv.new("UVMap")
    # (y, half_width, half_thick, edge_width, notch_right, notch_left)
    # Bản đại kiếm rộng ~0.29 m, giữ mũi tại y=1.62 khớp collider & trail.
    sections = [
        (0.12, 0.132, 0.025, 0.032, 0.000, 0.000),
        (0.32, 0.144, 0.024, 0.034, 0.000, 0.000),
        (0.46, 0.145, 0.023, 0.034, 0.014, 0.000),  # vết mẻ mép phải 1
        (0.51, 0.144, 0.023, 0.034, 0.000, 0.000),
        (0.76, 0.140, 0.021, 0.032, 0.000, 0.016),  # vết mẻ mép trái 1
        (0.81, 0.139, 0.021, 0.032, 0.000, 0.000),
        (1.08, 0.132, 0.019, 0.030, 0.015, 0.000),  # vết mẻ mép phải 2
        (1.13, 0.130, 0.019, 0.030, 0.000, 0.000),
        (1.36, 0.118, 0.016, 0.028, 0.000, 0.000),
        (1.48, 0.088, 0.012, 0.024, 0.000, 0.000),
        (1.62, 0.004, 0.003, 0.002, 0.000, 0.000),
    ]
    rings = []
    ring_v = []
    for y, hw, ht, ew, nr, nl in sections:
        pts = _blade_profile(y, hw, ht, ew, nr, nl)
        rings.append([bm.verts.new(p) for p in pts])
        ring_v.append(max(0.0, min(1.0, (y - 0.12) / (1.62 - 0.12))))

    # U cho mỗi đỉnh mặt cắt (0 ở sống giữa, 1 ở mép sắc)
    u_coords = [0.0, 0.35, 0.72, 1.0, 0.72, 0.35, 0.0, 0.35, 0.72, 1.0, 0.72, 0.35]
    edge_faces = {2, 3, 8, 9}
    for i in range(len(rings) - 1):
        r0, r1 = rings[i], rings[i + 1]
        v0, v1 = ring_v[i], ring_v[i + 1]
        n = len(r0)
        for j in range(n):
            jn = (j + 1) % n
            f = bm.faces.new((r0[j], r0[jn], r1[jn], r1[j]))
            f.material_index = 1 if j in edge_faces else 0
            uvs = [
                (u_coords[j], v0),
                (u_coords[jn], v0),
                (u_coords[jn], v1),
                (u_coords[j], v1),
            ]
            for loop, uv in zip(f.loops, uvs):
                loop[uv_layer].uv = uv

    mesh = bpy.data.meshes.new("Blade")
    bm.normal_update()
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new("Blade", mesh)
    obj.data.materials.append(mat_core)
    obj.data.materials.append(mat_edge)
    bpy.context.collection.objects.link(obj)


def build_guard(mat_guard):
    """Chắn tay cánh dơi dày bản kiểu Demon-Slayer Sword (y = 0.08..0.21)."""
    bm = bmesh.new()
    segs = [
        (-0.25, 0.19, 0.022, 0.022),
        (-0.18, 0.14, 0.032, 0.034),
        (-0.08, 0.115, 0.038, 0.044),
        (0.0, 0.110, 0.046, 0.052),
        (0.08, 0.115, 0.038, 0.044),
        (0.18, 0.14, 0.032, 0.034),
        (0.25, 0.19, 0.022, 0.022),
    ]
    rings = []
    for x, yc, hy, hz in segs:
        pts = [
            (x, yc - hy, hz),
            (x, yc + hy, hz * 0.85),
            (x, yc + hy, -hz * 0.85),
            (x, yc - hy, -hz),
        ]
        rings.append([bm.verts.new(p) for p in pts])
    for i in range(len(rings) - 1):
        r0, r1 = rings[i], rings[i + 1]
        for j in range(4):
            jn = (j + 1) % 4
            bm.faces.new((r0[j], r1[j], r1[jn], r0[jn]))
    bm.faces.new(rings[0][::-1])
    bm.faces.new(rings[-1])
    add_mesh_obj("Guard", bm, mat_guard)


def build_grip_and_pommel(mat_wrap, mat_guard):
    """Chuôi bọc vải tối màu có gờ quấn + đốc kiếm bát giác nặng."""
    bm_g = bmesh.new()
    rings_n = 7
    y_bot, y_top = -0.27, 0.085
    rings = []
    for k in range(rings_n):
        t = k / (rings_n - 1)
        y = y_bot + (y_top - y_bot) * t
        bulge = 0.003 * (1.0 if k % 2 == 1 else -0.4)
        rx = 0.027 + bulge
        rz = 0.032 + bulge
        pts = []
        for s in range(10):
            ang = math.tau * s / 10.0
            pts.append((math.cos(ang) * rx, y, math.sin(ang) * rz))
        rings.append([bm_g.verts.new(p) for p in pts])
    for i in range(len(rings) - 1):
        r0, r1 = rings[i], rings[i + 1]
        for j in range(10):
            jn = (j + 1) % 10
            bm_g.faces.new((r0[j], r0[jn], r1[jn], r1[j]))
    bm_g.faces.new(rings[0][::-1])
    bm_g.faces.new(rings[-1])
    add_mesh_obj("Grip", bm_g, mat_wrap)

    # Đốc kiếm hình khối vát nặng nề (pommel)
    bm_p = bmesh.new()
    bmesh.ops.create_cube(bm_p, size=1.0)
    for v in bm_p.verts:
        v.co.x *= 0.088
        v.co.y = v.co.y * 0.072 - 0.305
        v.co.z *= 0.070
    bmesh.ops.bevel(bm_p, geom=bm_p.edges[:], offset=0.016, segments=1, affect='EDGES')
    add_mesh_obj("Pommel", bm_p, mat_guard)


def main():
    out = sys.argv[sys.argv.index("--") + 1] if "--" in sys.argv else "assets/items/greatsword.glb"
    clear_scene()
    mat_core = make_mat("DemonSlayerCore", (0.045, 0.045, 0.055), metallic=0.68, roughness=0.68)
    mat_edge = make_mat("DemonSlayerEdge", (0.14, 0.145, 0.16), metallic=0.84, roughness=0.42)
    mat_guard = make_mat("DemonGuardBlack", (0.055, 0.05, 0.06), metallic=0.78, roughness=0.52)
    mat_wrap = make_mat("GripClothDark", (0.08, 0.035, 0.04), metallic=0.05, roughness=0.88)

    build_blade(mat_core, mat_edge)
    build_guard(mat_guard)
    build_grip_and_pommel(mat_wrap, mat_guard)

    # Chuyển từ quy ước Y-dọc (Godot) sang Z-dọc (Blender) để glTF Y-up xuất đúng +Y dọc lưỡi kiếm.
    rot = Matrix.Rotation(math.pi * 0.5, 4, 'X')
    for obj in bpy.context.scene.objects:
        if obj.type == 'MESH':
            obj.data.transform(rot)

    bpy.ops.export_scene.gltf(filepath=out, export_format="GLB", export_apply=True)
    print("Exported:", out)


if __name__ == "__main__":
    main()
