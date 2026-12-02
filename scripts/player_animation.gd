extends Node
## Điều khiển animation của model bằng AnimationTree (dựng bằng code):
##   mặt đất : Idle, Move (blend 2D: đi/chạy/lùi/đi ngang), CrouchIdle, CrouchMove, TurnL, TurnR
##   trên không: JumpStart -> Air -> Land
##   ngã     : Fall -> GetUp -> Idle
## Chỉ đọc trạng thái nhân vật, không điều khiển vật lý (logic vật lý ở player.gd).

@export var character: CharacterBody3D
@export var model: Node3D
## Node xoay theo hướng nhân vật, dùng để đo tốc độ rẽ và hướng di chuyển so với mặt.
@export var pivot: Node3D
## Tốc độ (m/s) mà từng clip khớp với bước chân.
@export var walk_reference_speed: float = 2.7
@export var strafe_reference_speed: float = 2.4
@export var run_reference_speed: float = 5.0
@export var crouch_reference_speed: float = 2.0
@export var max_blend_speed: float = 10.0
## Dưới tốc độ này thì đứng yên.
@export var move_threshold: float = 0.3
## Tốc độ xoay (rad/s) để bắt đầu / dừng bước xoay người tại chỗ.
@export var turn_start_rate: float = 1.5
@export var turn_stop_rate: float = 0.6
@export var land_duration: float = 0.35
@export var land_min_duration: float = 0.12
@export var lean_forward: float = 0.10
@export var lean_turn: float = 0.012
@export var lean_smoothing: float = 8.0

const REQUIRED_CLIPS: Array[StringName] = [
	&"idle", &"walk", &"run", &"walk_back", &"strafe_left", &"strafe_right",
	&"turn_left", &"turn_right", &"crouch_idle", &"crouch_walk",
	&"jump_start", &"jump_air", &"jump_land", &"fall", &"get_up",
]
const LOOPING_CLIPS: Array[StringName] = [
	&"idle", &"walk", &"run", &"walk_back", &"strafe_left", &"strafe_right",
	&"turn_left", &"turn_right", &"crouch_idle", &"crouch_walk", &"jump_air",
]
const GROUND_STATES: Array[StringName] = [
	&"Idle", &"Move", &"CrouchIdle", &"CrouchMove", &"TurnL", &"TurnR",
]

var _anim_player: AnimationPlayer
var _tree: AnimationTree
var _playback: AnimationNodeStateMachinePlayback
var _in_air: bool = false
var _down: bool = false
var _crouching: bool = false
var _land_time: float = 0.0
var _prev_yaw: float = 0.0
var _yaw_rate: float = 0.0
var _turn_dir: int = 0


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
	for clip in REQUIRED_CLIPS:
		var animation := _anim_player.get_animation(clip)
		animation.loop_mode = Animation.LOOP_LINEAR if clip in LOOPING_CLIPS else Animation.LOOP_NONE

	# Signal up: player báo trạng thái, animator chỉ lắng nghe.
	character.connect(&"crouch_changed", _on_crouch_changed)
	character.connect(&"knocked_down", _on_knocked_down)
	character.connect(&"getting_up", _on_getting_up)
	character.connect(&"recovered", _on_recovered)

	_build_tree()
	if pivot:
		_prev_yaw = pivot.rotation.y
	set_physics_process(true)


