class_name ElementalSpellFx
extends Node3D
## Phần hình ảnh cho 5 phép nguyên tố (NOVA, STRIKE, SLASH, PRISON, SIPHON).
## Chỉ nghe signal từ ElementalArsenal và SpellCaster, không can thiệp logic gameplay.

const ART_MID := preload("res://assets/spell/ring_mid.png")
const ART_OUTER := preload("res://assets/spell/ring_outer.png")
const ART_GROUND := preload("res://assets/spell/ring_ground.png")
const ART_SAT := preload("res://assets/spell/ring_sat_0.png")

const PREVIEW_HEIGHT := 0.08
# SIPHON: vành rune ngoài + trường hút (shader siphon_field), xung mỗi nhịp hút (zone_ticked).
const SIPHON_FIELD_RATIO := 0.9
const SIPHON_FIELD_INTENSITY := 1.8
const SIPHON_RUNE_INTENSITY := 1.0
const SIPHON_RUNE_SPIN := 0.55
const SIPHON_REVEAL_TIME := 0.25
const SIPHON_FADE_TIME := 0.35
const SIPHON_PULSE_DECAY := 2.5
const SIPHON_SEED_RANGE := 7.0
const PRISON_RISE_TIME := 0.18
const PRISON_FADE_TIME := 0.35
## FX sống bằng thời gian làm chậm Boss (skill.duration_for); không ngắn hơn mức này.
const PRISON_MIN_DURATION := 1.15
const PRISON_PILLAR_HEIGHT := 2.8
const PRISON_PILLAR_TOP_RADIUS := 0.04
const PRISON_PILLAR_BOTTOM_RADIUS := 0.34
const PRISON_RING_INTENSITY := 1.9
const PRISON_SEED_RANGE := 7.0
const STRIKE_SPARK_TRAIL := 0.16  # giây, đuôi tia lửa STRIKE
const SLASH_SPARK_TRAIL := 0.12  # giây, đuôi tia lửa SLASH
const STRIKE_HEIGHT := 22.0
const STRIKE_SUB_HEIGHT := 18.0
const STRIKE_AIM_DISTANCE := 12.0

# STRIKE: tia thon dần về phía trên, nhánh phụ, độ sáng lõi/quầng (shader strike_bolt).
const STRIKE_SEGMENTS := 7
const STRIKE_DURATION := 0.45
const STRIKE_DECAY_POWER := 1.4
const STRIKE_CORE_RADIUS_TOP := 0.07
const STRIKE_CORE_RADIUS_BOTTOM := 0.12
const STRIKE_GLOW_RADIUS_TOP := 0.18
const STRIKE_GLOW_RADIUS_BOTTOM := 0.28
const STRIKE_CORE_INTENSITY := 3.0
const STRIKE_GLOW_INTENSITY := 1.3
const STRIKE_GLOW_HEAT := 0.55
const STRIKE_BRANCHES := 3
const STRIKE_BRANCH_SEGMENTS := 2
const STRIKE_BRANCH_LENGTH_RATIO := 0.1
const STRIKE_BRANCH_RADIUS := 0.11
const STRIKE_RING_INTENSITY := 2.8
const STRIKE_LIGHT_ENERGY := 9.0
const STRIKE_SEED_RANGE := 7.0

# SLASH: độ sáng lưỡi chính / quầng ngoài (shader slash_blade), thời gian tàn sau khi hết tầm bay.
const SLASH_BLADE_INTENSITY := 2.6
const SLASH_AURA_INTENSITY := 1.5
const SLASH_AURA_HEAT := 0.55
const SLASH_FADE_TIME := 0.22
const SLASH_SEED_RANGE := 7.0

