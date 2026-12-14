class_name MeleeFX
extends Node
## Hiệu ứng khi đòn đánh thường trúng: tia lửa bắn theo hướng chém và một vệt chém sáng ngắn,
## phân tầng số lượng, kích cỡ và màu sắc theo `ImpactTier`.
## Chỉ nghe signal `hit_landed` của Hitbox (nối trong player.tscn), không điều khiển logic đánh.

const SPARK_COUNT := 48
const SLASH_SIZE := Vector2(1.5, 0.09)
const SLASH_TIME := 0.16
const HIT_HEIGHT := 1.1
const SLASH_ROLL_RANGE := 55.0

const TIER_VISUALS := {
	ImpactTier.Level.LIGHT: {"ratio": 0.45, "slash_scale": 1.0, "spark": Color(1.0, 0.85, 0.45), "slash": Color(1.0, 0.95, 0.75)},
	ImpactTier.Level.MEDIUM: {"ratio": 0.72, "slash_scale": 1.35, "spark": Color(1.0, 0.68, 0.25), "slash": Color(1.0, 0.85, 0.45)},
	ImpactTier.Level.HEAVY: {"ratio": 1.0, "slash_scale": 1.75, "spark": Color(1.0, 0.42, 0.18), "slash": Color(1.0, 0.62, 0.30)},
}

@export var source: Node3D
@export var hitbox: Hitbox

var _sparks: GPUParticles3D
var _spark_mat: StandardMaterial3D
var _slash: MeshInstance3D
var _slash_mat: StandardMaterial3D
var _tween: Tween


func _ready() -> void:
	if hitbox == null and source:
		hitbox = source.get_node_or_null("Body/Hitbox") as Hitbox
	_sparks = _make_sparks()
	_slash = _make_slash()


## Nối với `hit_landed` của Hitbox người chơi.
func on_hit_landed(hurtbox: Hurtbox) -> void:
	if hurtbox == null or _sparks == null:
		return
	var dmg := hitbox.damage if hitbox else 10.0
	var style: Dictionary = TIER_VISUALS[ImpactTier.level_for(dmg)]
	var at := hurtbox.global_position + Vector3.UP * HIT_HEIGHT
	var origin := source.global_position if source else at
	var dir := at - origin
	dir.y = 0.0
	dir = dir.normalized() if dir.length_squared() > 0.0001 else Vector3.FORWARD
	_sparks.global_position = at
	_sparks.amount_ratio = float(style["ratio"])
	_spark_mat.albedo_color = style["spark"]
	(_sparks.process_material as ParticleProcessMaterial).direction = dir
	_sparks.restart()
	_sparks.emitting = true
	_play_slash(at, style)


func _play_slash(at: Vector3, style: Dictionary) -> void:
	var s: float = style["slash_scale"]
	_slash.global_position = at
	_slash.rotation.z = deg_to_rad(randf_range(-SLASH_ROLL_RANGE, SLASH_ROLL_RANGE))
	_slash.scale = Vector3(0.4 * s, s, 1.0)
	_slash_mat.albedo_color = style["slash"]
	_slash.visible = true
	if _tween and _tween.is_valid():
		_tween.kill()
	_tween = create_tween().set_parallel(true)
	_tween.tween_property(_slash, "scale:x", s, SLASH_TIME).set_ease(Tween.EASE_OUT)
	_tween.tween_property(_slash_mat, "albedo_color:a", 0.0, SLASH_TIME)
	_tween.chain().tween_callback(func() -> void: _slash.visible = false)


func _make_sparks() -> GPUParticles3D:
	var particles := GPUParticles3D.new()
	particles.top_level = true
	particles.amount = SPARK_COUNT
	particles.lifetime = 0.45
	particles.one_shot = true
	particles.explosiveness = 1.0
	particles.emitting = false
	particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3.FORWARD
	pm.spread = 38.0
	pm.initial_velocity_min = 5.0
	pm.initial_velocity_max = 12.0
	pm.gravity = Vector3(0.0, -9.0, 0.0)
	pm.damping_min = 1.0
	pm.damping_max = 3.0
	pm.particle_flag_align_y = true
	particles.process_material = pm
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.015, 0.16, 0.015)
	_spark_mat = StandardMaterial3D.new()
	_spark_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_spark_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_spark_mat.albedo_color = TIER_VISUALS[ImpactTier.Level.LIGHT]["spark"]
	mesh.material = _spark_mat
	particles.draw_pass_1 = mesh
	add_child(particles)
	return particles


func _make_slash() -> MeshInstance3D:
	var quad := QuadMesh.new()
	quad.size = SLASH_SIZE
	_slash_mat = StandardMaterial3D.new()
	_slash_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_slash_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_slash_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_slash_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	_slash_mat.albedo_color = TIER_VISUALS[ImpactTier.Level.LIGHT]["slash"]
	quad.material = _slash_mat
	var mesh := MeshInstance3D.new()
	mesh.top_level = true
	mesh.mesh = quad
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mesh.visible = false
	add_child(mesh)
	return mesh
