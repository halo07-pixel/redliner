extends SceneTree
## Test tổng hợp âm thanh SoundSynth & cấu hình Audio Bus (Master / SFX / Music).
## Chạy: godot --headless --path . --fixed-fps 60 -s tests/sound_synth_test.gd

var _failures: int = 0


func _initialize() -> void:
	_test_buses()
	_test_sfx_generators()
	_test_ambient_loops()
	print("sound_synth_test: %s (%d loi)" % ["DAT" if _failures == 0 else "LOI", _failures])
	quit(1 if _failures > 0 else 0)


func _test_buses() -> void:
	var sfx := AudioServer.get_bus_index(&"SFX")
	var music := AudioServer.get_bus_index(&"Music")
	_check(sfx >= 0, "co bus SFX")
	_check(music >= 0, "co bus Music")
	if sfx >= 0:
		_check(AudioServer.get_bus_send(sfx) == &"Master", "SFX gui toi Master")
	if music >= 0:
		_check(AudioServer.get_bus_send(music) == &"Master", "Music gui toi Master")
	PauseMenu._set_bus_volume(&"SFX", 0.0)
	_check(AudioServer.is_bus_mute(sfx), "volume 0 mute bus SFX")
	PauseMenu._set_bus_volume(&"SFX", 1.0)
	_check(not AudioServer.is_bus_mute(sfx), "volume 1 bo mute bus SFX")


func _test_sfx_generators() -> void:
	var streams: Dictionary = {
		"swing": SoundSynth.make_swing_whoosh(),
		"impact_light": SoundSynth.make_impact(ImpactTier.Level.LIGHT),
		"impact_med": SoundSynth.make_impact(ImpactTier.Level.MEDIUM),
		"impact_heavy": SoundSynth.make_impact(ImpactTier.Level.HEAVY),
		"roll": SoundSynth.make_roll_whoosh(),
		"land": SoundSynth.make_land_thud(),
		"charge": SoundSynth.make_spell_charge(),
		"beam": SoundSynth.make_spell_beam(),
		"bolt": SoundSynth.make_barrage_bolt(),
		"ward_raise": SoundSynth.make_ward_sound(&"raise"),
		"ward_upgrade": SoundSynth.make_ward_sound(&"upgrade"),
		"ward_absorb": SoundSynth.make_ward_sound(&"absorb"),
		"ward_break": SoundSynth.make_ward_sound(&"break"),
		"roar": SoundSynth.make_boss_roar(),
		"slam": SoundSynth.make_boss_slam(),
	}
	for label: String in streams.keys():
		var wav := streams[label] as AudioStreamWAV
		_check(wav != null and wav.data.size() > 0, "%s tao duoc PCM" % label)
		if wav:
			_check(wav.format == AudioStreamWAV.FORMAT_16_BITS, "%s 16-bit" % label)
			_check(wav.mix_rate == SoundSynth.MIX_RATE, "%s 44100 Hz" % label)
	var light_wav: AudioStreamWAV = streams["impact_light"]
	var heavy_wav: AudioStreamWAV = streams["impact_heavy"]
	_check(heavy_wav.data.size() > light_wav.data.size(), "impact heavy dai hon light")


func _test_ambient_loops() -> void:
	for mode: StringName in [&"idle", &"combat", &"enraged"]:
		var wav := SoundSynth.make_ambient_loop(mode)
		_check(wav != null and wav.data.size() > 0, "ambient %s hop le" % mode)
		if wav:
			_check(wav.loop_mode == AudioStreamWAV.LOOP_FORWARD, "ambient %s bat LOOP_FORWARD" % mode)
			_check(wav.loop_end == wav.data.size() / 2, "ambient %s loop_end khop so mau" % mode)


func _check(ok: bool, msg: String) -> void:
	if not ok:
		_failures += 1
		printerr("FAIL: ", msg)