# BLACK_HOLE: lõi đen + vành sáng + đĩa bồi tụ (shader black_hole), xung mỗi nhịp sát thương (zone_ticked).
const BH_CORE_RADIUS := 0.95
# Lõi, vành và đĩa lơ lửng trên mặt đất; đĩa nghiêng để nhìn từ camera đuổi vẫn thấy xoáy, vòng cổ ngữ ở sàn.
const BH_HOVER_HEIGHT := 1.1
const BH_DISC_TILT := 0.3
const BH_RUNE_HEIGHT := 0.05
const BH_RIM_SCALE := 1.22
const BH_DISC_RADIUS_RATIO := 0.65
const BH_DISC_INTENSITY := 2.0
const BH_RIM_INTENSITY := 1.6
const BH_RUNE_INTENSITY := 0.6
const BH_RUNE_SPIN := 0.35
const BH_REVEAL_TIME := 0.25
const BH_FADE_TIME := 0.35
const BH_PULSE_DECAY := 3.5
const BH_SEED_RANGE := 7.0

# NOVA: nhịp bùng nổ -> cháy đều -> tàn (giây) và độ sáng từng lớp shader nova_blast.
const NOVA_BURST_TIME := 0.45
const NOVA_SHOCK_TIME := 0.7
const NOVA_FLAME_RISE := 0.25
const NOVA_FADE_TIME := 0.5
const NOVA_DOME_INTENSITY := 2.0
const NOVA_SHOCK_INTENSITY := 2.2
const NOVA_FLAME_INTENSITY := 0.9  ## Thấp để vùng báo đòn của Boss còn đọc được trên nền lửa (đo ở Forward+)
const NOVA_SEED_RANGE := 7.0
const NOVA_RUNE_INTENSITY := 0.5
const NOVA_BURN_LIGHT := 0.8
const NOVA_RUNE_SPIN := 0.01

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
		arsenal.zone_ticked.connect(_on_zone_ticked)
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
	_preview_mesh = ElementalFxMaterials.make_circle_quad(ART_OUTER, 2.0)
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


## Nhịp sát thương/hút của vùng: xung `pulse` ở hiệu ứng cùng loại gần `origin` nhất.
func _on_zone_ticked(kind: int, origin: Vector3, _radius: float, _skill: SpellSkill) -> void:
	var fx_type: StringName
	match kind:
		SpellSkill.EffectKind.BLACK_HOLE:
			fx_type = &"black_hole"
		SpellSkill.EffectKind.SIPHON:
			fx_type = &"siphon"
		_:
			return
	var best: Dictionary = {}
	var best_d := INF
	for fx: Dictionary in _effects:
		if fx.get("type") != fx_type:
			continue
		var d := ((fx["root"] as Node3D).global_position - origin).length_squared()
		if d < best_d:
			best_d = d
			best = fx
	if not best.is_empty():
		best["pulse"] = 1.0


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
	var seed_value := fposmod(origin.x * 0.37 + origin.z * 0.61, NOVA_SEED_RANGE)
	var root_node := Node3D.new()
	add_child(root_node)
	root_node.global_position = origin

	var dome := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 1.0
	sm.height = 2.0
	dome.mesh = sm
	dome.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var dome_mat := ElementalFxMaterials.make_nova_material(ElementalFxMaterials.NOVA_KIND_DOME, skill.color_main, skill.color_accent, seed_value)
	dome.material_override = dome_mat
	dome.position = Vector3(0.0, 0.8, 0.0)
	root_node.add_child(dome)

	var shock_mat := ElementalFxMaterials.make_nova_material(ElementalFxMaterials.NOVA_KIND_SHOCK, skill.color_main, skill.color_accent, seed_value)
	var shock := ElementalFxMaterials.make_flat_quad(r, shock_mat)
	shock.position = Vector3(0.0, 0.1, 0.0)
	root_node.add_child(shock)

	# Nền cổ ngữ mờ dưới lửa để mặt đất cháy vẫn có hình, không thành mảng màu phẳng.
	var rune := ElementalFxMaterials.make_circle_quad(ART_GROUND, r)
	var rune_mat := rune.material_override as ShaderMaterial
	ElementalFxMaterials.tint_circle(rune_mat, skill.color_main, skill.color_accent, NOVA_RUNE_INTENSITY)
	rune.position = Vector3(0.0, 0.05, 0.0)
	root_node.add_child(rune)

	var burn_mat := ElementalFxMaterials.make_nova_material(ElementalFxMaterials.NOVA_KIND_FLAME, skill.color_main, skill.color_accent, seed_value)
	var burn := ElementalFxMaterials.make_flat_quad(r, burn_mat)
	burn.position = Vector3(0.0, 0.06, 0.0)
	root_node.add_child(burn)

	var embers := ElementalFxMaterials.make_particles(72, 0.85, 0.14, skill.color_main.lerp(skill.color_accent, 0.4), r * 0.82, 3.8)
	embers.position = Vector3(0.0, 0.15, 0.0)
	root_node.add_child(embers)

	var light := ElementalFxMaterials.make_light(skill.color_main, 7.0, r * 1.8)
	light.position = Vector3(0.0, 1.4, 0.0)
	root_node.add_child(light)

	_effects.append({
		"type": &"nova",
		"root": root_node,
		"dome": dome,
		"dome_mat": dome_mat,
		"shock": shock,
		"shock_mat": shock_mat,
		"rune": rune,
		"rune_mat": rune_mat,
		"burn": burn,
		"burn_mat": burn_mat,
		"embers": embers,
		"light": light,
		"radius": r,
		"age": 0.0,
		"duration": dur + NOVA_FADE_TIME,
		"burn_duration": dur,
	})


