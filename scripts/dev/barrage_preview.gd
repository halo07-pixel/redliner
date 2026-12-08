extends Node3D
## Cảnh thử Vạn Pháp Trận: 1/2/3 dựng theo cấp, Space xả (bắn vào bia, có thể trượt), Esc hủy, R đổi bố cục,
## C đổi góc nhìn sau lưng / phía trước, A/D xoay camera, W/S ngẩng/cúi camera. Không cần player.tscn hay SpellCaster.
## Chạy tự động để chụp ảnh: godot --path . scenes/dev/barrage_preview.tscn -- auto  (biến môi trường SHOT = thư mục ảnh)

const CAMERA_PITCH_UP := 0.3
const CAMERA_STEP := 0.08
const TARGET_SWAY := 3.0
const TARGET_SWAY_SPEED := 0.6
const AUTO_LEVEL := 3

var _rig: BarrageRig
var _stage: Dictionary
var _label: Label
var _level: int = 3
var _seed: int = 1
var _hits: int = 0
var _misses: int = 0
var _damage: float = 0.0
var _yaw: float = 0.0
var _front_view: bool = false


func _ready() -> void:
	_stage = SpellStage.build(self)
	(_stage.camera as Camera3D).rotation.x = CAMERA_PITCH_UP
	_rig = BarrageRig.new()
	(_stage.player as Node3D).add_child(_rig)
	_rig.bolt_hit.connect(_on_bolt_hit)
	_rig.bolt_missed.connect(_on_bolt_missed)
	_rig.dismissed.connect(_refresh)
	var layer := CanvasLayer.new()
	add_child(layer)
	_label = Label.new()
	_label.position = Vector2(16, 12)
	layer.add_child(_label)
	_refresh()
	if "auto" in OS.get_cmdline_user_args():
		_run_auto()


func _process(delta: float) -> void:
	_yaw += Input.get_axis(&"ui_left", &"ui_right") * delta
	(_stage.pivot as Node3D).rotation.y = _yaw + (PI if _front_view else 0.0)
	var t := Time.get_ticks_msec() / 1000.0
	(_stage.target as Node3D).position.x = sin(t * TARGET_SWAY_SPEED) * TARGET_SWAY


func _unhandled_input(event: InputEvent) -> void:
	var k := event as InputEventKey
	if k == null or not k.pressed or k.echo:
		return
	match k.physical_keycode:
		KEY_1, KEY_2, KEY_3:
			_level = k.physical_keycode - KEY_0
			_summon()
		KEY_SPACE:
			_unleash()
		KEY_ESCAPE:
			_rig.dismiss()
		KEY_R:
			_seed += 1
			_summon()
		KEY_C:
			_front_view = not _front_view
		KEY_W:
			(_stage.camera as Camera3D).rotation.x += CAMERA_STEP
		KEY_S:
			(_stage.camera as Camera3D).rotation.x -= CAMERA_STEP
	_refresh()


func _summon() -> void:
	_hits = 0
	_misses = 0
	_damage = 0.0
	_rig.summon(_level, _seed)


func _unleash() -> void:
	_rig.unleash(func() -> Vector3: return (_stage.target as Node3D).global_position)


func _on_bolt_hit(_index: int, _pos: Vector3, damage: float, _hurtbox: Object) -> void:
	_hits += 1
	_damage += damage
	_refresh()


func _on_bolt_missed(_index: int, _pos: Vector3) -> void:
	_misses += 1
	_refresh()


func _refresh() -> void:
	var total := _hits + _misses
	var rate := "" if total == 0 else " (%d%%)" % roundi(100.0 * _hits / total)
	_label.text = "Vạn Pháp Trận (xem thử)\n1/2/3: dựng cấp 1/2/3 (8/16/28 vòng)   Space: xả   Esc: hủy   R: đổi bố cục   C: góc nhìn trước/sau   A/D: xoay   W/S: ngẩng/cúi\nCấp %d · hạt giống %d · trúng %d, trượt %d%s · %d sát thương" % [_level, _seed, _hits, _misses, rate, int(_damage)]


func _run_auto() -> void:
	_level = AUTO_LEVEL
	_summon()
	await get_tree().create_timer(1.9).timeout
	_save("summon")
	_front_view = true
	await get_tree().create_timer(0.3).timeout
	_save("front")
	_front_view = false
	await get_tree().create_timer(0.3).timeout
	_unleash()
	await get_tree().create_timer(0.6).timeout
	_save("launch")
	await get_tree().create_timer(0.7).timeout
	_save("hover")
	await get_tree().create_timer(0.9).timeout
	_save("after")
	await get_tree().create_timer(2.5).timeout
	_label.text += "\n(hoàn tất)"
	_save("end")
	get_tree().quit()


func _save(tag: String) -> void:
	var dir := OS.get_environment("SHOT")
	if dir != "":
		get_viewport().get_texture().get_image().save_png("%s/barrage_%s.png" % [dir, tag])
