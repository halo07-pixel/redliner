extends Node
## Điều khiển animation của model bằng AnimationTree (dựng bằng code):
##   mặt đất : Idle, Move (blend 2D: đi/chạy/lùi/đi ngang), CrouchIdle, CrouchMove, TurnL, TurnR
##   trên không: JumpStart -> Air -> Land
##   ngã     : Fall -> GetUp -> Idle
## Ngoài ra, hai nút blend có bộ lọc chỉ cho xương ngón tay để nắm tay quanh món đang cầm.
## Chỉ đọc trạng thái nhân vật, không điều khiển vật lý (logic vật lý ở player.gd).

signal foot_planted(foot_side: StringName, intensity: float)
signal weapon_scraped(pos: Vector3)

const STEP_EVENT_DEBOUNCE := 0.14
const SCRAPE_EVENT_DEBOUNCE := 0.10
const LOCO_CYCLE_SEC := 0.80
const RUSH_CYCLE_SEC := 0.48

@export var character: CharacterBody3D
@export var model: Node3D
## Node xoay theo hướng nhân vật, dùng để đo tốc độ rẽ và hướng di chuyển so với mặt.
@export var pivot: Node3D
## Khi có món đồ gắn vào tay thì tay nắm lại quanh nó.
@export var attachments: AttachmentPoints
@export var grip_smoothing: float = 12.0
## Clip đại kiếm (idle, run, dash, backstep), bake bằng tools/bake_greatsword.gd. Trống thì bỏ qua.
@export var greatsword_library: AnimationLibrary
## Thời gian (giây) lớp tư thế phép hòa vào / ra khỏi animation đi bộ.
@export var spell_blend_time: float = 0.2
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
@export var lean_forward: float = 0.14
## Nghiêng thêm khi tăng tốc (ngả tới) và phanh (ngả ra sau), rad cho mỗi m/s^2.
@export var lean_accel: float = 0.008
@export var lean_turn: float = 0.012
@export var lean_smoothing: float = 8.0
## Bay: chúi người tối đa khi lao tới, nghiêng tối đa khi đi ngang (rad), ứng với tốc độ này (m/s).
@export var flight_pitch_max: float = 0.436
@export var flight_roll_max: float = 0.262
@export var flight_lean_speed: float = 9.0
## Squash/stretch bằng lò xo giảm chấn (có overshoot): đáp đất ép xuống rồi bật lại, lăn nén nhẹ.
@export var squash_enabled: bool = true
@export var squash_land_max: float = 0.22  # độ ép tối đa khi đáp đất mạnh
@export var squash_land_ref_speed: float = 14.0  # tốc độ rơi (m/s) cho độ ép tối đa
@export var squash_roll: float = 0.10
@export var squash_stiffness: float = 900.0
@export var squash_damping: float = 26.0

const REQUIRED_CLIPS: Array[StringName] = [
	&"idle", &"walk", &"run", &"walk_back", &"strafe_left", &"strafe_right",
	&"turn_left", &"turn_right", &"crouch_idle", &"crouch_walk",
	&"jump_start", &"jump_air", &"jump_land", &"fall", &"get_up", &"get_up_back", &"grip",
	&"run_start", &"hard_stop", &"pivot_180", &"land_heavy", &"exhausted_idle",
]
## Clip phép (tùy chọn: thiếu thì bỏ qua lớp phép). Chỉ xương thân trên được ghi đè, chân vẫn đi bộ.
const SPELL_CLIPS: Array[StringName] = [&"spell_cast", &"spell_hold", &"spell_release"]
## Clip đánh gậy (tùy chọn): hai đòn luân phiên, phát đè lên thân trên bằng AnimationNodeOneShot.
const ATTACK_CLIPS: Array[StringName] = [&"attack_a", &"attack_b"]
## Clip bị đánh (tùy chọn): thân trên giật ngửa ngắn, phát đè bằng OneShot (cùng bộ lọc xương với đánh).
const HIT_CLIP: StringName = &"hit_react"
## Clip lăn (tùy chọn): phát đè toàn thân bằng một OneShot khi người chơi lăn.
const ROLL_CLIP: StringName = &"roll"
const HEAVY_LIB: StringName = &"gs"
const HEAVY_STATES: Array[StringName] = [&"HeavyIdle", &"HeavyMove", &"HeavyGuard", &"HeavyCharge", &"HeavyRush", &"HeavyExhaustedIdle"]
const HEAVY_ATTACKS: Array[StringName] = [&"gs/attack1", &"gs/attack2", &"gs/attack3"]
const HEAVY_SWING_SHOTS: Array[String] = [
	"Slash1Shot", "Slash2Shot", "Slash3Shot", "JumpSlashShot", "DashSlashShot",
	"RollAttackShot", "BackstepLungeShot",
]
const HEAVY_DASH_SHOTS: Array[String] = [
	"DashShot", "BackstepShot", "DoubleDashShot", "SlideBrakeShot",
]
const HEAVY_SKILL_SHOTS: Array[String] = ["SpinShot", "ThrustShot"]
const TRANSITION_SHOTS: Array[String] = ["RunStartShot", "Pivot180Shot", "HardStopShot", "LandHeavyShot"]
const HEAVY_TRANSITION_SHOTS: Array[String] = ["HeavyRunStartShot", "HeavyPivot180Shot", "HeavyHardStopShot", "HeavyLandHeavyShot"]
const SETTLE_IDLE_DELAY := 0.12
const SETTLE_COOLDOWN := 1.2
const HEAVY_RUSH_SPEED := 11.5
const SPELL_STATES: Array[StringName] = [&"Cast", &"Hold", &"Release"]
const SPELL_BONES: Array[String] = [
	"Spine", "Chest", "Neck", "Head",
	"Clavicle", "UpperArm", "UpperArmTwist", "LowerArm", "ForearmTwist", "Hand",
]
const FINGER_NAMES: Array[String] = ["Index", "Middle", "Ring", "Pinky", "Thumb"]
const LOOPING_CLIPS: Array[StringName] = [
	&"idle", &"walk", &"run", &"walk_back", &"strafe_left", &"strafe_right",
	&"turn_left", &"turn_right", &"crouch_idle", &"crouch_walk", &"jump_air", &"grip",
	&"exhausted_idle",
]
const GROUND_STATES: Array[StringName] = [
	&"Idle", &"Move", &"CrouchIdle", &"CrouchMove", &"TurnL", &"TurnR", &"ExhaustedIdle",
]

