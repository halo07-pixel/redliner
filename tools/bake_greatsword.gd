extends SceneTree
## Bake clip đại kiếm cho X Bot (IK hai khớp) thành data/anim/greatsword.tres. Chạy lại sau khi sửa dáng hoặc đổi rig:
##   godot --headless --path . -s tools/bake_greatsword.gd
## Ghi chú xương: model nhìn về -Z; hậu tố `_L` là bên PHẢI của nhân vật (+X).

const OUT := "res://data/anim/greatsword.tres"
const BAKE_FPS := 30.0
const RUN_T := 0.6
const BUFF_T := 1.0
const SWORD_LAG := 0.12  # phần chu kỳ bước mà kiếm trễ sau hông
const RUN_SPEED := 5.0  # khớp Player.walk_speed; chạy nhanh hơn thì Animator tăng tốc clip
const WALK_T := 0.80  # 24 khung @ 30 FPS, đồng bộ pha trong BlendSpace2D
const WALK_DUTY := 0.55
const RUSH_T := 0.48
const RUSH_SPEED := 11.5  # khớp Player.rush_speed
const DUTY := 0.3
const IDLE_T := 2.4
const GRIP_GAP := 0.17  # khoảng cách hai bàn tay trên chuôi
const FLAT := Vector3(1, 0.3, 0)
## Góc xoay cổ tay quanh chuôi (rad), cố định để lưỡi kiếm không tự xoay. greatsword.tscn xoay bù -ROLL_R.
var roll_r := 0.0
var roll_l := 0.0

var sk: Skeleton3D
var player_anim: AnimationPlayer
var _wrist_state := {}  # góc cầm/xoay khuỷu khung trước, để đòn chém không giật
var stats := {"tip": 9.0, "wrist": 0.0}


func id(n: String) -> int:
	return sk.find_bone(n)


func gpos(n: String) -> Vector3:
	return sk.get_bone_global_pose(id(n)).origin


func set_global_basis(n: String, b: Basis) -> void:
	var p := sk.get_bone_parent(id(n))
	var pb := sk.get_bone_global_pose(p).basis if p >= 0 else Basis.IDENTITY
	sk.set_bone_pose_rotation(id(n), (pb.inverse() * b).orthonormalized().get_rotation_quaternion())


func aim(bone: String, child: String, dir: Vector3) -> void:
	var q := Quaternion((gpos(child) - gpos(bone)).normalized(), dir.normalized())
	set_global_basis(bone, Basis(q) * sk.get_bone_global_pose(id(bone)).basis)


func twist(bone: String, deg: float) -> void:
	set_global_basis(bone, Basis(Vector3.UP, deg_to_rad(deg)) * sk.get_bone_global_pose(id(bone)).basis)


## IK hai khớp: khuỷu/gối lệch về phía pole.
func ik(a: String, b: String, c: String, target: Vector3, pole: Vector3) -> void:
	var l1 := (gpos(b) - gpos(a)).length()
	var l2 := (gpos(c) - gpos(b)).length()
	var s := gpos(a)
	var to := target - s
	var d := clampf(to.length(), absf(l1 - l2) + 0.01, l1 + l2 - 0.001)
	var u := to.normalized()
	var v := (pole - u * pole.dot(u)).normalized()
	var x := (l1 * l1 - l2 * l2 + d * d) / (2.0 * d)
	var mid := s + u * x + v * sqrt(maxf(l1 * l1 - x * x, 0.0))
	aim(a, b, mid - s)
	aim(b, c, target - gpos(b))


static func grip_basis(dir: Vector3, roll: float) -> Basis:
	var y := dir.normalized()
	var z := (FLAT - y * FLAT.dot(y)).normalized().rotated(y, roll)
	return Basis(y.cross(z), y, z)


## Đặt tay sao cho socket (tâm nắm) nằm đúng trên chuôi, +Y của socket dọc theo chuôi.
func hold(right: bool, grip: Vector3, dir: Vector3, pole: Vector3, roll: float) -> void:
	var side := "_L" if right else "_R"
	var sock := "Socket_HandRight" if right else "Socket_HandLeft"
	var rel := sk.get_bone_global_rest(id("Hand" + side)).affine_inverse() * sk.get_bone_global_rest(id(sock))
	var hb := Transform3D(grip_basis(dir, roll), grip) * rel.affine_inverse()
	ik("UpperArm" + side, "LowerArm" + side, "Hand" + side, hb.origin, pole)
	set_global_basis("Hand" + side, hb.basis.orthonormalized())


## Góc xoay quanh chuôi cho cổ tay ít gập nhất ở dáng thủ thế.
func best_roll(right: bool, p: Dictionary) -> float:
	var side := "_L" if right else "_R"
	var best := 0.0
	var best_cost := INF
	for k in 72:
		var a := TAU * k / 72.0
		roll_r = a if right else roll_r
		roll_l = a if not right else roll_l
		apply(p)
		var fore := (gpos("Hand" + side) - gpos("LowerArm" + side)).normalized()
		var finger := (gpos("Middle1" + side) - gpos("Hand" + side)).normalized()
		var cost := fore.angle_to(finger)
		if cost < best_cost:
			best_cost = cost
			best = a
	return best


## Đòn chém: mỗi khung chọn góc cầm quanh chuôi + độ xoay khuỷu ít gập cổ tay nhất. `home` = 1 ép về góc
## cầm chuẩn (đầu/cuối clip). Xương socket tay phải được xoay bù nên lưỡi kiếm không xoay theo cổ tay.
func hold_free(right: bool, grip: Vector3, sb: Basis, pole: Vector3, home: float) -> void:
	var side := "_L" if right else "_R"
	var sock := "Socket_HandRight" if right else "Socket_HandLeft"
	var rel := sk.get_bone_global_rest(id("Hand" + side)).affine_inverse() * sk.get_bone_global_rest(id(sock))
	var base: float = roll_r if right else roll_l
	var last: float = _wrist_state.get(side, base)
	var last_sw: float = _wrist_state.get(side + "sw", 0.0)
	var axis := (grip - gpos("UpperArm" + side)).normalized()
	var torso := [gpos("Hips"), gpos("Chest"), gpos("Neck"), gpos("Head")]
	var best := base
	var best_sw := 0.0
	var cost := INF
	for j in range(-5, 6):
		var sw := j * 0.2
		for i in 72:
			var a := TAU * i / 72.0
			_solve(side, rel, Basis(sb.y, a) * sb, grip, pole.rotated(axis, sw))
			var c := wrist_bend(side) + 0.22 * absf(angle_difference(last, a)) + 0.6 * absf(sw - last_sw) + 0.15 * absf(sw)
			var elbow := gpos("LowerArm" + side)
			for n in 3:
				c += 8.0 * maxf(0.17 - elbow.distance_to(Geometry3D.get_closest_point_to_segment(elbow, torso[n], torso[n + 1])), 0.0)
			if c < cost:
				cost = c
				best = a
				best_sw = sw
	best = lerp_angle(best, base, home)
	best_sw = lerpf(best_sw, 0.0, home)
	_wrist_state[side] = best
	_wrist_state[side + "sw"] = best_sw
	_solve(side, rel, Basis(sb.y, best) * sb, grip, pole.rotated(axis, best_sw))
	stats.wrist = maxf(stats.wrist, rad_to_deg(wrist_bend(side)))
	if right:
		var blade := Basis(sb.y, roll_r) * sb
		set_global_basis(sock, blade)


func wrist_bend(side: String) -> float:
	return (gpos("Hand" + side) - gpos("LowerArm" + side)).angle_to(gpos("Middle1" + side) - gpos("Hand" + side))


func _solve(side: String, rel: Transform3D, sb: Basis, grip: Vector3, pole: Vector3) -> void:
	var hb := Transform3D(sb, grip) * rel.affine_inverse()
	ik("UpperArm" + side, "LowerArm" + side, "Hand" + side, hb.origin, pole)
	set_global_basis("Hand" + side, hb.basis.orthonormalized())


func foot(side: String, pos: Vector3, pitch: float, pole: Vector3) -> void:
	ik("UpperLeg" + side, "LowerLeg" + side, "Foot" + side, pos, pole)
	set_global_basis("Foot" + side, Basis(Vector3.RIGHT, pitch) * sk.get_bone_global_rest(id("Foot" + side)).basis)


func fingers() -> void:
	var a := player_anim.get_animation(&"grip")
	for t in a.get_track_count():
		if a.track_get_type(t) != Animation.TYPE_ROTATION_3D:
			continue
		var bone := String(a.track_get_path(t).get_concatenated_subnames())
		for f in ["Index", "Middle", "Ring", "Pinky", "Thumb"]:
			if f in bone and id(bone) >= 0:
				sk.set_bone_pose_rotation(id(bone), a.rotation_track_interpolate(t, 0.0))


func apply(p: Dictionary) -> void:
	_apply_body(p)
	var dir: Vector3 = p.dir.normalized()
	hold(true, p.grip, dir, p.rpole, roll_r)
	if p.has("lhand"):
		var lh_pos: Vector3 = p.lhand
		var lh_dir: Vector3 = p.get("ldir", Vector3(0.0, -0.9, -0.4))
		hold(false, lh_pos, lh_dir.normalized(), p.lpole, roll_l)
	else:
		hold(false, p.grip - dir * GRIP_GAP, dir, p.lpole, roll_l)
	_apply_head()


func apply_attack(p: Dictionary) -> void:
	_apply_body(p)
	var sb := Basis(p.q as Quaternion)
	hold_free(true, p.grip, sb, p.rpole, p.home)
	hold_free(false, p.grip - sb.y * GRIP_GAP, sb, p.lpole, p.home)
	_apply_head()


