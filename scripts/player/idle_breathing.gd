class_name IdleBreathing
extends SkeletonModifier3D
## Thêm dao động thở hình sin nhẹ lên xương Spine và Chest khi nhân vật đang đứng yên ở Idle.
## Chạy sau AnimationTree và trước FlightPose; tự ramp trọng số về 0 khi rời Idle để không giật pose.

const DEFAULT_AMPLITUDE_DEG := 1.5
const DEFAULT_PERIOD_SEC := 4.0
const DEFAULT_BLEND_SPEED := 4.0
const MIN_WEIGHT := 0.0001

@export var amplitude_degrees: float = DEFAULT_AMPLITUDE_DEG
@export var period_seconds: float = DEFAULT_PERIOD_SEC
@export var blend_speed: float = DEFAULT_BLEND_SPEED

var animator: Node
var character: CharacterBody3D

var _weight: float = 0.0
var _clock: float = 0.0
var _suppressed: bool = false
var _spine_idx: int = -1
var _chest_idx: int = -1


func _ready() -> void:
	active = false


## Nối animator và character; gọi một lần ngay sau khi gắn làm con của Skeleton3D.
func setup(p_animator: Node, p_character: CharacterBody3D = null) -> void:
	animator = p_animator
	character = p_character
	if character:
		character.connect(&"ragdoll_started", _on_ragdoll_started)
		character.connect(&"knocked_down", _on_knocked_down)
		character.connect(&"recovered", _on_recovered)


func get_weight() -> float:
	return _weight


func get_current_angle_deg() -> float:
	if _weight <= MIN_WEIGHT:
		return 0.0
	return sin(_clock * TAU / maxf(period_seconds, 0.5)) * amplitude_degrees * _weight


func _on_ragdoll_started(_velocity: Vector3) -> void:
	_suppressed = true
	_weight = 0.0
	_clock = 0.0
	active = false


func _on_knocked_down() -> void:
	_suppressed = true


func _on_recovered() -> void:
	_suppressed = false


func _physics_process(delta: float) -> void:
	var pure_idle := not _suppressed and animator != null and bool(animator.call(&"is_pure_idle"))
	var target := 1.0 if pure_idle else 0.0
	_weight = move_toward(_weight, target, delta * blend_speed)
	if _weight <= MIN_WEIGHT:
		_weight = 0.0
		_clock = 0.0
		active = false
		return
	active = true
	_clock += delta


func _process_modification() -> void:
	var skeleton := get_skeleton()
	if skeleton == null or _weight <= MIN_WEIGHT:
		return
	if _spine_idx < 0 or _chest_idx < 0:
		_cache_bones(skeleton)
	var angle_rad := deg_to_rad(get_current_angle_deg())
	var offset := Quaternion(Vector3.RIGHT, angle_rad)
	if _spine_idx >= 0:
		skeleton.set_bone_pose_rotation(_spine_idx, skeleton.get_bone_pose_rotation(_spine_idx) * offset)
	if _chest_idx >= 0:
		skeleton.set_bone_pose_rotation(_chest_idx, skeleton.get_bone_pose_rotation(_chest_idx) * offset)


func _cache_bones(skeleton: Skeleton3D) -> void:
	_spine_idx = skeleton.find_bone("Spine")
	_chest_idx = skeleton.find_bone("Chest")
