"""Điêu khắc giải phẫu (cơ bắp, nét mặt) lên thân mannequin liền khối.

Cách làm: sau khi build_player.py dựng thân bằng các khối loft (mật độ cao), mỗi cơ là một
"bướu mềm" (Gauss 2D) đẩy các đỉnh gần đó ra (hoặc lõm vào, nếu strength < 0) dọc pháp tuyến.
Không thêm/bớt đỉnh nên trọng số skin và bộ xương giữ nguyên; animation không bị ảnh hưởng.

Mỗi cơ: dict(axis, sign, at=(u, v), r=(ru, rv), k, bones, side=None, mirror=True)
- axis "y": cơ ở mặt trước (sign +1) hoặc sau (-1) thân; footprint theo (x, z).
- axis "x": cơ ở mặt ngoài (+1) / trong (-1) của chi bên +X; footprint theo (y, z).
- k: độ nổi (mét); âm = rãnh lõm. bones: chỉ đỉnh thuộc các xương này (theo trọng số) mới bị đẩy.
- mirror: tự tạo bản đối xứng (x -> -x), với axis "x" đổi cả sign.
Chỉnh tổng thể bằng ANATOMY_STRENGTH (0 = tắt, 1 = mặc định); chỉnh từng cơ ngay trong bảng MUSCLES.
"""
import math

ANATOMY_STRENGTH = 1.6
FACE_EDGE = (0.10, 0.65)  # n·hướng: dưới 0.10 = không ảnh hưởng, trên 0.65 = ảnh hưởng đủ

TORSO = ("Hips", "Spine", "Chest", "Clavicle_L", "Clavicle_R")
ARM_U = ("UpperArm_L", "UpperArm_R", "UpperArmTwist_L", "UpperArmTwist_R", "Clavicle_L", "Clavicle_R", "Chest")
ARM_L = ("LowerArm_L", "LowerArm_R", "ForearmTwist_L", "ForearmTwist_R", "UpperArm_L", "UpperArm_R")
LEG_U = ("UpperLeg_L", "UpperLeg_R", "Hips")
LEG_L = ("LowerLeg_L", "LowerLeg_R", "UpperLeg_L", "UpperLeg_R")
NECK = ("Neck", "Chest", "Head")
HEAD = ("Head", "Neck")


def M(axis, sign, u, v, ru, rv, k, bones, side=None, mirror=True):
    return dict(axis=axis, sign=sign, at=(u, v), r=(ru, rv), k=k, bones=bones, side=side, mirror=mirror)


AX = 0.27  # tâm cánh tay (giống build_player.AX)
LX = 0.095  # tâm chân