func _apply_body(p: Dictionary) -> void:
	sk.reset_bone_poses()
	sk.set_bone_pose_position(id("Hips"), sk.get_bone_rest(id("Hips")).origin + p.hips)
	twist("Hips", p.hyaw)
	var hbank: float = p.get("hip_bank", 0.0)
	if absf(hbank) > 0.01 and id("Hips") >= 0:
		var hid := id("Hips")
		sk.set_bone_pose_rotation(hid, sk.get_bone_pose_rotation(hid) * Quaternion(Vector3.FORWARD, deg_to_rad(hbank)))
	foot("_L", p.fr, p.frp, p.krp)
	foot("_R", p.fl, p.flp, p.klp)
	aim("Spine", "Chest", Vector3(0, 1, p.lean * 0.6))
	twist("Spine", p.cyaw * 0.45)
	aim("Chest", "Neck", Vector3(0.02, 1, p.lean))
	twist("Chest", p.cyaw * 0.55)
	var cy: float = p.get("clav_yaw", 0.0)
	var cp: float = p.get("clav_pitch", 0.0)
	if absf(cy) > 0.01 or absf(cp) > 0.01:
		if id("Clavicle_L") >= 0:
			var cr := sk.get_bone_pose_rotation(id("Clavicle_L"))
			sk.set_bone_pose_rotation(id("Clavicle_L"), cr * Quaternion.from_euler(Vector3(deg_to_rad(cp), deg_to_rad(cy), 0.0)))
		if id("Clavicle_R") >= 0:
			var cl := sk.get_bone_pose_rotation(id("Clavicle_R"))
			sk.set_bone_pose_rotation(id("Clavicle_R"), cl * Quaternion.from_euler(Vector3(deg_to_rad(-cp * 0.35), deg_to_rad(-cy * 0.45), 0.0)))
	fingers()


func _apply_head() -> void:
	aim("Neck", "Head", Vector3(0, 1, -0.05))
	set_global_basis("Head", Basis(Vector3.RIGHT, -0.06) * sk.get_bone_global_rest(id("Head")).basis)


# ---------------------------------------------------------------- các dáng
static func smooth(x: float) -> float:
	x = clampf(x, 0.0, 1.0)
	return x * x * (3.0 - 2.0 * x)


func key(hy: float, hz: float, hyaw: float, lean: float, cyaw: float, fr: Vector3, frp: float,
		fl: Vector3, flp: float, grip: Vector3, dir: Vector3) -> Dictionary:
	return {"hips": Vector3(0, hy, hz), "hyaw": hyaw, "hip_bank": 0.0, "lean": lean, "cyaw": cyaw,
		"clav_yaw": 0.0, "clav_pitch": 0.0, "fr": fr, "frp": frp,
		"fl": fl, "flp": flp, "grip": grip, "dir": dir.normalized(),
		"krp": Vector3(0.6, 0, -0.7), "klp": Vector3(-0.2, 0, -1),
		"rpole": Vector3(0.7, 0.1, 0.7), "lpole": Vector3(-0.8, -0.5, -0.2)}


static func with_lag(p: Dictionary, hip_bank: float, clav_yaw: float, clav_pitch: float) -> Dictionary:
	p.hip_bank = hip_bank
	p.clav_yaw = clav_yaw
	p.clav_pitch = clav_pitch
	return p


func stance() -> Dictionary:
	# Dáng đứng chuẩn Asta: đứng hiên ngang không ngồi xổm, chân trái bước nhẹ trước,
	# 1 tay phải vác Demon-Slayer Sword trên vai phải, vai trái thả lỏng giữ thăng bằng.
	var p := key(-0.08, 0.0, -14.0, -0.14, -20.0,
		Vector3(0.22, 0.09, 0.24), 0.04,
		Vector3(-0.19, 0.09, -0.26), -0.04,
		Vector3(0.24, 1.44, -0.08), Vector3(0.24, 0.42, 0.87).normalized())
	p.krp = Vector3(0.24, 0, -1.0)
	p.klp = Vector3(-0.18, 0, -1.0)
	p.rpole = Vector3(0.85, -0.25, 0.30)
	p.lhand = Vector3(-0.29, 0.89, -0.05)
	p.ldir = Vector3(-0.10, -0.92, -0.38)
	p.lpole = Vector3(-0.75, -0.35, 0.45)
	return p


func guard(t: float) -> Dictionary:
	var breath := sin(t / 1.2 * TAU) * 0.008
	var p := key(-0.18 + breath, 0.02, -18, -0.24, -14, Vector3(0.24, 0.09, 0.34), 0.0,
		Vector3(-0.20, 0.09, -0.34), 0.0, Vector3(-0.12, 1.24 + breath, -0.46), Vector3(0.66, 0.65, -0.22).normalized())
	p.krp = Vector3(0.26, 0, -0.95)
	p.klp = Vector3(-0.22, 0, -0.95)
	p.rpole = Vector3(0.85, -0.35, 0.25)
	p.lpole = Vector3(-0.85, -0.25, -0.15)
	return p


func charge_hold(t: float) -> Dictionary:
	var breath := sin(t / 1.2 * TAU) * 0.008
	var tremor := sin(t * 28.0) * 0.004
	var p := ak(-0.34 + breath, 0.04, -38, -0.28, -52, Vector3(-0.24, 0.10, -0.52),
		Vector3(0.30 + tremor, 1.38 + breath, 0.08), dq(Vector3(0.32, 0.58, 0.75).normalized(), FLAT),
		Vector3(0.85, -0.25, 0.35), Vector3(-0.75, -0.45, -0.25))
	p.fr = Vector3(0.34, 0.09, 0.46)
	p.home = 1.0
	return p


func idle(t: float) -> Dictionary:
	var p := stance()
	var w := sin(TAU * t / IDLE_T)
	var w2 := sin(TAU * t / IDLE_T - 0.65)
	p.hips += Vector3(0, 0.012 * w, 0)
	p.grip += Vector3(0, 0.012 * w2, 0)
	p.dir = (p.dir + Vector3(0, 0.022 * w2, 0)).normalized()
	p.lhand = p.lhand + Vector3(0, 0.010 * w, -0.008 * w2)
	return p


func run_foot(u: float, x: float) -> Array:
	var travel := RUN_SPEED * RUN_T * DUTY
	var front := -0.38
	if u < DUTY:
		var k := u / DUTY
		var off := smooth((k - 0.6) / 0.4)
		return [Vector3(x, 0.09 + 0.09 * off, front + travel * k), -0.7 * off]
	var s := (u - DUTY) / (1.0 - DUTY)
	var y := 0.09 + 0.09 * (1.0 - smooth(s * 3.0)) + 0.34 * sin(PI * pow(s, 0.75))
	var pitch := lerpf(-0.7, -1.1, smooth(s * 3.0)) if s < 0.33 else lerpf(-1.1, 0.12, smooth((s - 0.33) / 0.5))
	return [Vector3(x, y, lerpf(front + travel, front, smooth(s))), pitch]


## Chạy kéo kiếm 1 tay (chuẩn Asta): thân đổ tới tự nhiên, tay phải duỗi dọc sườn kéo kiếm thấp,
## tay trái đánh đối trọng ngược pha bước chân (không vắt chéo qua bụng).
func run(ph: float) -> Dictionary:
	var r := run_foot(fposmod(ph, 1.0), 0.14)
	var l := run_foot(fposmod(ph + 0.5, 1.0), -0.14)
	var bob := -cos(2.0 * TAU * (ph - DUTY * 0.5))
	var c := cos(TAU * ph)
	var grip := Vector3(0.30, 0.88 + 0.026 * bob, -0.04 + 0.04 * c)
	var tip_h := 0.06 + 0.035 * maxf(sin(2.0 * TAU * ph - 0.6), 0.0)
	var dy := -(grip.y - tip_h) / 1.6
	var side := 0.30
	return {"fr": r[0], "frp": r[1], "fl": l[0], "flp": l[1],
		"krp": Vector3(0.18, 0, -1), "klp": Vector3(-0.18, 0, -1),
		"hips": Vector3(0.015 * sin(TAU * ph), -0.15 + 0.032 * bob, -0.02), "lean": -0.58,
		"hyaw": -10.0 + 9.0 * c, "cyaw": -22.0 - 6.0 * c,
		"grip": grip, "dir": Vector3(side, dy, sqrt(maxf(1.0 - dy * dy - side * side, 0.05))),
		"rpole": Vector3(0.65, 0.1, 0.65),
		"lhand": Vector3(-0.30, 1.04 + 0.02 * bob, -0.14 - 0.18 * c),
		"ldir": Vector3(-0.15, -0.65, -0.74 - 0.12 * c),
		"lpole": Vector3(-0.70, -0.25, 0.65)}


func walk_foot(u: float, x: float, z_start: float, z_end: float, lift: float = 0.16) -> Array:
	if u < WALK_DUTY:
		var k := u / WALK_DUTY
		var off := smooth((k - 0.72) / 0.28)
		var pitch := lerpf(0.14, 0.0, smooth(k * 4.0)) - 0.45 * off
		return [Vector3(x, 0.09 + 0.05 * off, lerpf(z_start, z_end, k)), pitch]
	var s := (u - WALK_DUTY) / (1.0 - WALK_DUTY)
	var y := 0.09 + 0.05 * (1.0 - smooth(s * 2.5)) + lift * sin(PI * s)
	var pitch := lerpf(-0.45, -0.60, smooth(s * 2.5)) if s < 0.35 else lerpf(-0.60, 0.14, smooth((s - 0.35) / 0.65))
	return [Vector3(x, y, lerpf(z_end, z_start, smooth(s))), pitch]


