class_name ElementalSpellFx
extends Node3D
## Phần hình ảnh cho 5 phép nguyên tố (NOVA, STRIKE, SLASH, PRISON, SIPHON).
## Chỉ nghe signal từ ElementalArsenal và SpellCaster, không can thiệp logic gameplay.

const CIRCLE_SHADER := preload("res://shaders/spell_circle.gdshader")
const ART_CORE := preload("res://assets/spell/ring_core.png")
const ART_MID := preload("res://assets/spell/ring_mid.png")
const ART_OUTER := preload("res://assets/spell/ring_outer.png")
const ART_GROUND := preload("res://assets/spell/ring_ground.png")
const ART_SAT := preload("res://assets/spell/ring_sat_0.png")

const PREVIEW_HEIGHT := 0.08
const STRIKE_HEIGHT := 22.0
const STRIKE_SUB_HEIGHT := 18.0
const STRIKE_AIM_DISTANCE := 12.0

@export var arsenal: ElementalArsenal
@export var caster: SpellCaster
@export var player: Node3D

var _effects: Array[Dictionary] = []
var _preview_mesh: MeshInstance3D
var _preview_mat: ShaderMaterial
var _slash_guide: MeshInstance3D
var _slash_guide_mat: StandardMaterial3D
var _preview_kind: int = -1


func _ready() -> void:
	top_level = true
	_build_preview()
	if arsenal:
		arsenal.elemental_triggered.connect(_on_elemental_triggered)
		arsenal.secondary_strike.connect(_on_secondary_strike)
		arsenal.slash_wave_spawned.connect(_on_slash_wave_spawned)
		arsenal.cleared.connect(_on_cleared)
	if caster:
		caster.phase_changed.connect(_on_phase_changed)
		caster.selected_slot_changed.connect(_on_selected_slot_changed)
		caster.mode_rotated.connect(_on_mode_rotated)
		caster.interrupted.connect(_hide_preview)
		caster.fizzled.connect(_hide_preview)


func _process(delta: float) -> void:
	_update_preview(delta)
	_update_effects(delta)


# ------------------------------------------------------------ vòng định vị lúc đang thi triển
func _build_preview() -> void:
	_preview_mesh = _make_circle_quad(ART_OUTER, 2.0)
	_preview_mat = _preview_mesh.material_override as ShaderMaterial
	_preview_mat.set_shader_parameter("sweep_strength", 0.35)
	_preview_mat.set_shader_parameter("scan_strength", 0.0)
	_preview_mesh.visible = false
	add_child(_preview_mesh)

	_slash_guide_mat = StandardMaterial3D.new()
	_slash_guide_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_slash_guide_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_slash_guide_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_slash_guide_mat.albedo_color = Color(0.55, 0.95, 1.0, 0.72)
	_slash_guide = MeshInstance3D.new()
	var bar := BoxMesh.new()
	bar.size = Vector3(3.4, 0.07, 0.16)
	_slash_guide.mesh = bar
	_slash_guide.material_override = _slash_guide_mat
	_slash_guide.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_slash_guide.visible = false
	add_child(_slash_guide)


func _on_selected_slot_changed(_slot: int) -> void:
	_sync_slash_guide_visibility()


func _on_mode_rotated(_slash_deg: float, _spread: bool) -> void:
	_sync_slash_guide_visibility()
	if _preview_mesh and _preview_mesh.visible and caster and _preview_kind == SpellSkill.EffectKind.STRIKE:
		var base := caster.active_skill.width_for(caster.level) if caster.active_skill else 2.2
		_preview_mesh.scale = Vector3.ONE * maxf(base * (1.28 if caster.spread_mode else 0.92), 1.0)


func _sync_slash_guide_visibility() -> void:
	if _slash_guide == null or caster == null:
		return
	var sk := caster.active_skill
	if sk == null and caster.selected_slot >= 0 and caster.skill_bar:
		sk = caster.skill_bar.skill_at(caster.selected_slot)
	_slash_guide.visible = sk != null and sk.effect_kind == SpellSkill.EffectKind.SLASH and caster.phase != SpellCaster.Phase.RELEASE


