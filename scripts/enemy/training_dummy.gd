class_name TrainingDummy
extends StaticBody3D
## Bia tập DPS trong Sandbox: thuộc nhóm `lock_target`, Hurtbox layer 4,
## đo tổng sát thương & DPS trong giao chiến, tự hồi đầy máu và reset sau 3.5 giây không bị đánh.

signal stats_updated(dps: float, total: float)
signal stats_reset

const RESET_DELAY := 3.5
const LOCK_HEIGHT := 1.4
const MIN_DPS_WINDOW := 1.0
const HIT_FLASH_TIME := 0.14
const MAX_HP := 99999.0

@export var health: Health
@export var hurtbox: Hurtbox
@export var visual: Node3D
@export var dps_label: Label3D

var total_damage: float = 0.0
var current_dps: float = 0.0

var flash_amount: float = 0.0:
	set(value):
		flash_amount = value
		_refresh_flash()

var _combat_elapsed: float = 0.0
var _idle_since_hit: float = 0.0
var _in_combat: bool = false
var _meshes: Array[MeshInstance3D] = []
var _flash_overlay: StandardMaterial3D
var _flash_tween: Tween
var _scale_tween: Tween
var _hit_stop := LocalHitStop.new()


func _ready() -> void:
	add_to_group(&"lock_target")
	_ensure_nodes()
	if visual:
		_hit_stop.bind_visual(visual)
		for node in visual.find_children("*", "MeshInstance3D", true, false):
			_meshes.append(node as MeshInstance3D)
	_flash_overlay = StandardMaterial3D.new()
	_flash_overlay.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_flash_overlay.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_flash_overlay.albedo_color = Color(1.0, 1.0, 1.0, 0.0)
	if health:
		health.max_health = MAX_HP
		health.reset()
		if not health.damaged.is_connected(_on_damaged):
			health.damaged.connect(_on_damaged)
		if not health.died.is_connected(_on_died):
			health.died.connect(_on_died)
	_update_label()


func _process(delta: float) -> void:
	tick(_hit_stop.step(delta, visual))


## Khựng cục bộ bia tập khi trúng đòn (không chạm Engine.time_scale).
func apply_hit_stop(duration: float, scale: float = 0.05) -> void:
	if duration <= 0.0:
		return
	_hit_stop.trigger(duration, scale)
	if _flash_tween and _flash_tween.is_valid():
		_flash_tween.set_speed_scale(_hit_stop.scale)
	if _scale_tween and _scale_tween.is_valid():
		_scale_tween.set_speed_scale(_hit_stop.scale)
	await get_tree().create_timer(duration, true, false, true).timeout
	if not is_instance_valid(self):
		return
	if _hit_stop.left <= 0.0:
		if _flash_tween and _flash_tween.is_valid():
			_flash_tween.set_speed_scale(1.0)
		if _scale_tween and _scale_tween.is_valid():
			_scale_tween.set_speed_scale(1.0)


## Tách khỏi _process để unit test chủ động tiến thời gian.
func tick(delta: float) -> void:
	if not _in_combat:
		return
	_combat_elapsed += delta
	_idle_since_hit += delta
	if _idle_since_hit >= RESET_DELAY:
		reset_stats()
		return
	current_dps = total_damage / maxf(_combat_elapsed, MIN_DPS_WINDOW)
	_update_label()


func reset_stats() -> void:
	_in_combat = false
	_combat_elapsed = 0.0
	_idle_since_hit = 0.0
	total_damage = 0.0
	current_dps = 0.0
	if health:
		health.reset()
	_update_label()
	stats_reset.emit()


func get_lock_point() -> Vector3:
	return global_position + Vector3.UP * LOCK_HEIGHT


func _on_damaged(amount: float, _source: Node) -> void:
	if amount <= 0.0:
		return
	if not _in_combat:
		_in_combat = true
		_combat_elapsed = 0.0
		total_damage = 0.0
	_idle_since_hit = 0.0
	total_damage += amount
	current_dps = total_damage / maxf(_combat_elapsed, MIN_DPS_WINDOW)
	_update_label()
	stats_updated.emit(current_dps, total_damage)
	_play_hit_flash()


func _on_died() -> void:
	if health:
		health.reset()


func _play_hit_flash() -> void:
	if not is_inside_tree():
		return
	if _flash_tween and _flash_tween.is_valid():
		_flash_tween.kill()
	flash_amount = 0.7
	_flash_tween = create_tween()
	_flash_tween.tween_property(self, "flash_amount", 0.0, HIT_FLASH_TIME)
	if visual:
		if _scale_tween and _scale_tween.is_valid():
			_scale_tween.kill()
		visual.scale = Vector3(1.07, 0.95, 1.07)
		_scale_tween = create_tween()
		_scale_tween.tween_property(visual, "scale", Vector3.ONE, 0.14)


func _refresh_flash() -> void:
	var overlay: Material = null
	if flash_amount > 0.02 and _flash_overlay:
		_flash_overlay.albedo_color.a = clampf(flash_amount, 0.0, 1.0)
		overlay = _flash_overlay
	for mesh in _meshes:
		if is_instance_valid(mesh):
			mesh.material_overlay = overlay


func _update_label() -> void:
	if dps_label:
		dps_label.text = "DPS: %d | Tổng: %d" % [roundi(current_dps), roundi(total_damage)]


func _ensure_nodes() -> void:
	if health == null:
		health = get_node_or_null("Health") as Health
		if health == null:
			health = Health.new()
			health.name = "Health"
			health.max_health = MAX_HP
			add_child(health)
	if hurtbox == null:
		hurtbox = get_node_or_null("Hurtbox") as Hurtbox
		if hurtbox == null:
			hurtbox = Hurtbox.new()
			hurtbox.name = "Hurtbox"
			hurtbox.collision_layer = 4
			hurtbox.collision_mask = 0
			hurtbox.monitoring = false
			hurtbox.health = health
			var col := CollisionShape3D.new()
			var cap := CapsuleShape3D.new()
			cap.radius = 0.55
			cap.height = 2.0
			col.shape = cap
			col.position = Vector3(0.0, 1.0, 0.0)
			hurtbox.add_child(col)
			add_child(hurtbox)
	if visual == null:
		visual = get_node_or_null("Visual") as Node3D
	if dps_label == null:
		dps_label = get_node_or_null("DpsLabel") as Label3D
		if dps_label == null:
			dps_label = Label3D.new()
			dps_label.name = "DpsLabel"
			dps_label.position = Vector3(0.0, 2.45, 0.0)
			dps_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			dps_label.no_depth_test = true
			dps_label.font_size = 44
			dps_label.outline_size = 8
			add_child(dps_label)
