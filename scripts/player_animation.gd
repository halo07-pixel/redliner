extends Node
## Điều khiển animation của model bằng AnimationTree (dựng bằng code):
## Idle <-> Move (blend đi/chạy theo tốc độ) và chuỗi nhảy JumpStart -> Air -> Land.
## Chỉ đọc trạng thái của nhân vật, không điều khiển vật lý (logic vật lý ở player.gd).

@export var character: CharacterBody3D
@export var model: Node3D
## Node xoay theo hướng chạy, dùng để đo tốc độ rẽ và nghiêng người.
@export var pivot: Node3D
## Tốc độ (m/s) mà clip đi bộ / chạy khớp với bước chân.
@export var walk_reference_speed: float = 2.7
@export var run_reference_speed: float = 5.0
@export var max_blend_speed: float = 10.0
## Dưới tốc độ này thì đứng yên (Idle).
@export var move_threshold: float = 0.3
## Thời gian tối đa ở trạng thái tiếp đất trước khi quay lại đi/đứng.
@export var land_duration: float = 0.35
## Sau thời gian này, nếu đang chạy thì cắt tiếp đất để chạy tiếp.
@export var land_min_duration: float = 0.12
@export var lean_forward: float = 0.10
@export var lean_turn: float = 0.012
@export var lean_smoothing: float = 8.0

const REQUIRED_CLIPS: Array[StringName] = [
	&"idle", &"walk", &"run", &"jump_start", &"jump_air", &"jump_land",
]

var _anim_player: AnimationPlayer
var _tree: AnimationTree
var _playback: AnimationNodeStateMachinePlayback
var _in_air: bool = false
var _land_time: float = 0.0
var _prev_yaw: float = 0.0


func _ready() -> void:
	set_physics_process(false)
	if character == null or model == null:
		return
	_anim_player = model.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if _anim_player == null:
		push_warning("Không tìm thấy AnimationPlayer trong model nhân vật.")
		return
	for clip in REQUIRED_CLIPS:
		if not _anim_player.has_animation(clip):
			push_warning("Thiếu animation: %s" % clip)
			return
	for clip in [&"idle", &"walk", &"run", &"jump_air"]:
		_anim_player.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
	for clip in [&"jump_start", &"jump_land"]:
		_anim_player.get_animation(clip).loop_mode = Animation.LOOP_NONE

	_build_tree()
	if pivot:
		_prev_yaw = pivot.rotation.y
	set_physics_process(true)


func _build_tree() -> void:
	var machine := AnimationNodeStateMachine.new()
	machine.add_node(&"Idle", _clip(&"idle"), Vector2(0, 0))
	machine.add_node(&"Move", _build_move_node(), Vector2(250, 0))
	machine.add_node(&"JumpStart", _clip(&"jump_start"), Vector2(0, 150))
	machine.add_node(&"Air", _clip(&"jump_air"), Vector2(250, 150))
	machine.add_node(&"Land", _clip(&"jump_land"), Vector2(500, 150))

	# Mặt đất
	_link(machine, &"Idle", &"Move", 0.2)
	_link(machine, &"Move", &"Idle", 0.2)
	# Rời mặt đất (bật nhảy hoặc rơi)
	for ground in [&"Idle", &"Move", &"Land"]:
		_link(machine, ground, &"JumpStart", 0.08)
		_link(machine, ground, &"Air", 0.15)
	# Chuỗi nhảy: tự chuyển sang Air khi hết đoạn bật lên
	_link(machine, &"JumpStart", &"Air", 0.12, true)
	_link(machine, &"JumpStart", &"Land", 0.05)
	_link(machine, &"Air", &"Land", 0.05)
	# Sau tiếp đất
	_link(machine, &"Land", &"Idle", 0.2)
	_link(machine, &"Land", &"Move", 0.15)

	_tree = AnimationTree.new()
	add_child(_tree)
	_tree.anim_player = _tree.get_path_to(_anim_player)
	_tree.tree_root = machine
	_tree.active = true
	_playback = _tree.get("parameters/playback") as AnimationNodeStateMachinePlayback
	_playback.start(&"Idle")