func _on_phase_changed(phase: int, _level: int) -> void:
	_sync_slash_guide_visibility()
	var skill := caster.active_skill if caster else null
	if skill == null:
		_hide_preview()
		return
	if skill.effect_kind in [SpellSkill.EffectKind.STRIKE, SpellSkill.EffectKind.BLACK_HOLE] and phase == SpellCaster.Phase.READY:
		var rad := skill.width_for(caster.level) * (1.28 if caster.spread_mode else 0.92)
		_show_preview(skill.effect_kind, skill.color_main, skill.color_accent, rad)
	elif skill.effect_kind == SpellSkill.EffectKind.NOVA and phase in [SpellCaster.Phase.CAST, SpellCaster.Phase.CHALLENGE, SpellCaster.Phase.CHARGE]:
		_show_preview(SpellSkill.EffectKind.NOVA, skill.color_main, skill.color_accent, 2.6)
	else:
		_hide_preview()


func _show_preview(kind: int, main_c: Color, accent_c: Color, radius: float) -> void:
	_preview_kind = kind
	_preview_mat.set_shader_parameter("tint", main_c)
	_preview_mat.set_shader_parameter("accent", accent_c)
	_preview_mat.set_shader_parameter("intensity", 1.1)
	_preview_mat.set_shader_parameter("reveal", 1.0)
	_preview_mat.set_shader_parameter("dissolve", 0.0)
	_preview_mesh.scale = Vector3.ONE * maxf(radius, 1.0)
	_preview_mesh.visible = true


func _hide_preview() -> void:
	_preview_kind = -1
	if _preview_mesh:
		_preview_mesh.visible = false


func _update_preview(delta: float) -> void:
	if _slash_guide and _slash_guide.visible and caster:
		var yaw := caster._aim_yaw if caster.aim_airborne else caster._yaw
		var pitch := caster.aim_pitch
		var basis := Basis.from_euler(Vector3(pitch, yaw, 0.0))
		var fwd := basis * Vector3.FORWARD
		_slash_guide.global_position = _player_pos() + Vector3.UP * 1.25 + fwd * 2.2
		_slash_guide.global_basis = basis * Basis(Vector3.FORWARD, deg_to_rad(caster.slash_angle_deg))
	if not _preview_mesh or not _preview_mesh.visible:
		return
	var pos := _player_pos()
	if _preview_kind in [SpellSkill.EffectKind.STRIKE, SpellSkill.EffectKind.BLACK_HOLE] and arsenal:
		var yaw := caster._aim_yaw if (caster and caster.aim_airborne) else (caster._yaw if caster else 0.0)
		var pitch := caster.aim_pitch if caster else 0.0
		pos = arsenal.resolve_target_pos(_player_pos(), yaw, pitch, STRIKE_AIM_DISTANCE)
	_preview_mesh.global_position = Vector3(pos.x, pos.y + PREVIEW_HEIGHT, pos.z)
	_preview_mesh.rotate_y(delta * 1.4)


# ------------------------------------------------------------ nhận sự kiện từ Arsenal
func _on_elemental_triggered(kind: int, level: int, origin: Vector3, target_pos: Vector3, skill: SpellSkill) -> void:
	_hide_preview()
	if skill == null:
		return
	match kind:
		SpellSkill.EffectKind.NOVA:
			_spawn_nova_fx(origin, skill.length_for(level), skill.duration_for(level), skill)
		SpellSkill.EffectKind.STRIKE:
			_spawn_strike_fx(target_pos, skill.width_for(level), STRIKE_HEIGHT, skill, 1.0)
		SpellSkill.EffectKind.PRISON:
			_spawn_prison_fx(target_pos, level, skill.length_for(level), skill)
		SpellSkill.EffectKind.SIPHON:
			_spawn_siphon_fx(origin, skill.length_for(level), skill.duration_for(level), skill)
		SpellSkill.EffectKind.BLACK_HOLE:
			_spawn_black_hole_fx(target_pos, skill.length_for(level), skill.duration_for(level), skill)


func _on_secondary_strike(_origin: Vector3, target_pos: Vector3, radius: float, skill: SpellSkill) -> void:
	if skill:
		_spawn_strike_fx(target_pos, radius, STRIKE_SUB_HEIGHT, skill, 0.72)