func strafe_foot(u: float, x_start: float, x_end: float, z: float, lift: float = 0.15) -> Array:
	if u < WALK_DUTY:
		var k := u / WALK_DUTY
		var off := smooth((k - 0.72) / 0.28)
		return [Vector3(lerpf(x_start, x_end, k), 0.09 + 0.04 * off, z), -0.25 * off]
	var s := (u - WALK_DUTY) / (1.0 - WALK_DUTY)
	var y := 0.09 + 0.04 * (1.0 - smooth(s * 2.5)) + lift * sin(PI * s)
	var pitch := lerpf(-0.25, -0.35, smooth(s * 2.5)) if s < 0.4 else lerpf(-0.35, 0.0, smooth((s - 0.4) / 0.6))
	return [Vector3(lerpf(x_end, x_start, smooth(s)), y, z), pitch]


## Đi bộ chậm 1 tay vác đại kiếm trên vai phải, tay trái đánh nhẹ tự nhiên giữ thăng bằng.
func walk(ph: float) -> Dictionary:
	var r := walk_foot(fposmod(ph, 1.0), 0.15, -0.28, 0.28, 0.09)
	var l := walk_foot(fposmod(ph + 0.5, 1.0), -0.15, -0.28, 0.28, 0.09)
	var bob := -cos(2.0 * TAU * (ph - WALK_DUTY * 0.5))
	var c := cos(TAU * ph)
	var s := sin(TAU * ph)
	# Kiếm và cổ tay trễ sau nhịp hông một đoạn để không cứng theo thân.
	var cl := cos(TAU * (ph - SWORD_LAG))
	var sl := sin(TAU * (ph - SWORD_LAG))
	var bl := -cos(2.0 * TAU * (ph - SWORD_LAG - WALK_DUTY * 0.5))
	var pose := {"fr": r[0], "frp": r[1], "fl": l[0], "flp": l[1],
		"krp": Vector3(0.16, 0, -0.98), "klp": Vector3(-0.16, 0, -0.98),
		"hips": Vector3(0.022 * s, -0.09 + 0.015 * bob, 0.0), "lean": -0.18,
		"hyaw": -14.0 + 6.0 * c, "cyaw": -20.0 - 7.0 * c,
		"grip": Vector3(0.24 + 0.008 * sl, 1.43 + 0.020 * bl, -0.08 + 0.022 * cl),
		"dir": Vector3(0.24 + 0.050 * sl, 0.42 + 0.055 * bl, 0.87).normalized(),
		"rpole": Vector3(0.85, -0.25, 0.30),
		"lhand": Vector3(-0.28, 0.96 + 0.012 * bob, -0.06 - 0.12 * c),
		"ldir": Vector3(-0.12, -0.86, -0.49 - 0.08 * c),
		"lpole": Vector3(-0.75, -0.35, 0.50)}
	return with_lag(pose, 2.5 * s, 2.5 * sl, 2.0 * bl)


## Bật trạng thái kiếm (xem materials/sss.mp4): kiếm đưa chéo trước ngực, tay trái vuốt dọc lưỡi.
## Chỉ thân trên được phát (bone mask trong PlayerAnimation), chân giữ nhịp đi.
func buff(t: float) -> Dictionary:
	var u := t / BUFF_T
	var w := smooth(u / 0.28) * (1.0 - smooth((u - 0.76) / 0.24))
	var along := smooth((u - 0.28) / 0.45)
	var p := stance()
	var dir: Vector3 = (p.dir as Vector3).slerp(Vector3(-0.60, 0.50, -0.62).normalized(), w)
	var grip: Vector3 = (p.grip as Vector3).lerp(Vector3(0.18, 1.14, -0.34), w)
	var lhand: Vector3 = grip + dir * lerpf(0.16, 0.62, along) + Vector3(0.0, -0.05, 0.0)
	p.grip = grip
	p.dir = dir
	p.lhand = (p.lhand as Vector3).lerp(lhand, w)
	p.ldir = (p.ldir as Vector3).slerp(Vector3(0.45, 0.30, -0.84).normalized(), w)
	p.cyaw = lerpf(p.cyaw, -10.0, w)
	return p


## Bước lùi giữ kiếm chéo trước/vai, trọng tâm hạ thấp.
func walk_back(ph: float) -> Dictionary:
	var r := walk_foot(fposmod(ph, 1.0), 0.15, 0.34, -0.34, 0.14)
	var l := walk_foot(fposmod(ph + 0.5, 1.0), -0.15, 0.34, -0.34, 0.14)
	var bob := -cos(2.0 * TAU * (ph - WALK_DUTY * 0.5))
	var c := cos(TAU * ph)
	var s := sin(TAU * ph)
	return {"fr": r[0], "frp": r[1] * 0.5, "fl": l[0], "flp": l[1] * 0.5,
		"krp": Vector3(0.45, 0, -0.85), "klp": Vector3(-0.35, 0, -0.85),
		"hips": Vector3(0.02 * s, -0.32 + 0.020 * bob, 0.02), "lean": -0.38,
		"hyaw": -20.0 + 6.0 * c, "cyaw": -18.0 - 6.0 * c,
		"grip": Vector3(-0.06, 1.10 + 0.015 * bob, -0.38 + 0.015 * c),
		"dir": Vector3(0.58, 0.68, -0.44).normalized(),
		"rpole": Vector3(0.85, -0.35, 0.25), "lpole": Vector3(-0.85, -0.25, -0.15)}


## Đi ngang (dir_sign = -1.0 sang trái, +1.0 sang phải), giữ trọng lượng đại kiếm và xoay hông nhẹ.
func strafe(ph: float, dir_sign: float) -> Dictionary:
	var r := strafe_foot(fposmod(ph, 1.0), 0.20 + 0.22 * dir_sign, 0.20 - 0.22 * dir_sign, 0.20)
	var l := strafe_foot(fposmod(ph + 0.5, 1.0), -0.20 + 0.22 * dir_sign, -0.20 - 0.22 * dir_sign, -0.20)
	var bob := -cos(2.0 * TAU * (ph - WALK_DUTY * 0.5))
	var c := cos(TAU * ph)
	return {"fr": r[0], "frp": r[1], "fl": l[0], "flp": l[1],
		"krp": Vector3(0.40, 0, -0.85), "klp": Vector3(-0.35, 0, -0.85),
		"hips": Vector3(0.03 * sin(TAU * ph) * dir_sign, -0.28 + 0.020 * bob, 0.0), "lean": -0.40,
		"hyaw": -22.0 - 10.0 * dir_sign * c, "cyaw": -24.0 + 5.0 * dir_sign * c,
		"grip": Vector3(0.20 + 0.015 * dir_sign * c, 1.24 + 0.016 * bob, -0.20),
		"dir": Vector3(0.32, 0.56 + 0.015 * bob, 0.76).normalized(),
		"rpole": Vector3(0.85, -0.25, 0.35), "lpole": Vector3(-0.75, -0.45, -0.25)}


## Chạy bứt riêng: thân chúi thấp, sải bước dài, kéo kiếm thấp phía sau.
func rush_foot(u: float, x: float) -> Array:
	var travel := 1.45
	var front := -0.56
	if u < DUTY:
		var k := u / DUTY
		var off := smooth((k - 0.55) / 0.45)
		return [Vector3(x, 0.09 + 0.11 * off, front + travel * k), -0.85 * off]
	var s := (u - DUTY) / (1.0 - DUTY)
	var y := 0.09 + 0.10 * (1.0 - smooth(s * 3.0)) + 0.42 * sin(PI * pow(s, 0.75))
	var pitch := lerpf(-0.85, -1.2, smooth(s * 3.0)) if s < 0.33 else lerpf(-1.2, 0.15, smooth((s - 0.33) / 0.5))
	return [Vector3(x, y, lerpf(front + travel, front, smooth(s))), pitch]


## Chạy bứt kiểu Black Asta Surge: chúi cực thấp lao về trước, 1 tay phải ghì kiếm chéo sau lưng,
## tay trái giữ thăng bằng sườn trái.
func rush(ph: float) -> Dictionary:
	var r := rush_foot(fposmod(ph, 1.0), 0.15)
	var l := rush_foot(fposmod(ph + 0.5, 1.0), -0.15)
	var bob := -cos(2.0 * TAU * (ph - DUTY * 0.5))
	var c := cos(TAU * ph)
	var grip := Vector3(0.32 + sin(TAU * ph) * 0.03, 0.78 + 0.024 * bob, -0.06 + 0.03 * c)
	var tip_h := 0.22 + 0.05 * maxf(sin(2.0 * TAU * ph - 0.5), 0.0)
	var dy := -(grip.y - tip_h) / 1.6
	var side := 0.40
	return {"fr": r[0], "frp": r[1], "fl": l[0], "flp": l[1], "krp": Vector3(0.18, 0, -1), "klp": Vector3(-0.18, 0, -1),
		"hips": Vector3(0, -0.24 + 0.035 * bob, -0.05), "lean": -0.96, "hyaw": -14.0 + 10.0 * c, "cyaw": -30.0 - 5.0 * c,
		"grip": grip, "dir": Vector3(side, dy, sqrt(maxf(1.0 - dy * dy - side * side, 0.05))),
		"rpole": Vector3(0.75, 0.05, 0.7),
		"lhand": Vector3(-0.30, 0.92 + 0.02 * bob, -0.24 - 0.14 * c),
		"ldir": Vector3(-0.18, -0.55, -0.82),
		"lpole": Vector3(-0.75, -0.25, 0.60)}


