class_name RagdollController
extends Node
## Ragdoll vật lý dùng chính khung xương của model: mỗi xương chính có một PhysicalBone3D
## với khung va chạm hình viên nang. Chỉ dựng khi bắt đầu và dọn khi kết thúc, nên lúc
## bình thường không tốn tài nguyên. Không biết gì về player; player gọi start()/stop().

## Xương -> [lệch dọc theo xương (m), chiều cao viên nang, bán kính, khối lượng].
## Lệch ~ nửa chiều dài xương để viên nang phủ đúng đoạn xương.
const BONES := {
	"Hips": [0.06, 0.24, 0.14, 10.0],
	"Spine": [0.075, 0.20, 0.11, 6.0],
	"Chest": [0.14, 0.30, 0.15, 10.0],
	"Head": [0.10, 0.24, 0.10, 4.5],
	"UpperArm_L": [0.135, 0.27, 0.05, 3.2],
	"UpperArm_R": [0.135, 0.27, 0.05, 3.2],
	"LowerArm_L": [0.125, 0.25, 0.045, 2.2],
	"LowerArm_R": [0.125, 0.25, 0.045, 2.2],
	"Hand_L": [0.05, 0.12, 0.04, 1.2],
	"Hand_R": [0.05, 0.12, 0.04, 1.2],
	"UpperLeg_L": [0.215, 0.43, 0.075, 7.5],
	"UpperLeg_R": [0.215, 0.43, 0.075, 7.5],
	"LowerLeg_L": [0.205, 0.41, 0.06, 4.0],
	"LowerLeg_R": [0.205, 0.41, 0.06, 4.0],
	"Foot_L": [0.055, 0.20, 0.04, 1.5],
	"Foot_R": [0.055, 0.20, 0.04, 1.5],
}
## Lớp va chạm: 2 = xương ragdoll; đụng thế giới (1), mặt đất (16), mảnh đá (64) — không đụng PlayerBody (8).
const LAYER_BONES := 2
const LAYER_WORLD := 1 | 16 | 64
const BONE_LINEAR_DAMP := 1.0
const BONE_ANGULAR_DAMP := 4.5
const BONE_FRICTION := 0.85
const BONE_BOUNCE := 0.05
const ANGULAR_SPEED_WEIGHT := 0.15
const HIT_IMPULSE_FALLOFF := 0.65
const NON_PHYSICAL_ARM_BONES: Array[StringName] = [
	&"Clavicle_L", &"Clavicle_R",
	&"UpperArmTwist_L", &"UpperArmTwist_R",
	&"ForearmTwist_L", &"ForearmTwist_R",
]

## Giới hạn góc khớp 6DOF (độ) theo trục cục bộ xương của player.glb:
## X: gập/duỗi trước-sau, Y: xoắn dọc trục xương, Z: nghiêng/dạng hai bên.
const JOINT_LIMITS := {
	"Spine": {"x": [-30.0, 20.0], "y": [-25.0, 25.0], "z": [-20.0, 20.0]},
	"Chest": {"x": [-25.0, 18.0], "y": [-25.0, 25.0], "z": [-18.0, 18.0]},
	"Head": {"x": [-35.0, 30.0], "y": [-45.0, 45.0], "z": [-25.0, 25.0]},
	"UpperArm_L": {"x": [-45.0, 135.0], "y": [-45.0, 45.0], "z": [-85.0, 20.0]},
	"UpperArm_R": {"x": [-45.0, 135.0], "y": [-45.0, 45.0], "z": [-20.0, 85.0]},
	"LowerArm_L": {"x": [0.0, 135.0], "y": [-5.0, 5.0], "z": [-5.0, 5.0]},
	"LowerArm_R": {"x": [0.0, 135.0], "y": [-5.0, 5.0], "z": [-5.0, 5.0]},
	"Hand_L": {"x": [-45.0, 45.0], "y": [-15.0, 15.0], "z": [-25.0, 25.0]},
	"Hand_R": {"x": [-45.0, 45.0], "y": [-15.0, 15.0], "z": [-25.0, 25.0]},
	"UpperLeg_L": {"x": [-30.0, 105.0], "y": [-25.0, 25.0], "z": [-45.0, 15.0]},
	"UpperLeg_R": {"x": [-30.0, 105.0], "y": [-25.0, 25.0], "z": [-15.0, 45.0]},
	"LowerLeg_L": {"x": [-130.0, 0.0], "y": [-4.0, 4.0], "z": [-4.0, 4.0]},
	"LowerLeg_R": {"x": [-130.0, 0.0], "y": [-4.0, 4.0], "z": [-4.0, 4.0]},
	"Foot_L": {"x": [-35.0, 40.0], "y": [-15.0, 15.0], "z": [-15.0, 15.0]},
	"Foot_R": {"x": [-35.0, 40.0], "y": [-15.0, 15.0], "z": [-15.0, 15.0]},
}

