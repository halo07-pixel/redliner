class_name SpellChallengeRig
extends Node3D
## Hiển thị nốt của mini game trên vòng phép. Chỉ nghe signal của CastChallenge, không chấm điểm.
## Không sửa SpellRig: chỉ mượn vị trí, biến `brightness` có sẵn, texture và shader vệ tinh.

const NOTE_SHADER := preload("res://shaders/challenge_note.gdshader")
## Bán kính và độ sâu theo lớp vòng (0 = ngoài cùng), khớp ba vòng chính của SpellRig.
const RING_RADIUS: Array[float] = [2.3, 1.25, 0.62]
const RING_DEPTH: Array[float] = [-1.7, -0.85, -0.3]
const NOTE_SIZE := 0.46
const DIM_RATIO := 0.85
const GOLD := Color(1.0, 0.82, 0.3)
const GOLD_TIME := 0.5
## TẠM: vệ tinh riêng cho nốt MASH (cùng texture và quỹ đạo với SpellRig, nên trong game thật sẽ
## thấy hai bộ). M5 thay bằng móc điều khiển vệ tinh thật của SpellRig.
const SATELLITES := 6
const SATELLITE_ORBIT_BASE := 1.45
const SATELLITE_ORBIT_STEP := 0.3
const SATELLITE_SIZE := 0.34
const SATELLITE_SPIN := Vector2(40.0, 420.0)
const SATELLITE_GATHER := 0.35

@export var challenge: CastChallenge
@export var spell_rig: SpellRig
## Tùy chọn: lấy màu theo phép đang thi triển.
@export var caster: SpellCaster
@export var color_main: Color = Color(0.25, 1.0, 0.7)
## Tắt = chế độ chỉ HUD.
@export var show_notes: bool = true

var _state := ChallengeViewState.new()
var _notes: Array[Dictionary] = []
var _hold_arc: MeshInstance3D
var _gold: MeshInstance3D
var _satellites: Array[MeshInstance3D] = []
var _holding: bool = false
var _mash_ratio: float = 0.0
var _orbit_angle: float = 0.0
var _gold_left: float = 0.0
var _saved_brightness: float = -1.0


func _ready() -> void:
	top_level = true
	visible = false
	for i in ChallengeViewState.MAX_VISIBLE:
		_notes.append(_make_note())
	_hold_arc = _make_quad(1)
	_gold = _make_quad(2)
	_set_param(_gold, &"color", GOLD)
	_build_satellites()
	if challenge == null:
		push_warning("SpellChallengeRig: chưa gán challenge.")
		return
	challenge.started.connect(_on_started)
	challenge.note_judged.connect(_on_note_judged)
	challenge.note_progress.connect(_on_note_progress)
	challenge.finished.connect(_on_finished)
	challenge.aborted.connect(_on_aborted)


func _exit_tree() -> void:
	_restore_brightness()


func shown_note_count() -> int:
	return _notes.filter(func(n: Dictionary) -> bool: return n.root.visible).size()


# ------------------------------------------------------------ signal
func _on_started(pattern: ChallengePattern) -> void:
	_state.begin(pattern)
	_reset_note_state()
	_gold_left = 0.0
	if caster and caster.active_skill:
		color_main = caster.active_skill.color_main
	_hide_all()
	visible = show_notes
	if show_notes:
		_dim()


func _on_note_judged(index: int, _grade: int, _error_ms: float) -> void:
	_state.advance(index)
	_reset_note_state()


func _on_note_progress(_index: int, ratio: float) -> void:
	_holding = true
	_mash_ratio = ratio


func _on_finished(result: ChallengeResult) -> void:
	_state.clear()
	_restore_brightness()
	_hide_all()
	if show_notes and result.miss == 0 and result.level > 0:
		_gold_left = GOLD_TIME
		visible = true
	else:
		visible = false


func _on_aborted() -> void:
	_state.clear()
	_restore_brightness()
	_hide_all()
	visible = false


# ------------------------------------------------------------ mỗi khung hình
func _process(delta: float) -> void:
	if not visible:
		return
	if spell_rig:
		global_transform = spell_rig.global_transform
	if _gold_left > 0.0:
		_update_gold(delta)
		return
	if challenge == null or not challenge.is_running():
		return
	var elapsed := challenge.elapsed()
	var indices := _state.visible_indices(elapsed)
	for i in _notes.size():
		_notes[i].root.visible = i < indices.size()
		if i < indices.size():
			_update_note(_notes[i], indices[i], elapsed)
	var current: ChallengeNote = _state.pattern.notes[indices[0]] if not indices.is_empty() else null
	_update_hold_arc(current, elapsed)
	_update_satellites(current, delta)


func _update_note(widget: Dictionary, index: int, elapsed: float) -> void:
	var note := _state.pattern.notes[index]
	var ring := clampi(note.ring, 0, RING_RADIUS.size() - 1)
	var angle := deg_to_rad(ChallengeViewState.display_angle(note.angle))
	widget.root.position = Vector3(cos(angle) * RING_RADIUS[ring], sin(angle) * RING_RADIUS[ring], RING_DEPTH[ring])
	_set_param(widget.quad, &"color", color_main)
	_set_param(widget.quad, &"progress", _state.approach_ratio(index, elapsed))
	var text := KeyPool.label_for(note.key)
	if note.type == ChallengeNote.Type.MASH:
		text = "%s %s" % [text, KeyPool.label_for(note.alt_key)]
	widget.label.text = text