# ---------------------------------------------------------------- dựng AnimationTree
func _build_tree() -> void:
	var machine := AnimationNodeStateMachine.new()
	machine.add_node(&"Idle", _clip(&"idle"), Vector2(0, 0))
	machine.add_node(&"Move", _build_move_node(), Vector2(250, 0))
	machine.add_node(&"CrouchIdle", _clip(&"crouch_idle"), Vector2(0, 120))
	machine.add_node(&"CrouchMove", _build_crouch_move_node(), Vector2(250, 120))
	machine.add_node(&"TurnL", _clip(&"turn_left"), Vector2(500, 0))
	machine.add_node(&"TurnR", _clip(&"turn_right"), Vector2(500, 120))
	machine.add_node(&"JumpStart", _clip(&"jump_start"), Vector2(0, 260))
	machine.add_node(&"Air", _clip(&"jump_air"), Vector2(250, 260))
	machine.add_node(&"Land", _clip(&"jump_land"), Vector2(500, 260))
	machine.add_node(&"Fall", _clip(&"fall"), Vector2(0, 400))
	machine.add_node(&"GetUp", _clip(&"get_up"), Vector2(250, 400))

	# Mặt đất: chuyển qua lại giữa mọi trạng thái
	for src in GROUND_STATES:
		for dst in GROUND_STATES:
			if src != dst:
				_link(machine, src, dst, 0.2)
	# Rời mặt đất (bật nhảy hoặc rơi)
	for ground in GROUND_STATES + [&"Land"]:
		_link(machine, ground, &"JumpStart", 0.08)
		_link(machine, ground, &"Air", 0.15)
	# Chuỗi nhảy: tự chuyển sang Air khi hết đoạn bật lên
	_link(machine, &"JumpStart", &"Air", 0.12, true)
	_link(machine, &"JumpStart", &"Land", 0.05)
	_link(machine, &"Air", &"Land", 0.05)
	for ground in GROUND_STATES:
		_link(machine, &"Land", ground, 0.2)
	# Ngã: từ bất kỳ trạng thái nào, rồi đứng dậy và về Idle
	for source in GROUND_STATES + [&"JumpStart", &"Air", &"Land"]:
		_link(machine, source, &"Fall", 0.1)
	_link(machine, &"Fall", &"GetUp", 0.15)
	_link(machine, &"GetUp", &"Idle", 0.2, true)

	_tree = AnimationTree.new()
	add_child(_tree)
	_tree.anim_player = _tree.get_path_to(_anim_player)
	_tree.tree_root = machine
	_tree.active = true
	_playback = _tree.get("parameters/playback") as AnimationNodeStateMachinePlayback
	_playback.start(&"Idle")


func _build_move_node() -> AnimationNodeBlendTree:
	# Blend 2D theo vận tốc so với hướng mặt: x = sang phải, y = tiến.
	# Mọi clip đều dài 20 khung và cùng pha nên blend đồng bộ không bị lệch bước.
	var space := AnimationNodeBlendSpace2D.new()
	var limit := max_blend_speed
	space.min_space = Vector2(-limit, -limit)
	space.max_space = Vector2(limit, limit)
	space.sync = true
	space.add_blend_point(_clip(&"walk"), Vector2(0.0, walk_reference_speed))
	space.add_blend_point(_clip(&"run"), Vector2(0.0, run_reference_speed))
	space.add_blend_point(_clip(&"walk_back"), Vector2(0.0, -walk_reference_speed))
	space.add_blend_point(_clip(&"strafe_left"), Vector2(-strafe_reference_speed, 0.0))
	space.add_blend_point(_clip(&"strafe_right"), Vector2(strafe_reference_speed, 0.0))
	return _with_time_scale(space)


func _build_crouch_move_node() -> AnimationNodeBlendTree:
	return _with_time_scale(_clip(&"crouch_walk"))


func _with_time_scale(source: AnimationNode) -> AnimationNodeBlendTree:
	var tree := AnimationNodeBlendTree.new()
	tree.add_node(&"Blend", source, Vector2(0, 0))
	tree.add_node(&"TimeScale", AnimationNodeTimeScale.new(), Vector2(250, 0))
	tree.connect_node(&"TimeScale", 0, &"Blend")
	tree.connect_node(&"output", 0, &"TimeScale")
	return tree


func _clip(clip_name: StringName) -> AnimationNodeAnimation:
	var node := AnimationNodeAnimation.new()
	node.animation = clip_name
	return node


func _link(machine: AnimationNodeStateMachine, src: StringName, dst: StringName,
		xfade: float, at_end: bool = false) -> void:
	var transition := AnimationNodeStateMachineTransition.new()
	transition.xfade_time = xfade
	if at_end:
		transition.advance_mode = AnimationNodeStateMachineTransition.ADVANCE_MODE_AUTO
		transition.switch_mode = AnimationNodeStateMachineTransition.SWITCH_MODE_AT_END
	machine.add_transition(src, dst, transition)


