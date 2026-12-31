class_name SoundSynth
extends RefCounted
## Bộ tổng hợp âm thanh procedural (AudioStreamWAV 16-bit mono 44.1 kHz) không cần file âm thanh ngoài.

const MIX_RATE := 44100
const BASE_SEED := 20261214
const PCM_PEAK := 30000.0


static func _make_wav(samples: PackedFloat32Array, loop: bool = false) -> AudioStreamWAV:
	var count := samples.size()
	var data := PackedByteArray()
	data.resize(count * 2)
	for i in count:
		var clamped := clampf(samples[i], -1.0, 1.0)
		data.encode_s16(i * 2, int(clamped * PCM_PEAK))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = MIX_RATE
	stream.data = data
	if loop and count > 0:
		stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
		stream.loop_begin = 0
		stream.loop_end = count
	return stream


static func _crossfade_loop(raw: PackedFloat32Array, fade_samples: int) -> PackedFloat32Array:
	var count := maxi(raw.size() - fade_samples, 1)
	var out := PackedFloat32Array()
	out.resize(count)
	var peak := 0.0001
	for i in count:
		var v := raw[i] if i >= fade_samples else lerpf(raw[count + i], raw[i], float(i) / float(fade_samples))
		out[i] = v
		peak = maxf(peak, absf(v))
	for i in count:
		out[i] = out[i] / peak * 0.72
	return out


## Tiếng vung gậy cận chiến: quét nhiễu lọc + sóng trầm ngắn.
static func make_swing_whoosh() -> AudioStreamWAV:
	var length := 0.18
	var total := int(length * MIX_RATE)
	var rng := RandomNumberGenerator.new()
	rng.seed = BASE_SEED + 1
	var samples := PackedFloat32Array()
	samples.resize(total)
	var lp := 0.0
	var phase := 0.0
	for i in total:
		var t := float(i) / float(total)
		var env := sin(t * PI) * pow(1.0 - t, 0.7)
		var cutoff := lerpf(0.32, 0.08, t)
		lp += (rng.randf_range(-1.0, 1.0) - lp) * cutoff
		phase += TAU * lerpf(230.0, 85.0, t) / MIX_RATE
		samples[i] = (lp * 1.3 + sin(phase) * 0.35) * env
	return _make_wav(samples)


## Tiếng vung đại kiếm (Anti-Magic): sub-bass drop + gió rít trầm đặc, nặng dần theo đòn.
static func make_heavy_swing(step: int) -> AudioStreamWAV:
	var index := clampi(step, 0, 2)
	var length: float = [0.29, 0.31, 0.44][index]
	var pitch: float = [1.0, 0.86, 0.72][index]
	var total := int(length * MIX_RATE)
	var rng := RandomNumberGenerator.new()
	rng.seed = BASE_SEED + 110 + index
	var samples := PackedFloat32Array()
	samples.resize(total)
	var lp := 0.0
	var phase := 0.0
	var sub_p := 0.0
	for i in total:
		var t := float(i) / float(total)
		var env := pow(sin(t * PI), 1.55)
		lp += (rng.randf_range(-1.0, 1.0) - lp) * (0.04 + 0.16 * sin(t * PI)) * pitch
		phase += TAU * lerpf(135.0, 44.0, t) * pitch / MIX_RATE
		sub_p += TAU * lerpf(88.0, 26.0, pow(t, 0.6)) / MIX_RATE
		samples[i] = (lp * 1.9 + sin(phase) * 0.42 + sin(sub_p) * 0.46) * env
	return _make_wav(samples)


## Né hoàn hảo: gió hút ngược dâng lên rồi dội một cú trầm kèm tiếng ngân kim loại.
static func make_perfect_dodge() -> AudioStreamWAV:
	var length := 0.62
	var peak := 0.28
	var total := int(length * MIX_RATE)
	var rng := RandomNumberGenerator.new()
	rng.seed = BASE_SEED + 140
	var samples := PackedFloat32Array()
	samples.resize(total)
	var lp := 0.0
	var sub_p := 0.0
	var ring_p := 0.0
	for i in total:
		var t := float(i) / float(total)
		var rise := minf(t / peak, 1.0)
		var fall := clampf((t - peak) / (1.0 - peak), 0.0, 1.0)
		lp += (rng.randf_range(-1.0, 1.0) - lp) * lerpf(0.03, 0.3, rise)
		var swell := lp * 1.7 * rise * rise if t < peak else 0.0
		var hit := 0.0
		if t >= peak:
			sub_p += TAU * lerpf(96.0, 30.0, sqrt(fall)) / MIX_RATE
			ring_p += TAU * 1180.0 / MIX_RATE
			hit = sin(sub_p) * 0.85 * pow(1.0 - fall, 1.6) + sin(ring_p) * 0.22 * pow(1.0 - fall, 3.0)
		samples[i] = swell + hit
	return _make_wav(samples)


