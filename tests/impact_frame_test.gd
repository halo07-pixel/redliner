extends SceneTree
## Test Đợt 1A: ImpactFrameOverlay (shader compile, đảo cực 2 pha, cooldown 0.42s, công tắc giảm nháy),
## ImpactBurstFx (Starburst, Shock Disc, Smoke Pool, clear_active) và cụm lục giác trên WardRig.
## Chạy: godot --headless --path . --fixed-fps 60 -s tests/impact_frame_test.gd

var _failures: int = 0


func _initialize() -> void:
	await process_frame
	await _test_impact_overlay()
	await _test_impact_burst_and_ward()
	print("impact_frame_test: %s (%d loi)" % ["DAT" if _failures == 0 else "LOI", _failures])
	quit(1 if _failures > 0 else 0)


func _test_impact_overlay() -> void:
	var shader := load("res://shaders/impact_frame.gdshader") as Shader
	_check(shader != null, "impact_frame.gdshader tai thanh cong")
	if shader:
		_check(shader.get_shader_uniform_list().size() >= 5, "impact_frame.gdshader bien dich sach uniforms")

	var overlay := ImpactFrameOverlay.new()
	root.add_child(overlay)
	await process_frame

	var ok1 := overlay.trigger(Vector3(0.0, 1.5, -5.0), 0.05, true)
	_check(ok1, "Kich hoat ImpactFrameOverlay thanh cong")
	_check(overlay.is_active(), "ImpactFrame dang active ngay sau trigger")
	_check(is_equal_approx(overlay.current_strength(), 1.0), "Pha 1 strength = 1.0")
	_check(is_equal_approx(overlay.current_invert(), 0.0), "Pha 1 invert = 0.0 (nen trang muc den)")

	# Tiến qua mốc 55% thời lượng -> đảo cực sang Pha 2
	overlay.tick_realtime(0.032)
	_check(overlay.is_active() and is_equal_approx(overlay.current_invert(), 1.0),
		"Pha 2 dao cuc invert = 1.0 (nen den net trang)")

	# Kết thúc impact frame
	overlay.tick_realtime(0.03)
	_check(not overlay.is_active() and is_equal_approx(overlay.current_strength(), 0.0),
		"Ket thuc ImpactFrame sau duration")

	# Trong cooldown 0.42s không được kích hoạt lại
	var blocked_cd := overlay.trigger(Vector3.ZERO, 0.05, true)
	_check(not blocked_cd, "Chan trigger trong cooldown 0.42 s")

	# Qua cooldown -> bật chế độ giảm nháy
	overlay.tick_realtime(0.45)
	overlay.set_reduced_flashes(true)
	var ok_reduced := overlay.trigger(Vector3.ZERO, 0.05, true)
	_check(ok_reduced, "Van nhan trigger o che do giam nhay")
	_check(is_equal_approx(overlay.current_strength(), 0.0), "Che do giam nhay khong chop den trang (strength = 0)")

	overlay.clear_active()
	overlay.queue_free()
	await process_frame


func _test_impact_burst_and_ward() -> void:
	var burst := ImpactBurstFx.new()
	root.add_child(burst)
	await process_frame

	burst.spawn_starburst(Vector3(0.0, 1.5, -3.0), Color.ORANGE, Color.WHITE, 2.2, 7)
	burst.spawn_shock_disc(Vector3(0.0, 1.0, -3.0), Vector3.UP, 3.0, Color.CYAN)
	burst.spawn_ground_smoke(Vector3(0.0, 0.0, -3.0), 2.5)
	_check(burst.active_count() == 2, "ImpactBurstFx tao du Starburst + Shock Disc (%d)" % burst.active_count())

	burst.clear_active()
	_check(burst.active_count() == 0, "clear_active don sach ImpactBurstFx")
	burst.queue_free()

	var barrier := Barrier.new()
	var ward := WardRig.new()
	root.add_child(barrier)
	root.add_child(ward)
	await process_frame
	ward.bind(barrier)
	barrier.raise(2, true)
	barrier.set_facing(Vector3.FORWARD)
	barrier.intercept(20.0, Vector3(0.0, 1.0, -3.0))
	await process_frame
	_check(ward._hex_root != null and ward._hex_root.visible, "WardRig bat cum khiên luc giac khi chan/parry")

	ward.queue_free()
	barrier.queue_free()
	await process_frame
	await process_frame


func _check(ok: bool, msg: String) -> void:
	if not ok:
		_failures += 1
		printerr("FAIL: ", msg)
