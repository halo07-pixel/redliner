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
from mathutils.bvhtree import BVHTree

OUT_DIR = os.environ.get("REDLINER_BODY_OUT", tempfile.gettempdir())
SUBDIV = int(os.environ.get("REDLINER_BODY_SUBDIV", "3"))
# Sao chép Global.RIG (shoulder / bulk), test_m44 kiểm tra khớp.
RIG = {"swordsman": (1.1, 1.1), "gunner": (0.78, 0.8), "elite": (1.25, 1.3), "rusher": (0.82, 0.85), "bomber": (1.0, 1.25), "titan": (1.2, 1.2)}
ROLE_COLORS = {"bd_cloth": (0.85, 0.85, 0.9), "bd_pants": (0.6, 0.6, 0.63), "bd_dark": (0.42, 0.42, 0.45), "bd_skin": (0.84, 0.68, 0.57), "bd_glow": (0.95, 0.95, 1.0),
               "bd_trim": (0.95, 0.9, 0.75), "bd_hair": (0.12, 0.09, 0.08), "bd_eye": (0.96, 0.96, 0.96), "bd_sole": (0.1, 0.1, 0.1)}
# vai trò nền theo loại: thân (áo lót / trần), tay, bàn tay
TORSO_ROLE = {"titan": "bd_skin"}
ARM_ROLE = {"titan": "bd_skin", "rusher": "bd_skin"}
HAND_ROLE = {"bomber": "bd_dark"}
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


def arm_dx(sw, b, y, hy=1.04):
    """Độ lệch ngang của lưới tay (không đổi xương): vai hẹp thì bàn tay nằm trong đùi nên lưới dính vào nhau và rách khi vung tay; xoè tay dần ra ngoài (tư thế chữ A nhẹ) cho tới sát cổ tay."""
    bl = min(b, 1.12)
    need = max(0.0, 0.12 + 0.1 * bl + 0.07 - 0.23 * sw)
    t = smooth01(((hy + 0.45) - y) / 0.45)
    return need * t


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
        N["fi_" + tag] = ((hd[0], hd[1] - 0.112, -0.006), (0.034 * b, 0.012 * b))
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
        E += [("shcen", "sh_" + tag), ("sh_" + tag, "bi_" + tag), ("bi_" + tag, "el_" + tag), ("el_" + tag, "fo_" + tag), ("fo_" + tag, "wr_" + tag), ("wr_" + tag, "ha_" + tag), ("ha_" + tag, "fi_" + tag), ("wr_" + tag, "tb_" + tag),
              ("pelvis", "hp_" + tag), ("hp_" + tag, "th_" + tag), ("th_" + tag, "kn_" + tag), ("kn_" + tag, "ca_" + tag), ("ca_" + tag, "ak_" + tag), ("ak_" + tag, "to_" + tag), ("ak_" + tag, "he_" + tag)]
    for n_ in list(N):
        if n_[:3] in ("sh_", "bi_", "el_", "fo_", "wr_", "ha_", "fi_", "tb_"):
            pos, rad = N[n_]
            side = -1 if n_.endswith("_l") else 1
            N[n_] = ((pos[0] + side * arm_dx(sw, bt, pos[1]), pos[1], pos[2]), rad)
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


def smooth01(t):
    t = max(0.0, min(1.0, t))
    return t * t * (3 - 2 * t)


def interp(table, y):
    """Nội suy tuyến tính bảng [(y, a, b...)] sắp y GIẢM DẦN; ngoài khoảng thì lấy đầu mút."""
    if y >= table[0][0]:
        return table[0][1:]
    for a, c in zip(table[:-1], table[1:]):
        if y >= c[0]:
            t = (a[0] - y) / (a[0] - c[0])
            return tuple(a[i] * (1 - t) + c[i] * t for i in range(1, len(a)))
    return table[-1][1:]


def nearest_w(seg, gp, only=None):
    """3 xương gần nhất; `only` = tiền tố xương cho phép (đồ ôm chân chỉ theo chân, đồ ôm tay chỉ theo tay: bàn tay đứng cạnh giày/đùi không kéo nhầm)."""
    ds = sorted(((seg_dist(gp, *seg[jn]), jn) for jn in seg if only is None or jn.startswith(only)))[:3]
    hip_zone = abs(gp[1] - 1.04) < 0.22                   # vùng hông: chuyển trọng số mềm hơn để thân/đùi không rách khi gập hông mạnh
    ex_, off = 6, 0.012
    ws = [1.0 / (d + off) ** ex_ for d, _ in ds]
    tot = sum(ws)
    return [(jn, w / tot) for (d, jn), w in zip(ds, ws)]