## Tiếng đập bản đại kiếm thép nặng khi Parry phản phép/đòn.
static func make_heavy_parry() -> AudioStreamWAV:
	var length := 0.38
	var total := int(length * MIX_RATE)
	var samples := PackedFloat32Array()
	samples.resize(total)
	var p1 := 0.0
	var p2 := 0.0
	var sub_p := 0.0
	for i in total:
		var t := float(i) / float(total)
		var attack := minf(float(i) / 14.0, 1.0)
		var env := pow(1.0 - t, 1.75) * attack
		p1 += TAU * 420.0 / MIX_RATE
		p2 += TAU * 645.0 / MIX_RATE
		sub_p += TAU * lerpf(115.0, 32.0, pow(t, 0.5)) / MIX_RATE
		var clang := (sin(p1) * 0.45 + sin(p2) * 0.35) * pow(1.0 - t, 2.4)
		var thud := sin(sub_p) * 0.62
		samples[i] = (clang + thud) * env
	return _make_wav(samples)


## Tiếng xoáy gió phản ma của kỹ năng Black Hurricane.
static func make_black_hurricane() -> AudioStreamWAV:
	var length := 0.62
	var total := int(length * MIX_RATE)
	var rng := RandomNumberGenerator.new()
	rng.seed = BASE_SEED + 119
	var samples := PackedFloat32Array()
	samples.resize(total)
	var lp := 0.0
	var p := 0.0
	var mod_p := 0.0
	for i in total:
		var t := float(i) / float(total)
		var env := sin(t * PI) * 0.92
		mod_p += TAU * 6.5 / MIX_RATE
		var cut := 0.06 + 0.14 * (0.5 + 0.5 * sin(mod_p))
		lp += (rng.randf_range(-1.0, 1.0) - lp) * cut
		p += TAU * lerpf(92.0, 42.0, t) / MIX_RATE
		samples[i] = (lp * 1.8 + sin(p) * 0.45) * env
	return _make_wav(samples)


## Tiếng bật Black Asta (phím E): tiếng rền trầm tụ áp + sét phản ma xé không khí.
static func make_black_asta_burst() -> AudioStreamWAV:
	var length := 0.48
	var total := int(length * MIX_RATE)
	var rng := RandomNumberGenerator.new()
	rng.seed = BASE_SEED + 157
	var samples := PackedFloat32Array()
	samples.resize(total)
	var p_sub := 0.0
	var p_buzz := 0.0
	for i in total:
		var t := float(i) / float(total)
		var env := pow(1.0 - t, 1.45) * minf(float(i) / 18.0, 1.0)
		p_sub += TAU * lerpf(145.0, 36.0, pow(t, 0.45)) / MIX_RATE
		p_buzz += TAU * lerpf(260.0, 82.0, t) / MIX_RATE
		var crackle := (rng.randf_range(-1.0, 1.0) * 0.45) if (i % 7 < 2) else 0.0
		var rumble := sin(p_sub) * 0.65 + clampf(sin(p_buzz) * 1.9, -0.8, 0.8) * 0.35
		samples[i] = clampf((rumble + crackle) * env, -0.98, 0.98)
	return _make_wav(samples)


## Tiếng trúng đòn theo ImpactTier.Level (LIGHT / MEDIUM / HEAVY).
static func make_impact(tier: int) -> AudioStreamWAV:
	var level := clampi(tier, ImpactTier.Level.LIGHT, ImpactTier.Level.HEAVY)
	var durations := [0.13, 0.19, 0.28]
	var freqs_start := [180.0, 140.0, 105.0]
	var freqs_end := [65.0, 48.0, 32.0]
	var length: float = durations[level]
	var total := int(length * MIX_RATE)
	var rng := RandomNumberGenerator.new()
	rng.seed = BASE_SEED + 10 + level
	var samples := PackedFloat32Array()
	samples.resize(total)
	var lp := 0.0
	var phase := 0.0
	var click_phase := 0.0
	var gain := 0.75 + 0.12 * float(level)
	for i in total:
		var t := float(i) / float(total)
		var attack := minf(float(i) / 40.0, 1.0)
		var env := pow(1.0 - t, 2.2) * attack
		phase += TAU * lerpf(freqs_start[level], freqs_end[level], t) / MIX_RATE
		click_phase += TAU * lerpf(950.0, 260.0, minf(t * 3.0, 1.0)) / MIX_RATE
		lp += (rng.randf_range(-1.0, 1.0) - lp) * lerpf(0.45, 0.09, t)
		var punch := sin(phase) * (0.7 + 0.1 * float(level))
		var snap := sin(click_phase) * pow(1.0 - minf(t * 4.0, 1.0), 2.0) * 0.45
		samples[i] = (punch + snap + lp * 0.65) * env * gain
	return _make_wav(samples)


