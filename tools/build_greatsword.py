"""Dựng model Đại kiếm (.glb) chuẩn socket hand_right (+Y dọc lưỡi, +Z lên) cho Redliner."""
import math
import sys
import bpy
import bmesh
from mathutils import Matrix


def clear_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def make_mat(name, color, metallic=0.85, roughness=0.35):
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


def build_blade(mat_steel, mat_edge):
    bm = bmesh.new()
    # Các lát cắt dọc trục Y: (y, half_width, half_thick, edge_width)
    sections = [
        (0.14, 0.088, 0.018, 0.024),
        (0.35, 0.092, 0.017, 0.025),
        (0.95, 0.084, 0.015, 0.024),
        (1.38, 0.072, 0.012, 0.022),
        (1.60, 0.002, 0.002, 0.002),
    ]
    rings = []
    for y, hw, ht, ew in sections:
        iw = max(hw - ew, 0.001)
        # 6 điểm tạo mặt cắt lục giác dẹt (sống giữa dày, 2 mép lưỡi sắc)
        pts = [
            (0.0, y, ht),
            (iw, y, ht * 0.72),
            (hw, y, 0.0),
            (iw, y, -ht * 0.72),
            (0.0, y, -ht),
            (-iw, y, -ht * 0.72),
            (-hw, y, 0.0),
            (-iw, y, ht * 0.72),
        ]
        rings.append([bm.verts.new(p) for p in pts])

    for i in range(len(rings) - 1):
        r0, r1 = rings[i], rings[i + 1]
        n = len(r0)
        for j in range(n):
            jn = (j + 1) % n
            f = bm.faces.new((r0[j], r0[jn], r1[jn], r1[j]))
            f.material_index = 1 if j in (1, 2, 5, 6) else 0

    mesh = bpy.data.meshes.new("Blade")
    bm.normal_update()
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new("Blade", mesh)
    obj.data.materials.append(mat_steel)
    obj.data.materials.append(mat_edge)
    bpy.context.collection.objects.link(obj)


def build_guard(mat_guard):
    bm = bmesh.new()
    # Chắn tay chữ V nhẹ ôm gốc lưỡi (y = 0.09..0.16)
    segs = [
        (-0.20, 0.17, 0.024, 0.028),
        (-0.10, 0.125, 0.028, 0.036),
        (0.0, 0.115, 0.034, 0.042),
        (0.10, 0.125, 0.028, 0.036),
        (0.20, 0.17, 0.024, 0.028),
    ]
    rings = []
    for x, yc, hy, hz in segs:
        pts = [
            (x, yc - hy, hz),
            (x, yc + hy, hz),
            (x, yc + hy, -hz),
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


def build_grip_and_pommel(mat_leather, mat_guard):
    bm_g = bmesh.new()
    bmesh.ops.create_cone(
        bm_g,
        cap_ends=True,
        segments=10,
        radius1=0.025,
        radius2=0.028,
        depth=0.35,
        matrix=Matrix.Translation((0.0, -0.085, 0.0)) @ Matrix.Rotation(math.pi * 0.5, 4, 'X')
    )
    add_mesh_obj("Grip", bm_g, mat_leather)

    bm_p = bmesh.new()
    bmesh.ops.create_icosphere(bm_p, subdivisions=1, radius=0.046)
    for v in bm_p.verts:
        v.co.y = v.co.y * 1.25 - 0.285
        v.co.z *= 0.85
    add_mesh_obj("Pommel", bm_p, mat_guard)


def main():
    out = sys.argv[sys.argv.index("--") + 1] if "--" in sys.argv else "assets/items/greatsword.glb"
    clear_scene()
    mat_steel = make_mat("SteelDark", (0.16, 0.17, 0.20), metallic=0.88, roughness=0.38)
    mat_edge = make_mat("SteelEdge", (0.58, 0.61, 0.66), metallic=0.92, roughness=0.22)
    mat_guard = make_mat("GuardBronze", (0.36, 0.29, 0.18), metallic=0.85, roughness=0.32)
    mat_leather = make_mat("GripLeather", (0.12, 0.07, 0.04), metallic=0.05, roughness=0.82)

    build_blade(mat_steel, mat_edge)
    build_guard(mat_guard)
    build_grip_and_pommel(mat_leather, mat_guard)

    # Chuyển từ quy ước Y-dọc (Godot) sang Z-dọc (Blender) để glTF Y-up xuất đúng +Y dọc lưỡi kiếm.
    rot = Matrix.Rotation(math.pi * 0.5, 4, 'X')
    for obj in bpy.context.scene.objects:
        if obj.type == 'MESH':
            obj.data.transform(rot)

    bpy.ops.export_scene.gltf(filepath=out, export_format="GLB", export_apply=True)
    print("Exported:", out)


if __name__ == "__main__":
    main()