def loose_w(seg, j, gp):
    """Vải rộng (áo choàng/váy/áo khoác): trên eo theo xương gần nhất; dưới eo bám hông, càng thấp càng theo đùi/cẳng chân theo bên trái/phải (nửa váy)."""
    hy = j["hips"][1]
    t = smooth01((hy + 0.05 - gp[1]) / 0.4)
    sp = smooth01((gp[1] - (hy + 0.02)) / 0.2)               # áo ngoài chỉ theo hông/thân (không theo tay -> không bị kéo rách khi giơ tay)
    base = [("spine", sp), ("hips", 1.0 - sp)]
    if t <= 0.0:
        return base
    u = smooth01((hy - 0.5 - gp[1]) / 0.35)
    side = max(0.0, min(1.0, 0.5 + gp[0] / 0.4))          # 0 = trái ... 1 = phải
    leg = 0.5 * t
    sk = {"hips": 1.0 - leg}
    for tag, share in (("l", 1.0 - side), ("r", side)):
        sk["hip_" + tag] = leg * share            # tối đa 4 ảnh hưởng (hips, spine, hip_l, hip_r): glTF chỉ giữ 4, thừa sẽ rách vải
    out = {}
    for jn, w in base:
        out[jn] = out.get(jn, 0.0) + w * (1 - t)
    for jn, w in sk.items():
        out[jn] = out.get(jn, 0.0) + w * t
    return list(out.items())