MUSCLES = [
    # ---------------------------------------------------------------- ngực
    M("y", +1, 0.095, 1.375, 0.085, 0.058, 0.020, TORSO),  # cơ ngực lớn
    M("y", +1, 0.085, 1.465, 0.090, 0.030, 0.008, TORSO),  # ngực trên / xương đòn
    M("y", +1, 0.090, 1.305, 0.095, 0.012, -0.008, TORSO),  # đường chân ngực
    M("y", +1, 0.000, 1.370, 0.011, 0.110, -0.010, TORSO, mirror=False),  # rãnh giữa ngực
    # ---------------------------------------------------------------- bụng (sáu múi)
    M("y", +1, 0.036, 1.250, 0.030, 0.026, 0.011, TORSO),
    M("y", +1, 0.036, 1.185, 0.031, 0.026, 0.011, TORSO),
    M("y", +1, 0.036, 1.120, 0.031, 0.026, 0.010, TORSO),
    M("y", +1, 0.034, 1.050, 0.030, 0.024, 0.008, TORSO),
    M("y", +1, 0.000, 1.150, 0.007, 0.160, -0.006, TORSO, mirror=False),  # đường trắng giữa bụng
    M("x", +1, 0.030, 1.150, 0.060, 0.090, 0.007, TORSO),  # cơ chéo bụng
    M("y", +1, 0.080, 0.985, 0.022, 0.060, -0.006, TORSO),  # rãnh chữ V hông
    # ---------------------------------------------------------------- lưng
    M("y", -1, 0.120, 1.300, 0.090, 0.130, 0.016, TORSO),  # cơ lưng rộng
    M("y", -1, 0.065, 1.505, 0.075, 0.070, 0.016, TORSO + NECK),  # cơ thang
    M("y", -1, 0.110, 1.410, 0.060, 0.050, 0.009, TORSO),  # bả vai
    M("y", -1, 0.000, 1.280, 0.010, 0.170, -0.008, TORSO, mirror=False),  # rãnh cột sống
    M("y", -1, 0.038, 1.100, 0.030, 0.100, 0.008, TORSO),  # cơ dựng sống
    M("y", -1, 0.088, 0.880, 0.075, 0.070, 0.022, LEG_U),  # mông
    # ---------------------------------------------------------------- vai và tay
    M("x", +1, 0.040, 1.395, 0.034, 0.075, 0.013, ARM_U),  # delta trước
    M("x", +1, 0.000, 1.400, 0.036, 0.080, 0.015, ARM_U),  # delta giữa
    M("x", +1, -0.040, 1.395, 0.034, 0.075, 0.013, ARM_U),  # delta sau
    M("y", +1, AX, 1.300, 0.030, 0.075, 0.013, ARM_U),  # nhị đầu
    M("y", -1, AX, 1.310, 0.036, 0.095, 0.014, ARM_U),  # tam đầu
    M("x", +1, -0.005, 1.300, 0.030, 0.080, 0.006, ARM_U),  # tam đầu (đầu ngoài)
    M("y", +1, AX, 1.095, 0.030, 0.055, 0.009, ARM_L),  # cơ cánh tay quay
    M("x", -1, 0.000, 1.075, 0.040, 0.070, 0.008, ARM_L),  # cơ gấp cẳng tay
    M("x", +1, -0.010, 1.050, 0.035, 0.075, 0.007, ARM_L),  # cơ duỗi cẳng tay
    # ---------------------------------------------------------------- chân
    M("y", +1, LX, 0.740, 0.036, 0.150, 0.016, LEG_U),  # cơ đùi trước
    M("x", +1, 0.010, 0.700, 0.050, 0.140, 0.016, LEG_U),  # cơ rộng ngoài
    M("x", -1, 0.020, 0.585, 0.034, 0.052, 0.014, LEG_U),  # cơ rộng trong (giọt nước)
    M("y", -1, LX, 0.700, 0.042, 0.140, 0.011, LEG_U),  # gân kheo
    M("y", -1, LX + 0.024, 0.360, 0.026, 0.070, 0.016, LEG_L),  # bắp chân (đầu ngoài)
    M("y", -1, LX - 0.024, 0.360, 0.026, 0.070, 0.016, LEG_L),  # bắp chân (đầu trong)
    M("y", -1, LX, 0.255, 0.040, 0.060, 0.006, LEG_L),  # cơ dép
    # ---------------------------------------------------------------- cổ và đầu
    M("y", +1, 0.032, 1.550, 0.014, 0.050, 0.005, NECK),  # cơ ức đòn chũm
    M("y", +1, 0.000, 1.665, 0.013, 0.030, 0.010, HEAD, mirror=False),  # sống mũi
    M("y", +1, 0.000, 1.640, 0.020, 0.012, 0.005, HEAD, mirror=False),  # đầu mũi / mũi
    M("y", +1, 0.045, 1.727, 0.045, 0.011, 0.005, HEAD),  # gờ mày
    M("y", +1, 0.042, 1.703, 0.022, 0.011, -0.004, HEAD),  # hốc mắt
    M("y", +1, 0.062, 1.668, 0.025, 0.020, 0.005, HEAD),  # gò má
    M("y", +1, 0.000, 1.600, 0.030, 0.022, 0.008, HEAD, mirror=False),  # cằm
    M("x", +1, 0.020, 1.640, 0.050, 0.030, 0.004, HEAD),  # xương hàm
]


def _expand(muscles):
    """Thêm bản đối xứng (x -> -x) và gán side cho cơ axis 'x'."""
    out = []
    for m in muscles:
        base = dict(m)
        if base["axis"] == "x":
            base["side"] = +1
        out.append(base)
        if m["mirror"]:
            mir = dict(m)
            if m["axis"] == "y":
                mir["at"] = (-m["at"][0], m["at"][1])
            else:
                mir["sign"] = -m["sign"]
                mir["side"] = -1
            out.append(mir)
    return out


def _smooth(x, lo, hi):
    t = max(0.0, min(1.0, (x - lo) / (hi - lo)))
    return t * t * (3.0 - 2.0 * t)


def sculpt(bm, group_index, strength=None):
    """Đẩy đỉnh của bm theo bảng MUSCLES. group_index: {tên xương: chỉ số nhóm đỉnh}."""
    k_all = ANATOMY_STRENGTH if strength is None else strength
    if k_all == 0.0:
        return 0
    dvert = bm.verts.layers.deform.verify()
    bm.normal_update()
    muscles = _expand(MUSCLES)
    prepared = []
    for m in muscles:
        prepared.append((m, [group_index[b] for b in m["bones"] if b in group_index]))
    moves = []
    for v in bm.verts:
        p, n = v.co, v.normal
        weights = v[dvert]
        total = 0.0
        for m, idxs in prepared:
            u, w = (p.x, p.z) if m["axis"] == "y" else (p.y, p.z)
            du = (u - m["at"][0]) / m["r"][0]
            dw = (w - m["at"][1]) / m["r"][1]
            e = du * du + dw * dw
            if e > 9.0:
                continue
            if m["side"] is not None and p.x * m["side"] <= 0.0:
                continue
            facing = (n.y if m["axis"] == "y" else n.x) * m["sign"]
            face = _smooth(facing, *FACE_EDGE)
            if face <= 0.0:
                continue
            mask = 0.0
            for i in idxs:
                mask += weights.get(i, 0.0)
            if mask <= 0.0:
                continue
            total += m["k"] * math.exp(-e) * face * min(mask, 1.0)
        if total != 0.0:
            moves.append((v, n * (total * k_all)))
    for v, d in moves:
        v.co += d
    return len(moves)
