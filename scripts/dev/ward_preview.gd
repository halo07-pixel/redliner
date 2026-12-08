extends Node3D
## Cảnh thử Thất Tinh Kết Giới: F dựng cấp 1, 2/3 gia cố lên cấp 2/3, H đánh nhẹ (12) từ phía trước, J đánh nặng (45) từ phía trước,
## L đánh từ sườn / sau lưng (đi xuyên), K đánh vỡ, Q/E quay hướng chắn, A/D xoay camera. Chạy tự động để chụp ảnh: ... -- auto

const SOURCE_DISTANCE := 6.0
const CAMERA_DISTANCE := 4.6
const CAMERA_PITCH := -0.12
const SIDE_YAW := 0.85

var _barrier: Barrier
var _rig: WardRig
var _stage: Dictionary
var _label: Label
var _yaw: float = 0.0
var _pitch: float = 0.0


func _ready() -> void:
	_stage = SpellStage.build(self)
	(_stage.camera as Camera3D).rotation.x = -0.02
	(_stage.camera as Camera3D).position.z = CAMERA_DISTANCE
	_pitch = CAMERA_PITCH
	(_stage.pivot as Node3D).rotation.x = _pitch
	(_stage.target as Node3D).visible = false
	_barrier = Barrier.new()
	(_stage.player as Node3D).add_child(_barrier)
	_rig = WardRig.new()
	(_stage.player as Node3D).add_child(_rig)
	_rig.bind(_barrier)
	var layer := CanvasLayer.new()
	add_child(layer)
	_label = Label.new()
	_label.position = Vector2(16, 12)
	layer.add_child(_label)
	if "auto" in OS.get_cmdline_user_args():
		_run_auto()


func _process(delta: float) -> void:
	_yaw += Input.get_axis(&"ui_left", &"ui_right") * delta
	(_stage.pivot as Node3D).rotation.y = _yaw
	var info := "Kết giới: không"
	if _barrier.is_up():
		var m := _barrier.model
		info = "Kết giới cấp %d · %d layer · hút %d/%d · còn %.1f s" % [m.level, m.layers_left(), int(m.hp), int(m.max_hp), m.time_left]
	elif _barrier.model:
		info = "Kết giới đã %s" % ("vỡ" if _barrier.model.broken else "hết giờ")
	_label.text = "Thất Tinh Kết Giới (xem thử)\nF: dựng cấp 1   2/3: gia cố lên cấp 2/3   H: đánh nhẹ 12   J: đánh nặng 45   L: đánh từ sườn/sau (xuyên)   K: đánh vỡ   Q/E: quay hướng chắn   A/D: xoay camera\n" + info


func _unhandled_input(event: InputEvent) -> void:
	var k := event as InputEventKey
	if k == null or not k.pressed or k.echo:
		return
	match k.physical_keycode:
		KEY_F:
			_barrier.raise(1)
		KEY_2:
			_barrier.upgrade(2)
		KEY_3:
			_barrier.upgrade(3)
		KEY_H:
			_barrier.intercept(12.0, _source(0.0))
		KEY_J:
			_barrier.intercept(45.0, _source(randf_range(-0.6, 0.6)))
		KEY_L:
			_barrier.intercept(20.0, _source(PI * 0.5 + randf() * PI))
		KEY_K:
			_barrier.intercept(9999.0, _source(0.0))
		KEY_Q:
			_turn(0.5)
		KEY_E:
			_turn(-0.5)


## Vị trí nguồn đòn cách người chơi SOURCE_DISTANCE m, lệch `angle` radian so với hướng chắn.
func _source(angle: float) -> Vector3:
	var origin := (_stage.player as Node3D).global_position + Vector3(0.0, 1.0, 0.0)
	return origin + _barrier.facing_direction().rotated(Vector3.UP, angle) * SOURCE_DISTANCE


func _turn(radians: float) -> void:
	_barrier.set_facing(_barrier.facing_direction().rotated(Vector3.UP, radians))


func _run_auto() -> void:
	_barrier.raise(1)
	await get_tree().create_timer(0.6).timeout
	_save("level1")
	_barrier.upgrade(2)
	await get_tree().create_timer(0.3).timeout
	_barrier.upgrade(3)
	await get_tree().create_timer(1.6).timeout
	_save("full")
	_yaw = SIDE_YAW
	await get_tree().create_timer(0.4).timeout
	_save("side")
	_yaw = 0.0
	await get_tree().create_timer(0.4).timeout
	_barrier.intercept(40.0, _source(0.2))
	await get_tree().create_timer(0.25).timeout
	_save("hit")
	var side_hp := _barrier.model.hp
	_barrier.intercept(30.0, _source(PI * 0.5))
	_label.text += "\nĐòn từ sườn: hp %d -> %d (đi xuyên)" % [int(side_hp), int(_barrier.model.hp)]
	await get_tree().create_timer(0.4).timeout
	_barrier.intercept(70.0, _source(0.0))
	await get_tree().create_timer(0.2).timeout
	_save("cracked")
	await get_tree().create_timer(0.6).timeout
	_barrier.intercept(9999.0, _source(0.0))
	await get_tree().create_timer(0.2).timeout
	_save("broken")
	await get_tree().create_timer(1.0).timeout
	get_tree().quit()


func _save(tag: String) -> void:
	var dir := OS.get_environment("SHOT")
	if dir != "":
		get_viewport().get_texture().get_image().save_png("%s/ward_%s.png" % [dir, tag])