## Tiếng lăn né: luồng khí mềm.
static func make_roll_whoosh() -> AudioStreamWAV:
	var length := 0.24
	var total := int(length * MIX_RATE)
	var rng := RandomNumberGenerator.new()
	rng.seed = BASE_SEED + 20
	var samples := PackedFloat32Array()
	samples.resize(total)
	var lp := 0.0
	for i in total:
		var t := float(i) / float(total)
		var env := sin(t * PI) * 0.85
		lp += (rng.randf_range(-1.0, 1.0) - lp) * lerpf(0.18, 0.05, t)
		samples[i] = lp * 1.4 * env
	return _make_wav(samples)


## Tiếng lướt bứt của đại kiếm: xé gió trầm + sượt kim loại/đá.
static func make_heavy_dash() -> AudioStreamWAV:
	var length := 0.28
	var total := int(length * MIX_RATE)
	var rng := RandomNumberGenerator.new()
	rng.seed = BASE_SEED + 24
	var samples := PackedFloat32Array()
	samples.resize(total)
	var lp := 0.0
	var phase := 0.0
	for i in total:
		var t := float(i) / float(total)
		var env := pow(1.0 - t, 1.35) * minf(t / 0.08, 1.0)
		lp += (rng.randf_range(-1.0, 1.0) - lp) * lerpf(0.26, 0.06, t)
		var freq := lerpf(160.0, 65.0, t)
		phase += TAU * freq / MIX_RATE
		samples[i] = (lp * 1.45 + sin(phase) * 0.28) * env
	return _make_wav(samples)


## Tiếng bước chân chạm đất (nhẹ khi đi bộ, nặng khi chạy/phanh), có 4 biến thể.
static func make_footstep(heavy: bool = false, variant: int = 0) -> AudioStreamWAV:
	var v := clampi(variant, 0, 3)
	var length := (0.11 if heavy else 0.085) + float(v) * 0.004
	var total := int(length * MIX_RATE)
	var rng := RandomNumberGenerator.new()
	rng.seed = BASE_SEED + (33 if heavy else 32) + v * 17
	var samples := PackedFloat32Array()
	samples.resize(total)
	var lp := 0.0
	var phase := 0.0
	var f0 := (105.0 if heavy else 135.0) * (0.94 + 0.04 * float(v))
	var f1 := (36.0 if heavy else 52.0) * (0.95 + 0.03 * float(v))
	for i in total:
		var t := float(i) / float(total)
		var attack := minf(float(i) / 18.0, 1.0)
		var env := pow(1.0 - t, 2.4) * attack
		phase += TAU * lerpf(f0, f1, t) / MIX_RATE
		lp += (rng.randf_range(-1.0, 1.0) - lp) * lerpf(0.42 if heavy else 0.32, 0.08, t)
		samples[i] = (sin(phase) * (0.72 if heavy else 0.50) + lp * (0.65 if heavy else 0.55)) * env
	return _make_wav(samples)


## Tiếng lướt nối tiếp (Double-Dash): xé gió bén gọn + nhát thép lóe nhanh.
static func make_chain_dash() -> AudioStreamWAV:
	var length := 0.24
	var total := int(length * MIX_RATE)
	var rng := RandomNumberGenerator.new()
	rng.seed = BASE_SEED + 25
	var samples := PackedFloat32Array()
	samples.resize(total)
	var lp_fast := 0.0
	var lp_slow := 0.0
	var air_p := 0.0
	var steel_p1 := 0.0
	var steel_p2 := 0.0
	for i in total:
		var t := float(i) / float(total)
		var attack := minf(float(i) / 14.0, 1.0)
		var env := pow(1.0 - t, 1.65) * attack
		var n := rng.randf_range(-1.0, 1.0)
		lp_fast += (n - lp_fast) * lerpf(0.48, 0.14, t)
		lp_slow += (n - lp_slow) * lerpf(0.14, 0.04, t)
		var slice_noise := (lp_fast - lp_slow * 0.75) * 1.65
		air_p += TAU * lerpf(220.0, 72.0, t) / MIX_RATE
		var steel_t := minf(t * 5.2, 1.0)
		var steel_env := pow(1.0 - steel_t, 2.2) * attack
		steel_p1 += TAU * lerpf(2100.0, 780.0, steel_t) / MIX_RATE
		steel_p2 += TAU * lerpf(3150.0, 1170.0, steel_t) / MIX_RATE
		var steel := (sin(steel_p1) * 0.28 + sin(steel_p2) * 0.18) * steel_env
		samples[i] = (slice_noise + sin(air_p) * 0.26) * env + steel
	return _make_wav(samples)


