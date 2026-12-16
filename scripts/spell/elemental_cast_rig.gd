class_name ElementalCastRig
extends Node3D
## Hình ảnh 3 pha (thi triển -> gồng tăng cấp 1/2/3 -> bung bắn) cho 5 phép nguyên tố
## (NOVA, STRIKE, SLASH, PRISON, SIPHON), lấy chuẩn nhịp từ Pháp Trận Xung Kích và tối ưu cho cả khi bay.
## Chỉ nghe signal của SpellCaster, không can thiệp logic gameplay.

const CIRCLE_SHADER := preload("res://shaders/spell_circle.gdshader")
const ART_CORE := preload("res://assets/spell/ring_core.png")
const ART_MID := preload("res://assets/spell/ring_mid.png")
const ART_SEAL := preload("res://assets/spell/ring_seal.png")
const ART_OUTER := preload("res://assets/spell/ring_outer.png")
const ART_SAT := preload("res://assets/spell/ring_sat_0.png")

const RING_COUNT := 3
const CHEST_HEIGHT := 1.3
const AIR_SCALE := 0.78
const FADE_TIME := 0.36
const UNLOCK_RATE := 3.8

@export var caster: SpellCaster
@export var character: Node3D
@export var body: Node3D

var _rings: Array[MeshInstance3D] = []
var _mats: Array[ShaderMaterial] = []
var _orb: MeshInstance3D
var _orb_mat: StandardMaterial3D
var _shards: Array[MeshInstance3D] = []
var _shard_mat: StandardMaterial3D

var _skill: SpellSkill
var _active: bool = false
var _fading: bool = false
var _air: bool = false
var _t: float = 0.0
var _fade_t: float = 0.0
var _charge: float = 0.0
var _charge_target: float = 0.0
var _level: int = 1
var _pulse_t: float = 99.0
var _angles: Array[float] = [0.0, 40.0, 90.0]
var _unlocks: Array[float] = [1.0, 0.0, 0.0]
var _yaw: float = 0.0
var _pitch: float = 0.0


func _ready() -> void:
	top_level = true
	visible = false
	_build_nodes()
	set_process(false)
	if caster == null:
		push_warning("ElementalCastRig: chưa gán caster.")
		return
	caster.phase_changed.connect(_on_phase_changed)
	caster.charge_updated.connect(_on_charge_updated)
	caster.interrupted.connect(_start_fade)
	caster.fizzled.connect(_start_fade)


func _build_nodes() -> void:
	var arts: Array[Texture2D] = [ART_CORE, ART_MID, ART_SEAL]
	for i in RING_COUNT:
		var quad := QuadMesh.new()
		quad.size = Vector2(2.0, 2.0)
		var mesh := MeshInstance3D.new()
		mesh.mesh = quad
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var mat := ShaderMaterial.new()
		mat.shader = CIRCLE_SHADER
		mat.set_shader_parameter("art", arts[i])
		mat.set_shader_parameter("seed", float(i) * 2.7)
		mat.set_shader_parameter("sweep_speed", 0.9 + 0.3 * float(i))
		mesh.material_override = mat
		mesh.visible = false
		add_child(mesh)
		_rings.append(mesh)
		_mats.append(mat)

	_orb = MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.14
	sm.height = 0.34
	sm.radial_segments = 4
	sm.rings = 1
	_orb.mesh = sm
	_orb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_orb_mat = StandardMaterial3D.new()
	_orb_mat.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
	_orb_mat.rim_enabled = true
	_orb_mat.rim = 0.85
	_orb_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_orb_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_orb.material_override = _orb_mat
	_orb.visible = false
	add_child(_orb)

	_shard_mat = StandardMaterial3D.new()
	_shard_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_shard_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_shard_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var pm := CylinderMesh.new()
	pm.top_radius = 0.01
	pm.bottom_radius = 0.08
	pm.height = 0.45
	pm.radial_segments = 5
	for i in 6:
		var s := MeshInstance3D.new()
		s.mesh = pm
		s.material_override = _shard_mat
		s.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		s.visible = false
		add_child(s)
		_shards.append(s)


func _on_phase_changed(phase: int, level: int) -> void:
	var skill := caster.active_skill if caster else null
	if skill == null or skill.effect_kind < SpellSkill.EffectKind.NOVA:
		if _active and not _fading and phase == SpellCaster.Phase.IDLE:
			_start_fade()
		return
	match phase:
		SpellCaster.Phase.CAST:
			_begin(skill)
		SpellCaster.Phase.CHALLENGE, SpellCaster.Phase.CHARGE, SpellCaster.Phase.READY:
			if level > _level:
				_level = level
				_pulse_t = 0.0
		SpellCaster.Phase.RELEASE:
			_pulse_t = 0.0
			_start_fade()
		SpellCaster.Phase.IDLE:
			if _active and not _fading:
				_start_fade()