def build(kind):
    sw, b = RIG[kind]
    j, N, E = graph(sw, b)
    hy = j["hips"][1]
    bt = b
    bl = min(b, 1.12)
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
    TORSO = [(hy + 0.5, 0.075, 0.07), (hy + 0.44, 0.15 * sw, 0.115 * bt), (hy + 0.34, 0.2 * sw, 0.145 * bt), (hy + 0.17, 0.135 * sw, 0.105 * bt), (hy - 0.02, 0.15 * sw, 0.115 * bt), (hy - 0.2, 0.15 * sw, 0.115 * bt)]

    def in_torso(gp):
        """Điểm nằm trong khối thân (kể cả phần dính vai/hông): chỉ theo hông/thân, không theo tay, để cánh tay vung không kéo rách mặt hông."""
        return hy - 0.04 < gp[1] < hy + 0.44 and abs(gp[0]) < 0.9 * interp(TORSO, gp[1])[0]

    seg = bone_segments(j)
    torso_role = TORSO_ROLE.get(kind, "bd_trim")
    arm_role = ARM_ROLE.get(kind, "bd_cloth")
    hand_role = HAND_ROLE.get(kind, "bd_skin")
    # vai trò nền theo vị trí: đầu/cổ = da; bàn tay = da/găng; bàn chân = tối; chân = quần; thân = áo lót; tay = áo
    for poly in me2.polygons:
        c = poly.center
        gp = (c.x, c.z, -c.y)                  # Blender -> Godot
        near = min(seg, key=lambda jn: seg_dist(gp, *seg[jn]))
        if in_torso(gp) and near.startswith(("shoulder_", "elbow_", "hand_")):
            near = "spine"
        if near == "head" or gp[1] > hy + 0.52:
            role = "bd_skin"
        elif near.startswith("hand_"):
            role = hand_role
        elif near.startswith("ankle_") or gp[1] < j["ankle_l"][1] + 0.07:
            role = "bd_dark"
        elif near.startswith(("shoulder_", "elbow_")):
            role = arm_role
        elif gp[1] < hy + 0.06:                 # đường quần thẳng ngang (không theo xương nên không răng cưa)
            role = "bd_pants"
        else:
            role = torso_role
        poly.material_index = ROLES.index(role)
        poly.use_smooth = True

    bm = bmesh.new()
    bm.from_mesh(me2)
    body_bvh = BVHTree.FromBMesh(bm)
    ex_w = {}                                   # BMVert -> [(xương, trọng số)] cho phần thêm vào; thân gốc dùng công thức gần nhất

    def front_z(x, y):
        """z (Godot) của mặt trước đầu tại (x, y): bắn tia từ trong đầu ra phía -z."""
        hit = body_bvh.ray_cast(Vector(g((x, y, 0.0))), Vector(g((0, 0, -1))))
        return -hit[0].y if hit[0] is not None else -0.1

    def add_faces(verts, role, wfn):
        for v in verts:
            if v not in ex_w:
                ex_w[v] = wfn
        for v in verts:
            for f in v.link_faces:
                f.material_index = ROLES.index(role)
                f.smooth = True

    def ell(c, r, role, wfn="head", u=14, v=9, roll=0.0):
        """Ellipsoid mượt (mắt, mũi, tai, cằm...). c, r theo Godot; roll = nghiêng quanh trục trước-sau (độ)."""
        m = Matrix.Translation(Vector(g(c))) @ Matrix.Rotation(math.radians(-roll), 4, "Y") @ Matrix.Diagonal(Vector((r[0], r[2], r[1], 1.0)))
        ret = bmesh.ops.create_uvsphere(bm, u_segments=u, v_segments=v, radius=1.0, matrix=m)
        add_faces(ret["verts"], role, wfn)

    def stack(st, role_of, wfn, n=48, folds=8, phase=0.0, hem=0.0, hem_k=6, skip=None, cap=False):
        """Chồng vòng elip theo trục đứng: st = [dict(y, rx, rz, cx=0, cz=0, amp=0, wv=0)]; nếp gấp = sin(folds*θ) * amp; gấu lượn = hem * wv.
        θ = 0 ở phía trước (-z). role_of(i) = vai trò dải i (giữa vòng i và i+1). skip(i, kθ) bỏ mặt (khe hở/mở trước)."""
        rings = []
        for sdef in st:
            ring = []
            for k in range(n):
                th = 2 * math.pi * k / n
                f = 1.0 + sdef.get("amp", 0.0) * math.sin(folds * th + phase)
                x = sdef.get("cx", 0.0) + sdef["rx"] * f * math.sin(th)
                z = sdef.get("cz", 0.0) - sdef["rz"] * f * math.cos(th)
                y = sdef["y"] - hem * sdef.get("wv", 0.0) * (0.5 + 0.5 * math.sin(hem_k * th + 1.3))
                ring.append(bm.verts.new(g((x, y, z))))
            rings.append(ring)
        made = []
        for i in range(len(rings) - 1):
            a, c2 = rings[i], rings[i + 1]
            ctr = Vector((0, 0, 0))
            for v in a:
                ctr += v.co
            ctr /= n
            for k in range(n):
                k2 = (k + 1) % n
                if skip is not None and skip(i, (k + 0.5) * 2 * math.pi / n, st[i]):
                    continue
                f = bm.faces.new([a[k], a[k2], c2[k2], c2[k]])
                f.material_index = ROLES.index(role_of(i))
                f.smooth = True
                made.append((f, ctr))
        if cap:
            f = bm.faces.new(rings[0])
            f.material_index = ROLES.index(role_of(0))
            f.smooth = True
            made.append((f, None))
        bm.normal_update()
        for f, ctr in made:
            if ctr is None:
                if f.normal.z < 0:
                    f.normal_flip()
            else:
                cc = f.calc_center_median()
                if (Vector((cc.x - ctr.x, cc.y - ctr.y, 0.0))).dot(f.normal) < 0:
                    f.normal_flip()
        for ring in rings:
            for v in ring:
                ex_w[v] = wfn
        return rings

    def ang(th):
        d = abs(th)
        return min(d, 2 * math.pi - d)

    # ---- bảng bán kính cơ thể (theo đồ thị) để áo ôm sát ----
    ARM = [(hy + 0.49, 0.062 * bl), (hy + 0.28, 0.068 * bl), (hy + 0.0, 0.048 * bl), (hy - 0.09, 0.05 * bl), (j["hand_l"][1] + 0.02, 0.038 * bl), (j["hand_l"][1] - 0.04, 0.04 * bl)]
    LEG = [(hy - 0.05, 0.093 * bl), (hy - 0.25, 0.098 * bl), (hy - 0.57, 0.064 * bl), (hy - 0.68, 0.072 * bl), (hy - 0.95, 0.05 * bl), (j["ankle_l"][1], 0.046 * bl)]
    ankle_y = j["ankle_l"][1]
    knee_y = j["knee_l"][1]

    def torso_ys(y_top, y_hem, m):
        return [y_top + (y_hem - y_top) * i / (m - 1) for i in range(m)]

    SKIP = os.environ.get("REDLINER_SKIP", "").split(",")

    def coat(y_top, y_hem, off, flare, amp, hem, folds, slit=0.0, slit_top=None, m=18, roles=("bd_cloth", "bd_trim"), trim_h=0.035, wfn="loose", front_only=False, glow_band=None):
        """Áo dài ôm thân rồi xoè dần xuống gấu: vòng elip, nếp gấp tăng dần về gấu, gấu lượn sóng, khe mở phía trước."""
        if "coat" in SKIP:
            return None
        st = []
        wst = hy - 0.02
        for y in torso_ys(y_top, y_hem, m):
            rx, rz = interp(TORSO, y)
            tt = smooth01((wst - y) / max(wst - y_hem, 0.05))
            rx += off + flare[0] * tt
            rz += off + flare[1] * tt
            st.append({"y": y, "rx": rx, "rz": rz, "amp": amp * smooth01((hy + 0.25 - y) / max(hy + 0.25 - y_hem, 0.1)), "wv": tt})
        last = dict(st[-1])
        last["y"] = st[-1]["y"] - trim_h
        last["amp"] = st[-1]["amp"]
        last["wv"] = 1.0
        st[-1] = dict(st[-1], wv=1.0)
        st.append(last)
        sp = slit_top if slit_top is not None else hy + 0.3

        def skip(i, th, sd):
            if front_only:
                return ang(th) > 0.9 and ang(th) < 2.2
            return slit > 0 and sd["y"] < sp and ang(th) < slit

        return stack(st, lambda i: roles[1] if i == len(st) - 2 else roles[0], wfn_obj(wfn), hem=hem, folds=folds, skip=skip)

    def wfn_obj(w):
        return w

    def sleeves(flare, role="bd_cloth", trim="bd_trim", y_end=None, off=0.014, trim_h=0.04, folds=6, amp=0.03):
        if "sleeves" in SKIP:
            return
        for tag, side in (("l", -1), ("r", 1)):
            sh = j["shoulder_" + tag]
            yb = j["hand_" + tag][1] + 0.03 if y_end is None else y_end
            st = []
            for y in torso_ys(sh[1] + 0.05, yb, 12):
                r = interp(ARM, y)[0] + off
                tt = smooth01((sh[1] - 0.2 - y) / max(sh[1] - 0.2 - yb, 0.05))
                r += flare * tt
                top = smooth01((sh[1] + 0.05 - y) / 0.07)             # đầu vai thon lại (không vuông)
                r *= 0.55 + 0.45 * top
                st.append({"y": y, "cx": sh[0] - side * 0.02 * (1 - top) + side * arm_dx(sw, bt, y), "rx": r, "rz": r, "amp": amp * tt})
            st.append(dict(st[-1], y=yb - trim_h))
            stack(st, lambda i: trim if i == len(st) - 2 else role, "arms", n=24, folds=folds)

    def legs(off0, off_knee, off_hem, role="bd_pants", trim="bd_trim", y_top=None, y_hem=None, folds=7, amp=0.04, trim_h=0.04, hem=0.0):
        for tag, side in (("l", -1), ("r", 1)):
            cx = j["hip_" + tag][0]
            yt = hy - 0.03 if y_top is None else y_top
            yb = ankle_y + 0.12 if y_hem is None else y_hem
            st = []
            for y in torso_ys(yt, yb, 14):
                r = interp(LEG, y)[0]
                tk = smooth01((yt - y) / max(yt - knee_y, 0.05))
                tb = smooth01((knee_y - y) / max(knee_y - yb, 0.05))
                r += off0 + (off_knee - off0) * tk + (off_hem - off_knee) * tb
                st.append({"y": y, "cx": cx, "rx": r, "rz": r, "amp": amp * tk, "wv": tb})
            st.append(dict(st[-1], y=yb - trim_h))
            stack(st, lambda i: trim if i == len(st) - 2 else role, "legs", n=28, folds=folds, hem=hem)

    def boots(top_off, role="bd_dark", trim="bd_trim", top=None, flare=0.02, trim_h=0.035):
        if "boots" in SKIP:
            return
        for tag in ("l", "r"):
            cx = j["ankle_" + tag][0]
            yt = knee_y - 0.16 if top is None else top
            st = []
            for y in torso_ys(yt, ankle_y + 0.02, 8):
                r = interp(LEG, y)[0] + 0.012
                tt = smooth01((yt - y) / 0.12)
                st.append({"y": y, "cx": cx, "rx": r + flare * (1 - tt) + top_off * 0.0, "rz": r + flare * (1 - tt) + 0.008, "cz": 0.004})
            st.append(dict(st[-1], y=st[-1]["y"] - 0.0))
            rings_ = stack(st[:-1], lambda i: role, "legs", n=24)
            if trim:
                t2 = [dict(st[0], y=yt + 0.0), dict(st[0], y=yt - trim_h)]
                for d in t2:
                    d["rx"] += 0.012
                    d["rz"] += 0.012
                stack(t2, lambda i: trim, "legs", n=24)

    def bands(joint_tag_y, role, h=0.05, off=0.014, which="arm", n=20):
        for tag in ("l", "r"):
            if which == "arm":
                cx = j["shoulder_" + tag][0]
                f = lambda y: interp(ARM, y)[0]
            else:
                cx = j["hip_" + tag][0]
                f = lambda y: interp(LEG, y)[0]
            st = [{"y": joint_tag_y + h / 2 - h * i / 2.0, "cx": cx + (1 if tag == "r" else -1) * (arm_dx(sw, bt, joint_tag_y) if which == "arm" else 0.0), "rx": f(joint_tag_y) + off + (0.008 if i in (0, 2) else 0.0), "rz": f(joint_tag_y) + off + (0.008 if i in (0, 2) else 0.0)} for i in range(3)]
            stack(st, lambda i: role, "arms" if which == "arm" else "legs", n=n)

    def belt(y0, y1, off, role="bd_pants", rzx=1.0):
        st = []
        for y in (y1, (y0 + y1) / 2, y0):
            rx, rz = interp(TORSO, y)
            st.append({"y": y, "rx": rx + off, "rz": (rz + off) * rzx})
        stack(st, lambda i: role, "loose", n=40)

    def hair(kind_hair, extra=0.0, front_deg=62.0, drop=0.0, role="bd_hair", wfn="head"):
        """Mũ tóc / mũ trùm liền: vòng elip bao đầu, chừa khoảng hở ở mặt (chân tóc cong xuống thái dương); `drop` kéo vạt phía sau xuống vai (mũ trùm)."""
        hc = hy + 0.69
        n = 36
        front = math.radians(front_deg)
        st = []
        ys = [hc + 0.135, hc + 0.12, hc + 0.095, hc + 0.06, hc + 0.025, hc - 0.01, hc - 0.045, hc - 0.085]
        if drop > 0:
            ys += [hc - 0.085 - drop * 0.5, hc - 0.085 - drop]
        for y in ys:
            t = (y - hc) / 0.125
            e = math.sqrt(max(0.0, 1 - min(t, 1.0) ** 2)) if t > 0 else 1.0
            rx = 0.108 * e + 0.011 + extra if t < 0.97 else 0.004
            rz = 0.12 * e + 0.011 + extra if t < 0.97 else 0.004
            if y < hc - 0.04 and y >= hc - 0.085:
                rx -= 0.008 * smooth01((hc - 0.04 - y) / 0.045)
                rz -= 0.012 * smooth01((hc - 0.04 - y) / 0.045)
            if y < hc - 0.085:
                rx = 0.1 + extra + 0.06 * smooth01((hc - 0.085 - y) / drop)
                rz = 0.1 + extra + 0.05 * smooth01((hc - 0.085 - y) / drop)
            st.append({"y": y, "rx": rx, "rz": rz, "cz": 0.006})

        def skip(i, th, sd):
            line = hc + 0.07 - 0.055 * smooth01(ang(th) / front) + (0.01 if extra > 0 else 0.0)
            return ang(th) < front and sd["y"] < line and sd["y"] >= hc - 0.1

        stack(st, lambda i: role, wfn, n=n, skip=skip, cap=True)
        return hc

    def face():
        hc = hy + 0.69
        zs = lambda x, y: front_z(x, y)
        s_ = 1.15 if kind == "titan" else 1.0
        for ex in (-1.0, 1.0):
            x = 0.037 * ex
            z = zs(x, hc + 0.004)
            ell((x, hc + 0.004, z + 0.003), (0.0135, 0.009, 0.009), "bd_eye")
            ell((x, hc + 0.004, z - 0.004), (0.0062, 0.0062, 0.0035), "bd_hair")
            zb = zs(x, hc + 0.028)
            ell((0.036 * ex, hc + 0.025, zb + 0.002), (0.028 * s_, 0.007 * s_, 0.009), "bd_hair", roll=-9 * ex)                  # lông mày
            ell((0.042 * ex, hc + 0.02, zb + 0.002), (0.03, 0.008, 0.008), "bd_skin", roll=-6 * ex)                            # gờ mày
            ell((0.103 * ex, hc - 0.005, 0.002), (0.008, 0.02, 0.013), "bd_skin")                                              # tai
        zn = zs(0.0, hc - 0.008)
        ell((0.0, hc - 0.008, zn + 0.002), (0.0075, 0.02, 0.01), "bd_skin")                                                    # sống mũi
        ell((0.0, hc - 0.03, zn - 0.003), (0.0105, 0.008, 0.01), "bd_skin")                                                   # chóp mũi
        for ex in (-1.0, 1.0):
            ell((0.009 * ex, hc - 0.032, zn), (0.0055, 0.005, 0.007), "bd_skin")                                         # cánh mũi
        zm = zs(0.0, hc - 0.058)
        ell((0.0, hc - 0.058, zm + 0.003), (0.022, 0.0045, 0.007), "bd_hair")                                                    # miệng
        ell((0.0, hc - 0.069, zm + 0.004), (0.013, 0.005, 0.006), "bd_skin")                                                    # môi dưới
        zj = zs(0.0, hc - 0.083)
        ell((0.0, hc - 0.083, zj + 0.008), (0.022, 0.014, 0.015), "bd_skin")                                                         # cằm
        if kind == "titan":
            ell((0.048, hc + 0.018, zs(0.048, hc + 0.018) + 0.002), (0.0055, 0.038, 0.006), "bd_hair", roll=14)                   # vết sẹo

    # ---- sculpt nhẹ đầu: hàm thon dần xuống cằm, thái dương/gò má đầy ----
    hc0 = hy + 0.69
    bm.verts.ensure_lookup_table()
    for v in bm.verts:
        gx, gy, gz = v.co.x, v.co.z, -v.co.y
        if abs(gx) < 0.16 and hc0 - 0.14 < gy < hc0 + 0.14 and abs(gz) < 0.16:
            jaw = smooth01((hc0 - 0.02 - gy) / 0.08)
            gx *= 1.0 - 0.16 * jaw
            if gz < 0:
                gz *= 1.0 + 0.05 * smooth01((gy - (hc0 - 0.05)) / 0.05) * (1 - smooth01((gy - hc0) / 0.06))
            v.co = Vector(g((gx, gy, gz)))
    body_bvh = BVHTree.FromBMesh(bm)

    # ---- tóc, mặt, giày, trang phục theo loại ----
    face()
    for tag in ("l", "r"):
        a = j["ankle_" + tag]
        b2 = bl
        ell((a[0], a[1] - 0.034, a[2] - 0.065), (0.058 * b2, 0.02, 0.165), "bd_sole", wfn="ankle", u=16, v=8)                                 # đế dày
        ell((a[0], a[1] - 0.028, a[2] + 0.032), (0.052 * b2, 0.024, 0.045), "bd_sole", wfn="ankle", u=12, v=7)                               # gót
    if kind == "swordsman":
        hair("long")
        for k in range(4):                                                                                                         # đuôi ngựa cong về sau
            pass
        hc = hy + 0.69
        tail = [(hc + 0.06, 0.012, 0.115, 0.034), (hc + 0.0, 0.0, 0.17, 0.042), (hc - 0.083, 0.0, 0.185, 0.038), (hc - 0.22, 0.0, 0.175, 0.03), (hc - 0.34, 0.0, 0.16, 0.018), (hc - 0.43, 0.0, 0.15, 0.004)]
        stack([{"y": y, "cx": 0.0, "cz": z, "rx": r, "rz": r} for y, _, z, r in tail], lambda i: "bd_hair", "head", n=14)
        coat(hy + 0.5, hy - 0.36, 0.02, (0.1, 0.08), 0.05, 0.035, 9, slit=0.26, slit_top=hy + 0.46, roles=("bd_cloth", "bd_trim"))
        belt(hy - 0.1, hy + 0.05, 0.05, "bd_pants")
        legs(0.025, 0.085, 0.07, role="bd_pants", trim="bd_trim", hem=0.02)
        sleeves(0.085, "bd_cloth", "bd_trim", folds=5, amp=0.04)
    elif kind == "gunner":
        hair("hood", extra=0.03, front_deg=55.0, drop=0.14, role="bd_pants")
        coat(hy + 0.5, hy - 0.55, 0.03, (0.1, 0.09), 0.05, 0.05, 11, slit=0.3, slit_top=hy + 0.46, roles=("bd_pants", "bd_cloth"))
        sleeves(0.006, "bd_cloth", "bd_trim", folds=4, amp=0.02)
        boots(0.0, "bd_dark", "bd_trim", top=knee_y - 0.02, flare=0.026)
    elif kind == "elite":
        hair("long")
        hc = hy + 0.69
        tail = [(hc - 0.05, 0.1, -0.02, 0.04), (hc - 0.15, 0.115, -0.02, 0.046), (hc - 0.3, 0.12, -0.03, 0.042), (hc - 0.46, 0.115, -0.05, 0.03), (hc - 0.6, 0.11, -0.07, 0.012), (hc - 0.66, 0.108, -0.08, 0.003)]
        stack([{"y": y, "cx": x, "cz": z, "rx": r, "rz": r} for y, x, z, r in tail], lambda i: "bd_hair", "head", n=14)
        coat(hy + 0.52, 0.13, 0.02, (0.2, 0.17), 0.05, 0.045, 10, slit=0.24, slit_top=hy - 0.02, m=22, roles=("bd_pants", "bd_glow"), trim_h=0.03)
        belt(hy - 0.08, hy + 0.04, 0.045, "bd_glow")
        sleeves(0.03, "bd_pants", "bd_glow", folds=5, amp=0.03, trim_h=0.03)
    elif kind == "rusher":
        coat(hy + 0.5, hy + 0.03, 0.025, (0.1, 0.08), 0.04, 0.03, 8, slit=0.15, slit_top=hy + 0.3, roles=("bd_pants", "bd_glow"))
        bands(hd_y := j["hand_l"][1] + 0.16, "bd_glow", 0.1, which="arm")
        bands(knee_y - 0.18, "bd_glow", 0.09, which="leg")
        boots(0.0, "bd_dark", "bd_glow", top=knee_y - 0.3, flare=0.012, trim_h=0.025)
    elif kind == "bomber":
        hair("hood", extra=0.04, front_deg=58.0, drop=0.12, role="bd_pants")
        coat(hy + 0.5, hy - 0.2, 0.04, (0.06, 0.05), 0.03, 0.02, 7, slit=0.0, roles=("bd_pants", "bd_trim"), trim_h=0.06)
        sleeves(0.03, "bd_pants", "bd_trim", folds=4, amp=0.02, trim_h=0.06, off=0.03)
        boots(0.0, "bd_dark", "bd_trim", top=knee_y - 0.06, flare=0.03, trim_h=0.05)
    elif kind == "titan":
        hair("crop")
        belt(hy - 0.14, hy + 0.1, 0.05, "bd_cloth")
        coat(hy - 0.02, hy - 0.4, 0.03, (0.04, 0.03), 0.03, 0.025, 6, roles=("bd_pants", "bd_trim"), front_only=True, trim_h=0.04)
        bands(j["hand_l"][1] + 0.16, "bd_dark", 0.12, which="arm")
        bands(knee_y - 0.18, "bd_dark", 0.1, which="leg")
        boots(0.0, "bd_dark", "bd_dark", top=knee_y - 0.3, flare=0.01, trim_h=0.0)

    bm.normal_update()
    bm.verts.index_update()
    bm.to_mesh(me2)
    # ---- armature 15 xương: không xoay lúc nghỉ (matrix chỉ tịnh tiến), cha-con như mannequin.gd ----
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
    # ---- trọng số ----
    for jn in j:
        ob.vertex_groups.new(name=jn)
    me2.update()
    for v in bm.verts:
        gp = (v.co.x, v.co.z, -v.co.y)
        mode = ex_w.get(v)
        if mode is None and in_torso(gp):
            sp_ = smooth01((gp[1] - (hy + 0.02)) / 0.2)
            ws = [("spine", sp_), ("hips", 1.0 - sp_)]
        elif mode is None or mode == "tight":
            ws = nearest_w(seg, gp)
            if mode is None and gp[1] < hy + 0.1:
                # vùng tay đứng cạnh hông/đùi: tay chỉ ảnh hưởng điểm nằm ngoài mép trong của tay, chân chỉ ảnh hưởng điểm trong khối đùi (không lai -> không có gai/dải căng)
                armx = 0.23 * sw + arm_dx(sw, bt, gp[1])
                allow_arm = abs(gp[0]) >= armx - 0.075 * bl - 0.01
                allow_leg = abs(gp[0]) <= 0.12 + 0.1 * bl + 0.01
                ws2 = [(jn, w) for jn, w in ws if (allow_arm or not jn.startswith(("shoulder_", "elbow_", "hand_"))) and (allow_leg or not jn.startswith(("hip_", "knee_", "ankle_")))]
                if not ws2:
                    ws2 = [("hips", 1.0)]
                tot_ = sum(w for _, w in ws2)
                ws = [(jn, w / tot_) for jn, w in ws2]
        elif mode == "loose":
            ws = loose_w(seg, j, gp)
        elif mode == "legs":
            ws = nearest_w(seg, gp, ("hip_", "knee_", "ankle_", "hips"))
        elif mode == "arms":
            ws = nearest_w(seg, gp, ("shoulder_", "elbow_", "hand_", "spine"))
        elif mode == "head":
            ws = [("head", 1.0)]
        elif mode == "ankle":
            ws = [("ankle_l" if gp[0] < 0 else "ankle_r", 1.0)]
        else:
            ws = nearest_w(seg, gp)
        for jn, w in ws:
            if w > 1e-4:
                ob.vertex_groups[jn].add([v.index], w, "REPLACE")
    if os.environ.get("REDLINER_DEBUG"):
        mixed = []
        for v in me2.vertices:
            gs = {ob.vertex_groups[g_.group].name: g_.weight for g_ in v.groups}
            arm_w = sum(w for n_, w in gs.items() if n_.startswith(("shoulder_", "elbow_", "hand_")))
            leg_w = sum(w for n_, w in gs.items() if n_.startswith(("hip_", "knee_", "ankle_")))
            if arm_w > 0.1 and leg_w > 0.1:
                mixed.append((round(v.co.x, 2), round(v.co.z, 2), round(arm_w, 2), round(leg_w, 2)))
        print("MIXED", kind, len(mixed), mixed[:12])
    bake_colors(me2, bm, hy)
    bm.free()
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
                              export_extras=False, export_texcoords=False, export_normals=True, export_vertex_color="ACTIVE")
    return {"kind": kind, "tris": sum(len(p.vertices) - 2 for p in me2.polygons), "out": path}