var _anim_player: AnimationPlayer
var _tree: AnimationTree
var _playback: AnimationNodeStateMachinePlayback
var _in_air: bool = false
var _down: bool = false
var _flying: bool = false
var _crouching: bool = false
var _land_time: float = 0.0
var _prev_yaw: float = 0.0
var _yaw_rate: float = 0.0
var _turn_dir: int = 0
# Độ nắm của từng bàn tay (0 = thả lỏng, 1 = nắm quanh vật), theo tên socket.
var _grip_target: Dictionary = {&"hand_right": 0.0, &"hand_left": 0.0}
var _grip: Dictionary = {&"hand_right": 0.0, &"hand_left": 0.0}
var _has_spell: bool = false
var _spell_playback: AnimationNodeStateMachinePlayback
var _spell_weight: float = 0.0
var _spell_target: float = 0.0
var _has_attack: bool = false
var _has_roll: bool = false
var _has_hit: bool = false
var _has_heavy: bool = false
var _heavy: bool = false  # đang cầm đại kiếm
var _guarding: bool = false
var _gs_charging: bool = false
var _rushing: bool = false
var _exhausted: bool = false
var _combat: Node = null
var _had_heavy_action: bool = false
var _idle_after_combat: float = 0.0
var _settle_cooldown: float = 0.0
var _squash: float = 0.0  # 0 = bình thường, dương = ép (thấp và bè), âm = giãn
var _squash_velocity: float = 0.0
var _squash_applied: float = 0.0
var _squash_last_scale: Vector3 = Vector3.ONE
var _roll_left: float = 0.0
var _roll_backward: bool = false
var _hit_stop_left: float = 0.0
var _hit_stop_scale: float = 1.0
var _prev_speed: float = 0.0
var _attack_index: int = 0
var _foot_cd: float = 0.0
var _scrape_cd: float = 0.0
var _skeleton: Skeleton3D = null
var _loco_phase: float = 0.0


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

	_has_spell = true
	for clip in SPELL_CLIPS:
		if not _anim_player.has_animation(clip):
			push_warning("Thiếu animation phép: %s (bỏ qua lớp tư thế phép)" % clip)
			_has_spell = false
	if _has_spell:
		_anim_player.get_animation(&"spell_cast").loop_mode = Animation.LOOP_NONE
		_anim_player.get_animation(&"spell_hold").loop_mode = Animation.LOOP_LINEAR
		_anim_player.get_animation(&"spell_release").loop_mode = Animation.LOOP_NONE

	_has_attack = true
	for clip in ATTACK_CLIPS:
		if not _anim_player.has_animation(clip):
			push_warning("Thiếu animation đánh: %s (bỏ qua lớp đánh)" % clip)
			_has_attack = false
	if _has_attack:
		for clip in ATTACK_CLIPS:
			_anim_player.get_animation(clip).loop_mode = Animation.LOOP_NONE

	_has_hit = _anim_player.has_animation(HIT_CLIP)
	if _has_hit:
		_anim_player.get_animation(HIT_CLIP).loop_mode = Animation.LOOP_NONE
	else:
		push_warning("Thiếu animation bị đánh: hit_react (bỏ qua lớp bị đánh)")

	_has_roll = _anim_player.has_animation(ROLL_CLIP)
	if _has_roll:
		_anim_player.get_animation(ROLL_CLIP).loop_mode = Animation.LOOP_NONE
	else:
		push_warning("Thiếu animation lăn: roll (bỏ qua clip lăn)")

	_has_heavy = greatsword_library != null
	if _has_heavy and not _anim_player.has_animation_library(HEAVY_LIB):
		_anim_player.add_animation_library(HEAVY_LIB, greatsword_library)

	# Signal up: player báo trạng thái, animator chỉ lắng nghe.
	character.connect(&"crouch_changed", _on_crouch_changed)
	character.connect(&"knocked_down", _on_knocked_down)
	character.connect(&"getting_up", _on_getting_up)
	character.connect(&"recovered", _on_recovered)
	character.connect(&"ragdoll_started", _on_ragdoll_started)
	if character.has_signal(&"chain_dashed"):
		character.connect(&"chain_dashed", on_chain_dashed)
	if character.has_signal(&"slide_braked"):
		character.connect(&"slide_braked", on_slide_braked)
	if character.has_signal(&"run_started"):
		character.connect(&"run_started", on_run_started)
	if character.has_signal(&"hard_stopped"):
		character.connect(&"hard_stopped", on_hard_stopped)
	if character.has_signal(&"pivoted_180"):
		character.connect(&"pivoted_180", on_pivoted_180)
	if character.has_signal(&"heavy_landed"):
		character.connect(&"heavy_landed", on_heavy_landed)
	if character.has_signal(&"exhausted_changed"):
		character.connect(&"exhausted_changed", on_exhausted_changed)
	if character.has_method(&"is_exhausted"):
		_exhausted = bool(character.call(&"is_exhausted"))
	_combat = character.get_node_or_null("Combat")
	if _combat and _combat.has_signal(&"greatsword_combo_ended"):
		_combat.connect(&"greatsword_combo_ended", on_greatsword_combo_ended)

	if attachments:
		attachments.equipped.connect(_on_item_equipped)
		attachments.unequipped.connect(_on_item_unequipped)

	_attach_motion_event_tracks()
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
	machine.add_node(&"ExhaustedIdle", _clip(&"exhausted_idle"), Vector2(-240, 0))
	machine.add_node(&"JumpStart", _clip(&"jump_start"), Vector2(0, 260))
	machine.add_node(&"Air", _clip(&"jump_air"), Vector2(250, 260))
	machine.add_node(&"Land", _clip(&"jump_land"), Vector2(500, 260))
	machine.add_node(&"Fall", _clip(&"fall"), Vector2(0, 400))
	machine.add_node(&"GetUp", _clip(&"get_up"), Vector2(250, 400))
	machine.add_node(&"GetUpBack", _clip(&"get_up_back"), Vector2(500, 400))

	var ground_states: Array[StringName] = GROUND_STATES.duplicate()
	if _has_heavy:
		machine.add_node(&"HeavyIdle", _clip(&"gs/idle"), Vector2(0, -130))
		machine.add_node(&"HeavyMove", _build_move_node("gs/"), Vector2(250, -130))
		machine.add_node(&"HeavyGuard", _clip(&"gs/guard"), Vector2(500, -130))
		machine.add_node(&"HeavyCharge", _clip(&"gs/charge_hold"), Vector2(750, -130))
		machine.add_node(&"HeavyRush", _with_time_scale(_clip(&"gs/rush")), Vector2(500, -240))
		machine.add_node(&"HeavyExhaustedIdle", _clip(&"gs/exhausted_idle"), Vector2(-240, -130))
		ground_states.append_array(HEAVY_STATES)

	# Mặt đất: chuyển qua lại giữa mọi trạng thái
	for src in ground_states:
		for dst in ground_states:
			if src != dst:
				_link(machine, src, dst, 0.2)
	# Rời mặt đất (bật nhảy hoặc rơi)
	for ground in ground_states + [&"Land"]:
		_link(machine, ground, &"JumpStart", 0.08)
		_link(machine, ground, &"Air", 0.15)
	# Chuỗi nhảy: tự chuyển sang Air khi hết đoạn bật lên
	_link(machine, &"JumpStart", &"Air", 0.12, true)
	_link(machine, &"JumpStart", &"Land", 0.05)
	_link(machine, &"Air", &"Land", 0.05)
	for ground in ground_states:
		_link(machine, &"Land", ground, 0.2)
	# Ngã: từ bất kỳ trạng thái nào, rồi đứng dậy và về Idle
	for source in ground_states + [&"JumpStart", &"Air", &"Land"]:
		_link(machine, source, &"Fall", 0.1)
	_link(machine, &"Fall", &"GetUp", 0.15)
	_link(machine, &"GetUp", &"Idle", 0.2, true)
	_link(machine, &"GetUpBack", &"Idle", 0.2, true)

	# Gốc cây: state machine -> blend ngón tay phải -> blend ngón tay trái -> output.
	# bone _L nằm ở +X, tức tay phải của nhân vật.
	var root := AnimationNodeBlendTree.new()
	root.add_node(&"States", machine, Vector2(0, 0))
	root.add_node(&"GripClipRight", _clip(&"grip"), Vector2(0, 200))
	root.add_node(&"GripClipLeft", _clip(&"grip"), Vector2(0, 320))
	root.add_node(&"GripRight", _build_finger_blend(&"L"), Vector2(300, 0))
	root.add_node(&"GripLeft", _build_finger_blend(&"R"), Vector2(600, 0))
	root.connect_node(&"GripRight", 0, &"States")
	root.connect_node(&"GripRight", 1, &"GripClipRight")
	root.connect_node(&"GripLeft", 0, &"GripRight")
	root.connect_node(&"GripLeft", 1, &"GripClipLeft")
	var last: StringName = &"GripLeft"
	var base_transitions: Array = [
		["RunStart", &"run_start", 0.05, 0.12],
		["Pivot180", &"pivot_180", 0.04, 0.10],
		["HardStop", &"hard_stop", 0.05, 0.12],
		["LandHeavy", &"land_heavy", 0.04, 0.14],
	]
	for entry: Array in base_transitions:
		var shot := AnimationNodeOneShot.new()
		shot.fadein_time = float(entry[2])
		shot.fadeout_time = float(entry[3])
		var shot_name := StringName(String(entry[0]) + "Shot")
		var clip_node := StringName(String(entry[0]) + "_clip")
		root.add_node(clip_node, _clip(entry[1]), Vector2(750, 200))
		root.add_node(shot_name, shot, Vector2(750, 0))
		root.connect_node(shot_name, 0, last)
		root.connect_node(shot_name, 1, clip_node)
		last = shot_name
	if _has_spell:
		root.add_node(&"SpellMachine", _build_spell_machine(), Vector2(600, 200))
		root.add_node(&"Spell", _build_spell_blend(), Vector2(900, 0))
		root.connect_node(&"Spell", 0, last)
		root.connect_node(&"Spell", 1, &"SpellMachine")
		last = &"Spell"
	if _has_attack:
		var x := 1200.0
		for clip in ATTACK_CLIPS:
			var node_name := StringName("Attack_" + String(clip))
			root.add_node(StringName(String(clip) + "_clip"), _clip(clip), Vector2(x, 200))
			root.add_node(node_name, _build_attack_oneshot(clip), Vector2(x, 0))
			root.connect_node(node_name, 0, last)
			root.connect_node(node_name, 1, StringName(String(clip) + "_clip"))
			last = node_name
			x += 300.0
	if _has_hit:
		var hit_shot := _build_attack_oneshot(HIT_CLIP)
		hit_shot.fadein_time = 0.03
		hit_shot.fadeout_time = 0.12
		root.add_node(&"hit_clip", _clip(HIT_CLIP), Vector2(x_roll() - 300.0, 200))
		root.add_node(&"HitShot", hit_shot, Vector2(x_roll() - 300.0, 0))
		root.connect_node(&"HitShot", 0, last)
		root.connect_node(&"HitShot", 1, &"hit_clip")
		last = &"HitShot"
	if _has_roll:
		var roll_shot := AnimationNodeOneShot.new()
		roll_shot.fadein_time = 0.04
		roll_shot.fadeout_time = 0.12
		root.add_node(&"roll_clip", _clip(ROLL_CLIP), Vector2(x_roll(), 200))
		root.add_node(&"RollShot", roll_shot, Vector2(x_roll(), 0))
		root.connect_node(&"RollShot", 0, last)
		root.connect_node(&"RollShot", 1, &"roll_clip")
		last = &"RollShot"
	if _has_heavy:
		# Settle đặt đầu, kế tiếp các transition di chuyển, rồi mới tới đòn/lướt/kỹ năng để hành động chiến đấu luôn ưu tiên.
		var entries: Array = [
			["Settle", &"gs/settle", 0.08, 0.14],
			["HeavyRunStart", &"gs/run_start", 0.05, 0.12],
			["HeavyPivot180", &"gs/pivot_180", 0.04, 0.10],
			["HeavyHardStop", &"gs/hard_stop", 0.05, 0.12],
			["HeavyLandHeavy", &"gs/land_heavy", 0.04, 0.14],
		]
		for i in HEAVY_ATTACKS.size():
			entries.append(["Slash%d" % (i + 1), HEAVY_ATTACKS[i], 0.05, 0.2])
		entries.append_array([
			["JumpSlash", &"gs/jump_slash", 0.05, 0.2],
			["DashSlash", &"gs/dash_slash", 0.05, 0.2],
			["Spin", &"gs/spin", 0.05, 0.2],
			["Thrust", &"gs/thrust", 0.05, 0.2],
			["Dash", &"gs/dash", 0.05, 0.2],
			["Backstep", &"gs/backstep", 0.05, 0.2],
			["DoubleDash", &"gs/double_dash", 0.05, 0.16],
			["SlideBrake", &"gs/slide_brake", 0.05, 0.16],
			["RollAttack", &"gs/roll_attack", 0.05, 0.16],
			["BackstepLunge", &"gs/backstep_lunge", 0.05, 0.16],
		])
		for entry: Array in entries:
			var shot := AnimationNodeOneShot.new()
			shot.fadein_time = float(entry[2])
			shot.fadeout_time = float(entry[3])
			var shot_name := StringName(String(entry[0]) + "Shot")
			var clip_node := StringName(String(entry[0]) + "_clip")
			root.add_node(clip_node, _clip(entry[1]), Vector2(x_roll(), 400))
			root.add_node(shot_name, shot, Vector2(x_roll() + 150.0, 400))
			root.connect_node(shot_name, 0, last)
			root.connect_node(shot_name, 1, clip_node)
			last = shot_name
	root.add_node(&"MasterTimeScale", AnimationNodeTimeScale.new(), Vector2(x_roll() + 300.0, 0))
	root.connect_node(&"MasterTimeScale", 0, last)
	root.connect_node(&"output", 0, &"MasterTimeScale")

	_tree = AnimationTree.new()
	add_child(_tree)
	_tree.anim_player = _tree.get_path_to(_anim_player)
	_tree.root_node = _tree.get_path_to(_anim_player.get_parent())
	_tree.tree_root = root
	_tree.active = true
	_tree.set("parameters/MasterTimeScale/scale", 1.0)
	_playback = _tree.get("parameters/States/playback") as AnimationNodeStateMachinePlayback
	_playback.start(&"Idle")
	if _has_spell:
		_spell_playback = _tree.get("parameters/SpellMachine/playback") as AnimationNodeStateMachinePlayback
		_tree.set("parameters/Spell/blend_amount", 0.0)


