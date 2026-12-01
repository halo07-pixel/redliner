extends Node
## Chọn và chạy animation của model theo trạng thái nhân vật.
## Chỉ đọc trạng thái, không điều khiển vật lý (logic vật lý nằm ở player.gd).

@export var character: CharacterBody3D
@export var model: Node
## Tốc độ (m/s) mà clip gốc khớp với bước chân, dùng để chỉnh tốc độ phát.
@export var walk_reference_speed: float = 3.3
@export var run_reference_speed: float = 5.8
## Vượt tốc độ này thì chuyển từ đi bộ sang chạy.
@export var run_threshold: float = 6.5
@export var blend_time: float = 0.2

var _anim: AnimationPlayer


func _ready() -> void:
	if character == null or model == null:
		set_physics_process(false)
		return
	_anim = model.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if _anim == null:
		push_warning("Không tìm thấy AnimationPlayer trong model nhân vật.")
		set_physics_process(false)
		return
	for clip in ["idle", "walk", "run"]:
		if _anim.has_animation(clip):
			_anim.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
	if _anim.has_animation("jump"):
		_anim.get_animation("jump").loop_mode = Animation.LOOP_NONE
	_anim.play("idle")


func _physics_process(_delta: float) -> void:
	var speed := Vector2(character.velocity.x, character.velocity.z).length()
	var clip := "idle"
	var play_speed := 1.0

	if not character.is_on_floor():
		clip = "jump"
	elif speed > run_threshold:
		clip = "run"
		play_speed = clampf(speed / run_reference_speed, 0.6, 2.0)
	elif speed > 0.2:
		clip = "walk"
		play_speed = clampf(speed / walk_reference_speed, 0.4, 2.0)

	if clip != _anim.current_animation:
		_anim.play(clip, blend_time)
	_anim.speed_scale = play_speed
