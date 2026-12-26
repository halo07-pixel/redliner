class_name VoidFx
extends Node3D
## Hình ảnh riêng của Hư Không Khôi: 3 mảnh tinh thể (3 Boss cũ) quay quanh, lõi ở ngực,
## xoáy hạt khi hút, khe nứt/cột phun và tàn ảnh. Chỉ đọc và nghe signal, không đụng gameplay.

const RIFT_SHADER := preload("res://shaders/void_rift.gdshader")
const CRACK_LIFT := 0.06
## Màu gốc của Thiết Khôi, Băng Vệ, Thiên Khôi, pha về tím.
const SHARD_COLORS: Array[Color] = [Color(1.0, 0.25, 0.35), Color(0.3, 0.6, 1.0), Color(1.0, 0.75, 0.35)]
const VOID_MIX := 0.45
const SHARD_ORBIT := 2.6
const SHARD_HEIGHT := 3.2
const SHARD_SPIN := 0.9
const CORE_LOCAL := Vector3(0.0, 2.35, -0.55)
const MOTE_COUNT := 48
const MOTE_PERIOD := 0.9
const MOTE_TURNS := 1.5
const SPIKE_HEIGHT := 4.0
const GHOST_ALPHA := 0.4
const SHARD_SIZE := Vector2(0.34, 1.5)  ## bán kính, chiều cao
const SHARD_GLOW := 0.7
const DIM_EXPOSURE := 0.6
const DIM_TIME := 0.4

var shards: Array[MeshInstance3D] = []
var core: MeshInstance3D
var motes: Array[MeshInstance3D] = []

var _boss: Boss
var _traits: VoidTraits
var _time := 0.0
var _env: Environment
var _exposure := 1.0
var _dim: Tween


func setup(boss: Boss, traits: VoidTraits, skills: VoidSkills) -> void:
	_boss = boss
	_traits = traits
	skills.zone_opened.connect(_on_zone_opened)
	boss.attack_struck.connect(_on_attack_struck)
	boss.defeated.connect(func() -> void: visible = false)


func _ready() -> void:
	top_level = true
	for color in SHARD_COLORS:
		shards.append(_crystal(color.lerp(_boss.glow_color, VOID_MIX)))
	var ball := SphereMesh.new()
	ball.radius = 0.2
	ball.height = 0.4
	core = _mesh(ball, _boss.glow_color.lightened(0.6), 1.0)
	var mote := BoxMesh.new()
	mote.size = Vector3(0.09, 0.09, 1.3)  # vệt dài theo hướng bay
	for i in MOTE_COUNT:
		motes.append(_mesh(mote, _boss.glow_color.lightened(0.25), 0.9))


func _process(delta: float) -> void:
	if not is_instance_valid(_boss):
		return
	_time += delta
	var at := _boss.global_position
	for i in shards.size():
		var angle := _time * SHARD_SPIN + TAU * i / shards.size()
		var bob := sin(_time * 2.0 + i * 2.1) * 0.3
		shards[i].global_position = at + Vector3(cos(angle) * SHARD_ORBIT, SHARD_HEIGHT + bob, sin(angle) * SHARD_ORBIT)
		shards[i].rotation = Vector3(0.0, -angle, 0.25)
	core.global_position = _boss.body.to_global(CORE_LOCAL * (_boss.model.scale.x / 1.6))
	core.scale = Vector3.ONE * (1.0 + 0.18 * sin(_time * 4.0))
	for i in motes.size():
		motes[i].visible = _traits.pulling
		if not _traits.pulling:
			continue
		var t := fmod(_time / MOTE_PERIOD + float(i) / motes.size(), 1.0)
		var arm := float(i % 6) / 6.0
		motes[i].look_at_from_position(at + _swirl(arm, t), at + _swirl(arm, t + 0.04))


static func _swirl(arm: float, t: float) -> Vector3:
	var r := lerpf(VoidTraits.PULL_RADIUS * 0.7, 0.6, t * t)
	var a := TAU * (arm + t * MOTE_TURNS)
	return Vector3(cos(a) * r, 0.3 + 1.8 * t, sin(a) * r)


## Tinh thể hai đầu nhọn, có đổ bóng để thấy mặt cắt, kèm lõi tự sáng.
func _crystal(color: Color) -> MeshInstance3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.metallic = 0.4
	mat.roughness = 0.2
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = SHARD_GLOW
	var root_node := MeshInstance3D.new()
	for side: float in [1.0, -1.0]:
		var cone := CylinderMesh.new()
		cone.top_radius = 0.0 if side > 0.0 else SHARD_SIZE.x
		cone.bottom_radius = SHARD_SIZE.x if side > 0.0 else 0.0
		cone.height = SHARD_SIZE.y * 0.5
		cone.radial_segments = 5
		cone.rings = 1
		var half := MeshInstance3D.new()
		half.mesh = cone
		half.material_override = mat
		half.position.y = side * SHARD_SIZE.y * 0.25
		root_node.add_child(half)
	add_child(root_node)
	return root_node


