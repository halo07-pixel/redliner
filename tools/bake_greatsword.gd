extends SceneTree
## Bake clip đại kiếm cho X Bot (IK hai khớp) thành data/anim/greatsword.tres. Chạy lại sau khi sửa dáng hoặc đổi rig:
##   godot --headless --path . -s tools/bake_greatsword.gd
## Ghi chú xương: model nhìn về -Z; hậu tố `_L` là bên PHẢI của nhân vật (+X).

const OUT := "res://data/anim/greatsword.tres"
const BAKE_FPS := 30.0
const RUN_T := 0.6
const RUN_SPEED := 5.0  # khớp Player.walk_speed; chạy nhanh hơn thì Animator tăng tốc clip
const DUTY := 0.3
const IDLE_T := 2.4
const GRIP_GAP := 0.17  # khoảng cách hai bàn tay trên chuôi
const FLAT := Vector3(1, 0.3, 0)
## Góc xoay cổ tay quanh chuôi (rad), cố định để lưỡi kiếm không tự xoay. greatsword.tscn xoay bù -ROLL_R.
var roll_r := 0.0
var roll_l := 0.0

var sk: Skeleton3D
var player_anim: AnimationPlayer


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
	sk.reset_bone_poses()
	sk.set_bone_pose_position(id("Hips"), sk.get_bone_rest(id("Hips")).origin + p.hips)
	twist("Hips", p.hyaw)
	foot("_L", p.fr, p.frp, p.krp)
	foot("_R", p.fl, p.flp, p.klp)
	aim("Spine", "Chest", Vector3(0, 1, p.lean * 0.6))
	twist("Spine", p.cyaw * 0.45)
	aim("Chest", "Neck", Vector3(0.02, 1, p.lean))
	twist("Chest", p.cyaw * 0.55)
	fingers()
	var dir: Vector3 = p.dir.normalized()
	hold(true, p.grip, dir, p.rpole, roll_r)
	hold(false, p.grip - dir * GRIP_GAP, dir, p.lpole, roll_l)
	aim("Neck", "Head", Vector3(0, 1, -0.05))
	set_global_basis("Head", Basis(Vector3.RIGHT, -0.06) * sk.get_bone_global_rest(id("Head")).basis)


# ---------------------------------------------------------------- các dáng
static func smooth(x: float) -> float:
	x = clampf(x, 0.0, 1.0)
	return x * x * (3.0 - 2.0 * x)


func key(hy: float, hz: float, hyaw: float, lean: float, cyaw: float, fr: Vector3, frp: float,
		fl: Vector3, flp: float, grip: Vector3, dir: Vector3) -> Dictionary:
	return {"hips": Vector3(0, hy, hz), "hyaw": hyaw, "lean": lean, "cyaw": cyaw, "fr": fr, "frp": frp,
		"fl": fl, "flp": flp, "grip": grip, "dir": dir.normalized(),
		"krp": Vector3(0.6, 0, -0.7), "klp": Vector3(-0.2, 0, -1),
		"rpole": Vector3(0.7, 0.1, 0.7), "lpole": Vector3(-0.8, -0.5, -0.2)}


func stance() -> Dictionary:
	return key(-0.24, 0.02, -28, -0.42, -33, Vector3(0.3, 0.09, 0.42), 0.0, Vector3(-0.2, 0.09, -0.42), 0.0,
		Vector3(0.25, 0.84, -0.03), Vector3(0.22, -0.52, 0.82))


func idle(t: float) -> Dictionary:
	var p := stance()
	var w := sin(TAU * t / IDLE_T)
	p.hips += Vector3(0, 0.012 * w, 0)
	p.grip += Vector3(0, 0.008 * sin(TAU * t / IDLE_T - 0.6), 0)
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


