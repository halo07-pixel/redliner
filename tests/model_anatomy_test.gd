extends SceneTree
## Test model người chơi sau khi điêu khắc cơ: bộ xương/clip không đổi, tam giác trong ngân sách,
## chiều cao và hộp bao hợp lý. Chạy: godot --headless -s tests/model_anatomy_test.gd

const MIN_TRIANGLES := 15000
const MAX_TRIANGLES := 200000
const BONE_COUNT := 52
const REQUIRED_CLIPS := [&"idle", &"walk", &"run", &"roll", &"attack_a", &"attack_b", &"hit_react",
		&"spell_cast", &"spell_hold", &"spell_release", &"fall", &"get_up", &"crouch_idle", &"jump_land"]

var _failures: int = 0


func _initialize() -> void:
	var scene: Node = load("res://assets/characters/player.glb").instantiate()
	root.add_child(scene)
	var skeleton: Skeleton3D = scene.find_children("*", "Skeleton3D", true, false)[0]
	_check(skeleton.get_bone_count() >= BONE_COUNT, "so xuong = %d (>= %d)" % [skeleton.get_bone_count(), BONE_COUNT])
	for bone in [
		&"Hips", &"Spine", &"Chest", &"Neck", &"Head",
		&"Clavicle_L", &"Clavicle_R", &"UpperArm_L", &"UpperArmTwist_L", &"LowerArm_L", &"ForearmTwist_L",
		&"UpperArm_R", &"UpperArmTwist_R", &"LowerArm_R", &"ForearmTwist_R",
		&"LowerLeg_R", &"Foot_L", &"Index1_L", &"Index2_R", &"Socket_Back", &"Socket_HandRight",
	]:
		_check(skeleton.find_bone(bone) >= 0, "co xuong %s" % bone)
	var anim: AnimationPlayer = scene.find_children("*", "AnimationPlayer", true, false)[0]
	for clip in REQUIRED_CLIPS:
		_check(anim.has_animation(clip), "co clip %s" % clip)
	var triangles := 0
	var aabb := AABB()
	for node in scene.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		for s in mi.mesh.get_surface_count():
			var arrays := mi.mesh.surface_get_arrays(s)
			var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
			triangles += indices.size() / 3 if indices.size() > 0 else (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3
		aabb = aabb.merge(mi.get_aabb())
	print("triangles=", triangles, " aabb=", aabb)
	_check(triangles <= MAX_TRIANGLES, "tam giac %d <= %d" % [triangles, MAX_TRIANGLES])
	_check(triangles >= MIN_TRIANGLES, "co du chi tiet (%d >= %d tam giac)" % [triangles, MIN_TRIANGLES])
	_check(aabb.size.y > 1.7 and aabb.size.y < 1.95, "chieu cao %.2f m" % aabb.size.y)
	_check(aabb.size.x < 1.0, "be ngang %.2f m" % aabb.size.x)
	print("failures=", _failures)
	quit(1 if _failures > 0 else 0)


func _check(ok: bool, msg: String) -> void:
	if ok:
		print("PASS: ", msg)
	else:
		_failures += 1
		print("FAIL: ", msg)