# ---------------------------------------------------------------- mỗi khung vật lý
func _physics_process(delta: float) -> void:
	_update_yaw_rate(delta)
	var speed := Vector2(character.velocity.x, character.velocity.z).length()
	if not _down:
		_update_state(speed, delta)
		_update_locomotion(speed)
	_update_lean(speed, delta)


func _update_yaw_rate(delta: float) -> void:
	if pivot == null:
		return
	var yaw := pivot.rotation.y
	var rate := angle_difference(_prev_yaw, yaw) / maxf(delta, 0.0001)
	_prev_yaw = yaw
	_yaw_rate = lerpf(_yaw_rate, rate, 1.0 - exp(-15.0 * delta))


func _update_state(speed: float, delta: float) -> void:
	var current := _playback.get_current_node()
	if not character.is_on_floor():
		_land_time = 0.0
		_turn_dir = 0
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

	# Xoay người tại chỗ: đang đứng yên mà thân quay nhanh (thường là khi ngắm)
	if speed < move_threshold and not _crouching:
		if _turn_dir == 0 and absf(_yaw_rate) > turn_start_rate:
			_turn_dir = 1 if _yaw_rate > 0.0 else -1
		elif _turn_dir != 0 and absf(_yaw_rate) < turn_stop_rate:
			_turn_dir = 0
	else:
		_turn_dir = 0

	var wanted: StringName
	if _turn_dir != 0:
		wanted = &"TurnL" if _turn_dir > 0 else &"TurnR"
	elif speed > move_threshold:
		wanted = &"CrouchMove" if _crouching else &"Move"
	else:
		wanted = &"CrouchIdle" if _crouching else &"Idle"
	if current != wanted:
		_playback.travel(wanted)


func _update_locomotion(speed: float) -> void:
	# Vận tốc theo hệ trục của nhân vật: x = sang phải, y = tiến (-Z là phía trước).
	var local := Vector3.ZERO
	if pivot:
		local = pivot.global_basis.inverse() * character.velocity
	var planar := Vector2(local.x, -local.z)
	var min_ref := minf(walk_reference_speed, strafe_reference_speed)
	var blend_position := Vector2(0.0, walk_reference_speed)
	if planar.length() > 0.01:
		blend_position = planar.normalized() * clampf(planar.length(), min_ref, run_reference_speed)
	_tree.set("parameters/Move/Blend/blend_position", blend_position)

	# Giữ nhịp bước khớp tốc độ thật: trong khoảng giữa hai clip thì phát bình thường,
	# ngoài khoảng đó thì tăng/giảm tốc clip gần nhất.
	var move_scale := 1.0
	if speed > 0.01:
		move_scale = speed / clampf(speed, min_ref, run_reference_speed)
	_tree.set("parameters/Move/TimeScale/scale", move_scale)
	_tree.set("parameters/CrouchMove/TimeScale/scale",
		maxf(speed, 0.1) / crouch_reference_speed)


func _update_lean(speed: float, delta: float) -> void:
	if pivot == null:
		return
	var on_floor := character.is_on_floor() and not _down and not _crouching
	var target_pitch := -lean_forward * clampf(speed / 8.0, 0.0, 1.0) if on_floor else 0.0
	var target_roll := clampf(_yaw_rate * lean_turn, -0.2, 0.2) if on_floor else 0.0
	var weight := 1.0 - exp(-lean_smoothing * delta)
	model.rotation.x = lerpf(model.rotation.x, target_pitch, weight)
	model.rotation.z = lerpf(model.rotation.z, target_roll, weight)


# ---------------------------------------------------------------- signal từ player
func _on_crouch_changed(is_crouching: bool) -> void:
	_crouching = is_crouching


func _on_knocked_down() -> void:
	_down = true
	_in_air = false
	_land_time = 0.0
	_turn_dir = 0
	_playback.travel(&"Fall")


func _on_getting_up() -> void:
	_playback.travel(&"GetUp")


func _on_recovered() -> void:
	_down = false