func _on_charge_updated(progress: float, level: int) -> void:
	_charge_target = progress
	if level > _level:
		_level = level
		_pulse_t = 0.0


func _begin(skill: SpellSkill) -> void:
	_skill = skill
	_active = true
	_fading = false
	_air = caster.air_cast if caster else false
	_t = 0.0
	_fade_t = 0.0
	_charge = 0.0
	_charge_target = 0.0
	_level = 1
	_pulse_t = 99.0
	_unlocks = [1.0, 0.0, 0.0]
	var base_arts: Array[Texture2D] = [ART_CORE, ART_MID, ART_SEAL]
	for i in RING_COUNT:
		var art: Texture2D = ART_OUTER if (i == 2 and skill.effect_kind == SpellSkill.EffectKind.NOVA) else (
			ART_SAT if (i > 0 and skill.effect_kind == SpellSkill.EffectKind.SLASH) else base_arts[i])
		_mats[i].set_shader_parameter("art", art)
		_mats[i].set_shader_parameter("tint", skill.color_main.lerp(skill.color_far, 0.15 * float(i)))
		_mats[i].set_shader_parameter("accent", skill.color_accent)
	_orb_mat.albedo_color = Color(skill.color_accent.r, skill.color_accent.g, skill.color_accent.b, 0.85)
	_orb_mat.emission_enabled = true
	_orb_mat.emission = skill.color_main
	_orb_mat.emission_energy_multiplier = 2.2
	_shard_mat.albedo_color = Color(skill.color_main.r, skill.color_main.g, skill.color_main.b, 0.8)
	_shard_mat.emission_enabled = true
	_shard_mat.emission = skill.color_accent
	_shard_mat.emission_energy_multiplier = 1.8
	visible = true
	set_process(true)


func _start_fade() -> void:
	if not _active or _fading:
		return
	_fading = true
	_fade_t = 0.0


func _process(delta: float) -> void:
	if not _active or _skill == null:
		return
	_t += delta
	_pulse_t += delta
	_charge = lerpf(_charge, _charge_target, 1.0 - exp(-7.0 * delta))
	if _fading:
		_fade_t += delta
		if _fade_t >= FADE_TIME:
			_finish()
			return
	if body:
		_yaw = lerp_angle(_yaw, body.rotation.y, 1.0 - exp(-14.0 * delta))
	_pitch = lerpf(_pitch, caster.aim_pitch if caster else 0.0, 1.0 - exp(-14.0 * delta))
	if character:
		global_position = character.global_position
		rotation = Vector3(0.0, _yaw, 0.0)
	_update_visuals(delta)


func _update_visuals(delta: float) -> void:
	var kind := _skill.effect_kind
	var fade := 1.0 - clampf(_fade_t / FADE_TIME, 0.0, 1.0) if _fading else 1.0
	var pulse := SpellCurves.decay_pulse(_pulse_t, 5.0)
	var air_scl := AIR_SCALE if _air else 1.0
	var lvl_mul := 1.0 + 0.16 * float(_level - 1)
	var radii: Array[float] = [0.75, 1.25, 1.80]
	var spin_base: Array[float] = [95.0, -65.0, 42.0]

	for i in RING_COUNT:
		var unlock_need := i + 1
		if _level >= unlock_need:
			_unlocks[i] = move_toward(_unlocks[i], 1.0, delta * UNLOCK_RATE)
		else:
			_unlocks[i] = 0.0
		var u := _unlocks[i]
		var node := _rings[i]
		if u <= 0.001:
			node.visible = false
			continue
		var appear := SpellCurves.ease_out_back(SpellCurves.segment(_t, float(i) * 0.06, 0.34) * u, 1.1)
		var spin := spin_base[i] * (1.0 + 2.0 * _charge + 0.35 * float(_level - 1))
		_angles[i] += spin * delta
		var scl := radii[i] * appear * air_scl * (1.0 + 0.14 * pulse) * (1.28 if _fading else 1.0)
		var xf := _ring_transform(kind, i, scl, deg_to_rad(_angles[i]))
		node.transform = xf
		node.visible = fade > 0.01 and appear > 0.01
		var mat := _mats[i]
		mat.set_shader_parameter("reveal", clampf(appear, 0.0, 1.0))
		mat.set_shader_parameter("dissolve", 1.0 - fade)
		mat.set_shader_parameter("intensity", (0.65 + 0.5 * _charge + 0.55 * pulse) * lvl_mul * fade)

	_update_accents(kind, fade, pulse, air_scl)