## Tiếng phanh trượt kéo kiếm trên đá: cạ thép sắc + ma sát cát sỏi.
static func make_slide_brake() -> AudioStreamWAV:
	var length := 0.32
	var total := int(length * MIX_RATE)
	var rng := RandomNumberGenerator.new()
	rng.seed = BASE_SEED + 26
	var samples := PackedFloat32Array()
	samples.resize(total)
	var lp_hi := 0.0
	var lp_lo := 0.0
	var grit_p := 0.0
	var m1_p := 0.0
	var m2_p := 0.0
	var m3_p := 0.0
	for i in total:
		var t := float(i) / float(total)
		var env := pow(1.0 - t, 1.25) * minf(t / 0.045, 1.0)
		var n := rng.randf_range(-1.0, 1.0)
		lp_hi += (n - lp_hi) * lerpf(0.62, 0.22, t)
		lp_lo += (n - lp_lo) * lerpf(0.18, 0.05, t)
		grit_p += TAU * lerpf(48.0, 22.0, t) / MIX_RATE
		var grit_mod := 0.68 + 0.32 * sin(grit_p)
		var skid := (lp_hi - lp_lo * 0.65) * 1.45 * grit_mod
		m1_p += TAU * lerpf(1480.0, 920.0, t) / MIX_RATE
		m2_p += TAU * lerpf(2260.0, 1410.0, t) / MIX_RATE
		m3_p += TAU * lerpf(3380.0, 2120.0, t) / MIX_RATE
		var scrape_mod := 0.5 + 0.5 * clampf(lp_hi * 2.5, -1.0, 1.0)
		var scrape := (sin(m1_p) * 0.20 + sin(m2_p) * 0.16 + sin(m3_p) * 0.12) * scrape_mod
		samples[i] = (skid + scrape) * env * 0.85
	return _make_wav(samples)


## Tiếng phanh gắt 2 nhịp chân: dậm phanh hãm đà + sượt cát đá.
static func make_hard_stop() -> AudioStreamWAV:
	var length := 0.28
	var total := int(length * MIX_RATE)
	var rng := RandomNumberGenerator.new()
	rng.seed = BASE_SEED + 27
	var samples := PackedFloat32Array()
	samples.resize(total)
	var lp_hi := 0.0
	var lp_lo := 0.0
	var p1 := 0.0
	var p2 := 0.0
	for i in total:
		var t := float(i) / float(total)
		var n := rng.randf_range(-1.0, 1.0)
		lp_hi += (n - lp_hi) * lerpf(0.42, 0.16, t)
		lp_lo += (n - lp_lo) * lerpf(0.14, 0.04, t)
		var grit := lp_hi - lp_lo * 0.65
		var s1_t := clampf(t / 0.36, 0.0, 1.0)
		var s1_env := pow(1.0 - s1_t, 2.1) * minf(float(i) / 18.0, 1.0) if t < 0.36 else 0.0
		p1 += TAU * lerpf(125.0, 48.0, s1_t) / MIX_RATE
		var s2_env := 0.0
		if t >= 0.34:
			var s2_t := (t - 0.34) / 0.66
			s2_env = pow(1.0 - s2_t, 1.45) * minf(s2_t / 0.08, 1.0)
			p2 += TAU * lerpf(105.0, 40.0, s2_t) / MIX_RATE
		var thud := sin(p1) * 0.42 * s1_env + sin(p2) * 0.52 * s2_env
		var skid := grit * (0.7 * s1_env + 1.15 * s2_env)
		samples[i] = (thud + skid) * 0.85
	return _make_wav(samples)


## Tiếng tiếp đất: thịch trầm + bụi nhẹ.
static func make_land_thud() -> AudioStreamWAV:
	var length := 0.16
	var total := int(length * MIX_RATE)
	var rng := RandomNumberGenerator.new()
	rng.seed = BASE_SEED + 30
	var samples := PackedFloat32Array()
	samples.resize(total)
	var lp := 0.0
	var phase := 0.0
	for i in total:
		var t := float(i) / float(total)
		var env := pow(1.0 - t, 2.6) * minf(float(i) / 45.0, 1.0)
		phase += TAU * lerpf(95.0, 36.0, t) / MIX_RATE
		lp += (rng.randf_range(-1.0, 1.0) - lp) * 0.12
		samples[i] = (sin(phase) * 0.8 + lp * 0.5) * env
	return _make_wav(samples)


## Tiếng tiếp đất nặng: sub-bass dội sâu + sỏi đá văng nhẹ.
static func make_heavy_land() -> AudioStreamWAV:
	var length := 0.34
	var total := int(length * MIX_RATE)
	var rng := RandomNumberGenerator.new()
	rng.seed = BASE_SEED + 31
	var samples := PackedFloat32Array()
	samples.resize(total)
	var p_sub := 0.0
	var p_body := 0.0
	var grit_p := 0.0
	var lp_hi := 0.0
	var lp_lo := 0.0
	for i in total:
		var t := float(i) / float(total)
		var attack := minf(float(i) / 28.0, 1.0)
		var env := pow(1.0 - t, 1.85) * attack
		p_sub += TAU * lerpf(110.0, 26.0, pow(t, 0.55)) / MIX_RATE
		p_body += TAU * lerpf(180.0, 44.0, pow(t, 0.7)) / MIX_RATE
		var n := rng.randf_range(-1.0, 1.0)
		lp_hi += (n - lp_hi) * lerpf(0.50, 0.12, t)
		lp_lo += (n - lp_lo) * lerpf(0.16, 0.04, t)
		grit_p += TAU * lerpf(42.0, 18.0, t) / MIX_RATE
		var grit := (lp_hi - lp_lo * 0.5) * (0.72 + 0.28 * sin(grit_p))
		var thud := sin(p_sub) * 0.76 + sin(p_body) * 0.28
		samples[i] = (thud + grit * 0.72) * env * 0.88
	return _make_wav(samples)


