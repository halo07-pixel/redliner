"""Dựng nhân vật mannequin (người mẫu khớp rời) bằng Blender và xuất ra .glb.

Chạy bằng Blender (không cần giao diện):
    blender -b --python tools/build_player.py -- assets/characters/player.glb
hoặc bằng module bpy:
    python tools/build_player.py assets/characters/player.glb

Quy ước:
- Đơn vị mét, cao 1.8 m, gốc tọa độ ở chân, nhân vật quay mặt về +Y (Blender).
  Khi xuất glTF (Y-up) mặt nhân vật quay về -Z, khớp với hướng "tiến" của Godot.
- Mỗi khối là một phần cứng gắn vào một xương. Riêng vùng sát khớp được pha
  trọng số mềm giữa hai xương (0.5/0.5 tại tâm khớp), nên khi gập khuỷu hay gối
  hai khối vẫn dính liền, không hở và không gãy gập.
- Với các xương thẳng đứng, xoay quanh trục X (euler.x) dương = vung ra trước (+Y).
  Với xương đi lên (cột sống, cổ, đầu) thì dương = ngả ra sau.
- Xương tay/chân/ngón chỉ xuống nên Z cục bộ = +Y thế giới: euler.z ÂM = xoè ra ngoài
  với xương bên L (L nằm ở +X, tức bên phải của nhân vật).
  Với ngón tay: euler.z dương = co vào lòng bàn tay với bên L (âm với bên R).
"""
import math
import sys

import os

import bpy  # phải import trước bmesh khi chạy bằng module bpy
import bmesh  # noqa: E402
from mathutils import Matrix, Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import anatomy  # noqa: E402

FPS = 30
# Cấu hình mật độ lưới mặc định cho Player (Gói 1C): cân đối ~22k-28k tam giác ở cự ly 2-10 m,
# dồn lưới mượt vào vùng vai/cổ/hông. Boss gọi use_legacy_rig() để giữ nguyên 54 xương & mật độ cũ.
PLAYER_RIG = True
SIDES_BODY = 44
SIDES_LIMB = 28
JOINT_SEGMENTS = 20
JOINT_RINGS = 12
REFINE = 3  # số vòng chèn thêm giữa hai vòng điều khiển (làm mượt biên dạng)
# Điêu khắc cơ bắp/nét mặt lên thân (boss tắt cờ này vì thay hình học riêng).
ANATOMY = True
JOINT_DARK = False  # False: khớp cùng màu thân (liền khối); True: khớp màu tối như mannequin cũ

COLOR_BODY = (0.80, 0.80, 0.82, 1.0)
COLOR_JOINT = (0.30, 0.31, 0.35, 1.0)

AX = 0.27  # độ lệch ngang của cánh tay (xa thân hơn để tay không bị khép)
LX = 0.095  # độ lệch ngang của chân
LEG_UP = 0.43  # chiều dài đùi
LEG_LO = 0.41  # chiều dài cẳng chân

# Ngón tay: (tên, lệch trước/sau y, độ dài từng đốt, bán kính). Lòng bàn tay hướng vào thân,
# ngón cái ở phía trước (+Y). Player dùng 2 đốt/ngón (20 xương ngón); Boss giữ bộ 28 xương cũ.
PALM_BOTTOM = 0.84
LEGACY_FINGERS = [
    ("Index", 0.030, (0.032, 0.024, 0.020), 0.0095),
    ("Middle", 0.010, (0.034, 0.028, 0.022), 0.0100),
    ("Ring", -0.010, (0.032, 0.026, 0.020), 0.0092),
    ("Pinky", -0.028, (0.026, 0.020, 0.018), 0.0085),
    ("Thumb", 0.047, (0.035, 0.030), 0.0115),
]
PLAYER_FINGERS = [
    ("Index", 0.030, (0.040, 0.036), 0.0095),
    ("Middle", 0.010, (0.044, 0.040), 0.0100),
    ("Ring", -0.010, (0.041, 0.037), 0.0092),
    ("Pinky", -0.028, (0.034, 0.030), 0.0085),
    ("Thumb", 0.047, (0.035, 0.030), 0.0115),
]
FINGERS = PLAYER_FINGERS
FINGER_START_Z = {"Thumb": 0.905}

# Điểm gắn đồ (không có lưới). Mỗi socket: (xương cha, đầu, đuôi). Trục Y của xương là trục
# chính của món đồ: với đầu/lưng/hông là hướng "lên"; với tay là hướng "ra trước", để thân
# vật cầm nằm ngang xuyên qua nắm tay (ngón co quanh nó).
# Lưu ý: hậu tố _L/_R của các xương khác là bên +X/-X; còn tên socket dùng bên giải phẫu của
# nhân vật (nhân vật quay mặt +Y nên bên phải của nhân vật là +X, tức xương _L).
HAND_GRIP_Y = 0.0  # vị trí trước/sau của trục nắm trong lòng bàn tay
HAND_GRIP_Z = 0.845  # độ cao trục nắm (ngay dưới đáy lòng bàn tay, trong vòng ngón co)
HAND_GRIP_IN = 0.025  # lệch vào phía thân so với tâm cổ tay
SOCKETS = {
    "Socket_Head": ("Head", (0.0, 0.005, 1.80), (0.0, 0.005, 1.90)),
    "Socket_Back": ("Chest", (0.0, -0.14, 1.30), (0.0, -0.14, 1.40)),
    "Socket_HandRight": ("Hand_L", (AX - HAND_GRIP_IN, HAND_GRIP_Y - 0.01, HAND_GRIP_Z),
                         (AX - HAND_GRIP_IN, HAND_GRIP_Y + 0.07, HAND_GRIP_Z)),
    "Socket_HandLeft": ("Hand_R", (-AX + HAND_GRIP_IN, HAND_GRIP_Y - 0.01, HAND_GRIP_Z),
                        (-AX + HAND_GRIP_IN, HAND_GRIP_Y + 0.07, HAND_GRIP_Z)),
    "Socket_HipRight": ("Hips", (0.19, 0.0, 0.95), (0.19, 0.0, 1.03)),
    "Socket_HipLeft": ("Hips", (-0.19, 0.0, 0.95), (-0.19, 0.0, 1.03)),
}


def _build_bones(include_clavicles_twist=True, fingers=None):
    fingers = fingers or PLAYER_FINGERS
    bones = {
        "Root": (None, (0, 0, 0), (0, 0, 0.1)),
        "Hips": ("Root", (0, 0, 0.93), (0, 0, 1.05)),
        "Spine": ("Hips", (0, 0, 1.05), (0, 0, 1.20)),
        "Chest": ("Spine", (0, 0, 1.20), (0, 0, 1.48)),
        "Neck": ("Chest", (0, 0, 1.48), (0, 0, 1.60)),
        "Head": ("Neck", (0, 0, 1.60), (0, 0, 1.80)),
    }
    for _s, _k in (("L", 1), ("R", -1)):
        arm_parent = "Chest"
        if include_clavicles_twist:
            bones[f"Clavicle_{_s}"] = ("Chest", (_k * 0.045, 0.015, 1.43), (_k * AX, 0.0, 1.45))
            arm_parent = f"Clavicle_{_s}"
        bones[f"UpperArm_{_s}"] = (arm_parent, (_k * AX, 0, 1.45), (_k * AX, 0, 1.18))
        if include_clavicles_twist:
            bones[f"UpperArmTwist_{_s}"] = (f"UpperArm_{_s}", (_k * AX, 0, 1.45), (_k * AX, 0, 1.315))
        bones[f"LowerArm_{_s}"] = (f"UpperArm_{_s}", (_k * AX, 0, 1.18), (_k * AX, 0, 0.93))
        if include_clavicles_twist:
            bones[f"ForearmTwist_{_s}"] = (f"LowerArm_{_s}", (_k * AX, 0, 1.055), (_k * AX, 0, 0.93))
        bones[f"Hand_{_s}"] = (f"LowerArm_{_s}", (_k * AX, 0, 0.93), (_k * AX, 0, PALM_BOTTOM))
        bones[f"UpperLeg_{_s}"] = ("Hips", (_k * LX, 0, 0.93), (_k * LX, 0, 0.50))
        bones[f"LowerLeg_{_s}"] = (f"UpperLeg_{_s}", (_k * LX, 0, 0.50), (_k * LX, 0, 0.09))
        bones[f"Foot_{_s}"] = (f"LowerLeg_{_s}", (_k * LX, 0, 0.09), (_k * LX, 0.10, 0.035))
        bones[f"Toe_{_s}"] = (f"Foot_{_s}", (_k * LX, 0.10, 0.035), (_k * LX, 0.19, 0.02))
        for _name, _y, _lens, _r in fingers:
            _z = FINGER_START_Z.get(_name, PALM_BOTTOM)
            _parent = f"Hand_{_s}"
            for _i, _l in enumerate(_lens, 1):
                _bn = f"{_name}{_i}_{_s}"
                bones[_bn] = (_parent, (_k * AX, _y, _z), (_k * AX, _y, _z - _l))
                _z -= _l
                _parent = _bn
    for _name, (_parent, _head, _tail) in SOCKETS.items():
        bones[_name] = (_parent, _head, _tail)
    return bones


def _compute_finger_bones(bones, fingers):
    names = {f[0] for f in fingers}
    return {n for n in bones if n.rsplit("_", 1)[0].rstrip("123") in names
            and n.rsplit("_", 1)[0][-1] in "123"}


BONES = _build_bones(include_clavicles_twist=True, fingers=PLAYER_FINGERS)
FINGER_BONES = _compute_finger_bones(BONES, FINGERS)


def use_legacy_rig():
    """Khôi phục bộ xương 54 gốc & mật độ cũ cho Boss (build_boss.py / build_boss_variants.py)."""
    global PLAYER_RIG, SIDES_BODY, SIDES_LIMB, JOINT_SEGMENTS, JOINT_RINGS, REFINE
    global FINGERS, BONES, FINGER_BONES
    PLAYER_RIG = False
    SIDES_BODY = 64
    SIDES_LIMB = 44
    JOINT_SEGMENTS = 32
    JOINT_RINGS = 18
    REFINE = 5
    FINGERS = LEGACY_FINGERS
    BONES = _build_bones(include_clavicles_twist=False, fingers=LEGACY_FINGERS)
    FINGER_BONES = _compute_finger_bones(BONES, LEGACY_FINGERS)


# Biên dạng thân (z, nửa rộng x, nửa sâu y, lệch y): vai/lưng rộng, eo thon, hông rộng vừa.
TORSO_CONTROL = [
    (0.82, .030, .030, 0.000), (0.85, .090, .070, 0.000), (0.88, .140, .105, 0.000), (0.93, .165, .118, -0.004),
    (0.99, .160, .114, 0.000), (1.05, .146, .106, 0.002), (1.10, .139, .100, 0.0035),
    (1.14, .136, .098, 0.005), (1.17, .142, .100, 0.006), (1.22, .1605, .1066, 0.0072),
    (1.26, .176, .1135, 0.0085), (1.31, .198, .124, 0.010),
    (1.38, .222, .134, 0.014), (1.44, .214, .128, 0.012), (1.48, .176, .108, 0.004),
    (1.50, .130, .090, 0.000), (1.52, .092, .072, 0.000),
]
TORSO_STEP = 0.014


def _torso_rings():
    pts = TORSO_CONTROL
    rings = []
    n = len(pts)
    for i in range(n - 1):
        p0, p1, p2, p3 = pts[max(i - 1, 0)], pts[i], pts[i + 1], pts[min(i + 2, n - 1)]
        steps = max(1, round((p2[0] - p1[0]) / TORSO_STEP))
        for j in range(steps):
            f = j / steps
            row = [p1[0] + (p2[0] - p1[0]) * f]
            for c in range(1, 4):
                a, b, c2, d = p0[c], p1[c], p2[c], p3[c]
                row.append(0.5 * ((2 * b) + (-a + c2) * f + (2 * a - 5 * b + 4 * c2 - d) * f * f
                                  + (-a + 3 * b - 3 * c2 + d) * f ** 3))
            rings.append((row[0], row[1], row[2], 0.0, row[3]))
    rings.append((pts[-1][0], pts[-1][1], pts[-1][2], 0.0, pts[-1][3]))
    return rings