func _spawn_strike_fx(target_pos: Vector3, radius: float, height: float, skill: SpellSkill, power: float) -> void:
	var root_node := Node3D.new()
	add_child(root_node)
	root_node.global_position = target_pos

	var bolt_group := Node3D.new()
	root_node.add_child(bolt_group)
	var seed_value := fposmod(target_pos.x * 0.53 + target_pos.z * 0.37, STRIKE_SEED_RANGE)
	var core_mat := ElementalFxMaterials.make_strike_material(skill.color_main, skill.color_accent, seed_value, 1.0, STRIKE_CORE_INTENSITY * power)
	var glow_mat := ElementalFxMaterials.make_strike_material(skill.color_main, skill.color_accent, seed_value + 1.3, STRIKE_GLOW_HEAT, STRIKE_GLOW_INTENSITY * power)
	var seg_h := height / float(STRIKE_SEGMENTS)
	var prev := Vector3(0.0, height, 0.0)
	var points: Array[Vector3] = [prev]
	var rng := RandomNumberGenerator.new()
	rng.seed = int(absf(target_pos.x * 131.0 + target_pos.z * 97.0 + height * 17.0)) + 11
	for s in STRIKE_SEGMENTS:
		var t0 := float(s) / float(STRIKE_SEGMENTS)
		var t := float(s + 1) / float(STRIKE_SEGMENTS)
		var jitter := (1.0 - t) * 0.95 * power
		var next := Vector3(
			rng.randf_range(-jitter, jitter) if s < STRIKE_SEGMENTS - 1 else 0.0,
			height - seg_h * float(s + 1),
			rng.randf_range(-jitter, jitter) if s < STRIKE_SEGMENTS - 1 else 0.0
		)
		# Thon dần về phía trời, dày nhất ở điểm đánh xuống.
		bolt_group.add_child(ElementalFxMaterials.make_segment(prev, next,
				lerpf(STRIKE_CORE_RADIUS_TOP, STRIKE_CORE_RADIUS_BOTTOM, t0) * power, core_mat,
				lerpf(STRIKE_CORE_RADIUS_TOP, STRIKE_CORE_RADIUS_BOTTOM, t) * power))
		bolt_group.add_child(ElementalFxMaterials.make_segment(prev, next,
				lerpf(STRIKE_GLOW_RADIUS_TOP, STRIKE_GLOW_RADIUS_BOTTOM, t0) * power, glow_mat,
				lerpf(STRIKE_GLOW_RADIUS_TOP, STRIKE_GLOW_RADIUS_BOTTOM, t) * power))
		prev = next
		points.append(next)

	# Nhánh phụ mảnh tách ra từ giữa thân tia, dùng vật liệu lõi để vẫn sáng rõ khi tia chính đã dày.
	for b in STRIKE_BRANCHES:
		var from := points[rng.randi_range(1, STRIKE_SEGMENTS - 3)]
		var branch_dir := Vector3(rng.randf_range(-1.0, 1.0), -rng.randf_range(0.4, 0.9), rng.randf_range(-1.0, 1.0)).normalized()
		var branch_prev := from
		for k in STRIKE_BRANCH_SEGMENTS:
			var step := branch_dir * (height * STRIKE_BRANCH_LENGTH_RATIO)
			var branch_next := branch_prev + step + Vector3(rng.randf_range(-0.4, 0.4), 0.0, rng.randf_range(-0.4, 0.4)) * power
			bolt_group.add_child(ElementalFxMaterials.make_segment(branch_prev, branch_next, STRIKE_BRANCH_RADIUS * power, core_mat, STRIKE_BRANCH_RADIUS * 0.4 * power))
			branch_prev = branch_next

	var ring := ElementalFxMaterials.make_circle_quad(ART_SAT, radius * 1.25)
	var ring_mat := ring.material_override as ShaderMaterial
	ElementalFxMaterials.tint_circle(ring_mat, skill.color_accent, skill.color_main, STRIKE_RING_INTENSITY * power)
	ring.position = Vector3(0.0, 0.08, 0.0)
	root_node.add_child(ring)

	var sparks := ElementalFxMaterials.make_trail_particles(42, 0.42, 0.12, skill.color_accent, radius * 0.65, 6.5, STRIKE_SPARK_TRAIL)
	sparks.one_shot = true
	sparks.explosiveness = 1.0
	sparks.position = Vector3(0.0, 0.3, 0.0)
	root_node.add_child(sparks)

	var light := ElementalFxMaterials.make_light(skill.color_accent, STRIKE_LIGHT_ENERGY * power, radius * 4.5)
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
		"power": power,
		"age": 0.0,
		"duration": STRIKE_DURATION,
	})