@export var model: Node3D

var _skeleton: Skeleton3D
var _simulator: PhysicalBoneSimulator3D
var _bones: Array[PhysicalBone3D] = []
var _body_scale: Vector3 = Vector3.ONE
var _active: bool = false
var _prev_hips: Vector3 = Vector3.ZERO
var _speed: float = 0.0


func is_active() -> bool:
	return _active


## Đồng bộ kích thước viên nang & khối lượng xương theo CharacterVariant (`build_changed`).
func set_body_scale(model_scale: Vector3) -> void:
	_body_scale = Vector3(
		maxf(model_scale.x, 0.5),
		maxf(model_scale.y, 0.5),
		maxf(model_scale.z, 0.5))


## Tốc độ lớn nhất trên toàn bộ 16 xương (m/s), để player chỉ đứng dậy khi cả tay/chân đã yên.
func get_speed() -> float:
	return _speed


## Bắt đầu ragdoll. initial_velocity truyền động lượng chung; hit_position + hit_impulse truyền
## xung lực cục bộ vào nhóm xương gần điểm trúng đòn.
func start(initial_velocity: Vector3 = Vector3.ZERO, hit_position: Vector3 = Vector3.INF,
		hit_impulse: Vector3 = Vector3.ZERO) -> bool:
	if _active:
		return true
	if not _find_skeleton():
		return false
	_build()
	if _bones.is_empty():
		_cleanup()
		return false
	_simulator.physical_bones_start_simulation()
	for bone in _bones:
		bone.linear_velocity = initial_velocity
	if hit_impulse.length_squared() > 0.0001:
		_apply_directional_impulse(hit_position, hit_impulse)
	else:
		# Một cú hích nhỏ vào đầu để thân không đứng thẳng cứng rồi đổ như cây.
		var head := _find_bone(&"Head")
		if head:
			head.apply_central_impulse(Vector3(randf_range(-1.0, 1.0), 0.0, randf_range(-1.0, 1.0)) * head.mass)
	_active = true
	_prev_hips = get_hips_position()
	_speed = 99.0
	return true


## Kết thúc ragdoll: tắt va chạm, tắt trọng lực rồi trả xương về cho animation.
## Phải gọi get_lying_yaw()/get_hips_position() TRƯỚC khi gọi hàm này.
func stop(fade: float = 0.25) -> void:
	if not _active:
		return
	_active = false
	for bone in _bones:
		bone.collision_mask = 0
		bone.collision_layer = 0
		bone.gravity_scale = 0.0
		bone.linear_velocity = Vector3.ZERO
		bone.angular_velocity = Vector3.ZERO
	var simulator := _simulator
	if simulator and fade > 0.0:
		var tween := create_tween()
		tween.tween_property(simulator, "influence", 0.0, fade)
		tween.finished.connect(_cleanup_simulator.bind(simulator))
	else:
		_cleanup()


## Vị trí hông trong không gian thế giới.
func get_hips_position() -> Vector3:
	var hips := _find_bone(&"Hips")
	if hips:
		return hips.global_position
	return _prev_hips


## Nằm sấp (bụng úp xuống đất)? Trục +Z của xương hông hướng ra sau lưng, nên lưng
## quay xuống dưới là nằm ngửa, lưng quay lên trên là nằm sấp.
func is_face_down() -> bool:
	var hips := _find_bone(&"Hips")
	if hips == null:
		return true
	return hips.global_basis.z.y > 0.0


## Hướng nằm (yaw quanh trục Y) tính từ hông tới đầu, theo quy ước nhân vật quay -Z.
## Nằm sấp: đầu ở phía trước mặt. Nằm ngửa: đầu ở phía sau lưng.
func get_lying_yaw() -> float:
	var hips := _find_bone(&"Hips")
	var head := _find_bone(&"Head")
	if hips == null or head == null:
		return 0.0
	var dir := head.global_position - hips.global_position
	dir.y = 0.0
	if dir.length_squared() < 0.0001:
		return 0.0
	if is_face_down():
		return atan2(-dir.x, -dir.z)
	return atan2(dir.x, dir.z)


