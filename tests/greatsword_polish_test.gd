extends "res://tests/test_base.gd"
## Test Mục 1 + Polish Đại kiếm:
## 1) max_stamina == 100.0 trong player.tscn
## 2) Model đại kiếm mới (greatsword.glb) có Blade/Guard/Grip/Pommel
## 3) Impact Frame đòn kết: chém hụt không nổ, chém trúng mới nổ
## 4) Hitstop đòn 1 khi trúng + Shader vệt chém 2 kênh + hào quang tụ lực.

var _player: CharacterBody3D
var _combat: PlayerCombat


func _initialize() -> void:
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await physics_frame
		await process_frame


func _press_attack(pressed: bool) -> void:
	if pressed:
		Input.action_press("attack")
	else:
		Input.action_release("attack")
	var ev := InputEventAction.new()
	ev.action = &"attack"
	ev.pressed = pressed
	_combat._unhandled_input(ev)


func _run() -> void:
	var world: Node = (load("res://scenes/world.tscn") as PackedScene).instantiate()
	root.add_child(world)
	await _frames(10)

	var director := world.get_node("ArenaDirector") as ArenaDirector
	director.set_boss_ai_enabled(false)
	_player = director.player as CharacterBody3D
	_combat = _player.get_node("Combat") as PlayerCombat
	var boss := director.boss as Boss
	var stamina: Stamina = _player.get_node("Stamina")
	var gs_fx: GreatswordFX = _player.get_node("GreatswordFx")
	var animator: Node = _player.get_node("Animator")
	var impact_overlay := world.find_child("ImpactFrameOverlay", true, false)
	var inventory: Inventory = _player.get_node("Inventory")
	var sword: ItemData = load("res://data/items/greatsword.tres")

	_check(is_equal_approx(stamina.max_stamina, 100.0), "max_stamina đã trả về 100.0 (đang %.1f)" % stamina.max_stamina)

	var gs_scene: Node = sword.scene.instantiate()
	_check(gs_scene.find_child("Blade", true, false) != null and gs_scene.find_child("Guard", true, false) != null,
		"Model đại kiếm mới có Blade và Guard")
	gs_scene.free()

	var trail := gs_fx.get_node_or_null("Trail") as MeshInstance3D
	_check(trail != null and trail.material_override is ShaderMaterial, "GreatswordFX dùng ShaderMaterial 2 kênh")

	inventory.quick_transfer(&"bag", inventory.bag.find(sword))
	await _frames(15)

	# Kiểm tra hào quang tụ lực.
	var aura := gs_fx.get_node_or_null("ChargeAura") as MeshInstance3D
	_check(aura != null and not aura.visible, "Chưa tụ lực thì ChargeAura ẩn")
	_press_attack(true)
	await _frames(20)
	_check(aura != null and aura.visible, "Đang tụ lực thì ChargeAura hiện")

	# 1. Bổ tụ lực CHÉM HỤT (Boss ở xa) -> Impact Frame KHÔNG nổ.
	boss.global_position = Vector3(0.0, 0.0, -30.0)
	_player.global_position = Vector3(0.0, 0.0, 0.0)
	_player.get_node("Body").rotation.y = 0.0
	_press_attack(false)
	await _frames(22)
	_check(not _combat.last_heavy_hit_enemy(), "Bổ hụt: last_heavy_hit_enemy == false")
	if impact_overlay:
		_check(not bool(impact_overlay.get("_active")) and float(impact_overlay.get("_cooldown_left")) <= 0.0, "Bổ hụt: Impact Frame không nổ")
	await _frames(45)

	# 2. Bổ tụ lực CHÉM TRÚNG -> Impact Frame CÓ nổ.
	if impact_overlay:
		impact_overlay.set("_cooldown_left", 0.0)
	boss.global_position = Vector3(0.0, 0.0, -1.9)
	_press_attack(true)
	await _frames(20)
	_press_attack(false)
	await _frames(22)
	_check(_combat.last_heavy_hit_enemy(), "Bổ trúng: last_heavy_hit_enemy == true")
	if impact_overlay:
		_check(bool(impact_overlay.get("_active")) or float(impact_overlay.get("_cooldown_left")) > 0.0,
			"Bổ trúng: Impact Frame có nổ")
	await _frames(50)

	# 3. Đòn 1 chém trúng -> có hitstop nhẹ (animator.is_hit_stopped()).
	_press_attack(true)
	_press_attack(false)
	var boss_hp := boss.health.current
	for i in 30:  # chờ đúng khung chạm thay vì đếm khung cố định
		await _frames(1)
		if boss.health.current < boss_hp:
			break
	_check(bool(animator.call(&"is_hit_stopped")), "Đòn 1 trúng có hitstop nhẹ")

	world.queue_free()
	await _frames(2)
	print("greatsword_polish_test: %s (%d loi)" % ["PASS" if _failures == 0 else "FAIL", _failures])
	quit(1 if _failures > 0 else 0)