func _build_move_node() -> AnimationNodeBlendTree:
	# Blend đi bộ <-> chạy theo tốc độ; hai clip dài bằng nhau và cùng pha (chạm gót
	# chân trái ở đầu chu kỳ) nên blend đồng bộ không bị lệch bước.
	var space := AnimationNodeBlendSpace1D.new()
	space.min_space = 0.0
	space.max_space = max_blend_speed
	space.sync = true
	space.add_blend_point(_clip(&"walk"), walk_reference_speed)
	space.add_blend_point(_clip(&"run"), run_reference_speed)

	var tree := AnimationNodeBlendTree.new()
	tree.add_node(&"Blend", space, Vector2(0, 0))
	tree.add_node(&"TimeScale", AnimationNodeTimeScale.new(), Vector2(250, 0))
	tree.connect_node(&"TimeScale", 0, &"Blend")
	tree.connect_node(&"output", 0, &"TimeScale")
	return tree


func _clip(clip_name: StringName) -> AnimationNodeAnimation:
	var node := AnimationNodeAnimation.new()
	node.animation = clip_name
	return node


func _link(machine: AnimationNodeStateMachine, from: StringName, to: StringName,
		xfade: float, at_end: bool = false) -> void:
	var transition := AnimationNodeStateMachineTransition.new()
	transition.xfade_time = xfade
	if at_end:
		transition.advance_mode = AnimationNodeStateMachineTransition.ADVANCE_MODE_AUTO
		transition.switch_mode = AnimationNodeStateMachineTransition.SWITCH_MODE_AT_END
	machine.add_transition(from, to, transition)


func _physics_process(delta: float) -> void:
	var speed := Vector2(character.velocity.x, character.velocity.z).length()
	_update_state(speed, delta)
	_update_locomotion(speed)
	_update_lean(speed, delta)


func _update_state(speed: float, delta: float) -> void:
	var current := _playback.get_current_node()
	if not character.is_on_floor():
		_land_time = 0.0
		if not _in_air:
			_in_air = true
			_playback.travel(&"JumpStart" if character.velocity.y > 1.0 else &"Air")
		return

	if _in_air:
		_in_air = false
		_land_time = land_duration
		_playback.travel(&"Land")
		return

	if _land_time > 0.0:
		_land_time -= delta
		var moving_on := speed > move_threshold and _land_time < land_duration - land_min_duration
		if _land_time > 0.0 and not moving_on:
			return
		_land_time = 0.0

	var wanted: StringName = &"Move" if speed > move_threshold else &"Idle"
	if current != wanted:
		_playback.travel(wanted)


func _update_locomotion(speed: float) -> void:
	_tree.set("parameters/Move/Blend/blend_position", speed)
	# Giữ nhịp bước khớp tốc độ thật: trong khoảng giữa hai clip thì phát bình thường,
	# ngoài khoảng đó thì tăng/giảm tốc clip gần nhất.
	var ref_speed := clampf(speed, walk_reference_speed, run_reference_speed)
	_tree.set("parameters/Move/TimeScale/scale", speed / ref_speed if speed > 0.01 else 1.0)


func _update_lean(speed: float, delta: float) -> void:
	if pivot == null:
		return
	var yaw := pivot.rotation.y
	var yaw_rate := angle_difference(_prev_yaw, yaw) / maxf(delta, 0.0001)
	_prev_yaw = yaw

	var on_floor := character.is_on_floor()
	var target_pitch := -lean_forward * clampf(speed / 8.0, 0.0, 1.0) if on_floor else 0.0
	var target_roll := clampf(yaw_rate * lean_turn, -0.2, 0.2) if on_floor else 0.0
	var weight := 1.0 - exp(-lean_smoothing * delta)
	model.rotation.x = lerpf(model.rotation.x, target_pitch, weight)
	model.rotation.z = lerpf(model.rotation.z, target_roll, weight)
