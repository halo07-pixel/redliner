extends Node3D
## Cảnh thử Vạn Pháp Trận: 1/2/3 dựng đàn vòng theo cấp, Space xả (bắn vào bia), Esc hủy, R đổi hạt giống,
## A/D xoay camera, W/S ngẩng/cúi camera. Không cần player.tscn hay SpellCaster.
## Chạy tự động để chụp ảnh: godot --path . scenes/dev/barrage_preview.tscn -- auto

const CAMERA_PITCH_UP := 0.3
const AUTO_SHOTS: Array[Array] = [[1.6, "summon"], [3.4, "hold"]]

var _rig: BarrageRig
var _stage: Dictionary
var _label: Label
var _level: int = 3
var _seed: int = 1
var _hits: int = 0
var _damage: float = 0.0
var _yaw: float = 0.0


func _ready() -> void:
	_stage = SpellStage.build(self)
	(_stage.camera as Camera3D).rotation.x = CAMERA_PITCH_UP
	_rig = BarrageRig.new()
	(_stage.player as Node3D).add_child(_rig)
	_rig.bolt_hit.connect(_on_bolt_hit)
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
	var turn := Input.get_axis(&"ui_left", &"ui_right")
	_yaw += turn * delta
	(_stage.pivot as Node3D).rotation.y = _yaw
	var t := Time.get_ticks_msec() / 1000.0
	(_stage.target as Node3D).position.x = sin(t * 0.6) * 3.0


func _unhandled_input(event: InputEvent) -> void:
	var k := event as InputEventKey
	if k == null or not k.pressed or k.echo:
		return
	match k.physical_keycode:
		KEY_1, KEY_2, KEY_3:
			_level = k.physical_keycode - KEY_0
			_summon()
		KEY_SPACE:
			_rig.unleash(func() -> Vector3: return (_stage.target as Node3D).global_position)
		KEY_ESCAPE:
			_rig.dismiss()
		KEY_R:
			_seed += 1
			_summon()
		KEY_W:
			(_stage.camera as Camera3D).rotation.x += 0.08
		KEY_S:
			(_stage.camera as Camera3D).rotation.x -= 0.08
	_refresh()


func _summon() -> void:
	_hits = 0
	_damage = 0.0
	_rig.summon(_level, _seed)


func _on_bolt_hit(_index: int, _pos: Vector3, damage: float) -> void:
	_hits += 1
	_damage += damage
	_refresh()


func _refresh() -> void:
	_label.text = "Vạn Pháp Trận (xem thử)\n1/2/3: dựng đàn vòng cấp 1/2/3 (8/16/28 vòng)   Space: xả   Esc: hủy   R: đổi bố cục   A/D: xoay   W/S: ngẩng/cúi\nCấp %d · hạt giống %d · trúng %d mũi · %d sát thương" % [_level, _seed, _hits, int(_damage)]


func _run_auto() -> void:
	_summon()
	await get_tree().create_timer(1.8).timeout
	_save("summon")
	await get_tree().create_timer(0.8).timeout
	_rig.unleash(func() -> Vector3: return (_stage.target as Node3D).global_position)
	await get_tree().create_timer(0.7).timeout
	_save("firing")
	await get_tree().create_timer(2.0).timeout
	get_tree().quit()


func _save(tag: String) -> void:
	var dir := OS.get_environment("SHOT")
	if dir != "":
		get_viewport().get_texture().get_image().save_png("%s/barrage_%s.png" % [dir, tag])
