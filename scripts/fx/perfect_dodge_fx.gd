class_name PerfectDodgeFx
extends Node
## Hình ảnh né hoàn hảo: bóng đỏ đen đứng lại chỗ bắt đầu lăn, thế giới mất màu trong lúc Boss
## bị chậm, FOV giật nhẹ. Chỉ nghe signal.

const GHOST_SHADER := preload("res://shaders/afterimage.gdshader")
const DRAIN_SHADER := preload("res://shaders/time_drain.gdshader")
const GHOST_LIFE := 0.8
const DRAIN_IN := 0.06
const DRAIN_OUT := 0.3
const FOV_PUNCH := -6.0

@export var dodge: PerfectDodge
@export var player: CharacterBody3D
@export var model: Node3D
@export var camera_rig: CameraRig

var _skeleton: Skeleton3D
var _pose: Array[Transform3D] = []
var _pose_at := Transform3D.IDENTITY
var _layer: CanvasLayer
var _drain: ShaderMaterial
var _drain_tween: Tween


func _ready() -> void:
	_layer = CanvasLayer.new()
	_layer.layer = 0  # dưới HUD
	_layer.visible = false
	add_child(_layer)
	_drain = ShaderMaterial.new()
	_drain.shader = DRAIN_SHADER
	var rect := ColorRect.new()
	rect.material = _drain
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_layer.add_child(rect)
	dodge.perfect_dodged.connect(_on_perfect_dodged)
	player.connect(&"rolled", _remember_pose)
	player.connect(&"chain_dashed", func(_dir: Vector3, _step: int) -> void: _remember_pose())


## Ghi tư thế lúc bắt đầu lăn; chỉ dựng bóng nếu cú lăn đó hoá ra hoàn hảo.
func _remember_pose() -> void:
	if _skeleton == null or not is_instance_valid(_skeleton):
		var found := model.find_children("*", "Skeleton3D", true, false)
		_skeleton = found[0] as Skeleton3D if not found.is_empty() else null
	_pose_at = model.global_transform
	_pose.clear()
	if _skeleton:
		for bone in _skeleton.get_bone_count():
			_pose.append(_skeleton.get_bone_pose(bone))


func _on_perfect_dodged(slow_time: float) -> void:
	_spawn_ghost.call_deferred()  # signal có thể phát trong callback vật lý
	_play_drain(slow_time)
	if camera_rig:
		camera_rig.punch_fov(FOV_PUNCH, 0.07)
		var back := create_tween()
		back.tween_interval(slow_time * 0.4)
		back.tween_callback(camera_rig.punch_fov.bind(0.0, slow_time * 0.6))


func _spawn_ghost() -> void:
	if _pose.is_empty():
		return
	var ghost := model.duplicate(0) as Node3D
	for anim in ghost.find_children("*", "AnimationPlayer", true, false):
		anim.free()
	ghost.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var material := ShaderMaterial.new()
	material.shader = GHOST_SHADER
	material.render_priority = 8  # nổi trên vùng báo đòn và bụi
	material.set_shader_parameter(&"amount", 1.0)
	for node in ghost.find_children("*", "MeshInstance3D", true, false):
		var mesh := node as MeshInstance3D
		mesh.material_override = material
		mesh.material_overlay = null
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ghost.add_to_group(&"dodge_ghost")
	add_child(ghost)  # cha là Node thường nên transform chính là toạ độ thế giới
	ghost.transform = _pose_at
	var skeleton := ghost.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	for bone in mini(_pose.size(), skeleton.get_bone_count()):
		skeleton.set_bone_pose(bone, _pose[bone])
	var fade := create_tween()
	fade.tween_method(func(value: float) -> void: material.set_shader_parameter(&"amount", value),
		1.0, 0.0, GHOST_LIFE).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	fade.tween_callback(ghost.queue_free)


func _play_drain(duration: float) -> void:
	if _drain_tween:
		_drain_tween.kill()
	_layer.visible = true
	_set_drain(0.0)
	_drain_tween = create_tween()
	_drain_tween.tween_method(_set_drain, 0.0, 1.0, DRAIN_IN)
	_drain_tween.tween_interval(maxf(duration - DRAIN_IN - DRAIN_OUT, 0.0))
	_drain_tween.tween_method(_set_drain, 1.0, 0.0, DRAIN_OUT)
	_drain_tween.tween_callback(_layer.hide)


func _set_drain(value: float) -> void:
	_drain.set_shader_parameter(&"amount", value)