## Máy trạng thái ba tư thế phép: Cast (thi triển) -> Hold (chờ, lặp) -> Release (bắn).
func _build_spell_machine() -> AnimationNodeStateMachine:
	var machine := AnimationNodeStateMachine.new()
	machine.add_node(&"Cast", _clip(&"spell_cast"), Vector2(0, 0))
	machine.add_node(&"Hold", _clip(&"spell_hold"), Vector2(250, 0))
	machine.add_node(&"Release", _clip(&"spell_release"), Vector2(500, 0))
	for src in SPELL_STATES:
		for dst in SPELL_STATES:
			if src != dst:
				_link(machine, src, dst, 0.12)
	return machine


## OneShot đè clip đánh lên thân trên (cùng bộ lọc xương với phép), chân vẫn đi/chạy.
func _build_attack_oneshot(clip_name: StringName) -> AnimationNodeOneShot:
	var shot := AnimationNodeOneShot.new()
	shot.filter_enabled = true
	shot.fadein_time = 0.06
	shot.fadeout_time = 0.15
	var clip := _anim_player.get_animation(clip_name)
	for i in clip.get_track_count():
		var path := clip.track_get_path(i)
		var bone := String(path).get_slice(":", 1)
		if bone.get_slice("_", 0) in SPELL_BONES:
			shot.set_filter_path(path, true)
	return shot


