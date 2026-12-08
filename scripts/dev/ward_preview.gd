extends Node3D
## Cảnh thử Thất Tinh Kết Giới: F dựng cấp 1, 2/3 gia cố lên cấp 2/3, H đánh nhẹ (12), J đánh nặng (45) từ hướng ngẫu nhiên,
## K đánh vỡ, A/D xoay camera. Chạy tự động để chụp ảnh: ... -- auto

var _barrier: Barrier
var _rig: WardRig
var _stage: Dictionary
var _label: Label
var _yaw: float = 0.0
var _pitch: float = 0.0


func _ready() -> void:
	_stage = SpellStage.build(self)
	(_stage.camera as Camera3D).rotation.x = -0.05
	_pitch = -0.45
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
		info = "Kết giới cấp %d · %d tầng · hút %d/%d · còn %.1f s" % [m.level, m.layers_left(), int(m.hp), int(m.max_hp), m.time_left]
	elif _barrier.model:
		info = "Kết giới đã %s" % ("vỡ" if _barrier.model.broken else "hết giờ")
	_label.text = "Thất Tinh Kết Giới (xem thử)\nF: dựng cấp 1   2/3: gia cố lên cấp 2/3   H: đánh nhẹ 12   J: đánh nặng 45   K: đánh vỡ   A/D: xoay\n" + info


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
			_barrier.intercept(12.0, Vector3(0, 0, 1))
		KEY_J:
			_barrier.intercept(45.0, Vector3.FORWARD.rotated(Vector3.UP, randf() * TAU))
		KEY_K:
			_barrier.intercept(9999.0, Vector3(1, 0, 0))


func _run_auto() -> void:
	_barrier.raise(1)
	await get_tree().create_timer(0.3).timeout
	_barrier.upgrade(3)
	await get_tree().create_timer(1.6).timeout
	_save("full")
	_barrier.intercept(40.0, Vector3(0.6, 0.0, 1.0))
	await get_tree().create_timer(0.25).timeout
	_save("hit")
	await get_tree().create_timer(0.6).timeout
	_barrier.intercept(9999.0, Vector3(1, 0, 0))
	await get_tree().create_timer(0.2).timeout
	_save("broken")
	await get_tree().create_timer(1.0).timeout
	get_tree().quit()


func _save(tag: String) -> void:
	var dir := OS.get_environment("SHOT")
	if dir != "":
		get_viewport().get_texture().get_image().save_png("%s/ward_%s.png" % [dir, tag])