## Tiếng tụ phép: hòa âm nâng cao dần.
static func make_spell_charge() -> AudioStreamWAV:
	var length := 0.34
	var total := int(length * MIX_RATE)
	var samples := PackedFloat32Array()
	samples.resize(total)
	var p1 := 0.0
	var p2 := 0.0
	for i in total:
		var t := float(i) / float(total)
		var env := sin(t * PI) * 0.75
		var f := lerpf(260.0, 520.0, t)
		p1 += TAU * f / MIX_RATE
		p2 += TAU * (f * 1.498) / MIX_RATE
		samples[i] = (sin(p1) * 0.65 + sin(p2) * 0.35) * env
	return _make_wav(samples)


## Tiếng bắn tia phép chính: nổ năng lượng + quét tần số cao xuống trầm.
static func make_spell_beam() -> AudioStreamWAV:
	var length := 0.45
	var total := int(length * MIX_RATE)
	var rng := RandomNumberGenerator.new()
	rng.seed = BASE_SEED + 40
	var samples := PackedFloat32Array()
	samples.resize(total)
	var p1 := 0.0
	var p2 := 0.0
	var lp := 0.0
	for i in total:
		var t := float(i) / float(total)
		var attack := minf(float(i) / 60.0, 1.0)
		var env := pow(1.0 - t, 1.7) * attack
		var f := lerpf(780.0, 150.0, pow(t, 0.75))
		p1 += TAU * f / MIX_RATE
		p2 += TAU * (f * 2.0) / MIX_RATE
		lp += (rng.randf_range(-1.0, 1.0) - lp) * lerpf(0.38, 0.07, t)
		samples[i] = (sin(p1) * 0.55 + sin(p2) * 0.25 + lp * 0.75) * env
	return _make_wav(samples)


## Tiếng đạn Vạn Pháp Trận chạm đích.
static func make_barrage_bolt() -> AudioStreamWAV:
	var length := 0.14
	var total := int(length * MIX_RATE)
	var samples := PackedFloat32Array()
	samples.resize(total)
	var p1 := 0.0
	var p2 := 0.0
	for i in total:
		var t := float(i) / float(total)
		var env := pow(1.0 - t, 2.4) * minf(float(i) / 30.0, 1.0)
		p1 += TAU * lerpf(920.0, 320.0, t) / MIX_RATE
		p2 += TAU * lerpf(1380.0, 480.0, t) / MIX_RATE
		samples[i] = (sin(p1) * 0.65 + sin(p2) * 0.3) * env
	return _make_wav(samples)


## Tiếng Thất Tinh Kết Giới: raise / upgrade / absorb / break.
static func make_ward_sound(kind: StringName) -> AudioStreamWAV:
	match kind:
		&"raise":
			return _make_chime([330.0, 495.0, 660.0], 0.32, 0.0)
		&"upgrade":
			return _make_chime([440.0, 660.0, 880.0, 1100.0], 0.36, 120.0)
		&"absorb":
			return _make_chime([580.0, 870.0], 0.20, -140.0)
		&"break":
			return _make_shatter(0.38)
	return _make_chime([440.0], 0.2, 0.0)


## Tiếng 5 phép nguyên tố (NOVA, STRIKE, SLASH, PRISON, SIPHON).
static func make_elemental_sound(kind: int) -> AudioStreamWAV:
	match kind:
		SpellSkill.EffectKind.NOVA:
			return _make_fire_nova()
		SpellSkill.EffectKind.STRIKE:
			return _make_thunder_strike()
		SpellSkill.EffectKind.SLASH:
			return _make_crescent_slash()
		SpellSkill.EffectKind.PRISON:
			return _make_frost_prison()
		SpellSkill.EffectKind.SIPHON:
			return _make_chime([392.0, 587.33, 783.99], 0.58, 45.0)
		SpellSkill.EffectKind.BLACK_HOLE:
			return make_black_hole()
	return make_spell_beam()


## Tiếng hỗ trợ chiến thuật của Boss: guard / summon / stagger / buff.
static func make_boss_tactical_sound(kind: StringName) -> AudioStreamWAV:
	match kind:
		&"guard":
			return _make_chime([520.0, 780.0, 1040.0], 0.24, -90.0)
		&"summon":
			return _make_chime([220.0, 330.0, 440.0, 660.0], 0.50, 140.0)
		&"stagger":
			return _make_shatter(0.45)
		&"buff":
			return _make_chime([293.66, 440.0, 587.33], 0.44, 180.0)
		&"charge":
			return _make_chime([98.0, 147.0, 196.0], 0.36, 160.0)
	return make_boss_slam()


