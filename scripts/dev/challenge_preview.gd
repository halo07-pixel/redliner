extends Node3D
## Cảnh thử mini game (M4): chơi bằng bàn phím thật trên vòng phép thật, không cần player.tscn.
## SpellCaster ở đây chỉ để phát signal cho SpellRig; không chạy logic của nó.

const MODEL := preload("res://assets/characters/player.glb")
const SKILL := preload("res://data/skills/arcane_barrage.tres")
const TIERS: Array[ChallengeProfile] = [
	preload("res://data/challenges/tier1_small.tres"),
	preload("res://data/challenges/tier2_medium.tres"),
	preload("res://data/challenges/tier3_grand.tres"),
]
const LEFT_KEYS: Array[int] = [KEY_Z, KEY_X, KEY_V, KEY_B, KEY_G]
const RIGHT_KEYS: Array[int] = [KEY_H, KEY_J, KEY_K, KEY_L, KEY_U, KEY_I, KEY_O, KEY_P]
const KEY_SET_NAMES: Array[String] = ["16 phím", "tay trái (Z X V B G)", "tay phải (HJKL UIOP)"]
## Khớp camera trong game (CameraRig).
const CAMERA_HEIGHT := 1.5
const CAMERA_PITCH := -0.3
const CAMERA_DISTANCE := 5.0

var challenge: CastChallenge
var _caster: SpellCaster
var _rig: SpellChallengeRig
var _info: Label
var _tier: int = 0
var _key_set: int = 0
var _seed: int = 1
var _level: int = 1
var _note_total: int = 1
var _busy: bool = false
## Tăng mỗi lần thi triển hoặc hủy, để các bước hẹn giờ cũ tự bỏ.
var _sequence: int = 0
var _last_result: String = ""


func _ready() -> void:
	_build_stage()
	_build_challenge()
	_build_info()


func _unhandled_input(event: InputEvent) -> void:
	var key_event := event as InputEventKey
	if key_event and key_event.pressed and not key_event.echo:
		handle_key(key_event.physical_keycode)


## Phím điều khiển cảnh thử (không trùng bộ phím mini game).
func handle_key(key: int) -> void:
	match key:
		KEY_ENTER, KEY_KP_ENTER:
			_cast()
			return
		KEY_ESCAPE:
			_cancel()
		KEY_1, KEY_2, KEY_3:
			_cancel()
			_tier = key - KEY_1
		KEY_4:
			_cancel()
			_rig.show_notes = not _rig.show_notes
		KEY_5:
			_cancel()
			_seed += 1
		KEY_6:
			_cancel()
			_key_set = (_key_set + 1) % KEY_SET_NAMES.size()
		_:
			return
	_refresh_info()


func key_set_size() -> int:
	return _pool().size()


func build_pattern() -> ChallengePattern:
	return ChallengeGenerator.build(TIERS[_tier], _seed, _pool())


func _pool() -> KeyPool:
	match _key_set:
		1:
			return KeyPool.new(LEFT_KEYS)
		2:
			return KeyPool.new(RIGHT_KEYS)
	return KeyPool.new()


# ------------------------------------------------------------ giả lập luồng của SpellCaster
func _cast() -> void:
	if _busy:
		return
	_busy = true
	_sequence += 1
	var run := _sequence
	_level = 1
	_caster.active_skill = SKILL
	_caster.phase_changed.emit(SpellCaster.Phase.CAST, _level)
	await get_tree().create_timer(SKILL.cast_time).timeout
	if run != _sequence:
		return
	_caster.phase_changed.emit(SpellCaster.Phase.CHARGE, _level)
	var pattern := build_pattern()
	_note_total = pattern.notes.size()
	challenge.start(pattern)


func _cancel() -> void:
	_sequence += 1
	_busy = false
	challenge.abort()
	_caster.phase_changed.emit(SpellCaster.Phase.IDLE, _level)