def bake_colors(me, bm, hy):
    """Màu đỉnh = tối sáng đã nướng: chắn sáng (AO) bằng tia bán cầu + chuyển sắc theo độ cao (tối dần về gấu/chân, sáng ở vai/đầu). Nhân với màu vật liệu trong game."""
    bm.normal_update()
    tree = BVHTree.FromBMesh(bm)
    dirs = []
    for i in range(10):                                         # 10 hướng phân bố đều trên bán cầu (Fibonacci), z = pháp tuyến
        zc = (i + 0.5) / 10.0
        r = math.sqrt(1 - zc * zc)
        a = i * 2.399963
        dirs.append(Vector((r * math.cos(a), r * math.sin(a), zc)))
    col = me.color_attributes.new("Col", "FLOAT_COLOR", "POINT")
    for v in bm.verts:
        n = v.normal.normalized() if v.normal.length > 1e-6 else Vector((0, 0, 1))
        t = n.cross(Vector((0, 0, 1)) if abs(n.z) < 0.9 else Vector((1, 0, 0))).normalized()
        bt_ = n.cross(t)
        hits = 0
        for d in dirs:
            wd = t * d.x + bt_ * d.y + n * d.z
            if tree.ray_cast(v.co + n * 0.004, wd, 0.2)[0] is not None:
                hits += 1
        ao = 1.0 - 0.55 * hits / len(dirs)
        y = v.co.z                                               # Blender z = Godot y
        grad = 0.78 + 0.22 * smooth01((y - 0.1) / (hy + 0.8))
        val = max(0.25, min(1.0, ao * grad * 1.08))
        col.data[v.index].color = (val, val, val, 1.0)


ONLY = os.environ.get("REDLINER_ONLY", "")
result = [build(k) for k in RIG if not ONLY or k == ONLY]
if __name__ == "__main__":
    print(result)