## Tiếng Perfect Parry (F) phản đòn pha lê sắc nét.
static func make_parry_ring() -> AudioStreamWAV:
	return _make_chime([880.0, 1320.0, 1760.0, 2640.0], 0.36, 120.0)


## Tiếng Impact Frame: chớp rít ngắn + sub-bass dội mạnh.
static func make_impact_frame_drop() -> AudioStreamWAV:
	var length := 0.34
	var total := int(length * MIX_RATE)
	var rng := RandomNumberGenerator.new()
	rng.seed = BASE_SEED + 101
	var samples := PackedFloat32Array()
	samples.resize(total)
	var sub_p := 0.0
	var snap_p := 0.0
	var lp := 0.0
	for i in total:
		var t := float(i) / float(total)
		var env := pow(1.0 - t, 1.85) * minf(float(i) / 18.0, 1.0)
		sub_p += TAU * lerpf(150.0, 32.0, pow(t, 0.55)) / MIX_RATE
		snap_p += TAU * lerpf(2400.0, 420.0, minf(t * 7.0, 1.0)) / MIX_RATE
		lp += (rng.randf_range(-1.0, 1.0) - lp) * lerpf(0.7, 0.08, t)
		var snap := sin(snap_p) * pow(1.0 - minf(t * 7.0, 1.0), 2.0) * 0.55
		samples[i] = (sin(sub_p) * 0.8 + snap + lp * 0.45) * env
	return _make_wav(samples)


## Tiếng cắt đôi cột đá (Cleave): rít sắc + nứt gãy.
static func make_stone_cleave() -> AudioStreamWAV:
	var length := 0.38
	var total := int(length * MIX_RATE)
	var rng := RandomNumberGenerator.new()
	rng.seed = BASE_SEED + 102
	var samples := PackedFloat32Array()
	samples.resize(total)
	var p := 0.0
	var lp := 0.0
	for i in total:
		var t := float(i) / float(total)
		var env := pow(1.0 - t, 1.65) * minf(float(i) / 24.0, 1.0)
		p += TAU * lerpf(1600.0, 140.0, pow(t, 0.5)) / MIX_RATE
		lp += (rng.randf_range(-1.0, 1.0) - lp) * lerpf(0.62, 0.14, t)
		samples[i] = (sin(p) * 0.42 + lp * 0.85) * env
	return _make_wav(samples)


## Tiếng khối đá lớn đổ sập chạm sàn.
static func make_stone_collapse() -> AudioStreamWAV:
	var length := 0.56
	var total := int(length * MIX_RATE)
	var rng := RandomNumberGenerator.new()
	rng.seed = BASE_SEED + 103
	var samples := PackedFloat32Array()
	samples.resize(total)
	var p := 0.0
	var lp := 0.0
	for i in total:
		var t := float(i) / float(total)
		var env := pow(1.0 - t, 1.75) * minf(float(i) / 40.0, 1.0)
		p += TAU * lerpf(92.0, 26.0, pow(t, 0.6)) / MIX_RATE
		lp += (rng.randf_range(-1.0, 1.0) - lp) * lerpf(0.45, 0.06, t)
		samples[i] = (sin(p) * 0.82 + lp * 0.78) * env
	return _make_wav(samples)


## Tiếng Hư Không Hố Đen: lực hút trầm rền.
static func make_black_hole() -> AudioStreamWAV:
	var length := 0.85
	var total := int(length * MIX_RATE)
	var rng := RandomNumberGenerator.new()
	rng.seed = BASE_SEED + 99
	var samples := PackedFloat32Array()
	samples.resize(total)
	var p := 0.0
	var lp := 0.0
	for i in total:
		var t := float(i) / float(total)
		var env := sin(t * PI) * 0.9
		p += TAU * lerpf(160.0, 42.0, t) / MIX_RATE
		lp += (rng.randf_range(-1.0, 1.0) - lp) * lerpf(0.08, 0.28, t)
		samples[i] = (sin(p) * 0.65 + lp * 0.65) * env
	return _make_wav(samples)


static func _make_fire_nova() -> AudioStreamWAV:
	var length := 0.62
	var total := int(length * MIX_RATE)
	var rng := RandomNumberGenerator.new()
	rng.seed = BASE_SEED + 81
	var samples := PackedFloat32Array()
	samples.resize(total)
	var phase := 0.0
	var lp := 0.0
	for i in total:
		var t := float(i) / float(total)
		var env := pow(1.0 - t, 1.45) * minf(float(i) / 55.0, 1.0)
		phase += TAU * lerpf(135.0, 36.0, pow(t, 0.6)) / MIX_RATE
		lp += (rng.randf_range(-1.0, 1.0) - lp) * lerpf(0.42, 0.09, t)
		samples[i] = (sin(phase) * 0.65 + lp * 0.9) * env
	return _make_wav(samples)


