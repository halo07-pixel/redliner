extends SceneTree
## Smoke test phần hiển thị mini game. Chạy: godot --headless -s tests/challenge_view_test.gd
## Không kiểm tra chấm điểm (đã có cast_challenge_test).

const START := 1_000_000
const PREVIEW := "res://scenes/dev/challenge_preview.tscn"

var _failures: int = 0
var _now: int = START


func _initialize() -> void:
	await process_frame
	_test_view_state()
	_test_audio_helpers()
	await _test_rig_and_hud()
	await _test_preview_scene()
	print("ChallengeView test: %s" % ("OK" if _failures == 0 else "%d loi" % _failures))
	quit(1 if _failures > 0 else 0)


func _test_view_state() -> void:
	var state := ChallengeViewState.new()
	state.begin(_pattern(6, 0.2))
	_check(state.visible_indices(0.0).size() <= 1, "chua toi luc thi chua hien")
	_check(state.visible_indices(1.0) == [0, 1, 2], "chi hien toi da 3 not sap toi")
	state.advance(0)
	_check(state.visible_indices(1.0) == [1, 2, 3], "cham xong thi an not do")
	_check(is_equal_approx(state.approach_ratio(1, 1.1 - 0.45), 0.5), "vong co duoc mot nua")
	_check(is_equal_approx(state.approach_ratio(1, 1.1), 1.0), "dung thoi diem thi vong co het")
	state.clear()
	_check(state.visible_indices(1.0).is_empty(), "clear thi khong con not")
	for angle in range(0, 360, 5):
		var shown := ChallengeViewState.display_angle(angle)
		_check(shown >= -30.0 and shown <= 210.0, "goc hien thi nam tren cung -30..210")
	var arc := ChallengeViewState.hold_arc(-30.0)
	_check(arc.x == -30.0 and arc.y > 0.0, "cung HOLD ben phai quet len tren")
	arc = ChallengeViewState.hold_arc(200.0)
	_check(arc.y < 0.0, "cung HOLD ben trai quet len tren")


func _test_audio_helpers() -> void:
	var tone := ChallengeAudio.make_tone(880.0, 0.05)
	_check(tone.format == AudioStreamWAV.FORMAT_16_BITS and tone.data.size() == int(0.05 * 44100) * 2, "tieng sinh bang code")
	var pattern := _pattern(2, 1.0)
	pattern.notes[1].type = ChallengeNote.Type.HOLD
	pattern.notes[1].duration = 0.5
	_check(ChallengeAudio.cue_times(pattern) == PackedFloat32Array([0.9, 1.9, 2.4]), "tick dung not va luc nha HOLD")


func _test_rig_and_hud() -> void:
	var challenge := CastChallenge.new()
	challenge.clock = func() -> int: return _now
	var spell_rig := SpellRig.new()
	spell_rig.brightness = 0.8
	var rig := SpellChallengeRig.new()
	rig.challenge = challenge
	rig.spell_rig = spell_rig
	var hud := ChallengeHud.new()
	hud.challenge = challenge
	for node in [challenge, spell_rig, rig, hud]:
		root.add_child(node)
	await process_frame

	_check(not rig.visible and not hud.is_showing(), "chua chay thi an")
	challenge.start(_pattern(4, 0.2))
	_now = START + 1_000_000
	await process_frame
	_check(rig.visible and rig.shown_note_count() == 3 and hud.is_showing(), "dang chay thi hien 3 not")
	_check(is_equal_approx(spell_rig.brightness, 0.8 * 0.85), "ha sang vong 15%")
	challenge.abort()
	_check(is_equal_approx(spell_rig.brightness, 0.8), "bi huy thi tra lai do sang")
	_check(not rig.visible and not hud.is_showing(), "bi huy thi an")

	_now = START
	challenge.start(_pattern(1, 0.5))
	challenge.start(_pattern(1, 0.5))
	_check(is_equal_approx(spell_rig.brightness, 0.8 * 0.85), "start chong khong ha sang hai lan")
	challenge.feed(KEY_H, true, START + 900_000)
	_check(is_equal_approx(spell_rig.brightness, 0.8), "finished thi tra lai do sang")
	_check(hud.feedback_text() == "HOÀN HẢO", "khong Miss thi co nhip vang")

	rig.show_notes = false
	_now = START
	challenge.start(_pattern(2, 0.5))
	await process_frame
	_check(not rig.visible and is_equal_approx(spell_rig.brightness, 0.8), "che do chi HUD")
	challenge.feed(KEY_J, true, START + 900_000)
	_check(hud.feedback_text() == "MISS" and hud.combo() == 0, "hien MISS")
	challenge.abort()
	for node in [hud, rig, spell_rig, challenge]:
		node.queue_free()
	await process_frame


func _test_preview_scene() -> void:
	_check(ResourceLoader.exists(PREVIEW), "co canh thu")
	var preview: Node = load(PREVIEW).instantiate()
	root.add_child(preview)
	await process_frame
	await process_frame
	var sizes: Array = []
	for i in 3:
		sizes.append(preview.key_set_size())
		preview.handle_key(KEY_6)
	_check(sizes == [16, 5, 8], "phim 6 xoay ba bo phim")
	for tier_key in [KEY_1, KEY_2, KEY_3]:
		preview.handle_key(tier_key)
		_check(preview.build_pattern() != null, "ba tang deu sinh duoc pattern")
	preview.handle_key(KEY_6)
	_check(preview.build_pattern() != null, "bo 5 phim sinh duoc tang 3")
	preview.handle_key(KEY_ENTER)
	await create_timer(1.0).timeout
	_check(preview.challenge.is_running(), "Enter: thi trien roi vao luot nhap")
	preview.handle_key(KEY_ESCAPE)
	_check(not preview.challenge.is_running(), "Esc huy luot")
	preview.queue_free()
	await process_frame


func _pattern(count: int, spacing: float) -> ChallengePattern:
	var pattern := ChallengePattern.new()
	for i in count:
		var note := ChallengeNote.new()
		note.key = KEY_H
		note.time = 0.9 + spacing * i
		pattern.notes.append(note)
	return pattern


func _check(ok: bool, label: String) -> void:
	if not ok:
		_failures += 1
		printerr("FAIL: ", label)