func _spawn_slash_fx(origin: Vector3, velocity: Vector3, width: float, roll_rad: float, max_range: float, skill: SpellSkill) -> void:
	var root_node := Node3D.new()
	add_child(root_node)
	root_node.global_position = origin
	var dir := velocity.normalized() if velocity.length_squared() > 0.0001 else Vector3.FORWARD
	var look := Basis.looking_at(dir, Vector3.UP if absf(dir.dot(Vector3.UP)) < 0.99 else Vector3.RIGHT)
	root_node.global_basis = look * Basis(Vector3.FORWARD, roll_rad)

	var seed_value := fposmod(origin.x * 0.43 + origin.z * 0.29, SLASH_SEED_RANGE)
	var blade := MeshInstance3D.new()
	blade.mesh = ElementalFxMaterials.make_crescent_mesh(width, 1.2, 0.42, 0.14)
	blade.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var blade_mat := ElementalFxMaterials.make_slash_material(skill.color_main, skill.color_accent, seed_value, 1.0)
	blade_mat.set_shader_parameter("intensity", SLASH_BLADE_INTENSITY)
	blade.material_override = blade_mat
	root_node.add_child(blade)

	var aura := MeshInstance3D.new()
	aura.mesh = ElementalFxMaterials.make_crescent_mesh(width * 1.12, 1.55, 0.56, 0.24)
	aura.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var aura_mat := ElementalFxMaterials.make_slash_material(skill.color_main, skill.color_accent, seed_value + 1.7, SLASH_AURA_HEAT)
	aura_mat.set_shader_parameter("intensity", SLASH_AURA_INTENSITY)
	aura.material_override = aura_mat
	root_node.add_child(aura)

	var sparks := ElementalFxMaterials.make_trail_particles(24, 0.32, 0.1, skill.color_main, width * 0.4, 2.5, SLASH_SPARK_TRAIL)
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
		"duration": travel_time + SLASH_FADE_TIME,
	})