func _physics_process(delta: float) -> void:
	if not _active:
		return
	var now := get_hips_position()
	var hips_speed := (now - _prev_hips).length() / maxf(delta, 0.0001)
	_prev_hips = now
	var max_bone_speed := hips_speed
	for bone in _bones:
		var bone_speed := bone.linear_velocity.length() + bone.angular_velocity.length() * ANGULAR_SPEED_WEIGHT
		max_bone_speed = maxf(max_bone_speed, bone_speed)
	_speed = max_bone_speed


func _find_skeleton() -> bool:
	if _skeleton and is_instance_valid(_skeleton):
		return true
	if model == null:
		push_warning("RagdollController: chưa gán model.")
		return false
	var found := model.find_children("*", "Skeleton3D", true, false)
	if found.is_empty():
		push_warning("RagdollController: không có Skeleton3D trong model.")
		return false
	_skeleton = found[0] as Skeleton3D
	return true


func _build() -> void:
	_cleanup()
	for helper_name in NON_PHYSICAL_ARM_BONES:
		var idx := _skeleton.find_bone(helper_name)
		if idx >= 0:
			_skeleton.set_bone_pose_rotation(idx, _skeleton.get_bone_rest(idx).basis.get_rotation_quaternion())
	_simulator = PhysicalBoneSimulator3D.new()
	_simulator.name = "RagdollSimulator"
	_skeleton.add_child(_simulator)
	var radial_scale := (_body_scale.x + _body_scale.z) * 0.5
	var axial_scale := _body_scale.y
	var mass_scale := _body_scale.x * _body_scale.y * _body_scale.z
	for bone_name: String in BONES:
		if _skeleton.find_bone(bone_name) < 0:
			continue
		var spec: Array = BONES[bone_name]
		var bone := PhysicalBone3D.new()
		bone.name = "PB_" + bone_name
		bone.bone_name = bone_name
		bone.mass = float(spec[3]) * mass_scale
		bone.linear_damp = BONE_LINEAR_DAMP
		bone.angular_damp = BONE_ANGULAR_DAMP
		bone.friction = BONE_FRICTION
		bone.bounce = BONE_BOUNCE
		bone.collision_layer = LAYER_BONES
		bone.collision_mask = LAYER_WORLD
		_apply_joint_limits(bone, bone_name)
		var shape := CapsuleShape3D.new()
		var radius := float(spec[2]) * radial_scale
		var height := maxf(float(spec[1]) * axial_scale, radius * 2.0)
		shape.radius = radius
		shape.height = height
		var collider := CollisionShape3D.new()
		collider.shape = shape
		collider.position = Vector3(0.0, float(spec[0]) * axial_scale, 0.0)
		bone.add_child(collider)
		_simulator.add_child(bone)
		_bones.append(bone)


func _apply_joint_limits(bone: PhysicalBone3D, bone_name: String) -> void:
	if not JOINT_LIMITS.has(bone_name):
		bone.joint_type = PhysicalBone3D.JOINT_TYPE_NONE
		return
	bone.joint_type = PhysicalBone3D.JOINT_TYPE_6DOF
	var limits: Dictionary = JOINT_LIMITS[bone_name]
	for axis: String in ["x", "y", "z"]:
		var span: Array = limits[axis]
		bone.set("joint_constraints/%s/angular_limit_enabled" % axis, true)
		bone.set("joint_constraints/%s/angular_limit_lower" % axis, float(span[0]))
		bone.set("joint_constraints/%s/angular_limit_upper" % axis, float(span[1]))


func _apply_directional_impulse(hit_position: Vector3, hit_impulse: Vector3) -> void:
	var origin := hit_position
	if origin == Vector3.INF:
		var chest := _find_bone(&"Chest")
		origin = chest.global_position if chest else get_hips_position()
	for bone in _bones:
		var dist := bone.global_position.distance_to(origin)
		var weight := exp(-dist / HIT_IMPULSE_FALLOFF)
		if weight < 0.08:
			continue
		bone.apply_central_impulse(hit_impulse * bone.mass * weight * 0.45)


func _find_bone(bone_name: StringName) -> PhysicalBone3D:
	for bone in _bones:
		if bone.bone_name == bone_name:
			return bone
	return null


func _cleanup_simulator(simulator: PhysicalBoneSimulator3D) -> void:
	# Chỉ dọn nếu chưa có ragdoll mới thay thế.
	if simulator == _simulator:
		_cleanup()


func _cleanup() -> void:
	if _simulator and is_instance_valid(_simulator):
		_simulator.physical_bones_stop_simulation()
		_simulator.queue_free()
	_simulator = null
	_bones.clear()
