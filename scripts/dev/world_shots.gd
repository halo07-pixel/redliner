class_name WorldShots
extends Node
## Tự động chụp screenshot các trạng thái Milestone 1 khi chạy `scenes/world.tscn -- auto_shots`
## với biến môi trường `SHOT=<thu_muc_anh>`.

@export var director: ArenaDirector
@export var sandbox_panel: SandboxPanel
@export var damage_numbers: DamageNumbers
@export var themes: Array[ArenaTheme] = []


func _ready() -> void:
	if not ("auto_shots" in OS.get_cmdline_user_args()):
		return
	call_deferred(&"_run")


func _run() -> void:
	var shot_dir := OS.get_environment("SHOT")
	print("WorldShots renderer=", RenderingServer.get_current_rendering_method(), " dir=", shot_dir)
	await _wait_frames(8)

	if director:
		director.set_boss_ai_enabled(false)

	var names := ["twilight", "ember", "frost"]
	for i in mini(themes.size(), names.size()):
		if director and themes[i]:
			director.apply_theme(themes[i])
		await _wait_frames(18)
		_save("theme_%s" % names[i])

	if director and not themes.is_empty():
		director.apply_theme(themes[0])
	await _wait_frames(8)

	# Ảnh combat FX (MeleeFX heavy + DamageNumbers)
	if director and is_instance_valid(director.player) and is_instance_valid(director.boss):
		director.player.global_position = director.boss.global_position + Vector3(0.0, 0.0, 2.3)
		var combat := director.player.get_node_or_null("Combat") as PlayerCombat
		var melee_fx := director.player.get_node_or_null("MeleeFX") as MeleeFX
		var hitbox := director.player.get_node_or_null("Body/Hitbox") as Hitbox
		await _wait_frames(6)
		if hitbox:
			hitbox.damage = 36.0
		if combat:
			combat.try_attack()
		if melee_fx and director.boss.hurtbox:
			melee_fx.on_hit_landed(director.boss.hurtbox)
		director.boss.health.take_damage(36.0, director.player)
		if damage_numbers:
			damage_numbers.show_damage(54.0, director.boss.global_position + Vector3(0.35, 2.2, 0.0), true)
		await _wait_frames(4)
		_save("combat_fx_damage")

	# Ảnh Boss Phase 2 (gầm, rớt giáp vai, BossFX sóng + tia lửa)
	if director and is_instance_valid(director.boss):
		director.player.global_position = Vector3(0.0, 0.1, -2.5)
		await _wait_frames(4)
		director.boss.force_phase_2()
		await _wait_frames(12)
		_save("boss_phase2")

	# Ảnh SandboxPanel (F1) + đổi biến thể nhân vật
	if sandbox_panel:
		sandbox_panel.set_open(true)
		var variant := director.player.get_node_or_null("Variant") as CharacterVariant if director and director.player else null
		if variant:
			variant.set_team(CharacterVariant.Team.RED)
			variant.set_build(CharacterVariant.Build.STOCKY)
			sandbox_panel.set_open(true)
		await _wait_frames(6)
		_save("sandbox_panel")
		sandbox_panel.set_open(false)

	# Ảnh MatchOverlay chiến thắng
	if director and is_instance_valid(director.boss):
		director.boss.health.take_damage(9999.0, director.player)
		await _wait_frames(10)
		_save("match_victory")

	get_tree().quit(0)


func _wait_frames(count: int) -> void:
	for _i in count:
		await get_tree().process_frame


func _save(tag: String) -> void:
	var dir := OS.get_environment("SHOT")
	if dir == "":
		return
	var img := get_viewport().get_texture().get_image()
	var path := "%s/m1_%s.png" % [dir, tag]
	img.save_png(path)
	print("Saved ", path)