func _ring_transform(kind: int, i: int, scl: float, ang: float) -> Transform3D:
	var dir_basis := Basis(Vector3.RIGHT, _pitch)
	match kind:
		SpellSkill.EffectKind.NOVA:
			var y := 0.10 + 0.14 * float(i) if not _air else CHEST_HEIGHT - 0.55 - 0.12 * float(i)
			var rot := Basis(Vector3.RIGHT, -PI * 0.5) * Basis(Vector3.BACK, ang)
			return Transform3D(rot.scaled(Vector3.ONE * scl * 1.15), Vector3(0.0, y, 0.0))
		SpellSkill.EffectKind.STRIKE:
			var y := 2.35 + 0.24 * float(i) if not _air else CHEST_HEIGHT + 0.85 + 0.20 * float(i)
			var rot := Basis(Vector3.RIGHT, -PI * 0.5) * Basis(Vector3.BACK, ang)
			return Transform3D(rot.scaled(Vector3.ONE * scl * 0.9), Vector3(0.0, y, -0.3))
		SpellSkill.EffectKind.SLASH:
			var roll := deg_to_rad(-18.0 if i % 2 == 0 else 18.0) if _level >= 3 else deg_to_rad(-10.0)
			var rot := dir_basis * Basis(Vector3.FORWARD, roll) * Basis(Vector3.BACK, ang)
			var pos := Vector3(0.0, CHEST_HEIGHT, 0.0) + dir_basis * Vector3(0.0, 0.0, -0.75 - 0.25 * float(i))
			return Transform3D(rot.scaled(Vector3.ONE * scl * 0.85), pos)
		_:
			# PRISON, SIPHON: vòng cổ ngữ phẳng quanh người (khi bay nghiêng nhẹ theo hướng ngắm)
			var y := 0.08 + 0.10 * float(i) if not _air else CHEST_HEIGHT - 0.45 + 0.12 * float(i)
			var rot := Basis(Vector3.RIGHT, -PI * 0.5 + (_pitch * 0.3 if _air else 0.0)) * Basis(Vector3.BACK, ang)
			return Transform3D(rot.scaled(Vector3.ONE * scl * 1.1), Vector3(0.0, y, -0.15))


func _update_accents(kind: int, fade: float, pulse: float, air_scl: float) -> void:
	var show_orb := kind == SpellSkill.EffectKind.NOVA or kind == SpellSkill.EffectKind.STRIKE or kind == SpellSkill.EffectKind.BLACK_HOLE
	_orb.visible = show_orb and fade > 0.02
	if _orb.visible:
		var dir_basis := Basis(Vector3.RIGHT, _pitch)
		var base_pos := Vector3(0.0, CHEST_HEIGHT + 0.15, 0.0) + dir_basis * Vector3(0.0, 0.0, -0.85)
		if kind == SpellSkill.EffectKind.STRIKE:
			base_pos = Vector3(0.0, 2.5 if not _air else CHEST_HEIGHT + 1.0, -0.3)
		var orb_scl := (0.6 + 0.35 * _charge + 0.2 * float(_level - 1) + 0.2 * pulse) * air_scl * (1.25 if _fading else 1.0)
		var orb_rot := Basis(Vector3.UP, _t * 2.4) * Basis(Vector3.RIGHT, 0.25)
		_orb.transform = Transform3D(orb_rot.scaled(Vector3.ONE * orb_scl), base_pos)
		_orb_mat.albedo_color.a = 0.45 * fade

	var shard_count := 0
	if kind == SpellSkill.EffectKind.PRISON or kind == SpellSkill.EffectKind.SIPHON or kind == SpellSkill.EffectKind.STRIKE or kind == SpellSkill.EffectKind.BLACK_HOLE:
		shard_count = _level * 2
	for i in _shards.size():
		var s := _shards[i]
		s.visible = i < shard_count and fade > 0.02
		if not s.visible:
			continue
		var orb_ang := _t * 1.8 + TAU * float(i) / float(maxi(shard_count, 1))
		var r := (1.15 + 0.2 * float(_level - 1)) * air_scl
		var y := (0.85 if not _air else CHEST_HEIGHT) + 0.25 * sin(_t * 3.0 + float(i))
		var pos := Vector3(cos(orb_ang) * r, y, sin(orb_ang) * r)
		var tilt := Basis(Vector3.UP, -orb_ang) * Basis(Vector3.RIGHT, 0.35 if kind == SpellSkill.EffectKind.PRISON else 0.0)
		s.transform = Transform3D(tilt.scaled(Vector3.ONE * (0.8 + 0.35 * _charge) * air_scl), pos)
	_shard_mat.albedo_color.a = 0.8 * fade


func _finish() -> void:
	_active = false
	_fading = false
	visible = false
	for r in _rings:
		r.visible = false
	_orb.visible = false
	for s in _shards:
		s.visible = false
	set_process(false)