func _on_slash_wave_spawned(origin: Vector3, velocity: Vector3, width: float, roll_rad: float, max_range: float, skill: SpellSkill) -> void:
	if skill:
		_spawn_slash_fx(origin, velocity, width, roll_rad, max_range, skill)


func _on_cleared() -> void:
	_hide_preview()
	if _slash_guide:
		_slash_guide.visible = false
	for fx in _effects:
		var root_node := fx.get("root") as Node
		if is_instance_valid(root_node):
			root_node.queue_free()
	_effects.clear()


# ------------------------------------------------------------ dựng từng hiệu ứng
func _spawn_nova_fx(origin: Vector3, radius: float, duration: float, skill: SpellSkill) -> void:
	var r := maxf(radius, 3.0)
	var dur := duration if duration > 0.0 else 3.0
	var root_node := Node3D.new()
	add_child(root_node)
	root_node.global_position = origin

	var sphere := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 1.0
	sm.height = 2.0
	sphere.mesh = sm
	var sphere_mat := _additive_mat(skill.color_main, 1.6, 0.36)
	sphere.material_override = sphere_mat
	sphere.position = Vector3(0.0, 0.8, 0.0)
	root_node.add_child(sphere)

	var shock := _make_circle_quad(ART_SAT, r)
	var shock_mat := shock.material_override as ShaderMaterial
	_tint_circle(shock_mat, skill.color_accent, skill.color_main, 2.4)
	shock.position = Vector3(0.0, 0.1, 0.0)
	root_node.add_child(shock)

	var burn := _make_circle_quad(ART_GROUND, r)
	var burn_mat := burn.material_override as ShaderMaterial
	_tint_circle(burn_mat, skill.color_main, skill.color_accent, 1.35)
	burn.position = Vector3(0.0, 0.06, 0.0)
	root_node.add_child(burn)

	var embers := _make_particles(72, 0.85, 0.14, skill.color_main.lerp(skill.color_accent, 0.4), r * 0.82, 3.8)
	embers.position = Vector3(0.0, 0.15, 0.0)
	root_node.add_child(embers)

	var light := _make_light(skill.color_main, 7.0, r * 1.8)
	light.position = Vector3(0.0, 1.4, 0.0)
	root_node.add_child(light)

	_effects.append({
		"type": &"nova",
		"root": root_node,
		"sphere": sphere,
		"sphere_mat": sphere_mat,
		"shock": shock,
		"shock_mat": shock_mat,
		"burn": burn,
		"burn_mat": burn_mat,
		"embers": embers,
		"light": light,
		"radius": r,
		"age": 0.0,
		"duration": dur + 0.5,
		"burn_duration": dur,
	})


func _spawn_strike_fx(target_pos: Vector3, radius: float, height: float, skill: SpellSkill, power: float) -> void:
	var root_node := Node3D.new()
	add_child(root_node)
	root_node.global_position = target_pos

	var bolt_group := Node3D.new()
	root_node.add_child(bolt_group)
	var core_mat := _additive_mat(skill.color_accent, 4.5 * power, 0.95)
	var glow_mat := _additive_mat(skill.color_main, 2.4 * power, 0.65)
	var segments := 7
	var seg_h := height / float(segments)
	var prev := Vector3(0.0, height, 0.0)
	var rng := RandomNumberGenerator.new()
	rng.seed = int(absf(target_pos.x * 131.0 + target_pos.z * 97.0 + height * 17.0)) + 11
	for s in segments:
		var t := float(s + 1) / float(segments)
		var jitter := (1.0 - t) * 0.95 * power
		var next := Vector3(
			rng.randf_range(-jitter, jitter) if s < segments - 1 else 0.0,
			height - seg_h * float(s + 1),
			rng.randf_range(-jitter, jitter) if s < segments - 1 else 0.0
		)
		bolt_group.add_child(_make_segment(prev, next, 0.12 * power, core_mat))
		bolt_group.add_child(_make_segment(prev, next, 0.34 * power, glow_mat))
		prev = next

	var ring := _make_circle_quad(ART_SAT, radius * 1.25)
	var ring_mat := ring.material_override as ShaderMaterial
	_tint_circle(ring_mat, skill.color_accent, skill.color_main, 2.8 * power)
	ring.position = Vector3(0.0, 0.08, 0.0)
	root_node.add_child(ring)

	var sparks := _make_particles(42, 0.42, 0.12, skill.color_accent, radius * 0.65, 6.5)
	sparks.one_shot = true
	sparks.explosiveness = 1.0
	sparks.position = Vector3(0.0, 0.3, 0.0)
	root_node.add_child(sparks)

	var light := _make_light(skill.color_accent, 9.0 * power, radius * 4.5)
	light.position = Vector3(0.0, 2.0, 0.0)
	root_node.add_child(light)

	_effects.append({
		"type": &"strike",
		"root": root_node,
		"bolt": bolt_group,
		"core_mat": core_mat,
		"glow_mat": glow_mat,
		"ring": ring,
		"ring_mat": ring_mat,
		"light": light,
		"age": 0.0,
		"duration": 0.45,
	})