## Chạy kéo kiếm, ph = pha 0..1 của một chu kỳ hai bước.
func run(ph: float) -> Dictionary:
	var r := run_foot(fposmod(ph, 1.0), 0.13)
	var l := run_foot(fposmod(ph + 0.5, 1.0), -0.13)
	var bob := -cos(2.0 * TAU * (ph - DUTY * 0.5))
	var c := cos(TAU * ph)
	# Chuôi đặt trước hông phải đủ xa để cẳng tay trái vắt qua mà không cắt vào bụng.
	var grip := Vector3(0.25, 0.83 + 0.025 * bob, -0.14 + 0.02 * c)
	var tip_h := 0.07 + 0.04 * maxf(sin(2.0 * TAU * ph - 0.6), 0.0)
	var dy := -(grip.y - tip_h) / 1.6
	var side := 0.24
	return {"fr": r[0], "frp": r[1], "fl": l[0], "flp": l[1], "krp": Vector3(0.15, 0, -1), "klp": Vector3(-0.15, 0, -1),
		"hips": Vector3(0, -0.2 + 0.035 * bob, -0.02), "lean": -0.72, "hyaw": -8.0 + 8.0 * c, "cyaw": -26.0 - 4.0 * c,
		"grip": grip, "dir": Vector3(side, dy, sqrt(maxf(1.0 - dy * dy - side * side, 0.05))),
		"rpole": Vector3(0.7, 0.1, 0.7), "lpole": Vector3(-0.7, -0.45, -0.6)}


## Lướt tới. Di chuyển do Player lo (lăn 0,55 s), clip chỉ có dáng; 0,2 s cuối để hòa ra.
func dash_keys() -> Array:
	var lunge := key(-0.43, -0.16, -12, -1.3, -20, Vector3(0.2, 0.2, 0.69), -0.9, Vector3(-0.16, 0.14, -0.66), 0.25,
		Vector3(0.33, 0.74, -0.24), Vector3(0.22, -0.4, 0.89))
	var glide := key(-0.44, -0.14, -16, -1.1, -22, Vector3(0.22, 0.14, 0.66), -0.7, Vector3(-0.16, 0.11, -0.66), 0.3,
		Vector3(0.33, 0.7, -0.2), Vector3(0.24, -0.38, 0.9))
	var brake := key(-0.38, 0.08, -34, -0.28, -30, Vector3(0.34, 0.09, 0.46), 0.0, Vector3(-0.22, 0.09, -0.58), 0.3,
		Vector3(0.24, 0.73, -0.06), Vector3(0.34, -0.42, 0.84))
	return [[0.0, stance()], [0.08, lunge], [0.26, glide], [0.42, brake], [0.55, brake], [0.75, stance()]]


## Né lùi khi bấm Q mà không bấm hướng.
func back_keys() -> Array:
	var hop := key(-0.2, 0.1, -26, -0.62, -30, Vector3(0.3, 0.2, 0.34), -0.5, Vector3(-0.2, 0.18, -0.36), -0.2,
		Vector3(0.26, 0.86, -0.1), Vector3(0.24, -0.46, 0.84))
	var land := key(-0.36, 0.08, -30, -0.55, -34, Vector3(0.32, 0.09, 0.52), 0.0, Vector3(-0.2, 0.09, -0.36), 0.0,
		Vector3(0.26, 0.76, -0.06), Vector3(0.26, -0.44, 0.84))
	return [[0.0, stance()], [0.14, hop], [0.34, land], [0.5, land], [0.75, stance()]]


static func sample(keys: Array, t: float) -> Dictionary:
	var i := 0
	while i < keys.size() - 2 and t > keys[i + 1][0]:
		i += 1
	var w := smooth((t - keys[i][0]) / (keys[i + 1][0] - keys[i][0]))
	var out := {}
	for n in keys[i][1]:
		out[n] = lerp(keys[i][1][n], keys[i + 1][1][n], w)
	return out


# ---------------------------------------------------------------- bake
func bake(length: float, loop: bool, pose: Callable) -> Animation:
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
		if bone.begins_with("Socket_"):
			continue
		tracks[i] = anim.add_track(Animation.TYPE_ROTATION_3D)
		anim.track_set_path(tracks[i], NodePath(prefix + ":" + bone))
	var frames := roundi(length * BAKE_FPS)
	for f in frames + (0 if loop else 1):
		var time := length * f / frames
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
	roll_r = best_roll(true, stance())
	roll_l = best_roll(false, stance())
	return player


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	setup()
	var lib := AnimationLibrary.new()
	lib.add_animation(&"idle", bake(IDLE_T, true, idle))
	lib.add_animation(&"run", bake(RUN_T, true, func(t: float) -> Dictionary: return run(t / RUN_T)))
	lib.add_animation(&"dash", bake(0.75, false, func(t: float) -> Dictionary: return sample(dash_keys(), t)))
	lib.add_animation(&"backstep", bake(0.75, false, func(t: float) -> Dictionary: return sample(back_keys(), t)))
	var err := ResourceSaver.save(lib, OUT)
	print("bake: ", OUT, " err=", err, " roll_r=", roll_r, " roll_l=", roll_l)
	quit(0 if err == OK else 1)
