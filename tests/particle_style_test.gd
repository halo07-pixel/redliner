extends "res://tests/test_base.gd"
## Test kiểu hạt phép nguyên tố: hạt chung co nhỏ + nguội theo tuổi, hạt có đuôi ruy-băng
## (tia lửa SLASH/STRIKE), và nối dây thật trong ElementalSpellFx.
## Chạy: godot --headless --path . --fixed-fps 60 -s tests/particle_style_test.gd

const MAIN := Color(1.0, 0.45, 0.2)
const AMOUNT := 40
const LIFETIME := 0.9
const SIZE := 0.2
const TRAIL_TIME := 0.16


func _initialize() -> void:
	_test_common_particles()
	_test_trail_particles()
	await _test_wiring()
	print("particle_style_test: %s (%d loi)" % ["DAT" if _failures == 0 else "LOI", _failures])
	quit(1 if _failures > 0 else 0)


func _test_common_particles() -> void:
	var p := ElementalFxMaterials.make_particles(AMOUNT, LIFETIME, SIZE, MAIN, 3.0, 4.0)
	var pm := p.process_material as ParticleProcessMaterial
	_check(p.amount == AMOUNT and not p.trail_enabled, "hat chung giu so luong, khong duoi")
	_check(pm.scale_curve is CurveTexture, "hat chung co scale_curve")
	if pm.scale_curve is CurveTexture:
		var curve := (pm.scale_curve as CurveTexture).curve
		_check(is_equal_approx(curve.sample(0.0), 1.0), "scale_curve bat dau o 1.0")
		_check(is_equal_approx(curve.sample(1.0), ElementalFxMaterials.PARTICLE_END_SCALE), "scale_curve ket thuc o PARTICLE_END_SCALE")
	var ramp := pm.color_ramp as GradientTexture1D
	_check(ramp != null and ramp.use_hdr, "dai mau theo tuoi dung HDR")
	if ramp:
		var g := ramp.gradient
		_check(g.get_point_count() == 4, "dai mau 4 diem (got %d)" % g.get_point_count())
		_check(is_equal_approx(g.get_color(0).a, 0.0) and is_equal_approx(g.get_color(3).a, 0.0), "hat hien va tan qua alpha 0")
		_check(g.get_color(1).r > g.get_color(2).r, "loi sang hon luc giua doi (nguoi dan)")
		_check(g.get_color(3).r < g.get_color(2).r, "cuoi doi toi hon luc giua")
		_check(g.get_color(1).r <= 1.4, "do chay HDR luc moi sinh khong vuot 1.4")
	_check(pm.color.is_equal_approx(MAIN), "mau he van la proc.color")
	_check(p.draw_pass_1 is QuadMesh, "hat chung van ve bang QuadMesh")
	p.free()


func _test_trail_particles() -> void:
	var p := ElementalFxMaterials.make_trail_particles(AMOUNT, LIFETIME, SIZE, MAIN, 3.0, 4.0, TRAIL_TIME)
	_check(p.amount == AMOUNT, "hat duoi giu so luong")
	_check(p.trail_enabled and is_equal_approx(p.trail_lifetime, TRAIL_TIME), "bat duoi, trail_lifetime dung")
	_check(p.draw_pass_1 is RibbonTrailMesh, "hat duoi ve bang RibbonTrailMesh")
	if p.draw_pass_1 is RibbonTrailMesh:
		var ribbon := p.draw_pass_1 as RibbonTrailMesh
		var mat := ribbon.material as StandardMaterial3D
		_check(mat != null and mat.use_particle_trails, "vat lieu dung use_particle_trails")
		_check(ribbon.curve != null and ribbon.curve.sample(1.0) < ribbon.curve.sample(0.0), "duoi thon dan")
	_check((p.process_material as ParticleProcessMaterial).scale_curve is CurveTexture, "hat duoi cung co co nho")
	p.free()
	var clamped := ElementalFxMaterials.make_trail_particles(AMOUNT, 0.1, SIZE, MAIN, 3.0, 4.0, 5.0)
	_check(is_equal_approx(clamped.trail_lifetime, 0.1), "trail_lifetime bi chan boi lifetime")
	clamped.free()


func _count_trails(node: Node) -> int:
	var n := 0
	for child in node.find_children("*", "GPUParticles3D", true, false):
		if (child as GPUParticles3D).trail_enabled:
			n += 1
	return n


func _test_wiring() -> void:
	var player := load("res://scenes/player/player.tscn").instantiate() as Node3D
	root.add_child(player)
	await process_frame
	await process_frame
	var arsenal := player.get_node("ElementalArsenal") as ElementalArsenal
	var fx := player.get_node("ElementalSpellFx") as ElementalSpellFx
	var book := player.get_node("SpellBook") as SpellBook
	var at := Vector3(2, 0, -3)

	var strike := book.skill_for(&"thunder_strike")
	arsenal.elemental_triggered.emit(SpellSkill.EffectKind.STRIKE, 2, at, at, strike)
	await process_frame
	var strike_trails := 0
	for e: Dictionary in fx._effects:
		if e.get("type") == &"strike":
			strike_trails += _count_trails(e["root"])
	_check(strike_trails == 1, "STRIKE co dung 1 chum tia lua co duoi (got %d)" % strike_trails)

	var slash := book.skill_for(&"crescent_slash")
	arsenal.slash_wave_spawned.emit(at, Vector3(0, 0, -18.0), 3.0, 0.0, 9.0, slash)
	await process_frame
	var slash_trails := 0
	for e: Dictionary in fx._effects:
		if e.get("type") == &"slash":
			slash_trails += _count_trails(e["root"])
	_check(slash_trails == 1, "SLASH co dung 1 chum tia lua co duoi (got %d)" % slash_trails)

	var nova := book.skill_for(&"fire_nova")
	arsenal.elemental_triggered.emit(SpellSkill.EffectKind.NOVA, 2, at, at, nova)
	await process_frame
	var nova_trails := 0
	for e: Dictionary in fx._effects:
		if e.get("type") == &"nova":
			nova_trails += _count_trails(e["root"])
	_check(nova_trails == 0, "NOVA khong dung hat co duoi (got %d)" % nova_trails)

	player.queue_free()
	await process_frame
