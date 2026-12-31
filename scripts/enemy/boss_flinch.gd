class_name BossFlinch
extends Node
## Boss giật người theo hướng bị đánh: chỉ thân trên, chân vẫn đứng, không ngắt chiêu (thuần hình ảnh).
## Nghe `Health.damaged`; tự gắn lại bộ chỉnh xương khi Boss đổi model.

const MIN_DAMAGE := 5.0
const LEAN_DEG := {ImpactTier.Level.LIGHT: 10.0, ImpactTier.Level.MEDIUM: 16.0, ImpactTier.Level.HEAVY: 26.0}
const TWIST_RATIO := 0.7  # vặn người = góc ngả * tỉ lệ này, đổi bên sau mỗi cú

@export var health: Health
@export var model_root: Node3D  ## node cha của model (Body); model bên trong có thể bị thay

var _modifier: Modifier
var _side := 1.0


func _ready() -> void:
	if health:
		health.damaged.connect(_on_damaged)


func _on_damaged(amount: float, source: Node) -> void:
	if health.is_dead or health.last_damage_is_tick or amount < MIN_DAMAGE or not (source is Node3D):
		return
	var modifier := _ensure_modifier()
	if modifier == null:
		return
	var skeleton := modifier.get_skeleton()
	var push := skeleton.global_position - (source as Node3D).global_position
	push.y = 0.0
	if push.length_squared() < 0.0001:
		return
	var local := skeleton.global_basis.orthonormalized().inverse() * push.normalized()
	_side = -_side
	var lean := deg_to_rad(float(LEAN_DEG[ImpactTier.level_for(amount)]))
	modifier.kick(Vector3.UP.cross(local).normalized() * lean, lean * TWIST_RATIO * _side)


func _ensure_modifier() -> Modifier:
	if is_instance_valid(_modifier) and _modifier.is_inside_tree():
		return _modifier
	if model_root == null:
		return null
	for skeleton in model_root.find_children("*", "Skeleton3D", true, false):
		if not skeleton.is_queued_for_deletion():
			_modifier = Modifier.new()
			_modifier.name = "FlinchModifier"
			skeleton.add_child(_modifier)
			return _modifier
	return null


## Lò xo tắt dần trên xương thân trên: giật tới đỉnh ngay, giữ một nhịp (khớp hit-stop) rồi bật về.
class Modifier:
	extends SkeletonModifier3D
	const HOLD := 0.07
	const FREQUENCY := 3.0  # Hz
	const DAMPING := 0.38
	const BONES := {&"Spine": 0.55, &"Chest": 1.0, &"Neck": 0.55, &"Head": 0.7}

	var lean := Vector3.ZERO  # trục * góc đỉnh (rad), hệ trục skeleton
	var twist := 0.0
	var amount := 0.0  # 1 = đỉnh, âm = bật quá
	var _speed := 0.0
	var _hold := 0.0

	func kick(new_lean: Vector3, new_twist: float) -> void:
		lean = new_lean
		twist = new_twist
		amount = 1.0
		_speed = 0.0
		_hold = HOLD
		active = true

	func _physics_process(delta: float) -> void:
		if not active:
			return
		if _hold > 0.0:
			_hold -= delta
			return
		var omega := TAU * FREQUENCY
		_speed += (-omega * omega * amount - 2.0 * DAMPING * omega * _speed) * delta
		amount += _speed * delta
		if absf(amount) < 0.01 and absf(_speed) < 0.2:
			amount = 0.0
			active = false

	func _process_modification() -> void:
		var skeleton := get_skeleton()
		if skeleton == null or is_zero_approx(amount):
			return
		var angle := lean.length() * amount
		var tilt := Basis(lean.normalized(), angle) if lean.length_squared() > 0.000001 else Basis.IDENTITY
		for bone: StringName in BONES:
			var idx := skeleton.find_bone(bone)
			if idx < 0:
				continue
			var weight: float = BONES[bone]
			var delta_model := Basis.IDENTITY.slerp(tilt, weight) * Basis(Vector3.UP, twist * amount * weight * 0.6)
			var pose := skeleton.get_bone_global_pose(idx).basis.orthonormalized()
			var local := (pose.inverse() * delta_model * pose).orthonormalized().get_rotation_quaternion()
			skeleton.set_bone_pose_rotation(idx, skeleton.get_bone_pose_rotation(idx) * local)
