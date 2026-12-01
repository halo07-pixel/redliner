extends CharacterBody3D
## Di chuyển nhân vật. Chỉ chứa logic vật lý; camera nằm ở CameraRig.

@export var walk_speed: float = 5.0
@export var sprint_speed: float = 8.0
@export var jump_velocity: float = 4.5
@export var acceleration: float = 14.0
@export var air_acceleration: float = 5.0
@export var turn_speed: float = 12.0

@onready var _body: Node3D = $Body
@onready var _camera_rig: Node3D = $CameraRig

var _camera_yaw: float = 0.0
var _gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")


func _ready() -> void:
	# Signal up: camera báo hướng nhìn, player không gọi ngược lên camera.
	_camera_rig.yaw_changed.connect(_on_camera_yaw_changed)


func _physics_process(delta: float) -> void:
	if not is_on_floor():
		velocity.y -= _gravity * delta
	elif Input.is_action_just_pressed("jump"):
		velocity.y = jump_velocity

	var input := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var direction := Vector3(input.x, 0.0, input.y).rotated(Vector3.UP, _camera_yaw)
	var speed := sprint_speed if Input.is_action_pressed("sprint") else walk_speed
	var target := direction * speed

	var accel := acceleration if is_on_floor() else air_acceleration
	velocity.x = move_toward(velocity.x, target.x, accel * delta)
	velocity.z = move_toward(velocity.z, target.z, accel * delta)
	move_and_slide()

	if direction.length_squared() > 0.0001:
		var target_angle := atan2(-direction.x, -direction.z)
		_body.rotation.y = lerp_angle(_body.rotation.y, target_angle, 1.0 - exp(-turn_speed * delta))


func _on_camera_yaw_changed(yaw: float) -> void:
	_camera_yaw = yaw