static func _make_thunder_strike() -> AudioStreamWAV:
	var length := 0.55
	var total := int(length * MIX_RATE)
	var rng := RandomNumberGenerator.new()
	rng.seed = BASE_SEED + 82
	var samples := PackedFloat32Array()
	samples.resize(total)
	var zap_p := 0.0
	var boom_p := 0.0
	var lp := 0.0
	for i in total:
		var t := float(i) / float(total)
		var attack := minf(float(i) / 20.0, 1.0)
		var crack_env := pow(1.0 - minf(t * 4.5, 1.0), 2.0) * attack
		var rumble_env := pow(1.0 - t, 1.6) * attack
		zap_p += TAU * lerpf(2100.0, 280.0, minf(t * 5.0, 1.0)) / MIX_RATE
		boom_p += TAU * lerpf(96.0, 32.0, t) / MIX_RATE
		lp += (rng.randf_range(-1.0, 1.0) - lp) * lerpf(0.65, 0.12, t)
		samples[i] = (sin(zap_p) * 0.45 * crack_env + (sin(boom_p) * 0.6 + lp * 0.75) * rumble_env)
	return _make_wav(samples)


static func _make_crescent_slash() -> AudioStreamWAV:
	var length := 0.26
	var total := int(length * MIX_RATE)
	var rng := RandomNumberGenerator.new()
	rng.seed = BASE_SEED + 83
	var samples := PackedFloat32Array()
	samples.resize(total)
	var p := 0.0
	var lp := 0.0
	for i in total:
		var t := float(i) / float(total)
		var env := sin(t * PI) * pow(1.0 - t, 0.9)
		p += TAU * lerpf(1350.0, 380.0, pow(t, 0.75)) / MIX_RATE
		lp += (rng.randf_range(-1.0, 1.0) - lp) * lerpf(0.55, 0.18, t)
		samples[i] = (sin(p) * 0.45 + lp * 0.85) * env
	return _make_wav(samples)


static func _make_frost_prison() -> AudioStreamWAV:
	var length := 0.44
	var total := int(length * MIX_RATE)
	var rng := RandomNumberGenerator.new()
	rng.seed = BASE_SEED + 84
	var samples := PackedFloat32Array()
	samples.resize(total)
	var p1 := 0.0
	var p2 := 0.0
	var prev_noise := 0.0
	for i in total:
		var t := float(i) / float(total)
		var env := pow(1.0 - t, 1.7) * minf(float(i) / 40.0, 1.0)
		p1 += TAU * lerpf(960.0, 640.0, t) / MIX_RATE
		p2 += TAU * lerpf(1440.0, 960.0, t) / MIX_RATE
		var n := rng.randf_range(-1.0, 1.0)
		var hp := (n - prev_noise) * 0.5
		prev_noise = n
		samples[i] = (sin(p1) * 0.4 + sin(p2) * 0.35 + hp * 0.55 * pow(1.0 - t, 1.2)) * env
	return _make_wav(samples)


static func _make_chime(freqs: Array, length: float, sweep: float) -> AudioStreamWAV:
	var total := int(length * MIX_RATE)
	var samples := PackedFloat32Array()
	samples.resize(total)
	var phases := PackedFloat64Array()
	phases.resize(freqs.size())
	var weight := 1.0 / maxf(float(freqs.size()), 1.0)
	for i in total:
		var t := float(i) / float(total)
		var env := pow(1.0 - t, 1.9) * minf(float(i) / 70.0, 1.0)
		var sum := 0.0
		for k in freqs.size():
			var f := float(freqs[k]) + sweep * t
			phases[k] += TAU * maxf(f, 40.0) / MIX_RATE
			sum += sin(phases[k]) * weight
		samples[i] = sum * env * 0.85
	return _make_wav(samples)


static func _make_shatter(length: float) -> AudioStreamWAV:
	var total := int(length * MIX_RATE)
	var rng := RandomNumberGenerator.new()
	rng.seed = BASE_SEED + 50
	var samples := PackedFloat32Array()
	samples.resize(total)
	var p1 := 0.0
	var p2 := 0.0
	var lp := 0.0
	for i in total:
		var t := float(i) / float(total)
		var env := pow(1.0 - t, 1.8) * minf(float(i) / 35.0, 1.0)
		p1 += TAU * lerpf(1100.0, 190.0, t) / MIX_RATE
		p2 += TAU * lerpf(1470.0, 230.0, t) / MIX_RATE
		lp += (rng.randf_range(-1.0, 1.0) - lp) * lerpf(0.6, 0.15, t)
		samples[i] = (sin(p1) * 0.35 + sin(p2) * 0.3 + lp * 0.8) * env
	return _make_wav(samples)