func _spawn_slash_fx(origin: Vector3, velocity: Vector3, width: float, roll_rad: float, max_range: float, skill: SpellSkill) -> void:
	var root_node := Node3D.new()
	add_child(root_node)
	root_node.global_position = origin
	var dir := velocity.normalized() if velocity.length_squared() > 0.0001 else Vector3.FORWARD
	var look := Basis.looking_at(dir, Vector3.UP if absf(dir.dot(Vector3.UP)) < 0.99 else Vector3.RIGHT)
	root_node.global_basis = look * Basis(Vector3.FORWARD, roll_rad)

	var blade := MeshInstance3D.new()
	blade.mesh = _make_crescent_mesh(width, 1.2, 0.42, 0.14)
	blade.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var blade_mat := _additive_mat(skill.color_accent, 3.2, 0.95)
	blade.material_override = blade_mat
	root_node.add_child(blade)

	var aura := MeshInstance3D.new()
	aura.mesh = _make_crescent_mesh(width * 1.12, 1.55, 0.56, 0.24)
	aura.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var aura_mat := _additive_mat(skill.color_main, 2.2, 0.72)
	aura.material_override = aura_mat
	root_node.add_child(aura)

	var sparks := _make_particles(24, 0.32, 0.1, skill.color_main, width * 0.4, 2.5)
	root_node.add_child(sparks)

	var travel_time := max_range / maxf(velocity.length(), 1.0)
	_effects.append({
		"type": &"slash",
		"root": root_node,
		"velocity": velocity,
		"blade_mat": blade_mat,
		"aura_mat": aura_mat,
		"sparks": sparks,
		"age": 0.0,
		"travel_time": travel_time,
		"duration": travel_time + 0.22,
	})


func _spawn_prison_fx(target_pos: Vector3, level: int, radius: float, skill: SpellSkill) -> void:
	var r := maxf(radius, 2.5)
	var root_node := Node3D.new()
	add_child(root_node)
	root_node.global_position = target_pos

	var pillar_count: int = [4, 6, 8][clampi(level - 1, 0, 2)]
	var pillars: Array[MeshInstance3D] = []
	var pillar_mat := _ice_mat(skill.color_main, skill.color_accent)
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.04
	mesh.bottom_radius = 0.34
	mesh.height = 2.8
	mesh.radial_segments = 6
	for i in pillar_count:
		var angle := float(i) * TAU / float(pillar_count) + 0.25
		var p := MeshInstance3D.new()
		p.mesh = mesh
		p.material_override = pillar_mat
		p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var offset := Vector3(cos(angle), 0.0, sin(angle)) * (r * 0.68)
		p.position = offset + Vector3(0.0, 1.35, 0.0)
		p.look_at_from_position(p.position, Vector3(0.0, 1.35, 0.0), Vector3.UP)
		p.rotate_object_local(Vector3.RIGHT, deg_to_rad(-16.0))
		p.scale = Vector3(1.0, 0.01, 1.0)
		root_node.add_child(p)
		pillars.append(p)

	var ring := _make_circle_quad(ART_MID, r)
	var ring_mat := ring.material_override as ShaderMaterial
	_tint_circle(ring_mat, skill.color_main, skill.color_accent, 1.9)
	ring.position = Vector3(0.0, 0.07, 0.0)
	root_node.add_child(ring)

	var mist := _make_particles(48, 0.75, 0.14, skill.color_accent, r * 0.72, 2.4)
	mist.one_shot = true
	mist.explosiveness = 0.85
	mist.position = Vector3(0.0, 0.5, 0.0)
	root_node.add_child(mist)

	_effects.append({
		"type": &"prison",
		"root": root_node,
		"pillars": pillars,
		"pillar_mat": pillar_mat,
		"ring": ring,
		"ring_mat": ring_mat,
		"age": 0.0,
		"duration": 1.15,
	})