## Blend chỉ ghi đè xương thân trên (cột sống, đầu, tay): đầu vào 0 = đang đi/đứng, 1 = tư thế phép.
func _build_spell_blend() -> AnimationNodeBlend2:
	var blend := AnimationNodeBlend2.new()
	blend.filter_enabled = true
	for clip_name in SPELL_CLIPS:
		var clip := _anim_player.get_animation(clip_name)
		for i in clip.get_track_count():
			var path := clip.track_get_path(i)
			var bone := String(path).get_slice(":", 1)
			if bone.get_slice("_", 0) in SPELL_BONES:
				blend.set_filter_path(path, true)
	return blend


## Blend chỉ ảnh hưởng các xương ngón tay của một bên: đầu vào 0 = animation hiện tại,
## đầu vào 1 = tư thế nắm (clip grip). Lấy đường dẫn track trực tiếp từ clip grip.
func _build_finger_blend(side: StringName) -> AnimationNodeBlend2:
	var blend := AnimationNodeBlend2.new()
	blend.filter_enabled = true
	var grip := _anim_player.get_animation(&"grip")
	for i in grip.get_track_count():
		var path := grip.track_get_path(i)
		var bone := String(path).get_slice(":", 1)
		if bone.ends_with("_" + String(side)) and _is_finger_bone(bone):
			blend.set_filter_path(path, true)
	return blend


func _is_finger_bone(bone: String) -> bool:
	var base := bone.get_slice("_", 0)
	for finger in FINGER_NAMES:
		if base.begins_with(finger) and base.length() == finger.length() + 1 \
				and base.substr(base.length() - 1).is_valid_int():
			return true
	return false


func _build_move_node(prefix: String = "") -> AnimationNodeBlendTree:
	# Blend 2D theo vận tốc so với hướng mặt: x = sang phải, y = tiến.
	# Các clip cùng pha nên blend đồng bộ không bị lệch bước.
	var space := AnimationNodeBlendSpace2D.new()
	var limit := max_blend_speed
	space.min_space = Vector2(-limit, -limit)
	space.max_space = Vector2(limit, limit)
	space.sync = true
	space.add_blend_point(_clip(StringName(prefix + "walk")), Vector2(0.0, walk_reference_speed), -1, &"walk")
	space.add_blend_point(_clip(StringName(prefix + "run")), Vector2(0.0, run_reference_speed), -1, &"run")
	space.add_blend_point(_clip(StringName(prefix + "walk_back")), Vector2(0.0, -walk_reference_speed), -1, &"walk_back")
	space.add_blend_point(_clip(StringName(prefix + "strafe_left")), Vector2(-strafe_reference_speed, 0.0), -1, &"strafe_left")
	space.add_blend_point(_clip(StringName(prefix + "strafe_right")), Vector2(strafe_reference_speed, 0.0), -1, &"strafe_right")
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
	_foot_cd = maxf(_foot_cd - delta, 0.0)
	_scrape_cd = maxf(_scrape_cd - delta, 0.0)
	_update_hit_stop(delta)
	_update_yaw_rate(delta)
	var speed := Vector2(character.velocity.x, character.velocity.z).length()
	if not _down:
		_update_state(speed, delta)
		_update_locomotion(speed)
		_update_footstep_phase(speed, delta)
	_update_settle(speed, delta)
	_update_lean(speed, delta)
	_update_grip(delta)
	_update_spell(delta)
	_update_squash(delta)


## Khựng cục bộ animation của nhân vật khi va chạm, không làm chậm physics/input/camera.
func apply_hit_stop(duration: float, scale: float = 0.05) -> void:
	if duration <= 0.0 or _tree == null or not _tree.active:
		return
	var new_scale := clampf(scale, 0.0, 1.0)
	# Đang khựng thì cú mạnh hơn (scale thấp hơn) thắng, cú nhẹ không được nâng scale lên.
	_hit_stop_scale = minf(_hit_stop_scale, new_scale) if _hit_stop_left > 0.0 else new_scale
	_hit_stop_left = maxf(_hit_stop_left, duration)
	_tree.set("parameters/MasterTimeScale/scale", _hit_stop_scale)


func is_hit_stopped() -> bool:
	return _hit_stop_left > 0.0


func _update_hit_stop(delta: float) -> void:
	if _hit_stop_left <= 0.0:
		return
	_hit_stop_left = maxf(_hit_stop_left - delta, 0.0)
	if _hit_stop_left <= 0.0 and _tree:
		_tree.set("parameters/MasterTimeScale/scale", 1.0)


## Lò xo giảm chấn cho squash/stretch. Nhân lên scale hiện tại của model (đã gồm build), nên
## không ghi đè scale theo dáng người; bỏ phần đã nhân ở khung trước rồi nhân phần mới.
func _update_squash(delta: float) -> void:
	if model == null:
		return
	# Có nơi khác (đổi dáng người) đặt lại scale: coi scale mới là gốc, bỏ phần squash đã nhân trước đó.
	if not model.scale.is_equal_approx(_squash_last_scale):
		_squash_applied = 0.0
		_squash_last_scale = model.scale
	if not squash_enabled or _down:
		_squash = 0.0
		_squash_velocity = 0.0
	else:
		_squash_velocity += (-squash_stiffness * _squash - squash_damping * _squash_velocity) * delta
		_squash += _squash_velocity * delta
		_squash = clampf(_squash, -0.3, 0.4)
	if absf(_squash) < 0.0005 and absf(_squash_velocity) < 0.005:
		_squash = 0.0
		_squash_velocity = 0.0
	if _squash == _squash_applied:
		return
	model.scale = model.scale / _squash_factor(_squash_applied) * _squash_factor(_squash)
	_squash_applied = _squash
	_squash_last_scale = model.scale