## Sụp Đổ nổ: sân tối đi rồi sáng lại (chuyển chậm, không phải chớp).
func _on_attack_struck(attack: BossAttack) -> void:
	if attack.id != VoidSkills.COLLAPSE.id:
		return
	var world := get_viewport().find_world_3d().environment
	if world == null:
		return
	if _dim:
		_dim.kill()
		_env.tonemap_exposure = _exposure
	_env = world
	_exposure = _env.tonemap_exposure
	_dim = create_tween()
	_dim.tween_property(_env, "tonemap_exposure", _exposure * DIM_EXPOSURE, DIM_TIME)
	_dim.tween_interval(DIM_TIME)
	_dim.tween_property(_env, "tonemap_exposure", _exposure, DIM_TIME * 2.0)


func _exit_tree() -> void:
	if _env:
		_env.tonemap_exposure = _exposure

func _mesh(mesh: Mesh, color: Color, alpha: float) -> MeshInstance3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(color, alpha)
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.material_override = mat
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(instance)
	return instance


## Hình là con của vùng nên tự mất cùng vùng.
func _on_zone_opened(zone: VoidZone) -> void:
	if zone.kind == VoidZone.Kind.RIFT:
		_add_crack(zone)
	else:
		_add_ghost(zone)


func _add_crack(zone: VoidZone) -> void:
	var quad := PlaneMesh.new()
	quad.size = Vector2.ONE * zone.radius * 2.0
	var mat := ShaderMaterial.new()
	mat.shader = RIFT_SHADER
	mat.render_priority = Telegraph.RENDER_PRIORITY + 1
	mat.set_shader_parameter(&"power", 0.0)
	mat.set_shader_parameter(&"alpha", 1.0)
	var crack := MeshInstance3D.new()
	crack.name = "Crack"
	crack.mesh = quad
	crack.material_override = mat
	crack.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	crack.position.y = Telegraph.FLOOR_LIFT + CRACK_LIFT
	zone.add_child(crack)
	crack.create_tween().tween_property(mat, "shader_parameter/power", 1.0, zone.delay).from(0.0)
	zone.erupted.connect(func() -> void:
		crack.create_tween().tween_property(mat, "shader_parameter/alpha", 0.0, VoidZone.LINGER).from(1.0)
		_add_spikes(zone))


func _add_spikes(zone: VoidZone) -> void:
	var prism := CylinderMesh.new()
	prism.top_radius = 0.0
	prism.bottom_radius = 0.42
	prism.height = SPIKE_HEIGHT
	prism.radial_segments = 5
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(_boss.glow_color.lightened(0.2), 0.85)
	var spikes := Node3D.new()
	spikes.name = "Spikes"
	for i in 7:
		var angle := TAU * i / 6.0
		var spike := MeshInstance3D.new()
		spike.mesh = prism
		spike.material_override = mat
		spike.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var ring := 0.0 if i == 6 else zone.radius * 0.6
		var height := 1.0 if i == 6 else 0.55 + 0.1 * (i % 3)
		spike.position = Vector3(cos(angle) * ring, SPIKE_HEIGHT * 0.5 * height, sin(angle) * ring)
		spike.scale.y = height
		spikes.add_child(spike)
	zone.add_child(spikes)
	spikes.scale.y = 0.05
	var tween := spikes.create_tween()
	tween.tween_property(spikes, "scale:y", 1.0, 0.1).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_interval(0.2)
	tween.tween_property(mat, "albedo_color:a", 0.0, VoidZone.LINGER - 0.3)


## Bóng đứng yên đúng dáng lúc đánh; loé lên khi đòn lặp nổ rồi tan.
func _add_ghost(zone: VoidZone) -> void:
	var skeletons := _boss.find_children("*", "Skeleton3D", true, false)
	if skeletons.is_empty():
		return
	var skeleton := skeletons[0] as Skeleton3D
	var ghost := BossFX.snapshot_ghost(skeleton, _boss.glow_color, GHOST_ALPHA)
	ghost.name = "Ghost"
	zone.add_child(ghost)
	ghost.global_transform = skeleton.global_transform
	var mat := ghost.get_meta(&"material") as StandardMaterial3D
	zone.erupted.connect(func() -> void:
		var tween := ghost.create_tween()
		tween.tween_property(mat, "albedo_color:a", 0.0, VoidZone.LINGER).from(1.0))