func _spawn_siphon_fx(origin: Vector3, radius: float, duration: float, skill: SpellSkill) -> void:
	var r := radius if radius > 0.0 else 4.5
	var dur := duration if duration > 0.0 else 4.0
	var root_node := Node3D.new()
	add_child(root_node)
	root_node.global_position = origin

	var outer := _make_circle_quad(ART_OUTER, r)
	var outer_mat := outer.material_override as ShaderMaterial
	_tint_circle(outer_mat, skill.color_main, skill.color_accent, 1.6)
	outer.position = Vector3(0.0, 0.06, 0.0)
	root_node.add_child(outer)

	var inner := _make_circle_quad(ART_CORE, r * 0.62)
	var inner_mat := inner.material_override as ShaderMaterial
	_tint_circle(inner_mat, skill.color_accent, skill.color_main, 1.8)
	inner.position = Vector3(0.0, 0.08, 0.0)
	root_node.add_child(inner)

	var motes := _make_particles(56, 1.1, 0.11, skill.color_accent, r * 0.85, 2.6)
	motes.position = Vector3(0.0, 0.2, 0.0)
	root_node.add_child(motes)

	var light := _make_light(skill.color_main, 2.2, r * 1.6)
	light.position = Vector3(0.0, 1.0, 0.0)
	root_node.add_child(light)

	_effects.append({
		"type": &"siphon",
		"root": root_node,
		"outer": outer,
		"outer_mat": outer_mat,
		"inner": inner,
		"inner_mat": inner_mat,
		"motes": motes,
		"light": light,
		"age": 0.0,
		"duration": dur + 0.35,
		"active_duration": dur,
	})


func _spawn_black_hole_fx(target_pos: Vector3, radius: float, duration: float, skill: SpellSkill) -> void:
	var r := radius if radius > 0.0 else 7.0
	var dur := duration if duration > 0.0 else 4.5
	var root_node := Node3D.new()
	add_child(root_node)
	root_node.global_position = target_pos

	var core := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.95
	sm.height = 1.9
	core.mesh = sm
	var core_mat := StandardMaterial3D.new()
	core_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	core_mat.albedo_color = Color(0.03, 0.01, 0.06)
	core.material_override = core_mat
	core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root_node.add_child(core)

	var disc := _make_circle_quad(ART_OUTER, r * 0.65)
	var disc_mat := disc.material_override as ShaderMaterial
	_tint_circle(disc_mat, skill.color_main, skill.color_accent, 2.2)
	root_node.add_child(disc)

	var vortex := _make_particles(70, 0.9, 0.14, skill.color_accent, r * 0.75, -4.5)
	root_node.add_child(vortex)

	var light := _make_light(skill.color_main, 4.5, r * 2.2)
	root_node.add_child(light)

	_effects.append({
		"type": &"black_hole",
		"root": root_node,
		"core": core,
		"disc": disc,
		"disc_mat": disc_mat,
		"vortex": vortex,
		"light": light,
		"age": 0.0,
		"duration": dur + 0.35,
		"active_duration": dur,
	})


