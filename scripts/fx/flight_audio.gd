class_name FlightAudio
extends Node
## Tiếng gió khi bay, sinh bằng code (quyết định M0: không có file âm thanh): gió cao và to dần
## theo tốc độ, nổ ngắn mỗi cú lướt. Chỉ nghe signal; không có _process.

const MIX_RATE := 44100
const NOISE_SEED := 20261209
const WIND_LENGTH := 1.6
## Đoạn hòa đuôi vào đầu để chỗ lặp không lách tách.
const WIND_CROSSFADE := 0.15
## Hệ số lọc thông thấp của nhiễu: càng nhỏ gió càng trầm.
const WIND_SMOOTH := 0.12
const WIND_PITCH := Vector2(0.7, 1.9)
const WIND_VOLUME_DB := Vector2(-38.0, -14.0)
const WIND_FADE_OUT := 0.4
const WIND_SILENT_DB := -60.0
const DASH_LENGTH := 0.35
const DASH_VOLUME_DB := -8.0

var _wind: AudioStreamPlayer
var _burst: AudioStreamPlayer
var _flying: bool = false
var _fade: Tween


func _ready() -> void:
	_wind = AudioStreamPlayer.new()
	_wind.bus = &"SFX"
	_wind.stream = make_wind_loop()
	_wind.volume_db = WIND_SILENT_DB
	add_child(_wind)
	_burst = AudioStreamPlayer.new()
	_burst.bus = &"SFX"
	_burst.stream = make_dash_burst()
	_burst.volume_db = DASH_VOLUME_DB
	add_child(_burst)


static func pitch_for(intensity: float) -> float:
	return lerpf(WIND_PITCH.x, WIND_PITCH.y, clampf(intensity, 0.0, 1.0))


static func volume_for(intensity: float) -> float:
	return lerpf(WIND_VOLUME_DB.x, WIND_VOLUME_DB.y, clampf(intensity, 0.0, 1.0))


## Nhiễu trắng lọc thông thấp, lặp được; 16 bit mono.
static func make_wind_loop(length: float = WIND_LENGTH) -> AudioStreamWAV:
	var total := int(length * MIX_RATE)
	var fade := int(WIND_CROSSFADE * MIX_RATE)
	var rng := RandomNumberGenerator.new()
	rng.seed = NOISE_SEED
	var raw := PackedFloat32Array()
	raw.resize(total)
	var level := 0.0
	for i in total:
		level += (rng.randf_range(-1.0, 1.0) - level) * WIND_SMOOTH
		raw[i] = level
	# Bỏ `fade` mẫu cuối và trộn chúng vào đầu: mẫu cuối nối thẳng sang mẫu đầu.
	var count := total - fade
	var peak := 0.0001
	var mixed := PackedFloat32Array()
	mixed.resize(count)
	for i in count:
		var v := raw[i] if i >= fade else lerpf(raw[count + i], raw[i], float(i) / fade)
		mixed[i] = v
		peak = maxf(peak, absf(v))
	var data := PackedByteArray()
	data.resize(count * 2)
	for i in count:
		data.encode_s16(i * 2, int(mixed[i] / peak * 0.8 * 32767.0))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = MIX_RATE
	stream.data = data
	stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	stream.loop_begin = 0
	stream.loop_end = count
	return stream


## Tiếng "vút" khi lướt: nhiễu sáng rồi tối dần, kèm một tiếng thịch trầm.
static func make_dash_burst(length: float = DASH_LENGTH) -> AudioStreamWAV:
	var total := int(length * MIX_RATE)
	var rng := RandomNumberGenerator.new()
	rng.seed = NOISE_SEED + 1
	var data := PackedByteArray()
	data.resize(total * 2)
	var level := 0.0
	var phase := 0.0
	for i in total:
		var t := float(i) / total
		level += (rng.randf_range(-1.0, 1.0) - level) * lerpf(0.5, 0.06, t)
		phase += TAU * lerpf(110.0, 40.0, t) / MIX_RATE
		var envelope := pow(1.0 - t, 2.0) * minf(i / 200.0, 1.0)
		var sample := (level * 1.6 + sin(phase) * 0.5) * envelope
		data.encode_s16(i * 2, int(clampf(sample, -1.0, 1.0) * 30000.0))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = MIX_RATE
	stream.data = data
	return stream


## Nối với signal `flight_changed` của Player.
func on_flight_changed(flying: bool) -> void:
	_flying = flying
	if _fade:
		_fade.kill()
	if flying:
		_wind.volume_db = volume_for(0.0)
		_wind.pitch_scale = pitch_for(0.0)
		_wind.play()
		return
	_fade = create_tween()
	_fade.tween_property(_wind, "volume_db", WIND_SILENT_DB, WIND_FADE_OUT)
	_fade.tween_callback(_wind.stop)


## Nối với signal `speed_changed` của FlightFx (cường độ 0..1).
func on_speed_changed(intensity: float) -> void:
	if not _flying:
		return
	_wind.pitch_scale = pitch_for(intensity)
	_wind.volume_db = volume_for(intensity)


## Nối với signal `dashed` của FlightController.
func on_dashed() -> void:
	_burst.play()