## Thứ tự quan trọng (M5 phải giữ): lên cấp phát `phase_changed` TRƯỚC `charge_updated`.
func _on_note_judged(index: int, _grade: int, _error_ms: float) -> void:
	var projected := challenge.projected_level()
	if projected > _level:
		_level = projected
		_caster.phase_changed.emit(SpellCaster.Phase.CHARGE, _level)
	_caster.charge_updated.emit(float(index + 1) / _note_total, _level)


func _on_finished(result: ChallengeResult) -> void:
	_last_result = "Chính xác %d%% · Perfect %d · Good %d · Miss %d · combo %d · cấp %d" % [
		roundi(result.accuracy * 100.0), result.perfect, result.good, result.miss, result.max_combo, result.level]
	_refresh_info()
	var run := _sequence
	if result.level > 0:
		_caster.phase_changed.emit(SpellCaster.Phase.RELEASE, result.level)
		await get_tree().create_timer(SKILL.fire_delay).timeout
		if run != _sequence:
			return
		_caster.released.emit(result.level, 0.0)
		await get_tree().create_timer(SKILL.release_time).timeout
		if run != _sequence:
			return
	_busy = false
	_caster.phase_changed.emit(SpellCaster.Phase.IDLE, _level)


# ------------------------------------------------------------ dựng cảnh
func _build_stage() -> void:
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color(0.11, 0.13, 0.17)
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.4, 0.45, 0.55)
	var world := WorldEnvironment.new()
	world.environment = environment
	add_child(world)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.9, 0.5, 0.0)
	add_child(sun)
	var floor_mesh := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(60.0, 60.0)
	floor_mesh.mesh = plane
	add_child(floor_mesh)
	var pivot := Node3D.new()
	pivot.position.y = CAMERA_HEIGHT
	pivot.rotation.x = CAMERA_PITCH
	add_child(pivot)
	var camera := Camera3D.new()
	camera.position.z = CAMERA_DISTANCE
	pivot.add_child(camera)


func _build_challenge() -> void:
	var character := Node3D.new()
	add_child(character)
	var model := MODEL.instantiate()
	character.add_child(model)
	var animations := model.find_children("*", "AnimationPlayer", true, false)
	if not animations.is_empty() and animations[0].has_animation(&"idle"):
		animations[0].play(&"idle")
	_caster = SpellCaster.new()
	add_child(_caster)
	_caster.set_physics_process(false)
	_caster.set_process_unhandled_input(false)
	var spell_rig := SpellRig.new()
	spell_rig.caster = _caster
	spell_rig.character = character
	spell_rig.body = character
	add_child(spell_rig)
	challenge = CastChallenge.new()
	add_child(challenge)
	_rig = SpellChallengeRig.new()
	_rig.challenge = challenge
	_rig.spell_rig = spell_rig
	_rig.caster = _caster
	add_child(_rig)
	var hud := ChallengeHud.new()
	hud.challenge = challenge
	hud.caster = _caster
	add_child(hud)
	var audio := ChallengeAudio.new()
	audio.challenge = challenge
	add_child(audio)
	challenge.note_judged.connect(_on_note_judged)
	challenge.finished.connect(_on_finished)


func _build_info() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	_info = Label.new()
	_info.position = Vector2(16.0, 12.0)
	_info.add_theme_constant_override(&"outline_size", 6)
	_info.add_theme_color_override(&"font_outline_color", Color.BLACK)
	layer.add_child(_info)
	_refresh_info()


func _refresh_info() -> void:
	_info.text = "\n".join([
		"CẢNH THỬ MINI GAME (giữ chuột như khi chơi thật)",
		"Enter: thi triển    Esc: hủy",
		"1 2 3: tầng (đang: %d)    4: chỉ HUD (%s)" % [_tier + 1, "bật" if not _rig.show_notes else "tắt"],
		"5: đổi mẫu nốt (mẫu %d)    6: bộ phím (%s)" % [_seed, KEY_SET_NAMES[_key_set]],
		_last_result,
	])
