"""Hoạt ảnh góc nhìn người chơi dựng trong Blender (M47b) -> `assets/animations/lowpoly/viewmodel.glb`.

3 Empty: `sword` (tư thế TUYỆT ĐỐI của SwordPivot trong khung viewmodel), `gun` (GunPivot) và `part` (độ lệch của bộ phận chuyển động của súng:
băng / ống trượt / nắp / khoá nòng so với chỗ cũ). Mỗi clip là một NLA track keyframe dày 30 fps. Vị trí viết theo quy ước Godot (m), góc Euler
độ YXZ, đổi sang trục Blender (x, -z, y) khi ghi key. Hằng số nền lấy từ Global.VIEWMODEL (sword_pos/guard_pos...) - đổi nền thì dựng lại clip.
Clip kiếm: VM_Swing (0-0.30 lấy đà, 0.30-0.42 chém, 0.42-0.82 follow-through + thu về), VM_Parry (0-0.06 vào, 0.06-0.24 giữ, 0.24-0.42 hạ),
VM_ParryHit, VM_ParryFail, VM_Clash. Clip súng: VM_Reload_<id> (pistol/shotgun/launcher/sniper) = tay súng hạ xuống, các bước nạp, nâng lên.
Chạy: `REDLINER_VM_OUT=assets/animations/lowpoly python3 tools/blender/make_viewmodel_clips.py` (bpy) hoặc dán vào Blender; REDLINER_VM_BLEND=<.blend> để lưu.
"""
import math
import os
import tempfile

import bpy
from mathutils import Quaternion

OUT_DIR = os.environ.get("REDLINER_VM_OUT", tempfile.gettempdir())
BLEND = os.environ.get("REDLINER_VM_BLEND", "")
FPS = 30

SW_POS, SW_ROT = (0.34, -0.55, -0.6), (72.0, 0.0, -6.0)
GUARD_POS, GUARD_ROT = (0.2, -0.2, -0.62), (12.0, 82.0, 8.0)
GUN_POS = (-0.3, -0.26, -0.5)
GUN_LOW_POS, GUN_LOW_ROT = (GUN_POS[0], GUN_POS[1] - 0.35, GUN_POS[2] + 0.1), (-40.0, 0.0, 25.0)


def g(v):
    return (v[0], -v[2], v[1])


def euler_q(e):
    ex, ey, ez = (math.radians(a) for a in e)
    q = Quaternion((0, 1, 0), ey) @ Quaternion((1, 0, 0), ex) @ Quaternion((0, 0, 1), ez)
    return Quaternion((q.w, q.x, -q.z, q.y))


def clamp01(x):
    return min(max(x, 0.0), 1.0)


def e_lin(u):
    return clamp01(u)


def e_in(u):
    return clamp01(u) ** 3


def e_out(u):
    return 1.0 - (1.0 - clamp01(u)) ** 3


def e_io(u):
    u = clamp01(u)
    return u * u * (3.0 - 2.0 * u)


def e_elastic(u):
    u = clamp01(u)
    if u >= 1.0:
        return 1.0
    return 2.0 ** (-10.0 * u) * math.sin((u * 10.0 - 0.75) * 2.0 * math.pi / 3.0) + 1.0


def add(a, b):
    return tuple(x + y for x, y in zip(a, b))


def mix(a, b, t):
    return tuple(x + (y - x) * t for x, y in zip(a, b))


def track(t, segs):
    """segs: [(t0, t1, (pos, rot) từ, (pos, rot) đến, easing)] liên tiếp. Trả về (pos, rot) tại t (giữ tư thế cuối nếu quá hạn)."""
    for t0, t1, A, B, ez in segs:
        if t <= t1:
            e = ez((t - t0) / max(t1 - t0, 1e-6))
            return mix(A[0], B[0], e), mix(A[1], B[1], e)
    last = segs[-1][3]
    return last[0], last[1]


REST_SW = (SW_POS, SW_ROT)
REST_GUN = (GUN_POS, (0.0, 0.0, 0.0))
Z3 = (0.0, 0.0, 0.0)


