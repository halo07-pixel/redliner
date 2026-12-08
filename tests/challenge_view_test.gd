extends SceneTree
## Smoke test hiển thị mini game RUNE. Chạy: godot --headless -s tests/challenge_view_test.gd

const START := 1_000_000
const PREVIEW := "res://scenes/dev/challenge_preview.tscn"

var _failures: int = 0
var _now: int = START


func _initialize() -> void:
	await process_frame
	_test_placer()
	_test_audio()
	await _test_hud()
	await _test_preview()
	print("ChallengeView test: %s" % ("OK" if _failures == 0 else "%d loi" % _failures))
	quit(1 if _failures > 0 else 0)


func _test_placer() -> void:
	for screen: Vector2 in [Vector2(1152, 648), Vector2(1280, 720), Vector2(1920, 1080)]:
		var anchor: Vector2 = screen * Vector2(0.5, 0.48)
		var blocked := RunePlacer.hud_rects(screen)
		var placer := RunePlacer.new(7)
		var previous := Vector2.INF
		var bad := 0
		for i in 300:
			var point := placer.next_position(screen, anchor, previous, blocked)
			var distance := point.distance_to(anchor) / screen.y
			var inside := Rect2(Vector2.ZERO, screen).grow(-RunePlacer.EDGE_MARGIN).has_point(point)
			var clear := blocked.all(func(r: Rect2) -> bool: return not r.grow(RunePlacer.GLYPH_HALF).has_point(point))
			var moved := previous == Vector2.INF or point.distance_to(previous) >= RunePlacer.MIN_STEP_RATIO * screen.y - 0.5
			if not (inside and clear and moved and distance >= RunePlacer.INNER_RATIO - 0.001 and distance <= RunePlacer.OUTER_RATIO + 0.001):
				bad += 1
			previous = point
		_check(bad == 0, "vi tri hop le o %s (sai %d)" % [screen, bad])
	var a := RunePlacer.new(3)
	var b := RunePlacer.new(3)
	var size := Vector2(1280, 720)
	_check(a.next_position(size, size * 0.5, Vector2.INF, []) == b.next_position(size, size * 0.5, Vector2.INF, []), "cung seed cung vi tri")
	var covered := RunePlacer.new(1).next_position(size, size * 0.5, Vector2.INF, [Rect2(Vector2.ZERO, size)])
	_check(covered.is_finite(), "het cho van tra ve mot vi tri")
	var tiny := Vector2(64, 64)
	_check(RunePlacer.new(1).next_position(tiny, tiny * 0.5, Vector2.INF, []).is_finite(), "cua so rat nho khong loi")


func _test_audio() -> void:
	_check(ChallengeAudio.hit_frequency(1) > ChallengeAudio.hit_frequency(0), "tieng dung cao dan")
	_check(ChallengeAudio.hit_frequency(7) > ChallengeAudio.hit_frequency(6), "cao dan toi cuoi chuoi")
	var tone := ChallengeAudio.make_tone(440.0, 0.05)
	_check(tone.data.size() == int(0.05 * ChallengeAudio.MIX_RATE) * 2, "tieng sinh bang code")


func _test_hud() -> void:
	var challenge := CastChallenge.new()
	challenge.clock = func() -> int: return _now
	var hud := ChallengeHud.new()
	hud.challenge = challenge
	hud.placement_seed = 5
	# Cửa sổ gốc ở headless chỉ 64x64: đặt HUD vào một viewport cỡ thật.
	var viewport := SubViewport.new()
	viewport.size = Vector2i(1280, 720)
	root.add_child(viewport)
	viewport.add_child(challenge)
	viewport.add_child(hud)
	await process_frame
	_check(not hud.is_showing(), "chua chay thi an")

	challenge.start("ZXV", ChallengeProfile.new())
	await process_frame
	var first := hud.glyph_position()
	_check(hud.glyph_visible() and hud.glyph_text() == "Z" and not hud.dots_visible(), "hien mot chu")
	var bright := hud.glyph_alpha()
	_now = START + 1_200_000
	_check(hud.glyph_alpha() < bright, "chu mo dan")
	challenge.feed(KEY_G, true, START + 100_000)
	_check(hud.is_shaking(), "bam sai thi rung va chop do")
	_now = START + 200_000
	challenge.feed(KEY_Z, true, _now)
	_check(hud.glyph_text() == "X" and hud.glyph_position() != first and not hud.is_shaking(), "chu ke o cho khac")
	challenge.abort()
	_check(not hud.is_showing(), "bi huy thi an")

	_now = START
	challenge.start("ZXV", ChallengeProfile.new())
	_check(hud.glyph_position() == first, "cung seed thi cung vi tri")
	challenge.tick(START + 2_000_000)
	_check(hud.feedback_text() == "HỎNG" and not hud.glyph_visible(), "bao hong")

	hud.show_glyph = false
	_now = START
	challenge.start("ZX", ChallengeProfile.new())
	_check(not hud.glyph_visible() and hud.dots_visible(), "an goi y: chi con cham tien do")
	challenge.feed(KEY_Z, true, START)
	challenge.feed(KEY_X, true, START)
	_check(hud.feedback_text() == "CẤP 3", "bao cap")
	viewport.queue_free()
	await process_frame


func _test_preview() -> void:
	var preview: Node = load(PREVIEW).instantiate()
	root.add_child(preview)
	await process_frame
	var sequences: Array = []
	for key in [KEY_1, KEY_2, KEY_3]:
		preview.handle_key(key)
		sequences.append(preview.current_sequence())
	_check(sequences == ["ZXV", "ZZXVXB", "ZXBGZVBX"], "phim 1 2 3 chon phep/tang")
	var seed_before: int = preview.placement_seed()
	preview.handle_key(KEY_5)
	_check(preview.placement_seed() != seed_before, "phim 5 doi seed vi tri")
	preview.handle_key(KEY_4)
	_check(not preview.hint_visible(), "phim 4 an goi y")
	preview.handle_key(KEY_4)

	preview.handle_key(KEY_1)
	preview.handle_key(KEY_ENTER)
	_check(preview.challenge.is_running(), "Enter: go duoc ngay, khong cho vong moc")
	preview.handle_key(KEY_ESCAPE)
	_check(not preview.challenge.is_running() and not preview.is_busy(), "Esc huy")

	preview.handle_key(KEY_ENTER)
	for key in [KEY_Z, KEY_X, KEY_V]:
		preview.challenge.feed(key, true, Time.get_ticks_usec())
	_check(preview.is_busy(), "go xong som thi doi vong moc roi ban")
	await create_timer(2.6).timeout
	_check(not preview.is_busy(), "ban xong thi ranh")

	preview.handle_key(KEY_ENTER)
	preview.challenge.tick(Time.get_ticks_usec() + 5_000_000)
	preview.handle_key(KEY_ENTER)
	_check(not preview.challenge.is_running(), "hong thi khoa thi trien")
	OS.delay_msec(600)  # khóa tính theo giờ thật, không theo khung hình giả lập
	preview.handle_key(KEY_ENTER)
	_check(preview.challenge.is_running(), "het khoa thi thi trien lai duoc")
	preview.queue_free()
	await process_frame


func _check(ok: bool, label: String) -> void:
	if not ok:
		_failures += 1
		printerr("FAIL: ", label)