TORSO_RINGS = _torso_rings()


# ---------------------------------------------------------------- mesh helpers
def smoothstep(t):
    t = max(0.0, min(1.0, t))
    return t * t * (3.0 - 2.0 * t)


def refine(rings, k):
    """Chèn k vòng giữa mỗi cặp vòng bằng nội suy Catmull-Rom để biên dạng tròn trịa hơn."""
    if k <= 0:
        return rings
    out = []
    n = len(rings)
    for i in range(n - 1):
        p0, p1 = rings[max(i - 1, 0)], rings[i]
        p2, p3 = rings[i + 1], rings[min(i + 2, n - 1)]
        out.append(p1)
        for j in range(1, k + 1):
            f = j / (k + 1)
            row = [p1[0] + (p2[0] - p1[0]) * f]  # vị trí nội suy tuyến tính
            for c in range(1, 5):
                a, b, c2, d = p0[c], p1[c], p2[c], p3[c]
                row.append(0.5 * ((2 * b) + (-a + c2) * f + (2 * a - 5 * b + 4 * c2 - d) * f * f
                                  + (-a + 3 * b - 3 * c2 + d) * f ** 3))
            out.append(tuple(row))
    out.append(rings[-1])
    return out


class MeshBuilder:
    def __init__(self):
        self.bm = bmesh.new()
        self.dvert = self.bm.verts.layers.deform.verify()
        self.group_index = {name: i for i, name in enumerate(BONES)}

    def _assign_weights(self, v, weights):
        items = sorted(((k, w) for k, w in weights.items() if w > 1e-4), key=lambda kv: -kv[1])[:4]
        total = sum(w for _, w in items)
        if total <= 1e-6:
            return
        for name, w in items:
            v[self.dvert][self.group_index[name]] = w / total

    def _weight(self, v, bone, blends, pos, weight_fn=None):
        if weight_fn is not None:
            self._assign_weights(v, weight_fn(v.co))
            return
        weights = {}
        total = 0.0
        for pivot, other, length in blends:
            d = abs(pos - pivot)
            if d < length:
                w = 0.5 * smoothstep(1.0 - d / length)
                weights[other] = weights.get(other, 0.0) + w
                total += w
        weights[bone] = max(0.0, 1.0 - total)
        self._assign_weights(v, weights)

    def _finish(self, faces, joint):
        for f in faces:
            f.material_index = 1 if joint else 0
            f.smooth = True

    def loft(self, bone, rings, sides, cx=0.0, axis="Z", blends=(), refine_level=None, joint=False,
             weight_fn=None):
        """Khối tròn dọc theo một trục.
        rings: (vị trí, bán kính a, bán kính b, tâm ngang, tâm dọc).
        blends: [(vị trí khớp, xương kia, độ dài vùng pha trộn)]."""
        bm = self.bm
        rings = refine(rings, REFINE if refine_level is None else refine_level)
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
                vert = bm.verts.new(co)
                self._weight(vert, bone, blends, pos, weight_fn=weight_fn)
                row.append(vert)
            ring_verts.append(row)
        faces = []
        for r in range(len(ring_verts) - 1):
            for i in range(sides):
                j = (i + 1) % sides
                faces.append(bm.faces.new((ring_verts[r][i], ring_verts[r][j],
                                           ring_verts[r + 1][j], ring_verts[r + 1][i])))
        faces.append(bm.faces.new(ring_verts[0][::-1]))
        faces.append(bm.faces.new(ring_verts[-1]))
        self._finish(faces, joint)

    def sphere(self, bone, center, radius, other=None, scale=(1, 1, 1),
               segments=None, rings=None, joint=True,
               blend_axis=None, blend_span=0.0):
        bm = self.bm
        before_v, before_f = set(bm.verts), set(bm.faces)
        segments = JOINT_SEGMENTS if segments is None else segments
        rings = JOINT_RINGS if rings is None else rings
        mat = Matrix.Translation(Vector(center)) @ Matrix.Diagonal((*scale, 1.0))
        bmesh.ops.create_uvsphere(bm, u_segments=segments, v_segments=rings,
                                  radius=radius, matrix=mat)
        c_vec = Vector(center)
        ax_dir = Vector(blend_axis).normalized() if (other and blend_axis and blend_span > 0.0) else None
        for v in [v for v in bm.verts if v not in before_v]:
            if other and ax_dir is not None:
                proj = (v.co - c_vec).dot(ax_dir)
                t = 0.08 + 0.84 * smoothstep(0.5 + proj / (2.0 * blend_span))
                v[self.dvert][self.group_index[bone]] = t
                v[self.dvert][self.group_index[other]] = 1.0 - t
            elif other:
                v[self.dvert][self.group_index[bone]] = 0.5
                v[self.dvert][self.group_index[other]] = 0.5
            else:
                v[self.dvert][self.group_index[bone]] = 1.0
        self._finish([f for f in bm.faces if f not in before_f], joint)

    def cap(self, bone, center, scale, plane_co, plane_no, lip=0.9,
            segments=56, rings=28, joint=True):
        """Mũ/chụp: nửa ellipsoid cắt phẳng (viền sạch, không giao nhau lởm chởm với thân),
        viền gập vào trong một chút tạo gờ."""
        bm = self.bm
        before_v, before_f, before_e = set(bm.verts), set(bm.faces), set(bm.edges)
        mat = Matrix.Translation(Vector(center)) @ Matrix.Diagonal((*scale, 1.0))
        bmesh.ops.create_uvsphere(bm, u_segments=segments, v_segments=rings, radius=1.0, matrix=mat)
        geom = ([v for v in bm.verts if v not in before_v] + [e for e in bm.edges if e not in before_e]
                + [f for f in bm.faces if f not in before_f])
        bmesh.ops.bisect_plane(bm, geom=geom, dist=1e-6, plane_co=plane_co, plane_no=plane_no,
                               clear_inner=True)
        new_v = [v for v in bm.verts if v not in before_v]
        new_f = [f for f in bm.faces if f not in before_f]
        rim = [e for e in {e for f in new_f for e in f.edges} if e.is_boundary]
        ret = bmesh.ops.extrude_edge_only(bm, edges=rim)
        c = Vector(center)
        n = Vector(plane_no).normalized()
        for g in ret["geom"]:
            if isinstance(g, bmesh.types.BMVert):
                g.co = c + ((g.co - n * 0.012) - c) * lip
        for v in [v for v in bm.verts if v not in before_v]:
            v[self.dvert][self.group_index[bone]] = 1.0
        self._finish([f for f in bm.faces if f not in before_f], joint)


def build_fingers(mb, side, ax):
    """Năm ngón tay, mỗi đốt là một khối nhỏ gắn cứng vào xương của đốt đó."""
    for name, y, lens, r in FINGERS:
        z = FINGER_START_Z.get(name, PALM_BOTTOM)
        for i, length in enumerate(lens, 1):
            last = i == len(lens)
            rings = [(z + 0.003, r * 0.85, r * 0.85, 0, y),
                     (z - length * 0.5, r, r, 0, y),
                     (z - length, r * (0.6 if last else 0.85), r * (0.6 if last else 0.85), 0, y)]
            mb.loft(f"{name}{i}_{side}", rings, 6, cx=ax, refine_level=0)
            z -= length


# Trang phục pháp sư (mũ trùm, khăn, đai, găng, ủng) — boss tắt cờ này vì dùng lại hàm dựng thân.
OUTFIT = True


def _chest_weight(co):
    z, ax = co.z, abs(co.x)
    side = "L" if co.x >= 0.0 else "R"
    w_spine = 0.5 * smoothstep(1.0 - abs(z - 1.22) / 0.09) if abs(z - 1.22) < 0.09 else 0.0
    w_neck = 0.45 * smoothstep((z - 1.46) / 0.07) if z > 1.46 else 0.0
    lat = smoothstep((ax - 0.10) / 0.12)
    vert = smoothstep((z - 1.31) / 0.11) * (1.0 - 0.5 * smoothstep((z - 1.48) / 0.04))
    w_clav = 0.72 * lat * vert
    w_chest = max(0.05, 1.0 - w_spine - w_neck - w_clav)
    return {"Chest": w_chest, "Spine": w_spine, "Neck": w_neck, f"Clavicle_{side}": w_clav}


def _cape_weight(co):
    z, ax = co.z, abs(co.x)
    side = "L" if co.x >= 0.0 else "R"
    lat = smoothstep((ax - 0.12) / 0.14)
    w_clav = 0.68 * lat * smoothstep((1.53 - z) / 0.08)
    w_ua = 0.24 * smoothstep((ax - 0.20) / 0.08) * smoothstep((1.48 - z) / 0.09)
    w_neck = 0.30 * smoothstep((z - 1.49) / 0.06) * (1.0 - lat)
    w_chest = max(0.05, 1.0 - w_clav - w_ua - w_neck)
    return {"Chest": w_chest, f"Clavicle_{side}": w_clav, f"UpperArm_{side}": w_ua, "Neck": w_neck}


def _hips_weight(co):
    z, ax = co.z, abs(co.x)
    side = "L" if co.x >= 0.0 else "R"
    w_spine = 0.5 * smoothstep(1.0 - abs(z - 1.10) / 0.09) if abs(z - 1.10) < 0.09 else 0.0
    lat = smoothstep((ax - 0.03) / 0.11)
    low = smoothstep((0.99 - z) / 0.14)
    w_leg = 0.45 * lat * low
    w_hips = max(0.05, 1.0 - w_spine - w_leg)
    return {"Hips": w_hips, "Spine": w_spine, f"UpperLeg_{side}": w_leg}


def _upper_arm_weight(side, k):
    def _fn(co):
        z = co.z
        t_sh = smoothstep((z - 1.32) / 0.13)
        w_clav = 0.58 * t_sh
        w_chest = 0.14 * t_sh * smoothstep((AX - co.x * k) / 0.05)
        w_twist = 0.65 * smoothstep((z - 1.24) / 0.12) * (1.0 - 0.6 * smoothstep((z - 1.40) / 0.05))
        w_la = 0.5 * smoothstep(1.0 - abs(z - 1.18) / 0.08) if abs(z - 1.18) < 0.08 else 0.0
        w_ua = max(0.05, 1.0 - w_clav - w_chest - w_twist - w_la)
        return {
            f"UpperArm_{side}": w_ua,
            f"Clavicle_{side}": w_clav,
            "Chest": w_chest,
            f"UpperArmTwist_{side}": w_twist,
            f"LowerArm_{side}": w_la,
        }
    return _fn


def _lower_arm_weight(side):
    def _fn(co):
        z = co.z
        w_ua = 0.5 * smoothstep(1.0 - abs(z - 1.18) / 0.08) if abs(z - 1.18) < 0.08 else 0.0
        w_ft = 0.88 * smoothstep((1.16 - z) / 0.20)
        w_hand = 0.5 * smoothstep(1.0 - abs(z - 0.93) / 0.06) if abs(z - 0.93) < 0.06 else 0.0
        w_la = max(0.0, 1.0 - w_ua - w_ft - w_hand)
        return {
            f"LowerArm_{side}": w_la,
            f"ForearmTwist_{side}": w_ft,
            f"UpperArm_{side}": w_ua,
            f"Hand_{side}": w_hand,
        }
    return _fn