func stance_two_handed() -> Dictionary:
	var p := stance()
	p.erase("lhand")
	p.erase("ldir")
	p.lpole = Vector3(-0.75, -0.45, -0.25)
	return p


## Lướt tới. Di chuyển do Player lo (lăn 0,55 s), clip chỉ có dáng; 0,2 s cuối để hòa ra.
func dash_keys() -> Array:
	var lunge := key(-0.43, -0.16, -12, -1.3, -20, Vector3(0.2, 0.2, 0.69), -0.9, Vector3(-0.16, 0.14, -0.66), 0.25,
		Vector3(0.33, 0.74, -0.24), Vector3(0.22, -0.4, 0.89))
	var glide := key(-0.44, -0.14, -16, -1.1, -22, Vector3(0.22, 0.14, 0.66), -0.7, Vector3(-0.16, 0.11, -0.66), 0.3,
		Vector3(0.33, 0.7, -0.2), Vector3(0.24, -0.38, 0.9))
	var brake := key(-0.38, 0.08, -34, -0.28, -30, Vector3(0.34, 0.09, 0.46), 0.0, Vector3(-0.22, 0.09, -0.58), 0.3,
		Vector3(0.24, 0.73, -0.06), Vector3(0.34, -0.42, 0.84))
	return [[0.0, stance_two_handed()], [0.08, lunge], [0.26, glide], [0.42, brake], [0.55, brake], [0.75, stance_two_handed()]]


## Né lùi khi bấm Q mà không bấm hướng.
func back_keys() -> Array:
	var hop := key(-0.2, 0.1, -26, -0.62, -30, Vector3(0.3, 0.2, 0.34), -0.5, Vector3(-0.2, 0.18, -0.36), -0.2,
		Vector3(0.26, 0.86, -0.1), Vector3(0.24, -0.46, 0.84))
	var land := key(-0.36, 0.08, -30, -0.55, -34, Vector3(0.32, 0.09, 0.52), 0.0, Vector3(-0.2, 0.09, -0.36), 0.0,
		Vector3(0.26, 0.76, -0.06), Vector3(0.26, -0.44, 0.84))
	return [[0.0, stance_two_handed()], [0.14, hop], [0.34, land], [0.5, land], [0.75, stance_two_handed()]]


## Phanh trượt cuối cú lướt: trụ chân rộng thấp, vặn hông hãm đà, quét mũi kiếm sát đất rồi hất về vai.
func slide_brake_keys() -> Array:
	var enter := ak(-0.44, 0.04, -42, -0.36, -38, Vector3(-0.34, 0.09, -0.66), Vector3(0.26, 0.74, -0.10),
		dq(Vector3(0.36, -0.39, 0.85), FLAT), Vector3(0.80, -0.15, 0.55), Vector3(-0.75, -0.45, -0.40))
	enter.fr = Vector3(0.40, 0.09, 0.42)
	enter.flp = 0.22
	enter.krp = Vector3(0.85, 0, -0.55)
	enter.klp = Vector3(-0.45, 0, -0.95)
	var arrest := ak(-0.47, 0.09, -56, -0.20, -46, Vector3(-0.38, 0.09, -0.72), Vector3(0.28, 0.70, 0.02),
		dq(Vector3(0.48, -0.39, 0.78), FLAT), Vector3(0.85, -0.15, 0.50), Vector3(-0.75, -0.45, -0.35))
	arrest.fr = Vector3(0.44, 0.09, 0.36)
	arrest.frp = -0.08
	arrest.flp = 0.28
	arrest.krp = Vector3(0.90, 0, -0.50)
	arrest.klp = Vector3(-0.50, 0, -0.92)
	var flick := ak(-0.38, 0.05, -44, -0.38, -42, Vector3(-0.30, 0.09, -0.56), Vector3(0.32, 0.96, 0.02),
		dq(Vector3(0.56, 0.22, 0.80), FLAT), Vector3(0.85, -0.25, 0.40), Vector3(-0.75, -0.45, -0.30))
	flick.fr = Vector3(0.38, 0.09, 0.42)
	flick.flp = 0.08
	flick.krp = Vector3(0.75, 0, -0.62)
	flick.klp = Vector3(-0.35, 0, -0.96)
	var rise := ak(-0.30, 0.03, -33, -0.44, -38, Vector3(-0.25, 0.09, -0.48), Vector3(0.26, 1.28, -0.10),
		dq(Vector3(0.36, 0.52, 0.77), FLAT), Vector3(0.85, -0.25, 0.35), Vector3(-0.75, -0.45, -0.25))
	rise.fr = Vector3(0.35, 0.09, 0.45)
	return [[0.0, enter, 0], [0.10, arrest, 0], [0.20, flick, 1], [0.29, rise, 0], [0.38, stance_attack(), 0]]


## Lướt nối (Double-Dash): hạ trọng tâm cực thấp, vặn vai đổi sải bước và ép gọn kiếm sát sườn.
func double_dash_keys() -> Array:
	var coil := ak(-0.45, -0.08, -24, -1.05, -32, Vector3(-0.20, 0.12, -0.54), Vector3(0.30, 0.75, -0.20),
		dq(Vector3(0.38, -0.24, 0.89), FLAT), Vector3(0.80, -0.10, 0.55), Vector3(-0.75, -0.45, -0.40))
	coil.fr = Vector3(0.24, 0.14, 0.54)
	coil.frp = -0.55
	coil.flp = 0.15
	var flicker := ak(-0.52, -0.18, 10, -1.30, 24, Vector3(-0.22, 0.18, 0.64), Vector3(0.27, 0.78, -0.26),
		dq(Vector3(0.56, -0.12, 0.82), FLAT), Vector3(0.85, -0.05, 0.45), Vector3(-0.75, -0.40, -0.45))
	flicker.fr = Vector3(0.28, 0.20, -0.58)
	flicker.frp = 0.30
	flicker.flp = -0.90
	flicker.krp = Vector3(0.30, 0, -0.90)
	flicker.klp = Vector3(-0.20, 0, -0.95)
	var glide := ak(-0.50, -0.15, 6, -1.22, 16, Vector3(-0.22, 0.12, 0.60), Vector3(0.28, 0.76, -0.22),
		dq(Vector3(0.52, -0.16, 0.84), FLAT), Vector3(0.85, -0.05, 0.45), Vector3(-0.75, -0.40, -0.45))
	glide.fr = Vector3(0.26, 0.13, -0.56)
	glide.frp = 0.20
	glide.flp = -0.70
	glide.krp = Vector3(0.30, 0, -0.90)
	glide.klp = Vector3(-0.20, 0, -0.95)
	var recover := ak(-0.38, 0.04, -22, -0.58, -24, Vector3(-0.24, 0.09, -0.50), Vector3(0.28, 0.96, -0.12),
		dq(Vector3(0.42, 0.22, 0.88), FLAT), Vector3(0.85, -0.25, 0.35), Vector3(-0.75, -0.45, -0.25))
	recover.fr = Vector3(0.32, 0.09, 0.48)
	return [[0.0, coil, 0], [0.09, flicker, 1], [0.22, glide, 2], [0.32, recover, 0], [0.42, stance_attack(), 0]]


static func sample(keys: Array, t: float) -> Dictionary:
	var i := 0
	while i < keys.size() - 2 and t > keys[i + 1][0]:
		i += 1
	var w := smooth((t - keys[i][0]) / (keys[i + 1][0] - keys[i][0]))
	var out := {}
	for n in keys[i][1]:
		out[n] = lerp(keys[i][1][n], keys[i + 1][1][n], w)
	return out


# ---------------------------------------------------------------- đòn chém
static func dq(dir: Vector3, flat: Vector3) -> Quaternion:
	var y := dir.normalized()
	var z := (flat - y * flat.dot(y)).normalized()
	return Basis(y.cross(z), y, z).get_rotation_quaternion()


## Khóa đòn chém: [thời điểm, dáng, nội suy vào khóa: 0 mượt, 1 tăng tốc, 2 đều].
func ak(hy: float, hz: float, hyaw: float, lean: float, cyaw: float, front: Vector3, grip: Vector3,
		q: Quaternion, rpole := Vector3(0.7, 0.1, 0.7), lpole := Vector3(-0.8, -0.5, -0.2)) -> Dictionary:
	var p := key(hy, hz, hyaw, lean, cyaw, Vector3(0.3, 0.09, 0.42), 0.0, front, 0.0, grip, Vector3.BACK)
	p.q = q
	p.rpole = rpole
	p.lpole = lpole
	return p


func stance_attack() -> Dictionary:
	var p := stance_two_handed()
	p.q = dq(p.dir, FLAT)
	return p


func slash_right_follow() -> Dictionary:  # hết nhát 1: kiếm bên trái, thấp + vai phải bị kéo trễ xuống
	return with_lag(ak(-0.36, -0.14, 2, -0.6, 32, Vector3(-0.22, 0.09, -0.62), Vector3(-0.16, 0.86, -0.34),
		dq(Vector3(-0.86, -0.34, -0.36), Vector3(0.3, -0.9, 0.2)), Vector3(0.6, -0.8, -0.2), Vector3(-0.8, -0.4, 0.4)),
		5.0, 15.0, -9.0)


func slash_left_follow() -> Dictionary:  # hết nhát 2: kiếm bên phải, thấp + lực văng sang phải
	return with_lag(ak(-0.36, -0.14, -30, -0.6, -40, Vector3(-0.22, 0.09, -0.62), Vector3(0.38, 0.94, -0.24),
		dq(Vector3(0.9, -0.22, -0.2), Vector3(0.1, 0.95, -0.2)), Vector3(0.8, -0.4, 0.4), Vector3(-0.6, -0.8, -0.2)),
		-5.5, -14.0, -8.0)