# ------------------------------------------------------------ cập nhật theo khung hình
func _update_effects(delta: float) -> void:
	for i in range(_effects.size() - 1, -1, -1):
		var fx: Dictionary = _effects[i]
		fx["age"] = float(fx["age"]) + delta
		var age: float = fx["age"]
		var dur: float = fx["duration"]
		if age >= dur:
			var node := fx.get("root") as Node
			if is_instance_valid(node):
				node.queue_free()
			_effects.remove_at(i)
			continue
		match fx["type"]:
			&"nova":
				_tick_nova_fx(fx, age)
			&"strike":
				_tick_strike_fx(fx, age, dur)
			&"slash":
				_tick_slash_fx(fx, age, delta)
			&"prison":
				_tick_prison_fx(fx, age, dur)
			&"siphon":
				_tick_siphon_fx(fx, age, delta)
			&"black_hole":
				_tick_black_hole_fx(fx, age, delta)


func _tick_nova_fx(fx: Dictionary, age: float) -> void:
	var r: float = fx["radius"]
	var burst_t := clampf(age / 0.45, 0.0, 1.0)
	var sphere := fx["sphere"] as MeshInstance3D
	var sphere_mat := fx["sphere_mat"] as StandardMaterial3D
	sphere.visible = burst_t < 1.0
	if sphere.visible:
		var s := lerpf(0.6, r * 0.62, SpellCurves.ease_out_cubic(burst_t))
		sphere.scale = Vector3.ONE * s
		sphere_mat.albedo_color.a = (1.0 - burst_t) * 0.36
	var shock := fx["shock"] as MeshInstance3D
	var shock_mat := fx["shock_mat"] as ShaderMaterial
	var shock_t := clampf(age / 0.55, 0.0, 1.0)
	shock.visible = shock_t < 1.0
	if shock.visible:
		shock.scale = Vector3.ONE * lerpf(0.3, 1.25, SpellCurves.ease_out_cubic(shock_t))
		shock_mat.set_shader_parameter("intensity", 2.4 * (1.0 - shock_t))
	var burn_dur: float = fx["burn_duration"]
	var fade := 1.0 - clampf((age - burn_dur) / 0.5, 0.0, 1.0)
	var pulse := 0.9 + 0.25 * absf(sin(age * PI * 2.0))
	(fx["burn"] as MeshInstance3D).rotate_y(0.01)
	(fx["burn_mat"] as ShaderMaterial).set_shader_parameter("intensity", 1.35 * pulse * fade)
	(fx["embers"] as GPUParticles3D).emitting = age < burn_dur
	(fx["light"] as OmniLight3D).light_energy = 7.0 * pow(1.0 - burst_t, 2.0) + 1.4 * fade


func _tick_strike_fx(fx: Dictionary, age: float, dur: float) -> void:
	var t := clampf(age / dur, 0.0, 1.0)
	var flicker := 0.75 + 0.25 * sin(age * 60.0)
	var alpha := pow(1.0 - t, 1.4) * flicker
	(fx["core_mat"] as StandardMaterial3D).albedo_color.a = 0.95 * alpha
	(fx["glow_mat"] as StandardMaterial3D).albedo_color.a = 0.65 * alpha
	(fx["ring"] as MeshInstance3D).scale = Vector3.ONE * lerpf(0.45, 1.35, SpellCurves.ease_out_cubic(t))
	(fx["ring_mat"] as ShaderMaterial).set_shader_parameter("intensity", 2.8 * (1.0 - t))
	(fx["light"] as OmniLight3D).light_energy = 9.0 * pow(1.0 - t, 2.2)


func _tick_slash_fx(fx: Dictionary, age: float, delta: float) -> void:
	var root_node := fx["root"] as Node3D
	var travel_time: float = fx["travel_time"]
	if age <= travel_time:
		root_node.global_position += (fx["velocity"] as Vector3) * delta
	var fade := 1.0 - clampf((age - travel_time) / 0.22, 0.0, 1.0)
	(fx["blade_mat"] as StandardMaterial3D).albedo_color.a = 0.95 * fade
	(fx["aura_mat"] as StandardMaterial3D).albedo_color.a = 0.65 * fade
	(fx["sparks"] as GPUParticles3D).emitting = age < travel_time