def build_outfit(mb):
    """Các mảnh trang phục gắn vào xương có sẵn (joint=True: dùng vật liệu phụ màu đậm).
    Mũ trùm và áo choàng là vỏ hở có viền sạch, đặt cách thân một khoảng để không giao lởm chởm."""
    # Mũ trùm đầu: chụp cắt phẳng nghiêng (cao ở trán, thấp ở gáy), chừa mặt
    mb.cap("Head", (0, -0.016, 1.727), (0.116, 0.130, 0.112),
           plane_co=(0, -0.016, 1.695), plane_no=(0, -0.45, 1.0), lip=0.97, segments=48, rings=28)
    # Cổ áo: loe ra phủ gốc cổ, lên tới trong đầu
    mb.loft("Neck", [(1.495, .120, .108, 0, 0), (1.52, .104, .096, 0, .002), (1.55, .082, .076, 0, .004),
                     (1.59, .064, .060, 0, .004), (1.64, .060, .058, 0, .004)],
            20, blends=[(1.49, "Chest", 0.03)], refine_level=1, joint=True)
    # Áo choàng ngắn che vai: vòm liền, mép dưới bo tròn nằm ngoài ngực; mép vai pha Clavicle/UpperArm
    mb.loft("Chest", [(1.382, .252, .158, 0, -.004), (1.392, .272, .170, 0, -.006),
                      (1.41, .280, .176, 0, -.006), (1.44, .272, .172, 0, -.006),
                      (1.47, .246, .162, 0, -.004), (1.50, .208, .140, 0, -.002),
                      (1.525, .160, .112, 0, 0), (1.548, .105, .085, 0, 0)],
            SIDES_BODY, refine_level=1, joint=True,
            weight_fn=_cape_weight if PLAYER_RIG else None)
    # Đai lưng quanh eo + túi bên hông
    mb.loft("Hips", [(0.885, .168, .146, 0, -.012), (0.90, .182, .156, 0, -.014),
                     (0.955, .184, .158, 0, -.014), (0.97, .172, .148, 0, -.012)],
            SIDES_BODY, refine_level=0, joint=True)
    mb.sphere("Hips", (0.186, 0.02, 0.89), 1.0, scale=(0.034, 0.05, 0.062), segments=14, rings=8, joint=True)
    # Tà áo trước và sau: tấm mỏng ôm theo thân, treo từ đai lưng
    mb.loft("Hips", [(0.935, .085, .016, 0, .130), (0.88, .080, .016, 0, .120), (0.80, .070, .015, 0, .109),
                     (0.74, .052, .013, 0, .104), (0.715, .024, .010, 0, .100)],
            16, refine_level=1, joint=True)
    mb.loft("Hips", [(0.935, .100, .018, 0, -.168), (0.88, .096, .018, 0, -.162), (0.80, .084, .017, 0, -.142),
                     (0.74, .066, .015, 0, -.122), (0.715, .030, .011, 0, -.112)],
            16, refine_level=1, joint=True)
    for side, k in (("L", 1), ("R", -1)):
        # Găng tay ở cẳng tay (đi theo ForearmTwist để không bị kẹt khi xoay cổ tay)
        mb.loft(f"LowerArm_{side}", [(1.10, .060, .058, 0, 0), (1.03, .062, .060, 0, 0), (0.96, .048, .046, 0, 0)],
                SIDES_LIMB, cx=k * AX, refine_level=1, joint=True,
                weight_fn=_lower_arm_weight(side) if PLAYER_RIG else None)
        # Ủng cao tới gần gối, kéo xuống phủ cổ chân để liền với bàn chân
        mb.loft(f"LowerLeg_{side}", [(0.30, .068, .072, 0, -.010), (0.20, .056, .058, 0, 0),
                                       (0.12, .052, .054, 0, 0), (0.08, .050, .054, 0, .004)],
                SIDES_LIMB, cx=k * LX, refine_level=1, joint=True)
        mb.loft(f"LowerLeg_{side}", [(0.33, .074, .078, 0, -.012), (0.31, .080, .082, 0, -.012), (0.29, .070, .074, 0, -.012)],
                SIDES_LIMB, cx=k * LX, refine_level=0, joint=True)


def build_geometry():
    mb = MeshBuilder()
    sb, sl = SIDES_BODY, SIDES_LIMB

    # --- thân: MỘT biên dạng liền (vai rộng, eo thon, hông, hợp chữ V) cắt thành Hips/Spine/Chest
    # để mỗi khối chỉ lấy đoạn của mình; bán kính khớp nhau tại chỗ nối nên không bị thắt.
    def torso_part(z0, z1):
        return [r for r in TORSO_RINGS if z0 - 1e-6 <= r[0] <= z1 + 1e-6]

    mb.loft("Hips", torso_part(0.85, 1.10), sb, blends=[(1.10, "Spine", 0.09)], refine_level=0,
            weight_fn=_hips_weight if PLAYER_RIG else None)
    mb.loft("Spine", torso_part(1.10, 1.22), sb, blends=[(1.10, "Hips", 0.09), (1.22, "Chest", 0.09)],
            refine_level=0)
    mb.loft("Chest", torso_part(1.22, 1.52), sb, blends=[(1.22, "Spine", 0.09)], refine_level=0,
            weight_fn=_chest_weight if PLAYER_RIG else None)
    # Bỏ nắp ở hai chỗ nối rồi hàn đỉnh trùng: thân liền khối, không còn vệt vòng ở chỗ nối.
    for z_join in (1.10, 1.22):
        caps = [f for f in mb.bm.faces if len(f.verts) == sb and all(abs(v.co.z - z_join) < 1e-5 for v in f.verts)]
        bmesh.ops.delete(mb.bm, geom=caps, context="FACES_ONLY")
        bmesh.ops.remove_doubles(mb.bm, verts=[v for v in mb.bm.verts if abs(v.co.z - z_join) < 1e-5], dist=1e-5)
    neck_sides = 20 if PLAYER_RIG else 12
    mb.loft("Neck", [(1.49, .060, .056, 0, 0), (1.55, .050, .048, 0, 0), (1.62, .045, .045, 0, 0)],
            neck_sides, blends=[(1.48, "Chest", 0.08 if PLAYER_RIG else 0.06), (1.60, "Head", 0.06 if PLAYER_RIG else 0.05)],
            refine_level=2 if PLAYER_RIG else None)
    head_seg, head_ring = (40, 24) if PLAYER_RIG else (64, 40)
    mb.sphere("Head", (0, 0.005, 1.70), 1.0, scale=(0.095, 0.11, 0.115), segments=head_seg, rings=head_ring,
              joint=False)
    mb.sphere("Neck", (0, 0, 1.60), .050, other="Head", joint=JOINT_DARK,
              blend_axis=(0, 0, -1), blend_span=0.050 if PLAYER_RIG else 0.0)

    for side, k in (("L", 1), ("R", -1)):
        ax, lx = k * AX, k * LX
        cl = f"Clavicle_{side}"
        ua, la, hd = f"UpperArm_{side}", f"LowerArm_{side}", f"Hand_{side}"
        ftw = f"ForearmTwist_{side}"
        ul, ll, ft, to = f"UpperLeg_{side}", f"LowerLeg_{side}", f"Foot_{side}", f"Toe_{side}"
        # --- tay (dày vòng lưới gần vai/khuỷu/cổ tay khi PLAYER_RIG bật)
        mb.loft(ua, [(1.44, .050, .050, 0, 0), (1.42, .058, .058, 0, .001), (1.40, .062, .062, 0, .002),
                     (1.32, .060, .064, 0, .006), (1.24, .051, .052, 0, .003),
                     (1.21, .045, .045, 0, .001), (1.19, .042, .042, 0, 0)], sl, cx=ax,
                blends=[(1.45, "Chest", 0.08), (1.18, la, 0.08)],
                refine_level=2 if PLAYER_RIG else None,
                weight_fn=_upper_arm_weight(side, k) if PLAYER_RIG else None)
        mb.loft(la, [(1.17, .041, .041, 0, 0), (1.145, .048, .046, 0, 0), (1.12, .054, .052, 0, 0),
                     (1.04, .049, .047, 0, 0), (0.97, .036, .034, 0, 0),
                     (0.95, .031, .029, 0, 0), (0.935, .028, .026, 0, 0)], sl, cx=ax,
                blends=[(1.18, ua, 0.08), (0.93, hd, 0.07)],
                refine_level=2 if PLAYER_RIG else None,
                weight_fn=_lower_arm_weight(side) if PLAYER_RIG else None)
        # lòng bàn tay (hướng vào thân): dày theo X, rộng theo Y
        mb.loft(hd, [(0.93, .020, .030, 0, .010), (0.915, .024, .040, 0, .010),
                     (0.88, .024, .046, 0, .010), (0.85, .020, .040, 0, .010),
                     (0.838, .014, .030, 0, .010)], sl, cx=ax,
                blends=[(0.93, ftw if PLAYER_RIG else la, 0.06)], refine_level=1)
        build_fingers(mb, side, ax)
        # --- chân: có gợi cơ đùi (trước) và bắp chân (sau)
        mb.loft(ul, [(0.93, .085, .085, 0, 0), (0.90, .094, .094, 0, .001), (0.87, .098, .098, 0, .002),
                     (0.75, .094, .100, 0, .008), (0.62, .074, .078, 0, .006),
                     (0.54, .060, .060, 0, .001), (0.52, .056, .056, 0, 0)], sb, cx=lx,
                blends=[(0.93, "Hips", 0.10 if PLAYER_RIG else 0.09), (0.50, ll, 0.09)],
                refine_level=2 if PLAYER_RIG else None)
        mb.loft(ll, [(0.485, .056, .056, 0, 0), (0.44, .066, .066, 0, -.008),
                     (0.36, .062, .068, 0, -.012), (0.28, .050, .052, 0, -.005),
                     (0.19, .040, .040, 0, 0), (0.11, .033, .033, 0, 0)], sb, cx=lx,
                blends=[(0.50, ul, 0.09), (0.09, ft, 0.07)],
                refine_level=2 if PLAYER_RIG else None)
        # bàn chân (gót -> ngón) gồm hai khối: Foot và Toe, khớp ở bóng bàn chân y=0.10
        mb.loft(ft, [(-0.07, .03, .035, 0, .035), (-0.03, .04, .04, 0, .04),
                     (0.03, .046, .038, 0, .038), (0.07, .046, .034, 0, .034),
                     (0.105, .043, .028, 0, .028)], sl, cx=lx, axis="Y",
                blends=[(0.10, to, 0.05)], refine_level=1 if PLAYER_RIG else None, joint=OUTFIT)
        mb.loft(to, [(0.105, .043, .028, 0, .028), (0.13, .042, .024, 0, .024),
                     (0.165, .034, .018, 0, .018), (0.19, .018, .01, 0, .01)],
                sl, cx=lx, axis="Y", blends=[(0.10, ft, 0.05)],
                refine_level=1 if PLAYER_RIG else None, joint=OUTFIT)
        # --- khớp bi/khớp tròn (gradient mượt theo trục khớp khi PLAYER_RIG bật)
        mb.sphere(cl if PLAYER_RIG else "Chest", (ax, 0, 1.43), 1.0, scale=(.062, .064, .080), other=ua,
                  joint=JOINT_DARK, blend_axis=(-k * 0.45, 0, 1.0), blend_span=0.068 if PLAYER_RIG else 0.0)
        mb.sphere(ua, (ax, 0, 1.18), .043, other=la, joint=JOINT_DARK,
                  blend_axis=(0, 0, 1.0), blend_span=0.043 if PLAYER_RIG else 0.0)
        mb.sphere(ftw if PLAYER_RIG else la, (ax, 0, 0.93), .029, other=hd, joint=JOINT_DARK,
                  blend_axis=(0, 0, 1.0), blend_span=0.029 if PLAYER_RIG else 0.0)
        mb.sphere("Hips", (lx, 0, 0.93), .088, other=ul, joint=JOINT_DARK,
                  blend_axis=(0, 0, 1.0), blend_span=0.088 if PLAYER_RIG else 0.0)
        mb.sphere(ul, (lx, 0, 0.50), .054, other=ll, joint=JOINT_DARK,
                  blend_axis=(0, 0, 1.0), blend_span=0.054 if PLAYER_RIG else 0.0)
        mb.sphere(ll, (lx, 0, 0.09), .040, other=ft, joint=OUTFIT or JOINT_DARK,
                  blend_axis=(0, 0, 1.0), blend_span=0.040 if PLAYER_RIG else 0.0)

    # Hàn bàn chân với ngón chân: bỏ nắp ở chỗ nối rồi gộp đỉnh trùng (hết vệt rãnh).
    caps = [f for f in mb.bm.faces if len(f.verts) == sl and all(abs(v.co.y - 0.105) < 1e-5 for v in f.verts)]
    bmesh.ops.delete(mb.bm, geom=caps, context="FACES_ONLY")
    bmesh.ops.remove_doubles(mb.bm, verts=[v for v in mb.bm.verts if abs(v.co.y - 0.105) < 1e-5], dist=1e-5)
    if ANATOMY:
        anatomy.sculpt(bm=mb.bm, group_index=mb.group_index)
    if OUTFIT:
        build_outfit(mb)
    bm = mb.bm
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    bmesh.ops.triangulate(bm, faces=bm.faces[:])
    return bm