## Nhát 1: quật chéo cực nặng từ vai phải xuống trái bằng lực vặn phân tầng hông -> ngực -> vai -> kiếm.
func attack1_keys() -> Array:
	var wind := with_lag(ak(-0.23, 0.06, -44, -0.24, -58, Vector3(-0.20, 0.12, -0.46), Vector3(0.36, 1.46, 0.06),
		dq(Vector3(0.46, 0.56, 0.68), Vector3(0.8, -0.1, -0.45)), Vector3(1, -0.4, 0.2), Vector3(-0.6, -0.8, -0.3)),
		-4.5, -18.0, 10.0)
	var mid := with_lag(ak(-0.30, -0.06, -20, -0.44, -18, Vector3(-0.22, 0.12, -0.58), Vector3(0.24, 1.28, -0.38),
		dq(Vector3(0.78, 0.34, -0.52), Vector3(-0.4, 0.9, 0.0)), Vector3(1, -0.5, 0.2), Vector3(-0.7, -0.7, -0.2)),
		1.0, 8.0, 2.0)
	var hit := with_lag(ak(-0.36, -0.14, -6, -0.70, 14, Vector3(-0.22, 0.09, -0.62), Vector3(0.02, 1.08, -0.54),
		dq(Vector3(-0.12, 0.0, -0.99), Vector3(-0.45, 0.9, 0.0)), Vector3(0.9, -0.6, 0.2), Vector3(-0.8, -0.6, 0.2)),
		4.0, 14.0, -4.0)
	var follow_over := with_lag(ak(-0.39, -0.17, 4, -0.72, 38, Vector3(-0.22, 0.09, -0.62), Vector3(-0.22, 0.80, -0.32),
		dq(Vector3(-0.90, -0.36, -0.24), Vector3(0.3, -0.9, 0.2)), Vector3(0.55, -0.85, -0.2), Vector3(-0.8, -0.4, 0.4)),
		6.5, 20.0, -13.0)
	return [[0.0, stance_attack(), 0], [0.2, wind, 0], [0.3, mid, 1], [0.37, hit, 2],
		[0.46, follow_over, 2], [0.62, slash_right_follow(), 0], [0.95, stance_attack(), 0]]


## Nhát 2: nối từ cuối nhát 1, vặn hông quét ngược rộng từ trái sang phải.
func attack2_keys() -> Array:
	var wind := with_lag(ak(-0.26, -0.08, 16, -0.38, 48, Vector3(-0.22, 0.09, -0.60), Vector3(-0.20, 1.34, -0.14),
		dq(Vector3(-0.78, 0.44, 0.44), Vector3(0.3, -0.4, 0.85)), Vector3(0.5, -0.9, 0.0), Vector3(-1, -0.4, 0.2)),
		4.5, 16.0, 6.0)
	var mid := with_lag(ak(-0.32, -0.12, -4, -0.54, 16, Vector3(-0.22, 0.09, -0.62), Vector3(-0.10, 1.24, -0.46),
		dq(Vector3(-0.80, 0.20, -0.56), Vector3(0.3, 0.95, 0.0)), Vector3(0.7, -0.7, 0.0), Vector3(-1, -0.4, 0.2)),
		-1.5, -6.0, 0.0)
	var hit := with_lag(ak(-0.36, -0.16, -22, -0.70, -16, Vector3(-0.22, 0.09, -0.62), Vector3(0.12, 1.08, -0.54),
		dq(Vector3(0.08, 0.0, -0.99), Vector3(0.45, 0.9, 0.0)), Vector3(0.9, -0.6, 0.2), Vector3(-0.8, -0.6, 0.2)),
		-4.5, -14.0, -4.0)
	var follow_over := with_lag(ak(-0.39, -0.17, -32, -0.70, -46, Vector3(-0.22, 0.09, -0.62), Vector3(0.42, 0.88, -0.18),
		dq(Vector3(0.92, -0.26, -0.14), Vector3(0.1, 0.95, -0.2)), Vector3(0.8, -0.4, 0.4), Vector3(-0.6, -0.8, -0.2)),
		-7.0, -19.0, -11.0)
	return [[0.0, slash_right_follow(), 0], [0.2, wind, 0], [0.29, mid, 1], [0.36, hit, 2],
		[0.46, follow_over, 2], [0.62, slash_left_follow(), 0], [0.95, stance_attack(), 0]]


static func pitch_dir(deg: float, side: float) -> Vector3:
	return Vector3(side, sin(deg_to_rad(deg)), cos(deg_to_rad(deg))).normalized()


## Chém xoay 360° trong 0,65 s với bước trụ chân trái.
func spin(t: float) -> Dictionary:
	var u := clampf(t / 0.65, 0.0, 1.0)
	var hy := -0.30
	var hyaw := -30.0
	var cyaw := -36.0
	var rad := deg_to_rad(135.0)
	var fr := Vector3(0.34, 0.09, 0.46)
	var fl := Vector3(-0.22, 0.09, -0.48)
	if t <= 0.15:
		var w := smooth(t / 0.15)
		hy = lerpf(-0.28, -0.36, w)
		hyaw = lerpf(-30.0, -45.0, w)
		cyaw = lerpf(-36.0, -65.0, w)
	else:
		var su := smooth((t - 0.15) / 0.50)
		hy = -0.36 if u < 0.75 else lerpf(-0.36, -0.38, smooth((u - 0.75) / 0.25))
		hyaw = -45.0 + 360.0 * su
		cyaw = lerpf(-65.0, -28.0, su)
		rad = deg_to_rad(135.0 - 360.0 * su)
	if u > 0.2 and u < 0.75:
		var lift := sin(PI * clampf((u - 0.2) / 0.50, 0.0, 1.0))
		fr = Vector3(lerpf(0.34, 0.42, smooth((u - 0.2) / 0.55)), 0.09 + 0.13 * lift, lerpf(0.46, 0.42, smooth((u - 0.2) / 0.55)))
	elif u >= 0.75:
		fr = Vector3(0.42, 0.09, 0.42)
	var dir := Vector3(sin(rad), -0.04, -cos(rad)).normalized()
	var grip := Vector3(sin(rad) * 0.44, 0.96, -cos(rad) * 0.44)
	var p := ak(hy, -0.04, hyaw, -0.58, cyaw, fl, grip,
		dq(dir, Vector3(0.0, 1.0, 0.0)), Vector3(0.8, -0.4, 0.4), Vector3(-0.8, -0.4, -0.4))
	p.fr = fr
	p.home = 1.0
	return p


## Lao đâm thẳng trong 0,46 s: thu kiếm về hông phải rồi đâm thẳng -Z.
func thrust_keys() -> Array:
	var pull := ak(-0.38, 0.10, -42, -0.45, -48, Vector3(-0.24, 0.12, -0.45), Vector3(0.30, 0.94, 0.22),
		dq(Vector3(0.12, -0.08, -0.98).normalized(), Vector3(0.2, 1.0, 0.0)), Vector3(0.8, -0.3, 0.5), Vector3(-0.6, -0.7, 0.2))
	var lunge := ak(-0.44, -0.22, -18, -1.05, -14, Vector3(-0.22, 0.09, -0.78), Vector3(0.06, 0.98, -0.64),
		dq(Vector3(0.0, 0.0, -1.0), Vector3(0.15, 1.0, 0.0)), Vector3(0.8, -0.4, 0.3), Vector3(-0.8, -0.4, 0.3))
	lunge.fr = Vector3(0.28, 0.14, 0.62)
	lunge.frp = -0.6
	return [[0.0, stance_attack(), 0], [0.12, pull, 0], [0.22, lunge, 2], [0.38, lunge, 0], [0.46, stance_attack(), 0]]


## Chém nhảy bổ xuống từ trên không kiểu Black Meteorite trong 0,75 s.
func jump_slash_keys() -> Array:
	var tuck := ak(-0.08, 0.04, -22, -0.35, -20, Vector3(-0.22, 0.36, -0.20), Vector3(0.14, 1.66, -0.12),
		dq(Vector3(0.06, 0.22, -0.97).normalized(), FLAT), Vector3(1.0, -0.2, -0.2), Vector3(-1.0, -0.2, -0.2))
	tuck.fr = Vector3(0.24, 0.34, 0.22)
	tuck.frp = -0.5
	tuck.flp = -0.4
	var plunge := ak(-0.26, -0.14, -10, -0.90, 4, Vector3(-0.22, 0.16, -0.56), Vector3(0.06, 0.92, -0.54),
		dq(pitch_dir(196, 0.02), FLAT), Vector3(0.8, -0.5, 0.3), Vector3(-0.8, -0.5, 0.3))
	plunge.fr = Vector3(0.26, 0.22, 0.44)
	plunge.frp = -0.4
	plunge.flp = 0.1
	var impact := ak(-0.46, -0.20, -8, -1.0, 6, Vector3(-0.22, 0.09, -0.68), Vector3(0.06, 0.80, -0.54),
		dq(pitch_dir(206, 0.02), FLAT), Vector3(0.8, -0.5, 0.3), Vector3(-0.8, -0.5, 0.3))
	impact.fr = Vector3(0.30, 0.09, 0.50)
	return [[0.0, stance_attack(), 0], [0.16, tuck, 0], [0.32, plunge, 1], [0.42, impact, 2],
		[0.52, impact, 0], [0.75, stance_attack(), 0]]