func _tick_prison_fx(fx: Dictionary, age: float, dur: float) -> void:
	var rise := SpellCurves.ease_out_back(clampf(age / 0.18, 0.0, 1.0), 1.1)
	var fade := 1.0 - clampf((age - (dur - 0.35)) / 0.35, 0.0, 1.0)
	var pillar_mat := fx["pillar_mat"] as StandardMaterial3D
	pillar_mat.albedo_color.a = 0.78 * fade
	for p: MeshInstance3D in fx["pillars"]:
		p.scale = Vector3(1.0, maxf(rise * (0.7 + 0.3 * fade), 0.01), 1.0)
	(fx["ring_mat"] as ShaderMaterial).set_shader_parameter("intensity", 1.9 * fade)


func _tick_siphon_fx(fx: Dictionary, age: float, delta: float) -> void:
	var active_dur: float = fx["active_duration"]
	var reveal := clampf(age / 0.25, 0.0, 1.0)
	var fade := 1.0 - clampf((age - active_dur) / 0.35, 0.0, 1.0)
	var pulse := 0.9 + 0.18 * sin(age * TAU)
	var outer := fx["outer"] as MeshInstance3D
	var inner := fx["inner"] as MeshInstance3D
	outer.rotate_y(delta * 0.55)
	inner.rotate_y(-delta * 0.95)
	(fx["outer_mat"] as ShaderMaterial).set_shader_parameter("intensity", 1.6 * reveal * fade * pulse)
	(fx["inner_mat"] as ShaderMaterial).set_shader_parameter("intensity", 1.8 * reveal * fade * pulse)
	(fx["motes"] as GPUParticles3D).emitting = age < active_dur
	(fx["light"] as OmniLight3D).light_energy = 2.2 * reveal * fade


func _tick_black_hole_fx(fx: Dictionary, age: float, delta: float) -> void:
	var active_dur: float = fx["active_duration"]
	var reveal := SpellCurves.ease_out_back(clampf(age / 0.25, 0.0, 1.0), 1.0)
	var fade := 1.0 - clampf((age - active_dur) / 0.35, 0.0, 1.0)
	var pulse := 0.9 + 0.16 * sin(age * 8.0)
	(fx["core"] as MeshInstance3D).scale = Vector3.ONE * (reveal * fade * pulse)
	var disc := fx["disc"] as MeshInstance3D
	disc.rotate_y(delta * 2.8)
	disc.scale = Vector3.ONE * (reveal * fade)
	(fx["disc_mat"] as ShaderMaterial).set_shader_parameter("intensity", 2.2 * reveal * fade)
	(fx["vortex"] as GPUParticles3D).emitting = age < active_dur
	(fx["light"] as OmniLight3D).light_energy = 4.5 * reveal * fade


# ------------------------------------------------------------ dựng mesh & material
func _player_pos() -> Vector3:
	return player.global_position if is_instance_valid(player) else Vector3.ZERO


func _make_circle_quad(art: Texture2D, radius: float) -> MeshInstance3D:
	var quad := QuadMesh.new()
	quad.size = Vector2(radius * 2.0, radius * 2.0)
	quad.orientation = PlaneMesh.FACE_Y
	var mesh := MeshInstance3D.new()
	mesh.mesh = quad
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := ShaderMaterial.new()
	mat.shader = CIRCLE_SHADER
	mat.set_shader_parameter("art", art)
	mat.set_shader_parameter("sweep_strength", 0.25)
	mat.set_shader_parameter("scan_strength", 0.0)
	mesh.material_override = mat
	return mesh


func _tint_circle(mat: ShaderMaterial, main_c: Color, accent_c: Color, intensity: float) -> void:
	mat.set_shader_parameter("tint", main_c)
	mat.set_shader_parameter("accent", accent_c)
	mat.set_shader_parameter("intensity", intensity)
	mat.set_shader_parameter("reveal", 1.0)
	mat.set_shader_parameter("dissolve", 0.0)