# ---------------------------------------------------------------- scene objects
def make_material(name, color, roughness, metallic=0.0):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = color
    bsdf.inputs["Roughness"].default_value = roughness
    bsdf.inputs["Metallic"].default_value = metallic
    mat.diffuse_color = color
    return mat


def build_character(collection):
    bm = build_geometry()
    mesh = bpy.data.meshes.new("PlayerMesh")
    bm.to_mesh(mesh)
    tri_count = len(mesh.polygons)
    bm.free()
    mesh.materials.append(make_material("Mannequin", COLOR_BODY, 0.55))
    mesh.materials.append(make_material("Joint", COLOR_JOINT, 0.35, 0.45))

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
        if name.startswith("Clavicle_"):
            eb.align_roll((0.0, 1.0, 0.0))
        if parent:
            eb.parent = arm_data.edit_bones[parent]
    bpy.ops.object.mode_set(mode="OBJECT")

    obj.parent = arm_obj
    mod = obj.modifiers.new("Armature", "ARMATURE")
    mod.object = arm_obj
    return obj, arm_obj, tri_count


# ---------------------------------------------------------------- animation helpers
def sin(t):
    return math.sin(2.0 * math.pi * t)


def cos(t):
    return math.cos(2.0 * math.pi * t)


def curve(knots, p):
    """Đường cong tuần hoàn (Catmull-Rom/Hermite) qua các mốc (pha, giá trị); pha đầu = 0, mốc cuối lặp lại mốc đầu."""
    pts = knots[:-1]
    n = len(pts)
    p %= 1.0

    def pt(j):
        return pts[j % n][0] + (j // n), pts[j % n][1]

    i = n - 1
    for k in range(n - 1):
        if pts[k][0] <= p < pts[k + 1][0]:
            i = k
            break
    x0, y0 = pt(i)
    x1, y1 = pt(i + 1)
    xm, ym = pt(i - 1)
    x2, y2 = pt(i + 2)
    m0 = (y1 - ym) / (x1 - xm)
    m1 = (y2 - y0) / (x2 - x0)
    h = x1 - x0
    t = (p - x0) / h
    t2, t3 = t * t, t * t * t
    return ((2 * t3 - 3 * t2 + 1) * y0 + (t3 - 2 * t2 + t) * h * m0
            + (-2 * t3 + 3 * t2) * y1 + (t3 - t2) * h * m1)


# Góc co của từng đốt ngón: thả lỏng và nắm chặt
FINGER_RELAXED = {1: 0.22, 2: 0.30, 3: 0.22}
FINGER_FIST = {1: 1.35, 2: 1.70, 3: 1.20}
THUMB_RELAXED = {1: 0.10, 2: 0.15}
THUMB_FIST = {1: 0.55, 2: 0.80}
# Nắm quanh thân vật bán kính ~1.8 cm (cầm gậy): lỏng hơn nắm đấm để còn chỗ cho vật
FINGER_GRIP = {1: 0.95, 2: 1.50, 3: 0.80}
THUMB_GRIP = {1: 0.60, 2: 0.50}


def finger_rotation(bone_name, values):
    """Góc xoay của đốt ngón. values['fist_L'/'fist_R'] từ 0 (thả lỏng) đến 1 (nắm chặt)."""
    base, side = bone_name.rsplit("_", 1)
    digit, finger = int(base[-1]), base[:-1]
    amount = values.get(f"fist_{side}", 0.0)
    grip = values.get(f"grip_{side}", 0.0)
    thumb = finger == "Thumb"
    relaxed, fist = (THUMB_RELAXED, THUMB_FIST) if thumb else (FINGER_RELAXED, FINGER_FIST)
    angle = relaxed[digit] + (fist[digit] - relaxed[digit]) * amount
    angle += ((THUMB_GRIP if thumb else FINGER_GRIP)[digit] - angle) * grip
    return (0.0, 0.0, angle if side == "L" else -angle)


def pose(arm_obj, values, frame):
    """values: {xương: (x, y, z)} là góc xoay euler; 'loc:Hips'/'loc:Root': dịch chuyển cục bộ;
    'fist_L'/'fist_R': độ nắm đấm; 'grip_L'/'grip_R': độ nắm quanh thân vật (0..1)."""
    for pb in arm_obj.pose.bones:
        # Cánh tay trên: xoay Z (xoè ra ngoài) áp dụng TRƯỚC, rồi mới vung X ra trước.
        # Với thứ tự XYZ, khi tay giơ ra trước thì xoay Z quanh trục dọc không còn tác dụng
        # và hai tay bị chụm lại như đệm bóng chuyền.
        pb.rotation_mode = "ZXY" if pb.name.startswith("UpperArm_") else "XYZ"
        if pb.name in FINGER_BONES:
            pb.rotation_euler = finger_rotation(pb.name, values)
        else:
            pb.rotation_euler = values.get(pb.name, (0.0, 0.0, 0.0))
        pb.keyframe_insert("rotation_euler", frame=frame)
        if pb.name in ("Hips", "Root"):
            pb.location = values.get(f"loc:{pb.name}", (0.0, 0.0, 0.0))
            pb.keyframe_insert("location", frame=frame)


def new_action(arm_obj, name):
    action = bpy.data.actions.new(name)
    if arm_obj.animation_data is None:
        arm_obj.animation_data_create()
    arm_obj.animation_data.action = action
    return action


def key_cycle(arm_obj, name, frames, fn):
    action = new_action(arm_obj, name)
    for f in range(frames + 1):
        pose(arm_obj, fn(f / frames), f + 1)
    return action


def key_poses(arm_obj, name, keys):
    action = new_action(arm_obj, name)
    for frame, values in keys:
        pose(arm_obj, values, frame)
    return action


# ---------------------------------------------------------------- chu kỳ đi/chạy
# Mốc cong theo pha của MỘT chân:
#   0.00 = heel-strike (chạm gót, gối hơi chùng đón lực)
#   0.10..0.34 = foot-flat (bàn chân đặt phẳng, gối duỗi dần qua mid-stance)
#   0.38..0.54 = heel-off (nhấc gót, mũi chân bẻ lên giữ điểm tựa không trượt)
#   0.56..0.62 = toe-off (rời mũi chân)
#   0.64..0.98 = swing (gập gối vung chân qua mặt sàn, duỗi cổ chân chuẩn bị chạm gót)
WALK_KNEE = [(0, .07), (.12, .26), (.32, .08), (.48, .22), (.60, .64), (.73, 1.0), (.87, .46), (1, .07)]
WALK_FOOT = [(0, .24), (.09, 0.0), (.34, 0.0), (.48, -.22), (.58, -.48), (.68, -.22), (.86, .10), (1, .24)]
WALK_TOE = [(0, 0.0), (.34, 0.0), (.48, .36), (.58, .54), (.68, .12), (.82, 0.0), (1, 0.0)]

# Chạy lùi: khuỵu gối vung ra sau -> chạm mũi chân (toe-first) -> hạ gót (foot-flat) -> đẩy mũi chân ra trước
BACK_KNEE = [(0, .22), (.14, .18), (.32, .12), (.48, .34), (.64, .72), (.78, .66), (.90, .38), (1, .22)]
BACK_FOOT = [(0, -.26), (.12, 0.0), (.36, 0.0), (.48, .16), (.58, .28), (.72, -.06), (.88, -.24), (1, -.26)]
BACK_TOE = [(0, .28), (.12, 0.0), (.38, 0.0), (.52, .32), (.64, .10), (.82, .18), (1, .28)]

WALK = dict(
    swing=0.58, h0=0.14, knee=0.92, foot=1.0, arm=0.44, elbow=0.18, elbow_gain=0.26, spread=0.14,
    lean=0.05, pel_yaw=0.13, pel_tilt=0.042, sway=0.022, ground=1.0, flight=0.0, fist=0.0,
    knee_k=WALK_KNEE, foot_k=WALK_FOOT, toe_k=WALK_TOE,
)
RUN = dict(
    swing=0.98, h0=0.10, knee=1.35, foot=1.0, arm=0.86, elbow=0.98, elbow_gain=0.36, spread=0.22,
    lean=0.22, pel_yaw=0.19, pel_tilt=0.036, sway=0.014, ground=0.80, flight=0.036, fist=0.55,
    knee_k=[(0, .18), (.10, .44), (.24, .16), (.40, .52), (.58, 1.0), (.76, .74), (.90, .38), (1, .18)],
    foot_k=[(0, .10), (.12, 0.0), (.26, -.24), (.38, -.52), (.56, -.12), (.78, .08), (1, .10)],
    toe_k=[(0, 0), (.26, .24), (.38, .54), (.50, .18), (.62, 0), (1, 0)],
)
# Đi khom: đùi và gối co sẵn, thân cúi, hông lùi ra sau
CROUCH = dict(
    swing=0.34, h0=0.14, knee=0.55, foot=0.55, arm=0.24, elbow=0.55, elbow_gain=0.20, spread=0.20,
    lean=0.55, pel_yaw=0.09, pel_tilt=0.032, sway=0.024, ground=1.0, flight=0.0, fist=0.0,
    th_base=0.75, flex_base=1.30, pel_back=0.10,
    knee_k=WALK_KNEE, foot_k=WALK_FOOT, toe_k=WALK_TOE,
)
# Bước tại chỗ (xoay người): nhấc gót và gối rõ nhịp, gần như không tiến
STEP = dict(
    swing=0.18, h0=0.0, knee=0.95, foot=0.55, arm=0.14, elbow=0.22, elbow_gain=0.10, spread=0.16,
    lean=0.03, pel_yaw=0.07, pel_tilt=0.025, sway=0.012, ground=1.0, flight=0.0, fist=0.0,
    knee_k=[(0, .06), (.14, .16), (.35, .06), (.52, .30), (.66, .85), (.80, .55), (1, .06)],
    foot_k=[(0, .08), (.14, 0.0), (.36, 0.0), (.52, -.28), (.66, -.18), (.84, .06), (1, .08)],
    toe_k=WALK_TOE,
)
# Đi ngang: hông dạng chân sang bên (th là góc dạng, không phải vung ra trước)
STRAFE = dict(
    swing=0.46, h0=0.28, knee=0.62, foot=0.35, arm=0.16, elbow=0.24, elbow_gain=0.10, spread=0.18,
    lean=0.04, pel_yaw=0.07, pel_tilt=0.028, sway=0.016, ground=1.0, flight=0.0, fist=0.0,
    knee_k=WALK_KNEE, foot_k=WALK_FOOT, toe_k=WALK_TOE,
)
BACK = dict(
    swing=0.46, h0=-0.12, knee=0.82, foot=0.95, arm=0.30, elbow=0.32, elbow_gain=0.16, spread=0.16,
    lean=0.08, pel_yaw=0.10, pel_tilt=0.032, sway=0.018, ground=1.0, flight=0.0, fist=0.10,
    th_base=-0.06, flex_base=0.10, pel_back=0.03,
    knee_k=BACK_KNEE, foot_k=BACK_FOOT, toe_k=BACK_TOE,
)


def leg_state(cfg, p):
    # Pha tựa (0..0.5) kéo chân đều hơn cos thuần để giảm trượt bàn chân trên sàn
    c = cos(p) + 0.08 * sin(2 * p)
    th = cfg.get("th_base", 0.0) + cfg["swing"] * (cfg["h0"] + (1.0 - abs(cfg["h0"])) * c)
    flex = cfg.get("flex_base", 0.0) + cfg["knee"] * curve(cfg["knee_k"], p)
    phi = cfg["foot"] * curve(cfg["foot_k"], p)
    toe = curve(cfg["toe_k"], p)
    lift = (LEG_UP + LEG_LO) - LEG_UP * math.cos(th) - LEG_LO * math.cos(th - flex)
    return th, flex, phi, toe, lift


def upper_body(out, cfg, t, pel):
    tilt = cfg["pel_tilt"] * sin(t)
    out["Hips"] = (0.0, pel, tilt)
    # Xoắn bù trừ nhiều tầng Hips <-> Spine <-> Chest với độ trễ pha tăng dần lên trên;
    # đầu ổn định theo hướng nhìn và nhún nhẹ theo nhịp bước.
    sh_sp = cfg["pel_yaw"] * cos(t - 0.05)
    sh_ch = cfg["pel_yaw"] * cos(t - 0.10)
    sh_hd = cfg["pel_yaw"] * cos(t - 0.13)
    out["Spine"] = (-cfg["lean"] * 0.58 + 0.014 * cos(2 * t), -0.52 * pel - 0.28 * sh_sp, -0.55 * tilt)
    out["Chest"] = (-cfg["lean"] * 0.42 + 0.012 * cos(2 * t - 0.22), -0.42 * pel - 0.68 * sh_ch, -0.45 * tilt)
    out["Neck"] = (cfg["lean"] * 0.30 - 0.008 * cos(2 * t - 0.28), 0.32 * pel + 0.28 * sh_hd, 0.25 * tilt)
    out["Head"] = (cfg["lean"] * 0.65 - 0.010 * cos(2 * t - 0.34), 0.62 * pel + 0.52 * sh_hd, 0.35 * tilt)
    out["fist_L"] = out["fist_R"] = cfg["fist"]


def swing_arms(out, cfg, t):
    for side, sgn in (("L", 1), ("R", -1)):
        # Độ trễ lan truyền dọc chuỗi: Clavicle -> UpperArm -> UpperArmTwist -> LowerArm -> ForearmTwist -> Hand
        sw_cl = -sgn * cfg["arm"] * cos(t - 0.04)
        sw = -sgn * cfg["arm"] * cos(t - 0.07)
        sw_tw = -sgn * cfg["arm"] * cos(t - 0.10)
        sw_lo = -sgn * cfg["arm"] * cos(t - 0.12)
        sw_ft = -sgn * cfg["arm"] * cos(t - 0.15)
        sw_hd = -sgn * cfg["arm"] * cos(t - 0.17)
        arm_ref = max(cfg["arm"], 1e-6)
        out[f"Clavicle_{side}"] = (0.16 * sw_cl, 0.04 * sw_cl, -sgn * 0.035 * max(0.0, sw_cl))
        out[f"UpperArm_{side}"] = (sw, 0.0, -sgn * (cfg["spread"] + 0.11 * max(0.0, sw) / arm_ref))
        out[f"UpperArmTwist_{side}"] = (0.0, sgn * 0.11 * sw_tw, 0.0)
        out[f"LowerArm_{side}"] = (cfg["elbow"] + cfg["elbow_gain"] * max(0.0, sw_lo), 0.0, 0.0)
        out[f"ForearmTwist_{side}"] = (0.0, sgn * 0.14 * sw_ft, 0.0)
        out[f"Hand_{side}"] = (0.26 * sw_hd, 0.0, 0.0)


def gait(t, cfg):
    """Tư thế tại pha t (0..1) của chu kỳ: chân L bắt đầu bằng chạm gót."""
    legs = {"L": leg_state(cfg, t % 1.0), "R": leg_state(cfg, (t + 0.5) % 1.0)}
    drop = -min(legs["L"][4], legs["R"][4]) * cfg["ground"]
    bounce = cfg["flight"] * (0.5 + 0.5 * cos(2 * (t - 0.15)))  # chỉ có khi chạy (pha bay)
    pel = cfg["pel_yaw"] * cos(t)
    # nhịp nhún hông hai lần mỗi chu kỳ (hấp thụ lực chạm chân) cộng vào đường chạm đất
    cushion = 0.007 * cfg["ground"] * (1.0 - cfg["flight"] * 10) * (0.5 - 0.5 * cos(2 * t))
    out = {"loc:Hips": (cfg["sway"] * sin(t), drop + bounce - cushion, cfg.get("pel_back", 0.0))}
    upper_body(out, cfg, t, pel)
    for side in ("L", "R"):
        th, flex, phi, toe, _ = legs[side]
        out[f"UpperLeg_{side}"] = (th, 0.0, 0.0)
        out[f"LowerLeg_{side}"] = (-flex, 0.0, 0.0)
        out[f"Foot_{side}"] = (phi - th + flex, 0.0, 0.0)
        out[f"Toe_{side}"] = (toe, 0.0, 0.0)
    swing_arms(out, cfg, t)
    return out


def gait_back(t):
    """Đi lùi chủ động: trọng tâm hạ nhẹ, gối khuỵu trước khi đặt mũi chân ra sau, thân giữ thăng bằng."""
    cfg = BACK
    legs = {
        "L": leg_state(cfg, t % 1.0),
        "R": leg_state(cfg, (t + 0.5) % 1.0),
    }
    # Đảo dấu góc đùi để vung ra sau ở pha đặt chân
    legs_back = {}
    for side, (th, flex, phi, toe, _) in legs.items():
        th_b = -th
        lift_b = (LEG_UP + LEG_LO) - LEG_UP * math.cos(th_b) - LEG_LO * math.cos(th_b - flex)
        legs_back[side] = (th_b, flex, phi, toe, lift_b)
    drop = -min(legs_back["L"][4], legs_back["R"][4]) * cfg["ground"] - 0.018
    cushion = 0.007 * (0.5 - 0.5 * cos(2 * t))
    pel = -cfg["pel_yaw"] * cos(t)
    out = {"loc:Hips": (cfg["sway"] * sin(t), drop - cushion, cfg["pel_back"])}
    upper_body(out, cfg, t, pel)
    for side in ("L", "R"):
        th_b, flex, phi, toe, _ = legs_back[side]
        out[f"UpperLeg_{side}"] = (th_b, 0.0, 0.0)
        out[f"LowerLeg_{side}"] = (-flex, 0.0, 0.0)
        out[f"Foot_{side}"] = (phi - th_b + flex, 0.0, 0.0)
        out[f"Toe_{side}"] = (toe, 0.0, 0.0)
    swing_arms(out, cfg, t)
    return out


def strafe(t, direction):
    """Đi ngang. direction=+1 sang phải của nhân vật (+X), -1 sang trái."""
    cfg = STRAFE
    legs = {"L": leg_state(cfg, t % 1.0), "R": leg_state(cfg, (t + 0.5) % 1.0)}
    drop = -min(legs["L"][4], legs["R"][4]) - 0.012
    cushion = 0.008 * (0.5 - 0.5 * cos(2 * t))
    pel = cfg["pel_yaw"] * cos(t) + direction * 0.14
    out = {"loc:Hips": (direction * 0.016 * sin(t), drop - cushion, 0.0)}
    upper_body(out, cfg, t, pel)
    # Bù nghiêng thân trên ngược hướng bước ngang để giữ trọng tâm ổn định
    tilt_comp = -direction * 0.045
    sp = out["Spine"]
    ch = out["Chest"]
    hd = out["Head"]
    out["Spine"] = (sp[0], sp[1], sp[2] + tilt_comp * 0.55)
    out["Chest"] = (ch[0], ch[1], ch[2] + tilt_comp * 0.45)
    out["Head"] = (hd[0], hd[1], hd[2] - tilt_comp * 0.65)
    for side in ("L", "R"):
        th, flex, phi, toe, _ = legs[side]
        out[f"UpperLeg_{side}"] = (0.06, direction * 0.08, -direction * th)
        out[f"LowerLeg_{side}"] = (-flex * 0.82, 0.0, 0.0)
        out[f"Foot_{side}"] = (0.18 * flex + 0.25 * phi, direction * th * 0.88, 0.0)
        out[f"Toe_{side}"] = (toe * 0.55, 0.0, 0.0)
    swing_arms(out, cfg, t)
    return out


def turn_in_place(t, direction):
    """Xoay người tại chỗ: nhấc gót/bước trụ rõ nhịp, đầu và ngực dẫn hướng. direction=+1 quay trái."""
    out = gait(t, STEP)
    # Xoay trụ theo nhịp 2 bước: chân L đặt/nhấc ở t~0.15, chân R ở t~0.65
    pivot_yaw = direction * 0.12 * sin(t)
    hy = out["Hips"]
    out["Hips"] = (hy[0], hy[1] + direction * 0.18 + pivot_yaw, hy[2])
    sp = out["Spine"]
    out["Spine"] = (sp[0], sp[1] + direction * 0.10, sp[2])
    ch = out["Chest"]
    out["Chest"] = (ch[0], ch[1] + direction * 0.08, ch[2])
    hd = out["Head"]
    out["Head"] = (hd[0], hd[1] + direction * 0.24, hd[2])
    # Xoay bàn chân theo nhịp nhấc gót (Foot_L trụ nửa đầu, Foot_R trụ nửa sau)
    for side, phase in (("L", t), ("R", (t + 0.5) % 1.0)):
        f = out[f"Foot_{side}"]
        step_lift = max(0.0, sin(phase))
        out[f"Foot_{side}"] = (f[0] - 0.12 * step_lift, f[1] + direction * 0.16 * step_lift, f[2])
    return out


def crouch_idle(t):
    th, flex = 0.90, 1.60
    lift = (LEG_UP + LEG_LO) - LEG_UP * math.cos(th) - LEG_LO * math.cos(th - flex)
    breathe = sin(t)
    out = {
        "loc:Hips": (0.0, -lift, 0.12),
        "Spine": (-0.30 - 0.012 * breathe, 0.0, 0.0),
        "Chest": (-0.22 - 0.03 * breathe, 0.0, 0.0),
        "Head": (0.45 + 0.02 * breathe, 0.04 * sin(t + 0.3), 0.0),
        "fist_L": 0.0, "fist_R": 0.0,
    }
    for side, sgn in (("L", 1), ("R", -1)):
        out[f"UpperLeg_{side}"] = (th, 0.0, 0.0)
        out[f"LowerLeg_{side}"] = (-flex, 0.0, 0.0)
        out[f"Foot_{side}"] = (0.0 - th + flex, 0.0, 0.0)
        out[f"UpperArm_{side}"] = (0.15, 0.0, -sgn * 0.22)
        out[f"LowerArm_{side}"] = (0.55 + 0.02 * breathe, 0.0, 0.0)
    return out


def idle_pose(t):
    """Tư thế contrapposto có trọng lượng: trụ nhẹ chân phải (+X / _L), gối chùng tự nhiên,
    hông xoay/nghiêng 3-4°, vai bù trừ ngược chiều, nhịp thở ngực-vai-cổ tay lệch pha."""
    br_chest = sin(t)
    br_sh = sin(t - 0.16)
    br_wrist = sin(t - 0.32)
    # Chân phải (+X, xương _L) chịu lực: hông dịch nhẹ sang +X (~1.8cm), nghiêng ~3.5° (0.06 rad)
    hip_yaw = -0.055 + 0.010 * sin(t)
    hip_tilt = 0.060 + 0.010 * sin(t + 0.25)
    th_r, flex_r = 0.04, 0.07   # chân trụ (+X, _L): gối hơi chùng, không khóa thẳng
    th_l, flex_l = 0.12, 0.18   # chân thả (-X, _R): chùng nhẹ, thả lỏng
    lift_r = (LEG_UP + LEG_LO) - LEG_UP * math.cos(th_r) - LEG_LO * math.cos(th_r - flex_r)
    out = {
        "loc:Hips": (0.018 + 0.005 * sin(t + 0.25), -lift_r - 0.003 * (1.0 - cos(t)) * 0.5, 0.0),
        "Hips": (0.0, hip_yaw, hip_tilt),
        "Spine": (-0.010 * br_chest, -0.55 * hip_yaw, -0.55 * hip_tilt),
        "Chest": (-0.028 * br_chest, -0.45 * hip_yaw, -0.45 * hip_tilt),
        "Neck": (0.010 * br_sh, 0.30 * hip_yaw, 0.25 * hip_tilt),
        "Head": (0.022 * br_wrist + 0.01, 0.65 * hip_yaw + 0.03 * sin(t + 0.3), 0.35 * hip_tilt),
        "UpperLeg_L": (th_r, 0.02, -0.03),
        "UpperLeg_R": (th_l, -0.04, 0.05),
        "LowerLeg_L": (-flex_r - 0.015 * max(0.0, sin(t)), 0.0, 0.0),
        "LowerLeg_R": (-flex_l - 0.020 * max(0.0, -sin(t)), 0.0, 0.0),
        "Foot_L": (flex_r - th_r + 0.015 * max(0.0, sin(t)), 0.0, 0.03),
        "Foot_R": (flex_l - th_l + 0.020 * max(0.0, -sin(t)), 0.0, -0.04),
    }
    for side, sgn in (("L", 1), ("R", -1)):
        out[f"Clavicle_{side}"] = (0.02 * br_sh, 0.0, -sgn * (0.02 + 0.012 * br_sh))
        out[f"UpperArm_{side}"] = (0.02 * sgn * br_sh, 0.0, -sgn * (0.20 + 0.014 * br_sh))
        out[f"UpperArmTwist_{side}"] = (0.0, sgn * 0.03 * br_sh, 0.0)
        out[f"LowerArm_{side}"] = (0.14 + 0.022 * br_sh, 0.0, 0.0)
        out[f"ForearmTwist_{side}"] = (0.0, sgn * 0.04 * br_wrist, 0.0)
        out[f"Hand_{side}"] = (0.05 + 0.025 * br_wrist, 0.0, 0.0)
    return out


def sym(left=None, right=None, both=None, **common):
    """Dựng dict tư thế đối xứng: both áp cho cả hai bên (tên không hậu tố)."""
    out = dict(common)
    for name, val in (both or {}).items():
        out[f"{name}_L"] = val
        out[f"{name}_R"] = val
    for name, val in (left or {}).items():
        out[f"{name}_L"] = val
    for name, val in (right or {}).items():
        out[f"{name}_R"] = val
    return out


def arms_up(forward, out_z, elbow):
    # Z cục bộ của xương tay (chỉ xuống) là +Y thế giới: Z âm = xoè ra ngoài với tay trái.
    return {"UpperArm_L": (forward, 0, -out_z), "UpperArm_R": (forward, 0, out_z),
            "LowerArm_L": (elbow, 0, 0), "LowerArm_R": (elbow, 0, 0)}


def jump_actions(arm_obj):
    crouch_light = {
        "loc:Hips": (0, -0.07, 0), "Spine": (-0.18, 0, 0), "Head": (0.15, 0, 0),
        **sym(both={"UpperLeg": (0.40, 0, 0), "LowerLeg": (-0.80, 0, 0), "Foot": (0.40, 0, 0)}),
        **arms_up(-0.40, 0.30, 0.20),
    }
    extend = {
        "loc:Hips": (0, 0.02, 0), "Spine": (0.04, 0, 0), "Chest": (0.03, 0, 0),
        **sym(both={"UpperLeg": (-0.05, 0, 0), "LowerLeg": (-0.05, 0, 0), "Foot": (-0.55, 0, 0),
                    "Toe": (0.3, 0, 0)}),
        "Clavicle_L": (-0.08, 0, -0.16), "Clavicle_R": (-0.08, 0, 0.16),
        **arms_up(0.85, 0.55, 0.30),
    }
    tuck_a = {
        "Spine": (-0.06, 0, 0), "Head": (0.04, 0, 0),
        **sym(left={"UpperLeg": (0.75, 0, 0), "LowerLeg": (-1.15, 0, 0), "Foot": (0.35, 0, 0)},
              right={"UpperLeg": (0.15, 0, 0), "LowerLeg": (-0.55, 0, 0), "Foot": (0.20, 0, 0)}),
        **arms_up(0.60, 0.55, 0.45),
    }
    tuck_b = {
        "Spine": (-0.08, 0, 0), "Head": (0.04, 0, 0),
        **sym(left={"UpperLeg": (0.60, 0, 0), "LowerLeg": (-1.00, 0, 0), "Foot": (0.30, 0, 0)},
              right={"UpperLeg": (0.30, 0, 0), "LowerLeg": (-0.75, 0, 0), "Foot": (0.25, 0, 0)}),
        **arms_up(0.50, 0.62, 0.50),
    }
    reach = {
        "Spine": (-0.03, 0, 0),
        **sym(left={"UpperLeg": (0.40, 0, 0), "LowerLeg": (-0.40, 0, 0), "Foot": (0.20, 0, 0)},
              right={"UpperLeg": (0.12, 0, 0), "LowerLeg": (-0.18, 0, 0), "Foot": (0.10, 0, 0)}),
        **arms_up(0.35, 0.70, 0.30),
    }
    crouch_deep = {
        "loc:Hips": (0, -0.15, 0), "Spine": (-0.30, 0, 0), "Chest": (-0.08, 0, 0), "Head": (0.25, 0, 0),
        **sym(both={"UpperLeg": (0.75, 0, 0), "LowerLeg": (-1.35, 0, 0), "Foot": (0.60, 0, 0)}),
        **arms_up(0.20, 0.40, 0.30),
    }
    settle = idle_pose(0.0)
    return [
        key_poses(arm_obj, "jump_start", [(1, crouch_light), (7, extend), (11, tuck_a)]),
        key_poses(arm_obj, "jump_air", [(1, tuck_a), (13, tuck_b), (25, tuck_a)]),
        key_poses(arm_obj, "jump_land", [(1, reach), (5, crouch_deep), (15, settle)]),
    ]


def fall_actions(arm_obj):
    """Ngã sấp (về phía trước) rồi chống tay đứng dậy. Root xoay quanh chân (gốc tọa độ),
    Root.x âm nên người đổ về phía +Y (phía trước)."""
    stand = idle_pose(0.0)
    stagger = {
        **stand, "Root": (-0.14, 0, 0), "loc:Hips": (0, -0.04, 0), "Spine": (-0.10, 0, 0),
        "Chest": (-0.12, 0, 0), "Head": (0.25, 0, 0),
        **arms_up(1.0, 0.5, 0.4),
        **sym(both={"UpperLeg": (0.15, 0, 0), "LowerLeg": (-0.35, 0, 0)}),
    }
    falling = {
        **stagger, "Root": (-0.80, 0, 0), "loc:Root": (0, 0.03, 0), "Head": (0.45, 0, 0),
        **arms_up(1.8, 0.5, 0.2),
        **sym(both={"UpperLeg": (-0.05, 0, 0), "LowerLeg": (-0.3, 0, 0)}),
    }
    down = {
        **stand, "Root": (-1.45, 0, 0), "loc:Root": (0, 0.14, 0), "Head": (0.35, 0.5, 0),
        **arms_up(2.3, 0.6, 0.35),
        **sym(left={"UpperLeg": (-0.12, 0, -0.08), "LowerLeg": (-0.25, 0, 0)},
              right={"UpperLeg": (-0.05, 0, 0.08), "LowerLeg": (-0.55, 0, 0)}),
    }
    lying = {**down, "Root": (-1.57, 0, 0), "loc:Root": (0, 0.14, 0)}

    # Chống hai tay dưới vai, thân nâng lên như tư thế hít đất.
    push_up = {
        **stand, "Root": (-1.30, 0, 0), "loc:Root": (0, 0.20, 0), "Head": (0.35, 0, 0),
        **arms_up(1.45, 0.25, 0.05),
        **sym(both={"UpperLeg": (-0.05, 0, 0), "LowerLeg": (-0.15, 0, 0)}),
    }
    # Co chân về phía ngực, hông hạ gần gót.
    kneel = {
        **crouch_idle(0.0), "Root": (-0.65, 0, 0), "loc:Root": (0, 0.05, 0), "Head": (0.5, 0, 0),
        **arms_up(1.25, 0.2, 0.1),
    }
    crouch_up = {**crouch_idle(0.0), "Root": (-0.22, 0, 0), "loc:Root": (0, 0.03, 0),
                 **arms_up(0.5, 0.35, 0.5)}
    # Đứng dậy từ tư thế nằm ngửa (dùng cho ragdoll khi rơi xuống ngửa).
    back_lying = {
        **stand, "Root": (1.57, 0, 0), "loc:Root": (0, 0.14, 0), "Head": (0.05, 0, 0),
        **arms_up(0.15, 0.8, 0.15),
        **sym(left={"UpperLeg": (0.60, 0, 0), "LowerLeg": (-1.2, 0, 0), "Foot": (0.3, 0, 0)},
              right={"UpperLeg": (0.20, 0, 0), "LowerLeg": (-0.5, 0, 0), "Foot": (0.1, 0, 0)}),
    }
    sit_up = {
        **stand, "Root": (1.15, 0, 0), "loc:Root": (0, 0.12, 0), "Spine": (-0.45, 0, 0),
        "Chest": (-0.25, 0, 0), "Head": (0.5, 0, 0),
        **arms_up(0.8, 0.3, 0.4),
        **sym(both={"UpperLeg": (1.2, 0, 0), "LowerLeg": (-1.6, 0, 0), "Foot": (0.4, 0, 0)}),
    }
    back_crouch_up = {**crouch_idle(0.0), "Root": (0.28, 0, 0), "loc:Root": (0, 0.03, 0),
                      **arms_up(0.5, 0.35, 0.5)}
    return [
        key_poses(arm_obj, "get_up_back", [(1, back_lying), (9, sit_up), (17, back_crouch_up),
                                           (25, crouch_idle(0.0)), (31, stand)]),
        key_poses(arm_obj, "fall", [(1, stand), (6, stagger), (13, falling), (19, down), (24, lying)]),
        key_poses(arm_obj, "get_up", [(1, lying), (9, push_up), (15, kneel), (21, crouch_up),
                                      (26, crouch_idle(0.0)), (31, stand)]),
    ]


def spell_actions(arm_obj):
    """Ba tư thế của kỹ năng phép (khớp thời gian SpellSkill: thi triển ~0.6 s, bắn tại ~0.14 s).
    Tay phải giải phẫu (xương _L) cầm gậy; tay trái mở ra làm tay dẫn phép. Chỉ phần thân trên được
    dùng (AnimationTree lọc xương), chân vẫn theo animation đi bộ."""
    stand = idle_pose(0.0)

    def P(over):
        return {**stand, "grip_L": 1.0, **over}

    ready = P({
        "Clavicle_L": (-0.16, 0, -0.20), "UpperArm_L": (1.35, 0, -0.14), "UpperArmTwist_L": (0, -0.15, 0),
        "LowerArm_L": (0.25, 0, 0), "ForearmTwist_L": (0, -0.20, 0),
        "Clavicle_R": (-0.14, 0, 0.16), "UpperArm_R": (1.18, 0, 0.50), "UpperArmTwist_R": (0, 0.18, 0),
        "LowerArm_R": (0.3, 0, 0), "ForearmTwist_R": (0, 0.32, 0),
        "Chest": (0.07, 0, 0), "Spine": (0.03, 0, 0), "loc:Hips": (0, -0.04, 0),
    })
    gather = P({
        "Clavicle_L": (0.05, 0, -0.10), "UpperArm_L": (0.85, 0, -0.1), "UpperArmTwist_L": (0, 0.12, 0),
        "LowerArm_L": (1.5, 0, 0), "ForearmTwist_L": (0, 0.25, 0),
        "Clavicle_R": (0.05, 0, 0.10), "UpperArm_R": (0.5, 0, 0.5), "UpperArmTwist_R": (0, -0.10, 0),
        "LowerArm_R": (0.9, 0, 0), "ForearmTwist_R": (0, 0.20, 0), "Chest": (0.04, 0, 0),
    })
    lift = P({
        "Clavicle_L": (-0.20, 0, -0.24), "UpperArm_L": (1.55, 0, -0.08), "UpperArmTwist_L": (0, -0.18, 0),
        "LowerArm_L": (0.1, 0, 0), "ForearmTwist_L": (0, -0.22, 0),
        "Clavicle_R": (-0.16, 0, 0.20), "UpperArm_R": (1.40, 0, 0.45), "UpperArmTwist_R": (0, 0.18, 0),
        "LowerArm_R": (0.15, 0, 0), "ForearmTwist_R": (0, 0.35, 0),
        "Chest": (0.1, -0.15, 0), "loc:Hips": (0, -0.03, 0),
    })
    cast = key_poses(arm_obj, "spell_cast", [(1, P({})), (6, gather), (12, lift), (19, ready)])

    def hold(t):
        return P({
            **ready,
            "Clavicle_L": (-0.16, 0, -0.20 - 0.02 * sin(t)),
            "UpperArm_L": (1.35 + 0.03 * sin(t), 0, -0.14),
            "UpperArm_R": (1.18 - 0.04 * sin(t + 0.2), 0, 0.50 + 0.03 * sin(t)),
            "Chest": (0.07 + 0.015 * sin(t), 0, 0),
            "loc:Hips": (0, -0.04 + 0.004 * sin(t), 0),
        })
    hold_a = key_cycle(arm_obj, "spell_hold", 30, hold)

    pull = P({
        "Clavicle_L": (0.10, 0, -0.12), "UpperArm_L": (1.00, 0, -0.15), "UpperArmTwist_L": (0, 0.15, 0),
        "LowerArm_L": (0.9, 0, 0), "ForearmTwist_L": (0, 0.25, 0),
        "Clavicle_R": (0.08, 0, 0.14), "UpperArm_R": (0.85, 0, 0.55), "UpperArmTwist_R": (0, -0.12, 0),
        "LowerArm_R": (0.7, 0, 0), "ForearmTwist_R": (0, 0.20, 0),
        "Chest": (0.2, 0.12, 0), "Spine": (0.06, 0, 0), "loc:Hips": (0, -0.05, 0),
    })
    thrust = P({
        "Clavicle_L": (-0.24, 0, -0.16), "UpperArm_L": (1.48, 0, -0.04), "UpperArmTwist_L": (0, -0.20, 0),
        "LowerArm_L": (0.02, 0, 0), "ForearmTwist_L": (0, -0.28, 0),
        "Clavicle_R": (-0.22, 0, 0.20), "UpperArm_R": (1.42, 0, 0.78), "UpperArmTwist_R": (0, 0.22, 0),
        "LowerArm_R": (0.05, 0, 0), "ForearmTwist_R": (0, 0.40, 0),
        "Chest": (-0.14, -0.1, 0), "Spine": (-0.05, 0, 0), "Head": (0.06, 0, 0),
        "loc:Hips": (0, -0.07, 0),
    })
    release = key_poses(arm_obj, "spell_release", [
        (1, ready), (5, pull), (8, thrust), (30, thrust), (42, P({}))])
    return [cast, hold_a, release]


def attack_actions(arm_obj):
    """Hai đòn vung gậy luân phiên (tay phải giải phẫu = xương _L cầm gậy), chỉ thân trên.
    Khớp PlayerCombat: Hitbox bật ~0.25 s, hồi chiêu 0.5 s (30 khung/giây): dồn lực -> chém (khung 8)
    -> theo đà -> thu về. Đòn B chém ngược chiều đòn A."""
    stand = idle_pose(0.0)

    def P(over):
        return {**stand, "grip_L": 1.0, **over}

    def slash(side):
        # side=+1: chém từ phải-trên xuống trái-dưới; -1: ngược lại (xoay thân ngược chiều)
        wind = P({
            "Clavicle_L": (0.14 * side, 0, -0.22),
            "UpperArm_L": (1.75, 0, -0.30 - 0.30 * side), "UpperArmTwist_L": (0, 0.24 * side, 0),
            "LowerArm_L": (1.2, 0, 0), "ForearmTwist_L": (0, 0.42 * side, 0),
            "Clavicle_R": (-0.06, 0, 0.10), "UpperArm_R": (0.5, 0, 0.45), "LowerArm_R": (0.6, 0, 0),
            "Chest": (0.05, 0.38 * side, 0.0), "Spine": (0.02, 0.18 * side, 0.0),
            "Head": (0.0, -0.10 * side, 0.0), "loc:Hips": (0, -0.05, 0),
        })
        hit = P({
            "Clavicle_L": (-0.22, 0, -0.14),
            "UpperArm_L": (1.28, 0, -0.18 + 0.22 * side), "UpperArmTwist_L": (0, -0.22 * side, 0),
            "LowerArm_L": (0.12, 0, 0), "ForearmTwist_L": (0, -0.45 * side, 0),
            "Clavicle_R": (0.08, 0, 0.12), "UpperArm_R": (0.35, 0, 0.7), "LowerArm_R": (0.4, 0, 0),
            "Chest": (-0.10, -0.50 * side, 0.0), "Spine": (-0.04, -0.24 * side, 0.0),
            "Head": (0.04, 0.12 * side, 0.0), "loc:Hips": (0, -0.08, 0.03),
        })
        follow = P({
            "Clavicle_L": (-0.16, 0, -0.08),
            "UpperArm_L": (0.95, 0, -0.1 + 0.30 * side), "UpperArmTwist_L": (0, -0.18 * side, 0),
            "LowerArm_L": (0.30, 0, 0), "ForearmTwist_L": (0, -0.35 * side, 0),
            "UpperArm_R": (0.3, 0, 0.6), "LowerArm_R": (0.4, 0, 0),
            "Chest": (-0.06, -0.60 * side, 0.0), "Spine": (-0.02, -0.28 * side, 0.0),
            "Head": (0.02, 0.15 * side, 0.0), "loc:Hips": (0, -0.06, 0.02),
        })
        return [(1, P({})), (5, wind), (8, hit), (12, follow), (19, P({}))]

    return [key_poses(arm_obj, "attack_a", slash(1)), key_poses(arm_obj, "attack_b", slash(-1))]


def hit_actions(arm_obj):
    """Bị đánh: thân trên giật ngửa ngắn (~0.3 s, 30 khung/giây) rồi về. Chỉ thân trên được dùng
    (AnimationNodeOneShot lọc xương), chân vẫn đi/chạy. Góc x dương = ngả ra sau (âm = cúi tới)."""
    stand = idle_pose(0.0)

    def P(over):
        return {**stand, **over}

    recoil = P({
        "Spine": (0.16, 0.0, 0.05), "Chest": (0.30, 0.0, 0.07),
        "Neck": (0.12, 0.0, 0.0), "Head": (0.24, 0.0, -0.05),
        "UpperArm_L": (0.30, 0, 0.50), "UpperArm_R": (0.30, 0, -0.50),
        "LowerArm_L": (0.35, 0, 0), "LowerArm_R": (0.35, 0, 0),
    })
    settle = P({
        "Spine": (0.07, 0.0, 0.02), "Chest": (0.12, 0.0, 0.03),
        "Neck": (0.05, 0.0, 0.0), "Head": (0.10, 0.0, -0.02),
        "UpperArm_L": (0.2, 0, 0.25), "UpperArm_R": (0.2, 0, -0.25),
        "LowerArm_L": (0.25, 0, 0), "LowerArm_R": (0.25, 0, 0),
    })
    return [key_poses(arm_obj, "hit_react", [(1, P({})), (3, recoil), (6, settle), (10, P({}))])]


def roll_actions(arm_obj):
    """Cú lăn sát đất: hạ trọng tâm thấp, thu gối/tay gọn rồi xoay Hips trọn một vòng quanh tâm
    gần mặt sàn (~0.45 m) trước khi bung chân đứng dậy. Toàn thân (không lọc xương)."""
    stand = idle_pose(0.0)

    def P(over):
        return {**stand, **over}

    tuck_upper = {
        "Spine": (-0.65, 0, 0), "Chest": (-0.60, 0, 0), "Neck": (-0.35, 0, 0), "Head": (-0.25, 0, 0),
        "UpperLeg_L": (1.85, 0, 0.05), "UpperLeg_R": (1.85, 0, -0.05),
        "LowerLeg_L": (-2.20, 0, 0), "LowerLeg_R": (-2.20, 0, 0),
        "Foot_L": (0.45, 0, 0), "Foot_R": (0.45, 0, 0),
        "UpperArm_L": (1.15, 0, 0.25), "UpperArm_R": (1.15, 0, -0.25),
        "LowerArm_L": (1.85, 0, 0), "LowerArm_R": (1.85, 0, 0),
    }
    dive_crouch = P({
        "Hips": (-0.45, 0.0, 0.0), "loc:Hips": (0, -0.22, 0.04),
        "Spine": (-0.32, 0, 0), "Chest": (-0.28, 0, 0), "Head": (0.0, 0, 0),
        "UpperLeg_L": (0.95, 0, 0), "UpperLeg_R": (0.95, 0, 0),
        "LowerLeg_L": (-1.55, 0, 0), "LowerLeg_R": (-1.55, 0, 0),
        "Foot_L": (0.45, 0, 0), "Foot_R": (0.45, 0, 0),
        "UpperArm_L": (0.90, 0, 0.15), "UpperArm_R": (0.90, 0, -0.15),
        "LowerArm_L": (1.25, 0, 0), "LowerArm_R": (1.25, 0, 0),
    })
    roll_q1 = P({**tuck_upper, "Hips": (-math.pi * 0.5, 0.0, 0.0), "loc:Hips": (0, -0.42, 0.0)})
    roll_q2 = P({**tuck_upper, "Hips": (-math.pi, 0.0, 0.0), "loc:Hips": (0, -0.34, 0.0)})
    roll_q3 = P({
        **tuck_upper,
        "Hips": (-math.pi * 1.5, 0.0, 0.0), "loc:Hips": (0, -0.40, 0.0),
        "UpperLeg_L": (1.25, 0, 0.04), "UpperLeg_R": (1.25, 0, -0.04),
        "LowerLeg_L": (-1.70, 0, 0), "LowerLeg_R": (-1.70, 0, 0),
    })
    open_up = P({
        "Hips": (-math.tau + 0.15, 0.0, 0.0), "loc:Hips": (0, -0.18, 0.0),
        "Spine": (-0.12, 0, 0), "Chest": (-0.10, 0, 0),
        "UpperLeg_L": (0.70, 0, 0), "UpperLeg_R": (0.35, 0, 0),
        "LowerLeg_L": (-0.95, 0, 0), "LowerLeg_R": (-0.55, 0, 0),
        "Foot_L": (0.25, 0, 0), "Foot_R": (0.15, 0, 0),
        "UpperArm_L": (0.65, 0, 0.30), "UpperArm_R": (0.65, 0, -0.30),
        "LowerArm_L": (0.50, 0, 0), "LowerArm_R": (0.50, 0, 0),
    })
    end_stand = P({"Hips": (-math.tau, 0.0, 0.0)})
    return [key_poses(arm_obj, "roll", [
        (1, P({})), (3, dive_crouch), (6, roll_q1), (9, roll_q2), (12, roll_q3), (15, open_up), (17, end_stand)
    ])]


def exhausted_idle_pose(t):
    """Tư thế thở dốc khi cạn thể lực: khom vai, gối khuỵu, hai tay buông thấp nặng nề theo nhịp thở 1.6 s."""
    br_chest = sin(t)
    br_sh = sin(t - 0.14)
    th_l, flex_l = 0.28, 0.50
    th_r, flex_r = 0.36, 0.58
    lift = (LEG_UP + LEG_LO) - LEG_UP * math.cos(th_l) - LEG_LO * math.cos(th_l - flex_l)
    return {
        "loc:Hips": (0.0, -lift - 0.012 * (0.5 - 0.5 * cos(t)), 0.04),
        "Hips": (0.0, -0.06, 0.03),
        "Spine": (-0.28 - 0.035 * br_chest, 0.03, 0.0),
        "Chest": (-0.24 - 0.055 * br_chest, 0.04, 0.0),
        "Neck": (0.20 + 0.03 * br_sh, -0.03, 0.0),
        "Head": (0.14 + 0.04 * br_sh, -0.04, 0.0),
        "UpperLeg_L": (th_l, 0.06, -0.08),
        "UpperLeg_R": (th_r, -0.06, 0.08),
        "LowerLeg_L": (-flex_l, 0.0, 0.0),
        "LowerLeg_R": (-flex_r, 0.0, 0.0),
        "Foot_L": (flex_l - th_l, 0.0, 0.04),
        "Foot_R": (flex_r - th_r, 0.0, -0.04),
        "Clavicle_L": (0.08 + 0.04 * br_sh, 0.0, -0.06 - 0.03 * br_sh),
        "Clavicle_R": (0.08 + 0.04 * br_sh, 0.0, 0.06 + 0.03 * br_sh),
        "UpperArm_L": (0.36 - 0.03 * br_sh, 0.0, -0.18 - 0.02 * br_sh),
        "UpperArm_R": (0.38 - 0.03 * br_sh, 0.0, 0.18 + 0.02 * br_sh),
        "LowerArm_L": (0.48 + 0.04 * br_sh, 0.0, 0.0),
        "LowerArm_R": (0.48 + 0.04 * br_sh, 0.0, 0.0),
        "Hand_L": (0.08, 0.0, 0.06),
        "Hand_R": (0.08, 0.0, -0.06),
        "fist_L": 0.15,
        "fist_R": 0.15,
    }


def locomotion_transition_actions(arm_obj):
    """5 clip chuyển pha di chuyển & cạn thể lực: run_start, hard_stop, pivot_180, land_heavy, exhausted_idle."""
    stand = idle_pose(0.0)

    def P(over):
        return {**stand, **over}

    run_coil = P({
        "loc:Hips": (0.0, -0.08, 0.04), "Hips": (0.0, 0.14, 0.0),
        "Spine": (-0.18, -0.08, 0.0), "Chest": (-0.14, -0.10, 0.0), "Head": (0.26, 0.10, 0.0),
        "UpperLeg_L": (0.58, 0.0, -0.04), "LowerLeg_L": (-0.92, 0.0, 0.0), "Foot_L": (0.34, 0.0, 0.0),
        "UpperLeg_R": (-0.24, 0.0, 0.04), "LowerLeg_R": (-0.46, 0.0, 0.0), "Foot_R": (-0.18, 0.0, 0.0), "Toe_R": (0.45, 0.0, 0.0),
        "UpperArm_L": (-0.38, 0.0, -0.22), "LowerArm_L": (0.85, 0.0, 0.0),
        "UpperArm_R": (0.54, 0.0, 0.22), "LowerArm_R": (1.05, 0.0, 0.0),
        "fist_L": 0.55, "fist_R": 0.55,
    })
    run_drive = P({
        "loc:Hips": (0.0, -0.11, -0.03), "Hips": (0.0, -0.12, 0.0),
        "Spine": (-0.26, 0.06, 0.0), "Chest": (-0.20, 0.10, 0.0), "Head": (0.36, -0.12, 0.0),
        "UpperLeg_L": (0.88, 0.0, -0.04), "LowerLeg_L": (-1.08, 0.0, 0.0), "Foot_L": (0.20, 0.0, 0.0),
        "UpperLeg_R": (-0.44, 0.0, 0.04), "LowerLeg_R": (-0.18, 0.0, 0.0), "Foot_R": (-0.40, 0.0, 0.0), "Toe_R": (0.35, 0.0, 0.0),
        "UpperArm_L": (-0.56, 0.0, -0.24), "LowerArm_L": (0.95, 0.0, 0.0),
        "UpperArm_R": (0.78, 0.0, 0.24), "LowerArm_R": (1.12, 0.0, 0.0),
        "fist_L": 0.55, "fist_R": 0.55,
    })
    stop_skid = P({
        "loc:Hips": (0.02, -0.17, 0.06), "Hips": (0.0, -0.28, 0.04),
        "Spine": (0.08, 0.14, 0.02), "Chest": (0.12, 0.18, 0.03), "Head": (-0.12, -0.22, -0.03),
        "UpperLeg_L": (0.68, 0.0, -0.08), "LowerLeg_L": (-0.54, 0.0, 0.0), "Foot_L": (0.28, 0.0, 0.0),
        "UpperLeg_R": (-0.22, 0.0, 0.10), "LowerLeg_R": (-0.88, 0.0, 0.0), "Foot_R": (0.20, 0.0, 0.0),
        "UpperArm_L": (-0.35, 0.0, -0.58), "LowerArm_L": (0.55, 0.0, 0.0),
        "UpperArm_R": (0.48, 0.0, 0.56), "LowerArm_R": (0.68, 0.0, 0.0),
        "fist_L": 0.35, "fist_R": 0.35,
    })
    stop_absorb = P({
        "loc:Hips": (0.01, -0.11, 0.03), "Hips": (0.0, -0.12, 0.02),
        "Spine": (-0.04, 0.06, 0.0), "Chest": (-0.03, 0.08, 0.0), "Head": (0.06, -0.10, 0.0),
        "UpperLeg_L": (0.38, 0.0, -0.05), "LowerLeg_L": (-0.62, 0.0, 0.0), "Foot_L": (0.24, 0.0, 0.0),
        "UpperLeg_R": (-0.06, 0.0, 0.06), "LowerLeg_R": (-0.42, 0.0, 0.0), "Foot_R": (0.18, 0.0, 0.0),
        "UpperArm_L": (-0.12, 0.0, -0.34), "LowerArm_L": (0.36, 0.0, 0.0),
        "UpperArm_R": (0.22, 0.0, 0.34), "LowerArm_R": (0.40, 0.0, 0.0),
        "fist_L": 0.15, "fist_R": 0.15,
    })
    pivot_plant = P({
        "loc:Hips": (0.0, -0.10, 0.02), "Hips": (0.0, 0.32, 0.06),
        "Spine": (-0.16, 0.18, 0.04), "Chest": (-0.12, 0.22, 0.04), "Head": (0.20, -0.25, -0.03),
        "UpperLeg_L": (0.52, 0.08, -0.14), "LowerLeg_L": (-0.92, 0.0, 0.0), "Foot_L": (0.36, 0.0, 0.0),
        "UpperLeg_R": (-0.14, -0.08, 0.12), "LowerLeg_R": (-0.68, 0.0, 0.0), "Foot_R": (0.22, 0.0, 0.0),
        "UpperArm_L": (0.38, 0.0, -0.36), "LowerArm_L": (0.95, 0.0, 0.0),
        "UpperArm_R": (-0.32, 0.0, 0.36), "LowerArm_R": (0.95, 0.0, 0.0),
        "fist_L": 0.50, "fist_R": 0.50,
    })
    pivot_whip = P({
        "loc:Hips": (0.0, -0.17, 0.02), "Hips": (0.0, -0.68, -0.07),
        "Spine": (-0.22, -0.36, -0.05), "Chest": (-0.18, -0.46, -0.06), "Head": (0.26, 0.48, 0.05),
        "UpperLeg_L": (0.48, 0.14, -0.18), "LowerLeg_L": (-0.88, 0.0, 0.0), "Foot_L": (0.36, 0.0, 0.0),
        "UpperLeg_R": (-0.26, -0.12, 0.18), "LowerLeg_R": (-0.74, 0.0, 0.0), "Foot_R": (0.24, 0.0, 0.0),
        "UpperArm_L": (-0.38, 0.0, -0.30), "LowerArm_L": (1.10, 0.0, 0.0),
        "UpperArm_R": (0.58, 0.0, 0.30), "LowerArm_R": (1.10, 0.0, 0.0),
        "fist_L": 0.55, "fist_R": 0.55,
    })
    land_impact = P({
        "loc:Hips": (0.0, -0.20, 0.04),
        "Spine": (-0.28, -0.04, 0.0), "Chest": (-0.18, -0.06, 0.0), "Head": (0.32, 0.05, 0.0),
        "UpperLeg_L": (0.82, 0.0, -0.10), "LowerLeg_L": (-1.45, 0.0, 0.0), "Foot_L": (0.58, 0.0, 0.0),
        "UpperLeg_R": (0.58, 0.0, 0.12), "LowerLeg_R": (-1.25, 0.0, 0.0), "Foot_R": (0.52, 0.0, 0.0),
        "UpperArm_L": (0.65, 0.0, -0.25), "LowerArm_L": (0.35, 0.0, 0.0),
        "UpperArm_R": (-0.25, 0.0, 0.42), "LowerArm_R": (0.65, 0.0, 0.0),
    })
    land_brace = P({
        "loc:Hips": (0.0, -0.45, 0.10), "Hips": (0.0, -0.18, 0.03),
        "Spine": (-0.44, -0.10, 0.02), "Chest": (-0.36, -0.16, 0.03), "Head": (0.52, 0.18, -0.02),
        "UpperLeg_L": (1.12, 0.0, -0.14), "LowerLeg_L": (-1.92, 0.0, 0.0), "Foot_L": (0.76, 0.0, 0.0),
        "UpperLeg_R": (0.72, 0.0, 0.16), "LowerLeg_R": (-1.68, 0.0, 0.0), "Foot_R": (0.62, 0.0, 0.0),
        "Clavicle_L": (0.10, 0.0, -0.08),
        "UpperArm_L": (1.05, 0.0, -0.22), "LowerArm_L": (0.14, 0.0, 0.0), "Hand_L": (-0.82, 0.0, 0.0),
        "UpperArm_R": (-0.58, 0.0, 0.50), "LowerArm_R": (0.68, 0.0, 0.0),
        "fist_L": 0.0, "fist_R": 0.40,
    })
    land_hold = {
        **land_brace, "loc:Hips": (0.0, -0.40, 0.08),
        "UpperArm_L": (0.95, 0.0, -0.22), "Hand_L": (-0.65, 0.0, 0.0),
    }
    land_rise = P({
        "loc:Hips": (0.0, -0.18, 0.04),
        "Spine": (-0.22, -0.04, 0.0), "Chest": (-0.15, -0.06, 0.0), "Head": (0.26, 0.06, 0.0),
        "UpperLeg_L": (0.58, 0.0, -0.08), "LowerLeg_L": (-1.05, 0.0, 0.0), "Foot_L": (0.44, 0.0, 0.0),
        "UpperLeg_R": (0.42, 0.0, 0.10), "LowerLeg_R": (-0.88, 0.0, 0.0), "Foot_R": (0.38, 0.0, 0.0),
        "UpperArm_L": (0.42, 0.0, -0.26), "LowerArm_L": (0.35, 0.0, 0.0),
        "UpperArm_R": (-0.20, 0.0, 0.34), "LowerArm_R": (0.42, 0.0, 0.0),
    })
    return [
        key_poses(arm_obj, "run_start", [(1, run_coil), (4.5, run_drive), (8.5, gait(0.25, RUN))]),
        key_poses(arm_obj, "hard_stop", [(1, gait(0.10, RUN)), (4.5, stop_skid), (8.5, stop_absorb), (12.4, stand)]),
        key_poses(arm_obj, "pivot_180", [(1, pivot_plant), (5, pivot_whip), (9.4, gait(0.15, RUN))]),
        key_poses(arm_obj, "land_heavy", [(1, land_impact), (4.5, land_brace), (7.5, land_hold), (10.5, land_rise), (13.6, stand)]),
        key_cycle(arm_obj, "exhausted_idle", 48, exhausted_idle_pose),
    ]


def build_animations(arm_obj):
    actions = [
        key_cycle(arm_obj, "idle", 90, idle_pose),
        key_cycle(arm_obj, "walk", 24, lambda t: gait(t, WALK)),
        key_cycle(arm_obj, "run", 24, lambda t: gait(t, RUN)),
        # đi lùi chủ động bằng gait_back(t), cùng chu kỳ 24 khung (0.80 s) để sync BlendSpace2D
        key_cycle(arm_obj, "walk_back", 24, gait_back),
        key_cycle(arm_obj, "strafe_right", 24, lambda t: strafe(t, 1)),
        key_cycle(arm_obj, "strafe_left", 24, lambda t: strafe(t, -1)),
        key_cycle(arm_obj, "turn_left", 24, lambda t: turn_in_place(t, 1)),
        key_cycle(arm_obj, "turn_right", 24, lambda t: turn_in_place(t, -1)),
        key_cycle(arm_obj, "crouch_idle", 90, crouch_idle),
        key_cycle(arm_obj, "crouch_walk", 24, lambda t: gait(t, CROUCH)),
    ]
    # tư thế nắm chặt của các ngón (chỉ các track ngón được dùng, bằng bộ lọc trong AnimationTree)
    actions.append(key_poses(arm_obj, "grip", [(1, {"grip_L": 1.0, "grip_R": 1.0}),
                                               (10, {"grip_L": 1.0, "grip_R": 1.0})]))
    actions += jump_actions(arm_obj)
    actions += fall_actions(arm_obj)
    actions += spell_actions(arm_obj)
    actions += attack_actions(arm_obj)
    actions += hit_actions(arm_obj)
    actions += roll_actions(arm_obj)
    actions += locomotion_transition_actions(arm_obj)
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
    return {"triangles": tri_count, "bones": len(BONES), "actions": [a.name for a in actions]}


if __name__ == "__main__":
    argv = sys.argv
    args = argv[argv.index("--") + 1:] if "--" in argv else argv[1:]
    out = args[0] if args else None
    print(build(clean=True, export_path=out))