## Chém lướt hất chéo lên từ tư thế chạy bứt thấp trong 0,65 s.
func dash_slash_keys() -> Array:
	var low_rush := with_lag(ak(-0.36, -0.14, -20, -1.05, -36, Vector3(-0.22, 0.09, -0.76), Vector3(0.35, 0.78, -0.10),
		dq(Vector3(0.42, -0.28, 0.86).normalized(), FLAT), Vector3(0.75, 0.05, 0.7), Vector3(-0.75, -0.45, -0.6)),
		-4.0, -14.0, -6.0)
	low_rush.fr = Vector3(0.28, 0.14, 0.62)
	low_rush.frp = -0.6
	var sweep_mid := with_lag(ak(-0.38, -0.22, -10, -1.0, -8, Vector3(-0.22, 0.09, -0.76), Vector3(0.14, 0.96, -0.44),
		dq(Vector3(0.68, 0.12, -0.72).normalized(), Vector3(-0.3, 0.9, 0.1)), Vector3(0.8, -0.5, 0.2), Vector3(-0.8, -0.5, -0.2)),
		2.0, 6.0, 2.0)
	sweep_mid.fr = Vector3(0.28, 0.12, 0.60)
	sweep_mid.frp = -0.5
	var sweep_high := with_lag(ak(-0.34, -0.22, 2, -0.85, 24, Vector3(-0.22, 0.09, -0.74), Vector3(-0.22, 1.12, -0.48),
		dq(Vector3(-0.55, 0.58, -0.60).normalized(), Vector3(0.2, 0.95, 0.2)), Vector3(0.6, -0.6, 0.1), Vector3(-0.9, -0.3, 0.2)),
		5.0, 14.0, 8.0)
	sweep_high.fr = Vector3(0.28, 0.10, 0.58)
	sweep_high.frp = -0.3
	var follow := with_lag(ak(-0.34, -0.16, 4, -0.70, 28, Vector3(-0.22, 0.09, -0.68), Vector3(-0.26, 1.18, -0.42),
		dq(Vector3(-0.62, 0.62, -0.48).normalized(), Vector3(0.2, 0.95, 0.2)), Vector3(0.6, -0.6, 0.1), Vector3(-0.9, -0.3, 0.2)),
		4.0, 16.0, 4.0)
	return [[0.0, low_rush, 0], [0.18, sweep_mid, 1], [0.28, sweep_high, 2], [0.42, follow, 0], [0.65, stance_attack(), 0]]


## Đòn nối từ lướt tới (Roll-Attack): cuộn thấp, xoay hông/ngực hất chéo lên (0,20..0,34 s) rồi thu về vai.
func roll_attack_keys() -> Array:
	var coil_start := with_lag(ak(-0.44, -0.10, -34, -0.90, -46, Vector3(-0.20, 0.09, -0.58), Vector3(0.32, 0.74, -0.18),
		dq(Vector3(0.44, -0.24, 0.86), FLAT), Vector3(0.80, -0.15, 0.55), Vector3(-0.75, -0.45, -0.40)),
		-5.0, -14.0, -4.0)
	coil_start.fr = Vector3(0.28, 0.09, 0.52)
	var coil_deep := with_lag(ak(-0.46, -0.06, -58, -0.78, -76, Vector3(-0.22, 0.09, -0.56), Vector3(0.36, 0.78, 0.08),
		dq(Vector3(0.85, -0.26, 0.45), Vector3(0.1, 0.9, 0.0)), Vector3(0.95, -0.35, 0.25), Vector3(-0.65, -0.75, -0.30)),
		-7.0, -20.0, -8.0)
	coil_deep.fr = Vector3(0.32, 0.09, 0.54)
	var hook_in := with_lag(ak(-0.38, -0.18, -16, -0.68, -10, Vector3(-0.22, 0.09, -0.66), Vector3(0.14, 0.88, -0.48),
		dq(Vector3(0.56, -0.16, -0.81), Vector3(-0.35, 0.92, 0.1)), Vector3(0.9, -0.5, 0.2), Vector3(-0.8, -0.5, -0.1)),
		-2.0, -4.0, 2.0)
	hook_in.fr = Vector3(0.30, 0.11, 0.54)
	var hook_mid := with_lag(ak(-0.32, -0.20, 6, -0.52, 24, Vector3(-0.22, 0.09, -0.66), Vector3(-0.10, 1.12, -0.52),
		dq(Vector3(-0.34, 0.32, -0.88), Vector3(0.3, 0.95, 0.0)), Vector3(0.75, -0.55, 0.2), Vector3(-0.9, -0.35, 0.2)),
		4.0, 12.0, 6.0)
	hook_mid.fr = Vector3(0.32, 0.10, 0.52)
	var hook_top := with_lag(ak(-0.30, -0.14, 12, -0.45, 36, Vector3(-0.22, 0.09, -0.62), Vector3(-0.22, 1.24, -0.40),
		dq(Vector3(-0.76, 0.46, -0.45), Vector3(0.3, 0.92, 0.2)), Vector3(0.6, -0.6, 0.1), Vector3(-0.9, -0.3, 0.2)),
		6.0, 18.0, 8.0)
	hook_top.fr = Vector3(0.32, 0.09, 0.50)
	var follow := with_lag(ak(-0.32, -0.08, -4, -0.50, 16, Vector3(-0.22, 0.09, -0.56), Vector3(-0.16, 1.16, -0.34),
		dq(Vector3(-0.42, 0.70, -0.58), Vector3(0.2, 0.95, 0.2)), Vector3(0.65, -0.55, 0.15), Vector3(-0.85, -0.35, 0.1)),
		3.0, 10.0, -4.0)
	follow.fr = Vector3(0.33, 0.09, 0.48)
	return [[0.0, coil_start, 0], [0.12, coil_deep, 0], [0.20, hook_in, 1], [0.27, hook_mid, 2],
		[0.34, hook_top, 2], [0.42, follow, 0], [0.55, stance_attack(), 0]]


## Đòn phản lao từ né lùi (Backstep-Lunge): thu nhẹ về sau rồi đâm/chém thẳng về trước -Z (0,18..0,32 s).
func backstep_lunge_keys() -> Array:
	var coil_start := with_lag(ak(-0.36, 0.08, -30, -0.55, -34, Vector3(-0.20, 0.09, -0.36), Vector3(0.26, 0.78, -0.06),
		dq(Vector3(0.34, -0.30, 0.89), FLAT), Vector3(0.8, -0.3, 0.5), Vector3(-0.7, -0.6, -0.2)),
		-4.0, -12.0, -2.0)
	coil_start.fr = Vector3(0.32, 0.09, 0.52)
	var coil_back := with_lag(ak(-0.40, 0.12, -44, -0.45, -52, Vector3(-0.22, 0.10, -0.42), Vector3(0.34, 0.94, 0.16),
		dq(Vector3(0.76, 0.12, -0.64), FLAT), Vector3(0.85, -0.3, 0.5), Vector3(-0.6, -0.7, 0.2)),
		-6.0, -18.0, 6.0)
	coil_back.fr = Vector3(0.32, 0.09, 0.58)
	var lunge_in := with_lag(ak(-0.45, -0.22, -18, -1.08, -14, Vector3(-0.22, 0.09, -0.78), Vector3(0.08, 0.98, -0.60),
		dq(Vector3(0.04, 0.02, -1.0), Vector3(0.15, 1.0, 0.0)), Vector3(0.8, -0.4, 0.3), Vector3(-0.8, -0.4, 0.3)),
		2.0, 6.0, -4.0)
	lunge_in.fr = Vector3(0.28, 0.14, 0.64)
	lunge_in.frp = -0.6
	var lunge_ext := with_lag(ak(-0.46, -0.26, -12, -1.12, -8, Vector3(-0.22, 0.09, -0.82), Vector3(0.02, 0.94, -0.68),
		dq(Vector3(-0.08, -0.04, -1.0), Vector3(0.2, 0.98, 0.0)), Vector3(0.8, -0.4, 0.3), Vector3(-0.8, -0.4, 0.3)),
		4.0, 12.0, -8.0)
	lunge_ext.fr = Vector3(0.28, 0.14, 0.66)
	lunge_ext.frp = -0.68
	var recoil := with_lag(ak(-0.36, -0.08, -24, -0.70, -24, Vector3(-0.22, 0.09, -0.56), Vector3(0.20, 1.14, -0.34),
		dq(Vector3(0.32, 0.42, -0.85), FLAT), Vector3(0.85, -0.3, 0.35), Vector3(-0.75, -0.45, -0.2)),
		1.0, 4.0, -6.0)
	recoil.fr = Vector3(0.32, 0.09, 0.54)
	return [[0.0, coil_start, 0], [0.09, coil_back, 0], [0.18, lunge_in, 2], [0.32, lunge_ext, 2],
		[0.42, recoil, 0], [0.55, stance_attack(), 0]]


## Bắt đầu chạy từ đứng yên (0,25 s): nhún bật tới trước rồi vào nhịp chạy kéo kiếm.
func gs_run_start_keys() -> Array:
	var coil := ak(-0.34, 0.02, -26, -0.70, -30, Vector3(-0.20, 0.09, -0.44), Vector3(0.24, 1.02, -0.18),
		dq(Vector3(0.26, -0.10, 0.96), FLAT), Vector3(0.75, -0.1, 0.55), Vector3(-0.75, -0.45, -0.35))
	coil.fr = Vector3(0.30, 0.09, 0.44)
	var drive := ak(-0.36, -0.10, -16, -0.92, -24, Vector3(-0.18, 0.12, -0.56), Vector3(0.26, 0.84, -0.16),
		dq(Vector3(0.24, -0.36, 0.90), FLAT), Vector3(0.70, 0.05, 0.65), Vector3(-0.70, -0.45, -0.50))
	drive.fr = Vector3(0.22, 0.14, 0.58)
	drive.frp = -0.60
	var into_run := ak(-0.22, -0.02, -10, -0.72, -26, Vector3(-0.13, 0.10, -0.42), Vector3(0.25, 0.83, -0.14),
		dq(Vector3(0.24, -0.45, 0.86), FLAT), Vector3(0.70, 0.10, 0.70), Vector3(-0.70, -0.45, -0.60))
	into_run.fr = Vector3(0.13, 0.12, 0.36)
	return [[0.0, coil, 0], [0.12, drive, 1], [0.25, into_run, 0]]