func _spawn_prison_fx(target_pos: Vector3, level: int, radius: float, skill: SpellSkill) -> void:
	var r := maxf(radius, 2.5)
	var root_node := Node3D.new()
	add_child(root_node)
	root_node.global_position = target_pos

	var pillar_count: int = [4, 6, 8][clampi(level - 1, 0, 2)]
	var pillars: Array[MeshInstance3D] = []
	var pillar_mat := ElementalFxMaterials.make_ice_material(
		skill.color_main, skill.color_accent, fmod(absf(target_pos.x * 3.1 + target_pos.z * 5.7), PRISON_SEED_RANGE), PRISON_PILLAR_HEIGHT)
	var mesh := CylinderMesh.new()
	mesh.top_radius = PRISON_PILLAR_TOP_RADIUS
	mesh.bottom_radius = PRISON_PILLAR_BOTTOM_RADIUS
	mesh.height = PRISON_PILLAR_HEIGHT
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

	var ring := ElementalFxMaterials.make_circle_quad(ART_MID, r)
	var ring_mat := ring.material_override as ShaderMaterial
	ElementalFxMaterials.tint_circle(ring_mat, skill.color_main, skill.color_accent, PRISON_RING_INTENSITY)
	ring.position = Vector3(0.0, 0.07, 0.0)
	root_node.add_child(ring)

	var mist := ElementalFxMaterials.make_particles(48, 0.75, 0.14, skill.color_accent, r * 0.72, 2.4)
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
		"duration": maxf(skill.duration_for(level), PRISON_MIN_DURATION),
	})


func _spawn_siphon_fx(origin: Vector3, radius: float, duration: float, skill: SpellSkill) -> void:
	var r := radius if radius > 0.0 else 4.5
	var dur := duration if duration > 0.0 else 4.0
	var root_node := Node3D.new()
	add_child(root_node)
	root_node.global_position = origin

	var seed_value := fposmod(origin.x * 0.43 + origin.z * 0.59, SIPHON_SEED_RANGE)
	var outer := ElementalFxMaterials.make_circle_quad(ART_OUTER, r)
	var outer_mat := outer.material_override as ShaderMaterial
	ElementalFxMaterials.tint_circle(outer_mat, skill.color_main, skill.color_accent, SIPHON_RUNE_INTENSITY)
	outer.position = Vector3(0.0, 0.06, 0.0)
	root_node.add_child(outer)

	var field_mat := ElementalFxMaterials.make_siphon_material(skill.color_main, skill.color_accent, seed_value, SIPHON_FIELD_INTENSITY)
	var field := ElementalFxMaterials.make_flat_quad(r * SIPHON_FIELD_RATIO, field_mat)
	field.position = Vector3(0.0, 0.08, 0.0)
	root_node.add_child(field)

	var motes := ElementalFxMaterials.make_particles(56, 1.1, 0.11, skill.color_accent, r * 0.85, 2.6)
	motes.position = Vector3(0.0, 0.2, 0.0)
	root_node.add_child(motes)

	var light := ElementalFxMaterials.make_light(skill.color_main, 2.2, r * 1.6)
	light.position = Vector3(0.0, 1.0, 0.0)
	root_node.add_child(light)

	_effects.append({
		"type": &"siphon",
		"root": root_node,
		"outer": outer,
		"outer_mat": outer_mat,
		"field": field,
		"field_mat": field_mat,
		"pulse": 0.0,
		"motes": motes,
		"light": light,
		"age": 0.0,
		"duration": dur + SIPHON_FADE_TIME,
		"active_duration": dur,
	})


