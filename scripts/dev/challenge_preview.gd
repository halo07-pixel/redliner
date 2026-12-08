extends Node3D
## Cảnh thử mini game RUNE: chơi bằng bàn phím thật trên vòng phép thật, không cần player.tscn.
## SpellCaster ở đây chỉ để phát signal cho SpellRig; không chạy logic của nó.

const MODEL := preload("res://assets/characters/player.glb")
const SMALL := preload("res://data/skills/arcane_barrage_lite.tres")
const BIG := preload("res://data/skills/arcane_barrage.tres")
## Ba mẫu cho ba tầng (phím 1 2 3).
const SAMPLES: Array[Dictionary] = [
	{"name": "Xung Kích Nhỏ", "sequence": "ZXV", "skill": SMALL,
		"profile": preload("res://data/challenges/tier1_small.tres")},
	{"name": "Pháp Trận Xung Kích", "sequence": "ZZXVXB", "skill": BIG,
		"profile": preload("res://data/challenges/tier2_medium.tres")},
	{"name": "Mẫu tầng 3", "sequence": "ZXBGZVBX", "skill": BIG,
		"profile": preload("res://data/challenges/tier3_grand.tres")},
]
## Khớp camera trong game (CameraRig).
const CAMERA_HEIGHT := 1.5
const CAMERA_PITCH := -0.3
const CAMERA_DISTANCE := 5.0
const USEC_PER_SEC := 1_000_000.0

var challenge: CastChallenge
var _caster: SpellCaster
var _hud: ChallengeHud
var _info: Label
var _sample: int = 0
var _seed: int = 1
var _level: int = 1
var _busy: bool = false
var _cast_usec: int = 0
var _locked_until_usec: int = 0
## Tăng mỗi lần thi triển hoặc hủy, để các bước hẹn giờ cũ tự bỏ.
var _sequence_id: int = 0
var _last_result: String = ""


func _ready() -> void:
	_build_stage()
	_build_challenge()
	_build_info()


func _unhandled_input(event: InputEvent) -> void:
	var key_event := event as InputEventKey
	if key_event and key_event.pressed and not key_event.echo:
		handle_key(key_event.physical_keycode)


## Phím điều khiển cảnh thử (không trùng Z X V B G).
func handle_key(key: int) -> void:
	match key:
		KEY_ENTER, KEY_KP_ENTER:
			_cast()
			return
		KEY_ESCAPE:
			_cancel()
		KEY_1, KEY_2, KEY_3:
			_cancel()
			_sample = key - KEY_1
		KEY_4:
			_hud.show_glyph = not _hud.show_glyph
		KEY_5:
			_cancel()
			_seed += 1
			_hud.placement_seed = _seed
		_:
			return
	_refresh_info()


func current_sequence() -> String:
	return SAMPLES[_sample].sequence


func placement_seed() -> int:
	return _hud.placement_seed


func hint_visible() -> bool:
	return _hud.show_glyph


func is_busy() -> bool:
	return _busy


# ------------------------------------------------------------ giả lập luồng của SpellCaster
## Gõ được ngay khi bắt đầu; vòng phép mọc song song.
func _cast() -> void:
	if _busy or Time.get_ticks_usec() < _locked_until_usec:
		return
	_busy = true
	_sequence_id += 1
	_level = 1
	_cast_usec = Time.get_ticks_usec()
	_caster.active_skill = SAMPLES[_sample].skill
	_caster.phase_changed.emit(SpellCaster.Phase.CAST, _level)
	_caster.phase_changed.emit(SpellCaster.Phase.CHARGE, _level)
	challenge.start(SAMPLES[_sample].sequence, SAMPLES[_sample].profile)


func _cancel() -> void:
	_sequence_id += 1
	_busy = false
	challenge.abort()
	_caster.phase_changed.emit(SpellCaster.Phase.IDLE, _level)


## Thứ tự quan trọng (M5 phải giữ): lên cấp phát `phase_changed` TRƯỚC `charge_updated`.
func _on_glyph_hit(index: int, _ratio: float) -> void:
	_caster.beat.emit()
	var projected := challenge.projected_level()
	if projected > _level:
		_level = projected
		_caster.phase_changed.emit(SpellCaster.Phase.CHARGE, _level)
	_caster.charge_updated.emit(float(index + 1) / current_sequence().length(), _level)


func _on_finished(result: ChallengeResult) -> void:
	_last_result = "%d/%d phím · lỗi %d · tốc độ %d%% thời gian sống · %s" % [
		result.typed, result.total, result.mistakes, roundi(result.average_ratio * 100.0),
		"HỎNG" if result.level == 0 else "cấp %d" % result.level]
	_refresh_info()
	if result.level == 0:
		var lock: float = SAMPLES[_sample].profile.fizzle_lock_time
		_locked_until_usec = Time.get_ticks_usec() + int(lock * USEC_PER_SEC)
		_busy = false
		_caster.fizzled.emit()
		_caster.phase_changed.emit(SpellCaster.Phase.IDLE, _level)
		return
	_release(result.level)


## Gõ xong sớm thì đợi vòng mọc đủ `cast_time` rồi mới bắn.
func _release(level: int) -> void:
	var run := _sequence_id
	var skill := _caster.active_skill
	var grown := (Time.get_ticks_usec() - _cast_usec) / USEC_PER_SEC
	if grown < skill.cast_time:
		await get_tree().create_timer(skill.cast_time - grown).timeout
	if run != _sequence_id:
		return
	_caster.phase_changed.emit(SpellCaster.Phase.RELEASE, level)
	await get_tree().create_timer(skill.fire_delay).timeout
	if run != _sequence_id:
		return
	_caster.released.emit(level, 0.0)
	await get_tree().create_timer(skill.release_time).timeout
	if run != _sequence_id:
		return
	_busy = false
	_caster.phase_changed.emit(SpellCaster.Phase.IDLE, level)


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
	_hud = ChallengeHud.new()
	_hud.challenge = challenge
	_hud.caster = _caster
	_hud.character = character
	_hud.placement_seed = _seed
	add_child(_hud)
	var audio := ChallengeAudio.new()
	audio.challenge = challenge
	add_child(audio)
	challenge.glyph_hit.connect(_on_glyph_hit)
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
	var sample := SAMPLES[_sample]
	var hint := _hud.show_glyph
	_info.text = "\n".join([
		"CẢNH THỬ RUNE",
		"Enter: thi triển    Esc: hủy",
		"1 2 3: phép/tầng    4: ẩn gợi ý (%s)    5: đổi vị trí chữ (seed %d)" % ["tắt" if hint else "bật", _seed],
		"Tầng %d: %s    chuỗi: %s    mỗi chữ %.1f s" % [_sample + 1, sample.name,
			sample.sequence if hint else "• ".repeat(sample.sequence.length()), sample.profile.glyph_lifetime],
		_last_result,
	])