static func _squash_factor(amount: float) -> Vector3:
	# Gần như bảo toàn thể tích: thấp đi bao nhiêu thì bè ra khoảng nửa đó.
	return Vector3(1.0 + amount * 0.5, 1.0 - amount, 1.0 + amount * 0.5)


func _update_spell(delta: float) -> void:
	if not _has_spell:
		return
	_spell_weight = move_toward(_spell_weight, _spell_target, delta / maxf(spell_blend_time, 0.01))
	_tree.set("parameters/Spell/blend_amount", _spell_weight)


func _update_grip(delta: float) -> void:
	var weight := 1.0 - exp(-grip_smoothing * delta)
	for socket in _grip:
		_grip[socket] = lerpf(_grip[socket], _grip_target[socket], weight)
	_tree.set("parameters/GripRight/blend_amount", _grip[&"hand_right"])
	_tree.set("parameters/GripLeft/blend_amount", _grip[&"hand_left"])


func _update_yaw_rate(delta: float) -> void:
	if pivot == null:
		return
	var yaw := pivot.rotation.y
	var rate := angle_difference(_prev_yaw, yaw) / maxf(delta, 0.0001)
	_prev_yaw = yaw
	_yaw_rate = lerpf(_yaw_rate, rate, 1.0 - exp(-15.0 * delta))


func _update_state(speed: float, delta: float) -> void:
	var current := _playback.get_current_node()
	if _flying or not character.is_on_floor():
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
		var moving_on := (speed > move_threshold and _land_time < land_duration - land_min_duration) or (_heavy and (_guarding or _gs_charging))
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
	if _heavy and _gs_charging and not _crouching:
		wanted = &"HeavyCharge"
	elif _heavy and _guarding and not _crouching:
		wanted = &"HeavyGuard"
	elif _heavy and _rushing and not _crouching:
		wanted = &"HeavyRush"
	elif _heavy and not _crouching:
		if speed > move_threshold:
			wanted = &"HeavyMove"
		else:
			wanted = &"HeavyExhaustedIdle" if _exhausted else &"HeavyIdle"
	elif speed > move_threshold:
		wanted = &"CrouchMove" if _crouching else &"Move"
	elif _crouching:
		wanted = &"CrouchIdle"
	elif _exhausted:
		wanted = &"ExhaustedIdle"
	elif _turn_dir != 0:
		wanted = &"TurnL" if _turn_dir > 0 else &"TurnR"
	else:
		wanted = &"Idle"
	if current != wanted:
		var travel_path := _playback.get_travel_path()
		if travel_path.is_empty() or travel_path[travel_path.size() - 1] != wanted:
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
	_tree.set("parameters/States/Move/Blend/blend_position", blend_position)

	# Giữ nhịp bước khớp tốc độ thật: trong khoảng giữa hai clip thì phát bình thường,
	# ngoài khoảng đó thì tăng/giảm tốc clip gần nhất.
	var move_scale := 1.0
	if speed > 0.01:
		move_scale = speed / clampf(speed, min_ref, run_reference_speed)
	_tree.set("parameters/States/Move/TimeScale/scale", move_scale)
	if _has_heavy:
		_tree.set("parameters/States/HeavyMove/Blend/blend_position", blend_position)
		_tree.set("parameters/States/HeavyMove/TimeScale/scale", move_scale)
		_tree.set("parameters/States/HeavyRush/TimeScale/scale", clampf(speed / HEAVY_RUSH_SPEED, 0.7, 1.5))
	_tree.set("parameters/States/CrouchMove/TimeScale/scale",
		maxf(speed, 0.1) / crouch_reference_speed)


func _update_lean(speed: float, delta: float) -> void:
	if pivot == null:
		return
	_roll_left = maxf(_roll_left - delta, 0.0)
	if _roll_left <= 0.0:
		_roll_backward = false
	var on_floor := character.is_on_floor() and not _down and not _crouching and _roll_left <= 0.0
	var accel := (speed - _prev_speed) / maxf(delta, 0.001)
	_prev_speed = speed
	var target_pitch := 0.22 if (_roll_left > 0.0 and _roll_backward) else (
		-lean_forward * clampf(speed / 8.0, 0.0, 1.0)
		- clampf(accel * lean_accel, -0.12, 0.12) if on_floor else 0.0)
	if _heavy and on_floor or _heavy and _roll_left > 0.0:
		target_pitch = 0.0  # clip đại kiếm đã có độ chúi người
	var target_roll := clampf(_yaw_rate * lean_turn, -0.2, 0.2) if on_floor else 0.0
	if _flying:
		var local := pivot.global_basis.inverse() * character.velocity
		target_pitch = -flight_pitch_max * clampf(-local.z / flight_lean_speed, -1.0, 1.0)
		target_roll = -flight_roll_max * clampf(local.x / flight_lean_speed, -1.0, 1.0)
	var weight := 1.0 - exp(-lean_smoothing * delta)
	model.rotation.x = lerpf(model.rotation.x, target_pitch, weight)
	model.rotation.z = lerpf(model.rotation.z, target_roll, weight)


# ---------------------------------------------------------------- signal từ player
## Nối với `flight_changed`: chưa có clip bay nên dùng tư thế trên không và nghiêng thân.
func set_flying(value: bool) -> void:
	_flying = value


func _on_crouch_changed(is_crouching: bool) -> void:
	_crouching = is_crouching
	if is_crouching:
		_abort_settle()
		_idle_after_combat = 0.0


func _on_knocked_down() -> void:
	_down = true
	_in_air = false
	_land_time = 0.0
	_turn_dir = 0
	_had_heavy_action = false
	_idle_after_combat = 0.0
	_abort_settle()
	_playback.travel(&"Fall")


func _on_item_equipped(socket: StringName, _item: Node3D) -> void:
	if _grip_target.has(socket):
		_grip_target[socket] = 1.0


func _on_item_unequipped(socket: StringName) -> void:
	if _grip_target.has(socket):
		_grip_target[socket] = 0.0


func _mark_heavy_action() -> void:
	_had_heavy_action = true
	_idle_after_combat = 0.0


func _fade_out_shots(shots: Array[String], except_shot: String = "") -> void:
	if _tree == null:
		return
	for shot_name in shots:
		if shot_name != except_shot and bool(_tree.get("parameters/%s/active" % shot_name)):
			_tree.set("parameters/%s/request" % shot_name, AnimationNodeOneShot.ONE_SHOT_REQUEST_FADE_OUT)


func _abort_settle() -> void:
	if _has_heavy and _tree != null and bool(_tree.get("parameters/SettleShot/active")):
		_tree.set("parameters/SettleShot/request", AnimationNodeOneShot.ONE_SHOT_REQUEST_ABORT)
		if _tree.active:
			_tree.advance(0.0)


func _has_move_input() -> bool:
	return character != null and character.has_method(&"has_move_input") and bool(character.call(&"has_move_input"))