## Tiếng gầm Boss khi chuyển Phase 2 / gục ngã.
static func make_boss_roar() -> AudioStreamWAV:
	var length := 1.25
	var total := int(length * MIX_RATE)
	var rng := RandomNumberGenerator.new()
	rng.seed = BASE_SEED + 60
	var samples := PackedFloat32Array()
	samples.resize(total)
	var p1 := 0.0
	var p2 := 0.0
	var mod_p := 0.0
	var lp := 0.0
	for i in total:
		var t := float(i) / float(total)
		var swell := minf(t / 0.18, 1.0) * pow(1.0 - maxf(t - 0.2, 0.0) / 0.8, 1.35)
		mod_p += TAU * 22.0 / MIX_RATE
		var base_f := lerpf(78.0, 48.0, t) + sin(mod_p) * 9.0
		p1 += TAU * base_f / MIX_RATE
		p2 += TAU * (base_f * 1.5) / MIX_RATE
		lp += (rng.randf_range(-1.0, 1.0) - lp) * 0.16
		var growl := tanh((sin(p1) * 0.8 + sin(p2) * 0.45) * 1.6)
		samples[i] = (growl * 0.72 + lp * 0.65) * swell
	return _make_wav(samples)


## Tiếng đập đất Boss: sub-bass nặng + đá vỡ.
static func make_boss_slam() -> AudioStreamWAV:
	var length := 0.55
	var total := int(length * MIX_RATE)
	var rng := RandomNumberGenerator.new()
	rng.seed = BASE_SEED + 70
	var samples := PackedFloat32Array()
	samples.resize(total)
	var phase := 0.0
	var lp := 0.0
	for i in total:
		var t := float(i) / float(total)
		var env := pow(1.0 - t, 2.1) * minf(float(i) / 45.0, 1.0)
		phase += TAU * lerpf(115.0, 28.0, pow(t, 0.65)) / MIX_RATE
		lp += (rng.randf_range(-1.0, 1.0) - lp) * lerpf(0.35, 0.06, t)
		samples[i] = (sin(phase) * 0.85 + lp * 0.7) * env
	return _make_wav(samples)


## Tiếng từ lực nhấc/phóng đá: ngân rung từ trường ấm + vút cao.
static func make_kinetic_hum() -> AudioStreamWAV:
	var length := 0.24
	var total := int(length * MIX_RATE)
	var samples := PackedFloat32Array()
	samples.resize(total)
	var p1 := 0.0
	var p2 := 0.0
	for i in total:
		var t := float(i) / float(total)
		var env := sin(t * PI) * 0.85
		var f := lerpf(160.0, 340.0, t)
		p1 += TAU * f / MIX_RATE
		p2 += TAU * (f * 1.5) / MIX_RATE
		samples[i] = (sin(p1) * 0.6 + sin(p2) * 0.4) * env
	return _make_wav(samples)


## Tiếng đâm đáp / đập nặng xuống đất: thịch siêu trầm + nổ đá ngắn.
static func make_plunge_slam() -> AudioStreamWAV:
	var length := 0.34
	var total := int(length * MIX_RATE)
	var rng := RandomNumberGenerator.new()
	rng.seed = BASE_SEED + 88
	var samples := PackedFloat32Array()
	samples.resize(total)
	var phase := 0.0
	var lp := 0.0
	for i in total:
		var t := float(i) / float(total)
		var env := pow(1.0 - t, 1.9) * minf(float(i) / 35.0, 1.0)
		phase += TAU * lerpf(135.0, 32.0, pow(t, 0.55)) / MIX_RATE
		lp += (rng.randf_range(-1.0, 1.0) - lp) * lerpf(0.45, 0.08, t)
		samples[i] = (sin(phase) * 0.82 + lp * 0.65) * env
	return _make_wav(samples)


## Loop nhạc nền hòa âm nối đầu-đuôi mượt cho các trạng thái: idle / combat / enraged.
static func make_ambient_loop(mode: StringName) -> AudioStreamWAV:
	var length := 3.6
	var fade_secs := 0.4
	var total := int(length * MIX_RATE)
	var fade := int(fade_secs * MIX_RATE)
	var raw := PackedFloat32Array()
	raw.resize(total)

	var freqs: Array[float] = [110.0, 164.81, 220.0]  # A2, E3, A3
	var pulse_hz := 0.5
	var pulse_depth := 0.15
	var grit := 0.0
	match mode:
		&"combat":
			freqs = [82.41, 123.47, 164.81, 246.94]  # E2, B2, E3, B3
			pulse_hz = 2.0
			pulse_depth = 0.28
			grit = 0.12
		&"enraged":
			freqs = [65.41, 98.0, 130.81, 185.0]  # C2, G2, C3, F#3
			pulse_hz = 3.5
			pulse_depth = 0.38
			grit = 0.22

	var phases := PackedFloat64Array()
	phases.resize(freqs.size())
	var lfo := 0.0
	for i in total:
		lfo += TAU * pulse_hz / MIX_RATE
		var mod := (1.0 - pulse_depth) + pulse_depth * (0.5 + 0.5 * sin(lfo))
		var sum := 0.0
		for k in freqs.size():
			phases[k] += TAU * freqs[k] / MIX_RATE
			var wave := sin(phases[k])
			if grit > 0.0:
				wave = lerpf(wave, tanh(wave * 2.2), grit)
			sum += wave / float(freqs.size())
		raw[i] = sum * mod
	return _make_wav(_crossfade_loop(raw, fade), true)