## Phanh gấp từ chạy (0,38 s): ghì gót trước, xoắn thân giữ thăng bằng với kiếm kéo thấp rồi thu về vai.
func gs_hard_stop_keys() -> Array:
	var enter := ak(-0.32, -0.06, -14, -0.72, -26, Vector3(-0.22, 0.09, -0.52), Vector3(0.26, 0.82, -0.14),
		dq(Vector3(0.28, -0.38, 0.88), FLAT), Vector3(0.75, 0.0, 0.65), Vector3(-0.75, -0.45, -0.50))
	enter.fr = Vector3(0.32, 0.09, 0.44)
	var skid := ak(-0.42, 0.08, -48, -0.22, -44, Vector3(-0.30, 0.09, -0.68), Vector3(0.30, 0.78, -0.04),
		dq(Vector3(0.48, -0.34, 0.81), FLAT), Vector3(0.85, -0.15, 0.45), Vector3(-0.75, -0.45, -0.30))
	skid.fr = Vector3(0.38, 0.09, 0.40)
	skid.flp = 0.24
	var recoil := ak(-0.34, 0.04, -34, -0.42, -36, Vector3(-0.25, 0.09, -0.52), Vector3(0.28, 1.06, -0.06),
		dq(Vector3(0.44, 0.28, 0.85), FLAT), Vector3(0.85, -0.20, 0.40), Vector3(-0.75, -0.45, -0.25))
	recoil.fr = Vector3(0.35, 0.09, 0.45)
	return [[0.0, enter, 0], [0.12, skid, 0], [0.25, recoil, 0], [0.38, stance_attack(), 0]]


## Quay đầu 180 độ khi chạy (0,28 s): trụ thấp, vặn hông/vai gắt rồi bung ra hướng ngược lại.
func gs_pivot_180_keys() -> Array:
	var plant := ak(-0.36, 0.0, 24, -0.68, 28, Vector3(-0.24, 0.09, -0.48), Vector3(0.28, 0.84, -0.14),
		dq(Vector3(0.34, -0.30, 0.89), FLAT), Vector3(0.75, -0.05, 0.60), Vector3(-0.75, -0.45, -0.45))
	plant.fr = Vector3(0.32, 0.09, 0.44)
	var whip := ak(-0.42, -0.04, -52, -0.78, -64, Vector3(-0.28, 0.09, -0.58), Vector3(0.28, 0.80, -0.18),
		dq(Vector3(0.42, -0.26, 0.87), FLAT), Vector3(0.80, -0.05, 0.55), Vector3(-0.75, -0.45, -0.45))
	whip.fr = Vector3(0.38, 0.09, 0.44)
	var drive_out := ak(-0.28, -0.06, -16, -0.72, -26, Vector3(-0.18, 0.11, -0.48), Vector3(0.25, 0.84, -0.14),
		dq(Vector3(0.26, -0.38, 0.89), FLAT), Vector3(0.70, 0.05, 0.68), Vector3(-0.70, -0.45, -0.58))
	drive_out.fr = Vector3(0.20, 0.12, 0.42)
	return [[0.0, plant, 0], [0.13, whip, 1], [0.28, drive_out, 0]]


## Tiếp đất nặng (0,42 s): khuỵu sâu chống kiếm/tay sát sàn (tip_min >= 0,04) rồi đứng dậy về vai.
func gs_land_heavy_keys() -> Array:
	var touch := ak(-0.30, 0.0, -24, -0.55, -28, Vector3(-0.24, 0.09, -0.48), Vector3(0.22, 1.04, -0.22),
		dq(Vector3(0.34, -0.16, 0.93), FLAT), Vector3(0.80, -0.20, 0.45), Vector3(-0.75, -0.45, -0.30))
	touch.fr = Vector3(0.34, 0.09, 0.44)
	var brace := ak(-0.52, 0.06, -32, -0.95, -36, Vector3(-0.30, 0.09, -0.54), Vector3(0.24, 0.62, -0.28),
		dq(Vector3(0.38, -0.32, 0.87), FLAT), Vector3(0.85, -0.15, 0.45), Vector3(-0.75, -0.45, -0.35))
	brace.fr = Vector3(0.38, 0.09, 0.42)
	var absorb := ak(-0.48, 0.05, -30, -0.82, -34, Vector3(-0.28, 0.09, -0.52), Vector3(0.24, 0.68, -0.24),
		dq(Vector3(0.36, -0.28, 0.89), FLAT), Vector3(0.85, -0.15, 0.45), Vector3(-0.75, -0.45, -0.35))
	absorb.fr = Vector3(0.36, 0.09, 0.44)
	return [[0.0, touch, 0], [0.12, brace, 1], [0.24, absorb, 0], [0.42, stance_attack(), 0]]


## Thở dốc cạn thể lực (1,6 s lặp): cắm thẳng mũi Demon-Slayer xuống đất trước mặt, hai tay chống lên chuôi thở sâu.
func gs_exhausted_idle(t: float) -> Dictionary:
	var br := sin(TAU * t / 1.6)
	var br2 := sin(TAU * t / 1.6 - 0.35)
	var p := ak(-0.14 - 0.014 * br, 0.02, -10, -0.48 - 0.035 * br, -8,
		Vector3(-0.18, 0.09, -0.22), Vector3(0.02, 1.46 - 0.018 * br2, -0.34),
		dq(Vector3(0.0, -0.88, -0.47).normalized(), FLAT),
		Vector3(0.75, -0.30, 0.25), Vector3(-0.75, -0.30, 0.25))
	p.fr = Vector3(0.20, 0.09, 0.22)
	p.krp = Vector3(0.18, 0, -0.95)
	p.klp = Vector3(-0.16, 0, -0.95)
	p.home = 0.0
	var dir := Basis(p.q as Quaternion).y
	stats.tip = minf(stats.tip, float(p.grip.y) + dir.y * 1.6)
	return p


## Stylish Settle (0,75 s): từ tư thế kiếm vươn thấp phía trước, vẩy cổ tay xoay nửa vòng dứt kiếm rồi gác lên vai.
func settle_keys() -> Array:
	var low_fwd := ak(-0.34, -0.06, -16, -0.60, -12, Vector3(-0.22, 0.09, -0.54), Vector3(0.14, 0.94, -0.44),
		dq(Vector3(0.22, -0.16, -0.96), Vector3(0.2, 0.96, 0.0)), Vector3(0.85, -0.4, 0.3), Vector3(-0.8, -0.5, 0.1))
	low_fwd.fr = Vector3(0.32, 0.09, 0.50)
	var flick_out := ak(-0.32, -0.02, -24, -0.50, -26, Vector3(-0.23, 0.09, -0.50), Vector3(0.32, 1.04, -0.24),
		dq(Vector3(0.84, 0.06, -0.54), Vector3(-0.2, 0.85, 0.5)), Vector3(0.9, -0.3, 0.25), Vector3(-0.75, -0.45, -0.1))
	flick_out.fr = Vector3(0.33, 0.09, 0.48)
	var half_spin := ak(-0.30, 0.01, -28, -0.46, -32, Vector3(-0.24, 0.09, -0.47), Vector3(0.34, 1.20, -0.10),
		dq(Vector3(0.80, 0.38, 0.46), Vector3(-0.85, -0.2, 0.45)), Vector3(0.9, -0.25, 0.3), Vector3(-0.75, -0.45, -0.2))
	half_spin.fr = Vector3(0.34, 0.09, 0.47)
	var arc_over := ak(-0.28, 0.02, -30, -0.46, -36, Vector3(-0.24, 0.09, -0.46), Vector3(0.28, 1.38, -0.12),
		dq(Vector3(0.42, 0.62, 0.66), FLAT), Vector3(0.85, -0.25, 0.35), Vector3(-0.75, -0.45, -0.25))
	arc_over.fr = Vector3(0.34, 0.09, 0.46)
	return [[0.0, low_fwd, 0], [0.18, flick_out, 1], [0.36, half_spin, 2], [0.54, arc_over, 0], [0.75, stance_attack(), 0]]