func _is_combat_swinging() -> bool:
	return _combat != null and _combat.has_method(&"is_swinging") and bool(_combat.call(&"is_swinging"))


func _any_heavy_action_shot_active() -> bool:
	if _tree == null:
		return false
	for shot_list in [HEAVY_SWING_SHOTS, HEAVY_SKILL_SHOTS, HEAVY_DASH_SHOTS, HEAVY_TRANSITION_SHOTS]:
		for shot_name: String in shot_list:
			if bool(_tree.get("parameters/%s/active" % shot_name)):
				return true
	return false


func _can_trigger_settle(speed: float) -> bool:
	if not _has_heavy or not _heavy or _tree == null or not _tree.active:
		return false
	if not _had_heavy_action or _settle_cooldown > 0.0:
		return false
	if _down or _flying or not character.is_on_floor() or _crouching or _guarding or _gs_charging or _rushing:
		return false
	if speed > move_threshold or _has_move_input():
		return false
	if _is_combat_swinging() or _any_heavy_action_shot_active():
		return false
	return not bool(_tree.get("parameters/SettleShot/active"))


func _trigger_settle() -> void:
	if not _has_heavy or _tree == null:
		return
	_had_heavy_action = false
	_idle_after_combat = 0.0
	_settle_cooldown = SETTLE_COOLDOWN
	_tree.set("parameters/SettleShot/request", AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)


func _update_settle(speed: float, delta: float) -> void:
	if _tree == null or not _tree.active:
		return
	if _has_move_input() or _guarding or _gs_charging or _rushing or _crouching or _down \
			or _flying or not character.is_on_floor():
		_fade_out_shots(["HardStopShot"])
		if _has_heavy:
			_fade_out_shots(["HeavyHardStopShot"])
	if not _has_heavy:
		return
	_settle_cooldown = maxf(_settle_cooldown - delta, 0.0)
	if bool(_tree.get("parameters/SlideBrakeShot/active")):
		if not _heavy or _down or _flying or not character.is_on_floor() or _crouching \
				or _guarding or _gs_charging or _rushing or _has_move_input():
			_fade_out_shots(["SlideBrakeShot"])
	if bool(_tree.get("parameters/SettleShot/active")):
		if not _heavy or _down or _flying or not character.is_on_floor() or _crouching \
				or _guarding or _gs_charging or _rushing or speed > move_threshold \
				or _has_move_input() or _is_combat_swinging() or _any_heavy_action_shot_active():
			_abort_settle()
		return
	if not _can_trigger_settle(speed):
		_idle_after_combat = 0.0
		if not _is_combat_swinging() and not _any_heavy_action_shot_active() \
				and (_has_move_input() or _crouching or _flying or not character.is_on_floor() or _rushing):
			_had_heavy_action = false
		return
	_idle_after_combat += delta
	if _idle_after_combat >= SETTLE_IDLE_DELAY:
		_trigger_settle()


## Nối với `greatsword_swung` của PlayerCombat: clip toàn thân, đòn sau hòa đè lên đòn trước.
func on_greatsword_swung(step: int) -> void:
	if not _has_heavy or _tree == null or not _tree.active or _down:
		return
	_mark_heavy_action()
	_abort_settle()
	_fade_out_shots(HEAVY_DASH_SHOTS)
	_fade_out_shots(HEAVY_TRANSITION_SHOTS)
	for i in HEAVY_SWING_SHOTS.size():
		var shot_name := HEAVY_SWING_SHOTS[i]
		var shot := "parameters/%s/request" % shot_name
		if i == step:
			_tree.set(shot, AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)
		elif bool(_tree.get("parameters/%s/active" % shot_name)):
			_tree.set(shot, AnimationNodeOneShot.ONE_SHOT_REQUEST_FADE_OUT)


## Nối với `greatsword_combo_ended` của PlayerCombat: nếu đã đứng yên thì kích hoạt Settle ngay.
func on_greatsword_combo_ended() -> void:
	if not _has_heavy or not _heavy or _tree == null or not _tree.active:
		return
	var speed := Vector2(character.velocity.x, character.velocity.z).length()
	if _can_trigger_settle(speed):
		_trigger_settle()


## Nối với `swing_cancelled` của PlayerCombat.
func on_swing_cancelled() -> void:
	if not _has_heavy or _tree == null:
		return
	for shot_name in HEAVY_SWING_SHOTS:
		if bool(_tree.get("parameters/%s/active" % shot_name)):
			_tree.set("parameters/%s/request" % shot_name, AnimationNodeOneShot.ONE_SHOT_REQUEST_ABORT)


## Nối với `skill_used` và `skill_cancelled` của GreatswordSkills.
func on_greatsword_skill_used(skill_id: int) -> void:
	if not _has_heavy or _tree == null or not _tree.active or _down:
		return
	_mark_heavy_action()
	_abort_settle()
	_fade_out_shots(HEAVY_DASH_SHOTS)
	_fade_out_shots(HEAVY_TRANSITION_SHOTS)
	on_swing_cancelled()
	var shot := "parameters/SpinShot/request" if skill_id == GreatswordSkills.SkillId.WHIRLWIND else "parameters/ThrustShot/request"
	_tree.set(shot, AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)


func on_greatsword_skill_cancelled() -> void:
	if not _has_heavy or _tree == null:
		return
	for shot_name in HEAVY_SKILL_SHOTS:
		if bool(_tree.get("parameters/%s/active" % shot_name)):
			_tree.set("parameters/%s/request" % shot_name, AnimationNodeOneShot.ONE_SHOT_REQUEST_ABORT)


## Nối với `guard_changed` của SwordGuard.
func set_guarding(active: bool) -> void:
	_guarding = active
	if active:
		_had_heavy_action = false
		_idle_after_combat = 0.0
		_abort_settle()
		_fade_out_shots(["SlideBrakeShot", "HardStopShot", "LandHeavyShot"])
		if _has_heavy:
			_fade_out_shots(HEAVY_TRANSITION_SHOTS)
		on_swing_cancelled()


## Nối với `greatsword_charge_changed` của PlayerCombat.
func set_gs_charging(active: bool) -> void:
	_gs_charging = active
	if active:
		_idle_after_combat = 0.0
		_abort_settle()
		_fade_out_shots(["SlideBrakeShot", "HardStopShot", "LandHeavyShot"])
		if _has_heavy:
			_fade_out_shots(HEAVY_TRANSITION_SHOTS)
		on_swing_cancelled()


## Nối với `equipment_changed` của Inventory.
func on_equipment_changed(slot: StringName, item: ItemData) -> void:
	if slot == &"hand_right":
		_heavy = _has_heavy and item != null and item.two_handed_heavy
		_had_heavy_action = false
		_idle_after_combat = 0.0
		_fade_out_shots(TRANSITION_SHOTS)
		if _has_heavy:
			_fade_out_shots(HEAVY_TRANSITION_SHOTS)
		if not _heavy:
			_abort_settle()
			_fade_out_shots(HEAVY_DASH_SHOTS)