def swing(t):
    back = (add(SW_POS, (0.1, 0.06, 0.18)), (88.0, 45.0, -35.0))
    hold = (add(back[0], (0.012, 0.008, 0.025)), (90.0, 47.0, -36.0))
    fwd = (add(SW_POS, (-0.2, -0.04, -0.28)), (0.0, -55.0, -22.0))
    follow = (add(fwd[0], (-0.03, -0.015, -0.05)), (-6.0, -62.0, -24.0))
    return {"sword": track(t, [(0.0, 0.24, REST_SW, back, e_out), (0.24, 0.30, back, hold, e_lin), (0.30, 0.42, hold, fwd, e_in),
                               (0.42, 0.46, fwd, follow, e_out), (0.46, 0.82, follow, REST_SW, e_io)])}


def parry(t):
    guard = (GUARD_POS, GUARD_ROT)
    held = (add(GUARD_POS, (0.0, 0.006, 0.012)), add(GUARD_ROT, (-1.5, 1.0, 0.0)))
    return {"sword": track(t, [(0.0, 0.06, REST_SW, guard, e_out), (0.06, 0.24, guard, held, e_lin), (0.24, 0.42, held, REST_SW, e_io)])}


def parry_hit(t):
    guard = (GUARD_POS, GUARD_ROT)
    out = (add(GUARD_POS, (0.06, 0.04, -0.16)), add(GUARD_ROT, (-10.0, 16.0, -10.0)))
    return {"sword": track(t, [(0.0, 0.07, guard, out, e_out), (0.07, 0.35, out, REST_SW, e_io)])}


def parry_fail(t):
    low = (add(SW_POS, (-0.05, -0.2, 0.1)), (25.0, 30.0, -35.0))
    return {"sword": track(t, [(0.0, 0.08, REST_SW, low, e_out), (0.08, 0.53, low, REST_SW, e_elastic)])}


def clash(t):
    up = (add(SW_POS, (-0.1, 0.12, 0.12)), (104.0, 30.0, -32.0))
    return {"sword": track(t, [(0.0, 0.06, REST_SW, up, e_out), (0.06, 0.46, up, REST_SW, e_elastic)])}


# bước nạp: [trọng số, lệch vị trí so với "low", góc]  (giống Viewmodel.reload_steps)
STEPS = {
    "pistol": [[0.35, (0.0, 0.02, 0.0), (-40.0, 0.0, 10.0)], [0.3, (0.0, -0.045, 0.0), (-46.0, 0.0, 20.0)], [0.35, (0.0, 0.0, 0.0), (-40.0, 0.0, 25.0)]],
    "shotgun": [[0.2, (0.0, 0.03, 0.0), (-32.0, 0.0, 38.0)], [0.2, (0.02, -0.03, 0.0), (-40.0, 0.0, 30.0)], [0.2, (0.02, -0.03, 0.0), (-42.0, 0.0, 32.0)],
                [0.15, (0.0, 0.04, 0.0), (-20.0, 0.0, 12.0)], [0.25, (0.0, 0.06, -0.06), (-8.0, 0.0, 5.0)]],
    "launcher": [[0.25, (0.05, 0.1, 0.0), (-30.0, 0.0, 40.0)], [0.35, (0.0, 0.12, 0.02), (-20.0, 0.0, 45.0)], [0.2, (0.0, 0.06, 0.0), (-35.0, 0.0, 25.0)],
                 [0.2, (0.0, 0.0, 0.0), (-40.0, 0.0, 25.0)]],
    "sniper": [[0.2, (0.0, 0.04, 0.0), (-25.0, 0.0, 50.0)], [0.25, (0.0, 0.05, 0.05), (-25.0, 0.0, 55.0)], [0.3, (0.0, -0.03, 0.02), (-35.0, 0.0, 45.0)],
               [0.25, (0.0, 0.0, 0.0), (-30.0, 0.0, 40.0)]],
}
TOTAL = {"pistol": 1.1, "shotgun": 1.8, "launcher": 2.2, "sniper": 2.2}
DOWN = UP = 0.2


def win(p, a, b):
    u = clamp01((p - a) / max(b - a, 1e-4))
    return u * u * (3.0 - 2.0 * u)