func _spawn_black_hole_fx(target_pos: Vector3, radius: float, duration: float, skill: SpellSkill) -> void:
	var r := radius if radius > 0.0 else 7.0
	var dur := duration if duration > 0.0 else 4.5
	var seed_value := fposmod(target_pos.x * 0.31 + target_pos.z * 0.47, BH_SEED_RANGE)
	var disc_radius := r * BH_DISC_RADIUS_RATIO
	var root_node := Node3D.new()
	add_child(root_node)
	root_node.global_position = target_pos

	var core := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = BH_CORE_RADIUS
	sm.height = BH_CORE_RADIUS * 2.0
	core.mesh = sm
	var core_mat := StandardMaterial3D.new()
	core_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	core_mat.albedo_color = Color(0.03, 0.01, 0.06)
	core.material_override = core_mat
	core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	core.position = Vector3(0.0, BH_HOVER_HEIGHT, 0.0)
	root_node.add_child(core)

	var rim_mat := ElementalFxMaterials.make_black_hole_material(ElementalFxMaterials.BLACK_HOLE_KIND_RIM, skill.color_main, skill.color_accent, seed_value, 0.0)
	var rim := MeshInstance3D.new()
	var rim_mesh := SphereMesh.new()
	rim_mesh.radius = BH_CORE_RADIUS
	rim_mesh.height = BH_CORE_RADIUS * 2.0
	rim.mesh = rim_mesh
	rim.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	rim.material_override = rim_mat
	rim.position = Vector3(0.0, BH_HOVER_HEIGHT, 0.0)
	root_node.add_child(rim)

	# Đĩa bồi tụ qua tâm lõi; mép trong dán sát mặt lõi.
	var disc_mat := ElementalFxMaterials.make_black_hole_material(ElementalFxMaterials.BLACK_HOLE_KIND_DISC, skill.color_main, skill.color_accent, seed_value, BH_CORE_RADIUS / disc_radius)
	var disc := ElementalFxMaterials.make_flat_quad(disc_radius, disc_mat)
	disc.position = Vector3(0.0, BH_HOVER_HEIGHT, 0.0)
	disc.rotation.x = BH_DISC_TILT
	root_node.add_child(disc)

	# Vòng cổ ngữ mờ dưới đĩa để mặt đất quanh hố vẫn có hình.
	var rune := ElementalFxMaterials.make_circle_quad(ART_OUTER, r * BH_DISC_RADIUS_RATIO * 1.15)
	var rune_mat := rune.material_override as ShaderMaterial
	ElementalFxMaterials.tint_circle(rune_mat, skill.color_main, skill.color_accent, BH_RUNE_INTENSITY)
	rune.position = Vector3(0.0, BH_RUNE_HEIGHT, 0.0)
	root_node.add_child(rune)

	var vortex := ElementalFxMaterials.make_particles(70, 0.9, 0.14, skill.color_accent, r * 0.75, -4.5)
	root_node.add_child(vortex)

	var light := ElementalFxMaterials.make_light(skill.color_main, 4.5, r * 2.2)
	light.position = Vector3(0.0, BH_HOVER_HEIGHT, 0.0)
	root_node.add_child(light)

	_effects.append({
		"type": &"black_hole",
		"root": root_node,
		"core": core,
		"rim": rim,
		"rim_mat": rim_mat,
		"disc": disc,
		"disc_mat": disc_mat,
		"rune": rune,
		"rune_mat": rune_mat,
		"vortex": vortex,
		"light": light,
		"pulse": 0.0,
		"age": 0.0,
		"duration": dur + BH_FADE_TIME,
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
	# Bùng nổ: cầu lửa phình ra rồi tắt nhanh.
	var burst_t := clampf(age / NOVA_BURST_TIME, 0.0, 1.0)
	var dome := fx["dome"] as MeshInstance3D
	dome.visible = burst_t < 1.0
	if dome.visible:
		dome.scale = Vector3.ONE * lerpf(0.6, r * 0.62, SpellCurves.ease_out_cubic(burst_t))
		var dome_mat := fx["dome_mat"] as ShaderMaterial
		dome_mat.set_shader_parameter("intensity", NOVA_DOME_INTENSITY)
		dome_mat.set_shader_parameter("fade", pow(1.0 - burst_t, 1.6))
	# Xung kích: vành giãn ra tới mép vùng, mờ dần về cuối.
	var shock := fx["shock"] as MeshInstance3D
	var shock_t := clampf(age / NOVA_SHOCK_TIME, 0.0, 1.0)
	shock.visible = shock_t < 1.0
	if shock.visible:
		var shock_mat := fx["shock_mat"] as ShaderMaterial
		shock_mat.set_shader_parameter("progress", SpellCurves.ease_out_cubic(shock_t))
		shock_mat.set_shader_parameter("intensity", NOVA_SHOCK_INTENSITY)
		shock_mat.set_shader_parameter("fade", 1.0 - shock_t * shock_t)
	# Cháy đều rồi tàn: lửa mọc dần ở đầu, tắt dần sau burn_duration.
	var burn_dur: float = fx["burn_duration"]
	var fade_in := clampf(age / NOVA_FLAME_RISE, 0.0, 1.0)
	var fade_out := 1.0 - clampf((age - burn_dur) / NOVA_FADE_TIME, 0.0, 1.0)
	var pulse := 0.9 + 0.25 * absf(sin(age * PI * 2.0))
	var burn_mat := fx["burn_mat"] as ShaderMaterial
	burn_mat.set_shader_parameter("intensity", NOVA_FLAME_INTENSITY * pulse)
	burn_mat.set_shader_parameter("fade", fade_in * fade_out)
	(fx["rune"] as MeshInstance3D).rotate_y(NOVA_RUNE_SPIN)
	(fx["rune_mat"] as ShaderMaterial).set_shader_parameter("intensity", NOVA_RUNE_INTENSITY * pulse * fade_in * fade_out)
	(fx["embers"] as GPUParticles3D).emitting = age < burn_dur
	(fx["light"] as OmniLight3D).light_energy = 7.0 * pow(1.0 - burst_t, 2.0) + NOVA_BURN_LIGHT * fade_out


func _tick_strike_fx(fx: Dictionary, age: float, dur: float) -> void:
	var t := clampf(age / dur, 0.0, 1.0)
	var power: float = fx["power"]
	# Nhấp nháy do shader (nhiễu chạy dọc tia); ở đây chỉ tắt dần theo tuổi đời.
	var fade := pow(1.0 - t, STRIKE_DECAY_POWER)
	(fx["core_mat"] as ShaderMaterial).set_shader_parameter("fade", fade)
	(fx["glow_mat"] as ShaderMaterial).set_shader_parameter("fade", fade)
	(fx["ring"] as MeshInstance3D).scale = Vector3.ONE * lerpf(0.45, 1.35, SpellCurves.ease_out_cubic(t))
	(fx["ring_mat"] as ShaderMaterial).set_shader_parameter("intensity", STRIKE_RING_INTENSITY * power * (1.0 - t))
	(fx["light"] as OmniLight3D).light_energy = STRIKE_LIGHT_ENERGY * power * pow(1.0 - t, 2.2)


func _tick_slash_fx(fx: Dictionary, age: float, delta: float) -> void:
	var root_node := fx["root"] as Node3D
	var travel_time: float = fx["travel_time"]
	if age <= travel_time:
		root_node.global_position += (fx["velocity"] as Vector3) * delta
	var fade := 1.0 - clampf((age - travel_time) / SLASH_FADE_TIME, 0.0, 1.0)
	var progress := clampf(age / float(fx["duration"]), 0.0, 1.0)
	for key in ["blade_mat", "aura_mat"]:
		var mat := fx[key] as ShaderMaterial
		mat.set_shader_parameter("progress", progress)
		mat.set_shader_parameter("fade", fade)
	(fx["sparks"] as GPUParticles3D).emitting = age < travel_time


func _tick_prison_fx(fx: Dictionary, age: float, dur: float) -> void:
	var rise := SpellCurves.ease_out_back(clampf(age / PRISON_RISE_TIME, 0.0, 1.0), 1.1)
	var fade := 1.0 - clampf((age - (dur - PRISON_FADE_TIME)) / PRISON_FADE_TIME, 0.0, 1.0)
	(fx["pillar_mat"] as ShaderMaterial).set_shader_parameter("fade", fade)
	for p: MeshInstance3D in fx["pillars"]:
		p.scale = Vector3(1.0, maxf(rise * (0.7 + 0.3 * fade), 0.01), 1.0)
	(fx["ring_mat"] as ShaderMaterial).set_shader_parameter("intensity", PRISON_RING_INTENSITY * fade)


func _tick_siphon_fx(fx: Dictionary, age: float, delta: float) -> void:
	var active_dur: float = fx["active_duration"]
	var reveal := clampf(age / SIPHON_REVEAL_TIME, 0.0, 1.0)
	var fade := 1.0 - clampf((age - active_dur) / SIPHON_FADE_TIME, 0.0, 1.0)
	var pulse := maxf(float(fx["pulse"]) - delta * SIPHON_PULSE_DECAY, 0.0)
	fx["pulse"] = pulse
	(fx["outer"] as MeshInstance3D).rotate_y(delta * SIPHON_RUNE_SPIN)
	(fx["outer_mat"] as ShaderMaterial).set_shader_parameter("intensity", SIPHON_RUNE_INTENSITY * reveal * fade)
	var field_mat := fx["field_mat"] as ShaderMaterial
	field_mat.set_shader_parameter("intensity", SIPHON_FIELD_INTENSITY * reveal * fade)
	field_mat.set_shader_parameter("pulse", pulse)
	(fx["motes"] as GPUParticles3D).emitting = age < active_dur
	(fx["light"] as OmniLight3D).light_energy = 2.2 * reveal * fade


func _tick_black_hole_fx(fx: Dictionary, age: float, delta: float) -> void:
	var active_dur: float = fx["active_duration"]
	var reveal := SpellCurves.ease_out_back(clampf(age / BH_REVEAL_TIME, 0.0, 1.0), 1.0)
	var fade := 1.0 - clampf((age - active_dur) / BH_FADE_TIME, 0.0, 1.0)
	var pulse_wave := 0.9 + 0.16 * sin(age * 8.0)
	var pulse := maxf(float(fx["pulse"]) - delta * BH_PULSE_DECAY, 0.0)
	fx["pulse"] = pulse
	var core_scale := reveal * fade * pulse_wave
	(fx["core"] as MeshInstance3D).scale = Vector3.ONE * core_scale
	var rim := fx["rim"] as MeshInstance3D
	rim.scale = Vector3.ONE * (core_scale * BH_RIM_SCALE)
	var rim_mat := fx["rim_mat"] as ShaderMaterial
	rim_mat.set_shader_parameter("intensity", BH_RIM_INTENSITY * reveal * fade)
	rim_mat.set_shader_parameter("pulse", pulse)
	var disc := fx["disc"] as MeshInstance3D
	disc.scale = Vector3.ONE * (reveal * fade)
	var disc_mat := fx["disc_mat"] as ShaderMaterial
	disc_mat.set_shader_parameter("intensity", BH_DISC_INTENSITY * reveal * fade)
	disc_mat.set_shader_parameter("pulse", pulse)
	var rune := fx["rune"] as MeshInstance3D
	rune.rotate_y(delta * BH_RUNE_SPIN)
	rune.scale = Vector3.ONE * (reveal * fade)
	(fx["rune_mat"] as ShaderMaterial).set_shader_parameter("intensity", BH_RUNE_INTENSITY * reveal * fade)
	(fx["vortex"] as GPUParticles3D).emitting = age < active_dur
	(fx["light"] as OmniLight3D).light_energy = (4.5 + 2.5 * pulse) * reveal * fade


# ------------------------------------------------------------ dựng mesh & material
func _player_pos() -> Vector3:
	return player.global_position if is_instance_valid(player) else Vector3.ZERO