func _update_hold_arc(note: ChallengeNote, elapsed: float) -> void:
	_hold_arc.visible = note != null and note.type == ChallengeNote.Type.HOLD
	if not _hold_arc.visible:
		return
	var arc := ChallengeViewState.hold_arc(ChallengeViewState.display_angle(note.angle))
	var filled := clampf((elapsed - note.time) / maxf(note.duration, 0.01), 0.0, 1.0) if _holding else 0.0
	_hold_arc.scale = Vector3.ONE * (RING_RADIUS[0] / 0.94)
	_hold_arc.position = Vector3(0.0, 0.0, RING_DEPTH[0])
	_set_param(_hold_arc, &"color", color_main)
	_set_param(_hold_arc, &"arc_start", deg_to_rad(arc.x))
	_set_param(_hold_arc, &"arc_span", deg_to_rad(arc.y))
	_set_param(_hold_arc, &"progress", filled)


## Quay nhanh dần theo số lần bấm rồi chụm lại.
func _update_satellites(note: ChallengeNote, delta: float) -> void:
	var active := note != null and note.type == ChallengeNote.Type.MASH
	_orbit_angle += lerpf(SATELLITE_SPIN.x, SATELLITE_SPIN.y, _mash_ratio) * delta
	var gather := lerpf(1.0, SATELLITE_GATHER, _mash_ratio * _mash_ratio)
	for i in _satellites.size():
		_satellites[i].visible = active
		_set_param(_satellites[i], &"tint", color_main)
		var angle := deg_to_rad(_orbit_angle + 360.0 * i / SATELLITES)
		var orbit := (SATELLITE_ORBIT_BASE + SATELLITE_ORBIT_STEP * (i % 3)) * gather
		_satellites[i].position = Vector3(cos(angle) * orbit, sin(angle) * orbit, RING_DEPTH[1])


func _update_gold(delta: float) -> void:
	_gold_left = maxf(_gold_left - delta, 0.0)
	var t := 1.0 - _gold_left / GOLD_TIME
	_gold.visible = _gold_left > 0.0
	_gold.scale = Vector3.ONE * lerpf(0.8, 3.2, t)
	_gold.position = Vector3(0.0, 0.0, RING_DEPTH[1])
	_set_param(_gold, &"opacity", 1.0 - t)
	if _gold_left <= 0.0:
		visible = false


# ------------------------------------------------------------ độ sáng vòng thật
func _dim() -> void:
	if spell_rig == null or _saved_brightness >= 0.0:
		return
	_saved_brightness = spell_rig.brightness
	spell_rig.brightness = _saved_brightness * DIM_RATIO


func _restore_brightness() -> void:
	if spell_rig and is_instance_valid(spell_rig) and _saved_brightness >= 0.0:
		spell_rig.brightness = _saved_brightness
	_saved_brightness = -1.0


func _reset_note_state() -> void:
	_holding = false
	_mash_ratio = 0.0


func _hide_all() -> void:
	for widget in _notes:
		widget.root.visible = false
	_hold_arc.visible = false
	_gold.visible = false
	for satellite in _satellites:
		satellite.visible = false


# ------------------------------------------------------------ dựng node
func _make_quad(mode: int) -> MeshInstance3D:
	var material := ShaderMaterial.new()
	material.shader = NOTE_SHADER
	material.render_priority = 10  # vẽ sau các vòng phép cộng sáng để không bị lóa
	material.set_shader_parameter(&"mode", mode)
	var mesh := _quad_mesh(material)
	add_child(mesh)
	return mesh


func _quad_mesh(material: Material) -> MeshInstance3D:
	var quad := QuadMesh.new()
	quad.size = Vector2(2.0, 2.0)
	var mesh := MeshInstance3D.new()
	mesh.mesh = quad
	mesh.material_override = material
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mesh.visible = false
	return mesh


## Chữ nằm trên lớp riêng, không quay theo vòng phép.
func _make_note() -> Dictionary:
	var holder := Node3D.new()
	holder.visible = false
	add_child(holder)
	var quad := _make_quad(0)
	remove_child(quad)
	quad.visible = true
	quad.scale = Vector3.ONE * NOTE_SIZE
	holder.add_child(quad)
	var label := Label3D.new()
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.font_size = 72
	label.outline_size = 22
	label.outline_modulate = Color(0.02, 0.03, 0.05)
	label.pixel_size = 0.004
	label.render_priority = 12
	label.outline_render_priority = 11
	holder.add_child(label)
	return {"root": holder, "quad": quad, "label": label}


func _build_satellites() -> void:
	for i in SATELLITES:
		var material := ShaderMaterial.new()
		material.shader = SpellRig.CIRCLE_SHADER
		material.set_shader_parameter(&"art", SpellRig.ART_SAT[i % SpellRig.ART_SAT.size()])
		material.set_shader_parameter(&"intensity", 0.6)
		var mesh := _quad_mesh(material)
		mesh.scale = Vector3.ONE * SATELLITE_SIZE
		add_child(mesh)
		_satellites.append(mesh)


func _set_param(mesh: MeshInstance3D, param: StringName, value: Variant) -> void:
	(mesh.material_override as ShaderMaterial).set_shader_parameter(param, value)