def part_delta(wid, p):
    """Độ lệch (pos, rot) của bộ phận chuyển động theo tiến độ nạp p (0..1) - cùng cửa sổ với Viewmodel._update_parts."""
    pos, rot = [0.0, 0.0, 0.0], [0.0, 0.0, 0.0]
    if wid == "pistol":
        pos[1] += -0.14 * (win(p, 0.18, 0.34) - win(p, 0.5, 0.68))
    elif wid == "shotgun":
        pos[2] += 0.07 * (win(p, 0.78, 0.88) - win(p, 0.88, 0.98))
    elif wid == "launcher":
        o = win(p, 0.1, 0.25) - win(p, 0.75, 0.9)
        rot[0] += -75.0 * o
        pos[1] += 0.05 * o
    elif wid == "sniper":
        lift = win(p, 0.2, 0.3) - win(p, 0.82, 0.9)
        pull = win(p, 0.3, 0.45) - win(p, 0.7, 0.82)
        rot[2] += 70.0 * lift
        pos[2] += 0.08 * pull
    return tuple(pos), tuple(rot)


def reload_fn(wid):
    T = TOTAL[wid]
    hold = T - DOWN - UP
    low = (GUN_LOW_POS, GUN_LOW_ROT)
    poses = [low]
    segs = [(0.0, DOWN, REST_GUN, low, e_io)]
    t0 = DOWN
    prev = low
    for w, dp, rot in STEPS[wid]:
        nxt = (add(GUN_LOW_POS, dp), rot)
        segs.append((t0, t0 + hold * w, prev, nxt, e_io))
        t0 += hold * w
        prev = nxt
    segs.append((T - UP, T, prev, REST_GUN, e_io))

    def fn(t):
        return {"gun": track(t, segs), "part": part_delta(wid, clamp01(t / T))}
    return fn


CLIPS = [("VM_Swing", 0.82, swing), ("VM_Parry", 0.42, parry), ("VM_ParryHit", 0.35, parry_hit), ("VM_ParryFail", 0.53, parry_fail), ("VM_Clash", 0.46, clash)]
for _wid in ("pistol", "shotgun", "launcher", "sniper"):
    CLIPS.append(("VM_Reload_" + _wid, TOTAL[_wid], reload_fn(_wid)))


def build():
    for o in list(bpy.data.objects):
        bpy.data.objects.remove(o, do_unlink=True)
    for a in list(bpy.data.actions):
        bpy.data.actions.remove(a)
    scene = bpy.context.scene
    scene.render.fps = FPS
    emp = {}
    for name in ("sword", "gun", "part"):
        e = bpy.data.objects.new(name, None)
        e.empty_display_type = "ARROWS"
        e.empty_display_size = 0.1
        e.rotation_mode = "QUATERNION"
        scene.collection.objects.link(e)
        emp[name] = e
    report = []
    for cname, length, fn in CLIPS:
        n = int(round(length * FPS))
        used = set(fn(0.0).keys())
        for en in used:
            e = emp[en]
            ad = e.animation_data or e.animation_data_create()
            act = bpy.data.actions.new("%s|%s" % (cname, en))
            ad.action = act
            for f in range(n + 1):
                pos, rot = fn(f / FPS)[en]
                e.location = g(pos)
                e.rotation_quaternion = euler_q(rot)
                e.keyframe_insert("location", frame=f)
                e.keyframe_insert("rotation_quaternion", frame=f)
            tr = ad.nla_tracks.new()
            tr.name = cname
            tr.strips.new(cname, 0, act)
            ad.action = None
        report.append({"clip": cname, "frames": n + 1, "empties": sorted(used)})
    return emp, report


def main():
    emp, report = build()
    bpy.ops.object.select_all(action="DESELECT")
    for e in emp.values():
        e.select_set(True)
    os.makedirs(OUT_DIR, exist_ok=True)
    path = os.path.join(OUT_DIR, "viewmodel.glb")
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True, export_animations=True,
                              export_animation_mode="NLA_TRACKS", export_nla_strips=True, export_optimize_animation_size=False,
                              export_optimize_animation_keep_anim_object=True, export_extras=False)
    if BLEND:
        bpy.ops.wm.save_as_mainfile(filepath=BLEND)
    return {"out": path, "bytes": os.path.getsize(path), "clips": report}


if __name__ == "__main__":
    print(main())