## Đòn kết (Black Divider Smash): vung vòng lên cao quá đầu rồi giáng sập xuống đất ở ~0,52 s.
func attack3_keys() -> Array:
	var x := Vector3(1, 0.3, 0)
	var step := Vector3(-0.2, 0.09, -0.68)
	var lift := with_lag(ak(-0.18, 0.0, -32, -0.12, -26, Vector3(-0.22, 0.12, -0.56), Vector3(0.28, 1.50, -0.12),
		dq(pitch_dir(30, 0.2), x), Vector3(1, -0.3, 0.2), Vector3(-0.6, -0.8, -0.3)),
		-3.0, -10.0, 8.0)
	var top := with_lag(ak(-0.04, 0.06, -26, 0.18, -20, Vector3(-0.2, 0.18, -0.46), Vector3(0.12, 1.80, 0.04),
		dq(pitch_dir(14, 0.1), x), Vector3(1, -0.1, -0.3), Vector3(-1, -0.1, -0.3)),
		-2.0, 0.0, 14.0)
	var over := with_lag(ak(-0.14, -0.08, -16, -0.18, -6, Vector3(-0.2, 0.18, -0.6), Vector3(0.1, 1.72, -0.24),
		dq(pitch_dir(100, 0.05), x), Vector3(1, -0.3, 0), Vector3(-1, -0.3, 0)),
		0.0, 4.0, 6.0)
	var hit := with_lag(ak(-0.42, -0.2, -8, -0.94, 6, step, Vector3(0.06, 0.84, -0.55),
		dq(pitch_dir(209, 0.02), x), Vector3(0.8, -0.5, 0.3), Vector3(-0.8, -0.5, 0.3)),
		2.0, 8.0, -10.0)
	var sink := with_lag(ak(-0.48, -0.22, -8, -1.02, 6, step, Vector3(0.06, 0.80, -0.55),
		dq(pitch_dir(206, 0.02), x), Vector3(0.8, -0.5, 0.3), Vector3(-0.8, -0.5, 0.3)),
		3.0, 10.0, -14.0)
	var bounce := with_lag(ak(-0.44, -0.18, -10, -0.92, 4, step, Vector3(0.08, 0.86, -0.52),
		dq(pitch_dir(200, 0.02), x), Vector3(0.8, -0.5, 0.3), Vector3(-0.8, -0.5, 0.3)),
		2.0, 6.0, -8.0)
	var drag := with_lag(ak(-0.34, -0.02, -24, -0.52, -22, Vector3(-0.2, 0.09, -0.56), Vector3(0.34, 0.92, -0.2),
		dq(Vector3(0.9, -0.42, -0.1), Vector3(0, 1, 0)), Vector3(0.6, 0, 0.8), Vector3(-0.8, -0.6, -0.4)),
		-3.0, -8.0, -6.0)
	return [[0.0, slash_left_follow(), 0], [0.18, lift, 0], [0.34, top, 0], [0.45, over, 1], [0.52, hit, 2],
		[0.62, sink, 0], [0.85, bounce, 0], [1.14, drag, 0], [1.42, stance_attack(), 0]]


func attack_pose(keys: Array, t: float, return_home: bool = true) -> Dictionary:
	var i := 0
	while i < keys.size() - 2 and t > keys[i + 1][0]:
		i += 1
	var w := clampf((t - keys[i][0]) / (keys[i + 1][0] - keys[i][0]), 0.0, 1.0)
	var mode: int = keys[i + 1][2]
	w = smooth(w) if mode == 0 else (w * w if mode == 1 else w)
	var w_body := clampf(pow(maxf(w, 0.0001), 0.72), 0.0, 1.0) if (mode == 1 and w > 0.0) else w
	var out := {}
	for n in keys[i][1]:
		var a = keys[i][1][n]
		var b = keys[i + 1][1][n]
		if n == "q":
			out[n] = (a as Quaternion).slerp(b, w)
		elif n in ["hips", "hyaw", "hip_bank", "cyaw", "lean", "fr", "fl"]:
			out[n] = lerp(a, b, w_body)
		else:
			out[n] = lerp(a, b, w)
	# không cho mũi kiếm chui xuống đất khi nội suy
	var dir := Basis(out.q as Quaternion).y
	var low: float = (0.04 - out.grip.y) / 1.6
	if dir.y < low:
		var flat_part := Vector3(dir.x, 0, dir.z).normalized() * sqrt(1.0 - low * low)
		out.q = Quaternion(dir, (flat_part + Vector3(0, low, 0)).normalized()) * (out.q as Quaternion)
	stats.tip = minf(stats.tip, out.grip.y + Basis(out.q as Quaternion).y.y * 1.6)
	var length: float = keys[-1][0]
	out.home = (1.0 - smooth((length - t) / 0.3) if t > length - 0.3 else 0.0) if return_home else 0.0
	if keys == attack1_keys():
		out.home = maxf(out.home, 1.0 - smooth(t / 0.18))
	return out


# ---------------------------------------------------------------- bake
func bake(length: float, loop: bool, pose: Callable, attack := false) -> Animation:
	var src := player_anim.get_animation(&"idle")
	var prefix := ""
	for t in src.get_track_count():
		prefix = String(src.track_get_path(t).get_concatenated_names())
		break
	var anim := Animation.new()
	anim.length = length
	anim.loop_mode = Animation.LOOP_LINEAR if loop else Animation.LOOP_NONE
	var tracks := {}
	var hips_track := anim.add_track(Animation.TYPE_POSITION_3D)
	anim.track_set_path(hips_track, NodePath(prefix + ":Hips"))
	for i in sk.get_bone_count():
		var bone := sk.get_bone_name(i)
		if bone.begins_with("Socket_") and bone != "Socket_HandRight":
			continue
		tracks[i] = anim.add_track(Animation.TYPE_ROTATION_3D)
		anim.track_set_path(tracks[i], NodePath(prefix + ":" + bone))
	var frames := roundi(length * BAKE_FPS)
	for f in frames + (0 if loop else 1):
		var time := length * f / frames
		if attack:
			apply_attack(pose.call(time))
		else:
			apply(pose.call(time))
		anim.position_track_insert_key(hips_track, time, sk.get_bone_pose_position(id("Hips")))
		for i in tracks:
			anim.rotation_track_insert_key(tracks[i], time, sk.get_bone_pose_rotation(i))
	return anim


## Nạp nhân vật và tìm góc cổ tay; gọi trước apply()/bake().
func setup() -> Node3D:
	var player: Node3D = load("res://scenes/player/player.tscn").instantiate()
	player.process_mode = Node.PROCESS_MODE_DISABLED
	root.add_child(player)
	sk = player.find_children("*", "Skeleton3D", true, false)[0]
	player_anim = player.find_children("*", "AnimationPlayer", true, false)[0]
	for tree in player.find_children("*", "AnimationTree", true, false):
		tree.active = false
	for child in sk.get_children():
		if child is SkeletonModifier3D:
			child.active = false
	roll_r = best_roll(true, stance_two_handed())
	roll_l = best_roll(false, stance_two_handed())
	return player


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	setup()
	var lib := AnimationLibrary.new()
	lib.add_animation(&"idle", bake(IDLE_T, true, idle))
	lib.add_animation(&"guard", bake(1.2, true, guard))
	lib.add_animation(&"charge_hold", bake(1.2, true, func(t: float) -> Dictionary: return charge_hold(t), true))
	lib.add_animation(&"walk", bake(WALK_T, true, func(t: float) -> Dictionary: return walk(t / WALK_T)))
	lib.add_animation(&"buff", bake(BUFF_T, false, buff))
	lib.add_animation(&"walk_back", bake(WALK_T, true, func(t: float) -> Dictionary: return walk_back(t / WALK_T)))
	lib.add_animation(&"strafe_left", bake(WALK_T, true, func(t: float) -> Dictionary: return strafe(t / WALK_T, -1.0)))
	lib.add_animation(&"strafe_right", bake(WALK_T, true, func(t: float) -> Dictionary: return strafe(t / WALK_T, 1.0)))
	lib.add_animation(&"run", bake(RUN_T, true, func(t: float) -> Dictionary: return run(t / RUN_T)))
	lib.add_animation(&"rush", bake(RUSH_T, true, func(t: float) -> Dictionary: return rush(t / RUSH_T)))
	lib.add_animation(&"dash", bake(0.75, false, func(t: float) -> Dictionary: return sample(dash_keys(), t)))
	lib.add_animation(&"backstep", bake(0.75, false, func(t: float) -> Dictionary: return sample(back_keys(), t)))
	stats = {"tip": 9.0, "wrist": 0.0}
	_wrist_state.clear()
	lib.add_animation(&"exhausted_idle", bake(1.6, true, func(t: float) -> Dictionary: return gs_exhausted_idle(t), true))
	print("exhausted_idle tip_min=%.2f wrist_max=%.0f" % [stats.tip, stats.wrist])
	stats = {"tip": 9.0, "wrist": 0.0}
	_wrist_state.clear()
	lib.add_animation(&"spin", bake(0.65, false, func(t: float) -> Dictionary: return spin(t), true))
	var t_keys := thrust_keys()
	stats = {"tip": 9.0, "wrist": 0.0}
	_wrist_state.clear()
	lib.add_animation(&"thrust", bake(t_keys[-1][0], false, func(t: float) -> Dictionary: return attack_pose(t_keys, t), true))
	var attacks := [["attack1", attack1_keys(), true], ["attack2", attack2_keys(), true], ["attack3", attack3_keys(), true],
		["jump_slash", jump_slash_keys(), true], ["dash_slash", dash_slash_keys(), true],
		["slide_brake", slide_brake_keys(), true], ["double_dash", double_dash_keys(), true],
		["roll_attack", roll_attack_keys(), true], ["backstep_lunge", backstep_lunge_keys(), true],
		["run_start", gs_run_start_keys(), false], ["hard_stop", gs_hard_stop_keys(), true],
		["pivot_180", gs_pivot_180_keys(), false], ["land_heavy", gs_land_heavy_keys(), true],
		["settle", settle_keys(), true]]
	for entry: Array in attacks:
		var keys: Array = entry[1]
		var return_home: bool = entry[2]
		stats = {"tip": 9.0, "wrist": 0.0}
		_wrist_state.clear()
		lib.add_animation(StringName(entry[0]),
				bake(keys[-1][0], false, func(t: float) -> Dictionary: return attack_pose(keys, t, return_home), true))
		print("%s tip_min=%.2f wrist_max=%.0f" % [entry[0], stats.tip, stats.wrist])
	var err := ResourceSaver.save(lib, OUT)
	print("bake: ", OUT, " err=", err, " roll_r=", roll_r, " roll_l=", roll_l)
	quit(0 if err == OK else 1)
