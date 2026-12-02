class_name RagdollController
extends Node
## Ragdoll vật lý dùng chính khung xương của model: mỗi xương chính có một PhysicalBone3D
## với khung va chạm hình viên nang. Chỉ dựng khi bắt đầu và dọn khi kết thúc, nên lúc
## bình thường không tốn tài nguyên. Không biết gì về player; player gọi start()/stop().

## Xương -> [lệch dọc theo xương (m), chiều cao viên nang, bán kính, khối lượng].
## Lệch ~ nửa chiều dài xương để viên nang phủ đúng đoạn xương.
const BONES := {
	"Hips": [0.06, 0.24, 0.14, 12.0],
	"Spine": [0.075, 0.20, 0.11, 6.0],
	"Chest": [0.14, 0.30, 0.15, 12.0],
	"Head": [0.10, 0.24, 0.10, 5.0],
	"UpperArm_L": [0.135, 0.27, 0.05, 3.0],
	"UpperArm_R": [0.135, 0.27, 0.05, 3.0],
	"LowerArm_L": [0.125, 0.25, 0.045, 2.0],
	"LowerArm_R": [0.125, 0.25, 0.045, 2.0],
	"Hand_L": [0.05, 0.12, 0.04, 0.5],
	"Hand_R": [0.05, 0.12, 0.04, 0.5],
	"UpperLeg_L": [0.215, 0.43, 0.075, 8.0],
	"UpperLeg_R": [0.215, 0.43, 0.075, 8.0],
	"LowerLeg_L": [0.205, 0.41, 0.06, 4.0],
	"LowerLeg_R": [0.205, 0.41, 0.06, 4.0],
	"Foot_L": [0.055, 0.20, 0.04, 1.0],
	"Foot_R": [0.055, 0.20, 0.04, 1.0],
}
## Lớp va chạm: 1 = thế giới, 2 = xương ragdoll (không đụng viên nang của player).
const LAYER_BONES := 2
const LAYER_WORLD := 1

@export var model: Node3D

var _skeleton: Skeleton3D
var _simulator: PhysicalBoneSimulator3D
var _bones: Array[PhysicalBone3D] = []
var _active: bool = false
var _prev_hips: Vector3 = Vector3.ZERO
var _speed: float = 0.0


func is_active() -> bool:
	return _active


## Tốc độ của hông (m/s), để player biết khi nào ragdoll đã nằm yên.
func get_speed() -> float:
	return _speed


## Bắt đầu ragdoll. initial_velocity truyền động lượng của player vào các xương.
func start(initial_velocity: Vector3 = Vector3.ZERO) -> bool:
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
	_speed = (now - _prev_hips).length() / maxf(delta, 0.0001)
	_prev_hips = now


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
	_simulator = PhysicalBoneSimulator3D.new()
	_simulator.name = "RagdollSimulator"
	_skeleton.add_child(_simulator)
	for bone_name: String in BONES:
		if _skeleton.find_bone(bone_name) < 0:
			continue
		var spec: Array = BONES[bone_name]
		var bone := PhysicalBone3D.new()
		bone.name = "PB_" + bone_name
		bone.bone_name = bone_name
		bone.mass = spec[3]
		bone.joint_type = PhysicalBone3D.JOINT_TYPE_CONE
		bone.collision_layer = LAYER_BONES
		bone.collision_mask = LAYER_WORLD
		var shape := CapsuleShape3D.new()
		shape.radius = spec[2]
		shape.height = spec[1]
		var collider := CollisionShape3D.new()
		collider.shape = shape
		collider.position = Vector3(0.0, spec[0], 0.0)
		bone.add_child(collider)
		_simulator.add_child(bone)
		_bones.append(bone)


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