## Nối với signal `phase_changed` của SpellCaster.
func on_spell_phase(phase: int, _level: int) -> void:
	if not _has_spell or _spell_playback == null or _tree == null or not _tree.active:
		return
	match phase:
		SpellCaster.Phase.CAST:
			_spell_target = 1.0
			_spell_playback.start(&"Cast")
		SpellCaster.Phase.CHARGE, SpellCaster.Phase.READY:
			if _spell_playback.get_current_node() != &"Hold":
				_spell_playback.travel(&"Hold")
		SpellCaster.Phase.RELEASE:
			_spell_playback.travel(&"Release")
		SpellCaster.Phase.IDLE:
			_spell_target = 0.0


func x_roll() -> float:
	return 1200.0 + 300.0 * (ATTACK_CLIPS.size() + 1)


## Nối với signal `rolled` của Player: phát clip lăn đè toàn thân (hoặc bước lùi khom khi né lùi).
func on_rolled() -> void:
	if _tree == null or not _tree.active or _down:
		return
	var roll_flip = character.get("_roll_flip") if character else 1.0
	_roll_backward = roll_flip != null and float(roll_flip) < 0.0
	var clip_len := _anim_player.get_animation(ROLL_CLIP).length if _has_roll else 0.55
	_roll_left = clip_len
	if _heavy:
		_mark_heavy_action()
		_abort_settle()
		_fade_out_shots(["DoubleDashShot", "SlideBrakeShot"])
		_fade_out_shots(HEAVY_TRANSITION_SHOTS)
		var shot := "BackstepShot" if _roll_backward else "DashShot"
		_tree.set("parameters/%s/request" % shot, AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)
		return
	_fade_out_shots(TRANSITION_SHOTS)
	if squash_enabled:
		_squash = maxf(_squash, squash_roll)
	if _roll_backward:
		_playback.travel(&"CrouchIdle")
	elif _has_roll:
		_tree.set("parameters/RollShot/request", AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)


## Nối với `chain_dashed` của Player: phát DoubleDashShot nối tiếp khi cầm đại kiếm.
func on_chain_dashed(_dir: Vector3, _step_index: int) -> void:
	if not _has_heavy or not _heavy or _tree == null or not _tree.active or _down:
		return
	_mark_heavy_action()
	_abort_settle()
	_fade_out_shots(["DashShot", "BackstepShot", "SlideBrakeShot"])
	_fade_out_shots(HEAVY_TRANSITION_SHOTS)
	var roll_flip = character.get("_roll_flip") if character else 1.0
	_roll_backward = roll_flip != null and float(roll_flip) < 0.0
	_roll_left = _anim_player.get_animation(&"gs/double_dash").length if _anim_player.has_animation(&"gs/double_dash") else 0.42
	_tree.set("parameters/DoubleDashShot/request", AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)


## Nối với `slide_braked` của Player: phát SlideBrakeShot khi phanh trượt cuối dash/rush.
func on_slide_braked(_pos: Vector3, _dir: Vector3) -> void:
	if not _has_heavy or not _heavy or _tree == null or not _tree.active or _down:
		return
	_mark_heavy_action()
	_abort_settle()
	_fade_out_shots(["DashShot", "BackstepShot", "DoubleDashShot"])
	_fade_out_shots(HEAVY_TRANSITION_SHOTS)
	_tree.set("parameters/SlideBrakeShot/request", AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)


## Nối với `run_started` của Player: bứt chạy từ đứng yên.
func on_run_started(_dir: Vector3) -> void:
	if _tree == null or not _tree.active or _down or _crouching or _flying:
		return
	_abort_settle()
	if _heavy and _has_heavy:
		_fade_out_shots(["HeavyHardStopShot"])
		_tree.set("parameters/HeavyRunStartShot/request", AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)
	else:
		_fade_out_shots(["HardStopShot"])
		_tree.set("parameters/RunStartShot/request", AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)


## Nối với `hard_stopped` của Player: phanh gấp từ chạy.
func on_hard_stopped(_pos: Vector3, _dir: Vector3, _speed: float) -> void:
	if _tree == null or not _tree.active or _down or _crouching or _flying:
		return
	_abort_settle()
	if _heavy and _has_heavy:
		_fade_out_shots(["HeavyRunStartShot", "HeavyPivot180Shot"])
		_tree.set("parameters/HeavyHardStopShot/request", AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)
	else:
		_fade_out_shots(["RunStartShot", "Pivot180Shot"])
		_tree.set("parameters/HardStopShot/request", AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)


## Nối với `pivoted_180` của Player: đổi hướng 180 độ khi đang chạy.
func on_pivoted_180(_new_dir: Vector3) -> void:
	if _tree == null or not _tree.active or _down or _crouching or _flying:
		return
	_abort_settle()
	if _heavy and _has_heavy:
		_fade_out_shots(["HeavyRunStartShot", "HeavyHardStopShot"])
		_tree.set("parameters/HeavyPivot180Shot/request", AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)
	else:
		_fade_out_shots(["RunStartShot", "HardStopShot"])
		_tree.set("parameters/Pivot180Shot/request", AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)


## Nối với `heavy_landed` của Player: đáp đất nặng chống tay/kiếm.
func on_heavy_landed(_world_pos: Vector3, _fall_speed: float) -> void:
	if _tree == null or not _tree.active or _down:
		return
	_abort_settle()
	if _heavy and _has_heavy:
		_fade_out_shots(["HeavyRunStartShot", "HeavyPivot180Shot", "HeavyHardStopShot"])
		_tree.set("parameters/HeavyLandHeavyShot/request", AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)
	else:
		_fade_out_shots(["RunStartShot", "Pivot180Shot", "HardStopShot"])
		_tree.set("parameters/LandHeavyShot/request", AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)


## Nối với `exhausted_changed` của Player: chuyển tư thế đứng thở dốc khi cạn thể lực.
func on_exhausted_changed(is_exhausted: bool) -> void:
	_exhausted = is_exhausted


## Nối với `rush_changed` của Player: vào chạy bứt thì bỏ phần thu chân của clip lướt.
func on_rush_changed(is_rushing: bool) -> void:
	_rushing = is_rushing
	if not is_rushing or _tree == null or not _has_heavy:
		return
	_mark_heavy_action()
	_abort_settle()
	_fade_out_shots(["DashShot", "DoubleDashShot", "SlideBrakeShot"])


## Nối với signal `landed` của Player: ép xuống theo tốc độ rơi, lò xo sẽ bật lại có overshoot.
func on_landed(fall_speed: float) -> void:
	if not squash_enabled or _down:
		return
	_squash = maxf(_squash, squash_land_max * clampf(fall_speed / squash_land_ref_speed, 0.25, 1.0))
	_squash_velocity = 0.0


## Nối với signal `damaged` của Health người chơi: giật ngửa thân trên (không phát khi đang lăn).
func on_damaged(amount: float, _source: Node) -> void:
	if not _has_hit or _tree == null or not _tree.active or _down or _roll_left > 0.0 or _heavy or amount <= 0.0:
		return
	_tree.set("parameters/HitShot/request", AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)