func _additive_mat(color: Color, emission_energy: float, alpha: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.albedo_color = Color(color.r, color.g, color.b, alpha)
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = emission_energy
	return mat


func _ice_mat(main_c: Color, accent_c: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(0.24, 0.78, 1.0, 0.84)
	mat.roughness = 0.14
	mat.metallic = 0.1
	mat.emission_enabled = true
	mat.emission = main_c.lerp(accent_c, 0.3)
	mat.emission_energy_multiplier = 0.75
	return mat


func _make_segment(a: Vector3, b: Vector3, radius: float, mat: Material) -> MeshInstance3D:
	var diff := b - a
	var length := maxf(diff.length(), 0.05)
	var cyl := CylinderMesh.new()
	cyl.top_radius = radius
	cyl.bottom_radius = radius
	cyl.height = length
	cyl.radial_segments = 8
	var mesh := MeshInstance3D.new()
	mesh.mesh = cyl
	mesh.material_override = mat
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mid := (a + b) * 0.5
	var dir := diff.normalized()
	var basis := Basis.looking_at(dir, Vector3.RIGHT if absf(dir.dot(Vector3.UP)) > 0.98 else Vector3.UP) * Basis(Vector3.RIGHT, PI * 0.5)
	mesh.transform = Transform3D(basis, mid)
	return mesh


func _make_crescent_mesh(width: float, depth: float, thickness: float, height: float = 0.12) -> ArrayMesh:
	var segments := 14
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var half_w := width * 0.5
	var verts_front_top: Array[Vector3] = []
	var verts_front_bot: Array[Vector3] = []
	var verts_back: Array[Vector3] = []
	for i in segments + 1:
		var t := float(i) / float(segments)
		var u := t * 2.0 - 1.0  # -1..1
		var arch := (1.0 - u * u)
		var x := u * half_w
		var z_front := -arch * depth
		var z_back := z_front + thickness * (0.25 + 0.75 * arch)
		var h := height * arch
		verts_front_top.append(Vector3(x, h, z_front))
		verts_front_bot.append(Vector3(x, -h, z_front))
		verts_back.append(Vector3(x, 0.0, z_back))
	for i in segments:
		# Mặt trên
		st.add_vertex(verts_front_top[i])
		st.add_vertex(verts_front_top[i + 1])
		st.add_vertex(verts_back[i + 1])
		st.add_vertex(verts_front_top[i])
		st.add_vertex(verts_back[i + 1])
		st.add_vertex(verts_back[i])
		# Mặt dưới
		st.add_vertex(verts_front_bot[i])
		st.add_vertex(verts_back[i + 1])
		st.add_vertex(verts_front_bot[i + 1])
		st.add_vertex(verts_front_bot[i])
		st.add_vertex(verts_back[i])
		st.add_vertex(verts_back[i + 1])
	st.generate_normals()
	return st.commit()


func _make_particles(amount: int, lifetime: float, size: float, color: Color, radius: float, speed_up: float) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = amount
	p.lifetime = lifetime
	p.emitting = true
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.visibility_aabb = AABB(Vector3(-12, -4, -12), Vector3(24, 16, 24))
	var proc := ParticleProcessMaterial.new()
	proc.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	proc.emission_ring_axis = Vector3.UP
	proc.emission_ring_height = 0.25
	proc.emission_ring_radius = radius
	proc.emission_ring_inner_radius = radius * 0.15
	proc.direction = Vector3.UP
	proc.spread = 35.0
	proc.initial_velocity_min = speed_up * 0.45
	proc.initial_velocity_max = speed_up
	proc.gravity = Vector3.ZERO
	proc.scale_min = 0.6
	proc.scale_max = 1.4
	proc.color = color
	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.2, 1.0])
	grad.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 1), Color(1, 1, 1, 0)])
	var ramp := GradientTexture1D.new()
	ramp.gradient = grad
	proc.color_ramp = ramp
	p.process_material = proc

	var quad := QuadMesh.new()
	quad.size = Vector2(size, size)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.vertex_color_use_as_albedo = true
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	var soft := Gradient.new()
	soft.offsets = PackedFloat32Array([0.0, 1.0])
	soft.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0)])
	var tex := GradientTexture2D.new()
	tex.gradient = soft
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	tex.width = 32
	tex.height = 32
	mat.albedo_texture = tex
	quad.material = mat
	p.draw_pass_1 = quad
	return p


func _make_light(color: Color, energy: float, light_range: float) -> OmniLight3D:
	var l := OmniLight3D.new()
	l.light_color = color
	l.light_energy = energy
	l.omni_range = light_range
	l.shadow_enabled = false
	return l