## Nối với signal `attacked` của PlayerCombat: phát đòn đánh kế tiếp (A rồi B luân phiên).
func on_attacked() -> void:
	if not _has_attack or _heavy or _tree == null or not _tree.active or _down:
		return
	_fade_out_shots(["HardStopShot", "LandHeavyShot"])
	var clip := ATTACK_CLIPS[_attack_index % ATTACK_CLIPS.size()]
	_attack_index += 1
	_tree.set("parameters/Attack_%s/request" % clip, AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)


func _on_ragdoll_started(_velocity: Vector3) -> void:
	# Vật lý điều khiển xương, nên tắt cây animation cho tới khi đứng dậy.
	_down = true
	_in_air = false
	_land_time = 0.0
	_turn_dir = 0
	_had_heavy_action = false
	_idle_after_combat = 0.0
	_tree.active = false


func _on_getting_up(face_down: bool) -> void:
	var clip := &"GetUp" if face_down else &"GetUpBack"
	if model:
		model.rotation.x = 0.0
		model.rotation.z = 0.0
	if not _tree.active:
		_tree.active = true
		_tree.set("parameters/MasterTimeScale/scale", 1.0)
		_hit_stop_left = 0.0
		_playback = _tree.get("parameters/States/playback") as AnimationNodeStateMachinePlayback
		_playback.start(clip)
		if _has_spell:
			_spell_playback = _tree.get("parameters/SpellMachine/playback") as AnimationNodeStateMachinePlayback
			_spell_target = 0.0
			_spell_weight = 0.0
	else:
		_playback.travel(clip)


func _attach_motion_event_tracks() -> void:
	if _anim_player == null or model == null:
		return
	_skeleton = model.find_child("Skeleton3D", true, false) as Skeleton3D
	var target_path := NodePath("../../Animator")
	var step_specs: Array = [
		[&"walk", 0.55],
		[&"run", 0.95],
		[&"gs/walk", 0.60],
		[&"gs/run", 0.95],
	]
	for spec: Array in step_specs:
		var clip_name: StringName = spec[0]
		if not _anim_player.has_animation(clip_name):
			continue
		var anim := _anim_player.get_animation(clip_name)
		var len_s := maxf(anim.length, 0.1)
		_ensure_method_keys(anim, target_path, [
			[len_s * 0.02, &"_on_anim_foot_planted", [&"left", float(spec[1])]],
			[len_s * 0.52, &"_on_anim_foot_planted", [&"right", float(spec[1])]],
		])
	for stop_clip: StringName in [&"hard_stop", &"gs/hard_stop"]:
		if not _anim_player.has_animation(stop_clip):
			continue
		var anim := _anim_player.get_animation(stop_clip)
		var len_s := maxf(anim.length, 0.1)
		_ensure_method_keys(anim, target_path, [
			[minf(0.08, len_s * 0.22), &"_on_anim_foot_planted", [&"right", 1.0]],
			[minf(0.22, len_s * 0.58), &"_on_anim_foot_planted", [&"left", 0.85]],
		])
	if _anim_player.has_animation(&"gs/slide_brake"):
		var brake_anim := _anim_player.get_animation(&"gs/slide_brake")
		_ensure_method_keys(brake_anim, target_path, [
			[0.06, &"_on_anim_weapon_scraped", []],
			[0.16, &"_on_anim_weapon_scraped", []],
		])


func _ensure_method_keys(anim: Animation, target_path: NodePath, keys: Array) -> void:
	for i in anim.get_track_count():
		if anim.track_get_type(i) == Animation.TYPE_METHOD and anim.track_get_path(i) == target_path:
			return
	var track := anim.add_track(Animation.TYPE_METHOD)
	anim.track_set_path(track, target_path)
	for entry: Array in keys:
		anim.track_insert_key(track, float(entry[0]), {"method": entry[1], "args": entry[2]})


func _on_anim_foot_planted(foot_side: StringName, intensity: float) -> void:
	if _down or _flying or character == null or not character.is_on_floor():
		return
	if _foot_cd > 0.0:
		return
	_foot_cd = STEP_EVENT_DEBOUNCE
	foot_planted.emit(foot_side, intensity)


func _update_footstep_phase(speed: float, delta: float) -> void:
	if _flying or not character.is_on_floor() or speed <= move_threshold or _playback == null:
		_loco_phase = 0.0
		return
	var state := _playback.get_current_node()
	if state != &"Move" and state != &"HeavyMove" and state != &"HeavyRush":
		return
	if _any_heavy_action_shot_active() or (_has_roll and bool(_tree.get("parameters/RollShot/active"))):
		return
	var min_ref := minf(walk_reference_speed, strafe_reference_speed)
	var cycle := RUSH_CYCLE_SEC if state == &"HeavyRush" else LOCO_CYCLE_SEC
	var time_scale := clampf(speed / HEAVY_RUSH_SPEED, 0.7, 1.5) if state == &"HeavyRush" \
		else (speed / clampf(speed, min_ref, run_reference_speed))
	var prev := _loco_phase
	_loco_phase = fposmod(_loco_phase + delta * time_scale / cycle, 1.0)
	var intensity := clampf(speed / run_reference_speed, 0.5, 1.0)
	if _loco_phase < prev:
		_on_anim_foot_planted(&"left", intensity)
	elif prev < 0.5 and _loco_phase >= 0.5:
		_on_anim_foot_planted(&"right", intensity)


func _on_anim_weapon_scraped() -> void:
	if _down or _flying or character == null or not character.is_on_floor():
		return
	if _scrape_cd > 0.0:
		return
	_scrape_cd = SCRAPE_EVENT_DEBOUNCE
	var pos := character.global_position + Vector3.UP * 0.06
	if _skeleton:
		var idx := _skeleton.find_bone(&"Socket_HandRight")
		if idx >= 0:
			var xf := _skeleton.global_transform * _skeleton.get_bone_global_pose(idx)
			pos = xf.origin + xf.basis.y.normalized() * 1.35
			pos.y = maxf(pos.y, character.global_position.y + 0.05)
	weapon_scraped.emit(pos)


func _on_recovered() -> void:
	_down = false


## Trả về true chỉ khi nhân vật đang đứng yên thuần túy ở trạng thái Idle trên mặt đất.
func is_pure_idle() -> bool:
	if _tree == null or not _tree.active or _playback == null:
		return false
	if _down or _flying or _crouching or _roll_left > 0.0:
		return false
	if _spell_weight > 0.01 or _spell_target > 0.01:
		return false
	if _playback.get_current_node() != &"Idle":
		return false
	if _has_hit and bool(_tree.get("parameters/HitShot/active")):
		return false
	if _has_roll and bool(_tree.get("parameters/RollShot/active")):
		return false
	for shot_name in TRANSITION_SHOTS:
		if bool(_tree.get("parameters/%s/active" % shot_name)):
			return false
	if _has_attack:
		for clip in ATTACK_CLIPS:
			if bool(_tree.get("parameters/Attack_%s/active" % clip)):
				return false
	return true
