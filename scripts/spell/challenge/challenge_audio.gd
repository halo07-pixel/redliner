class_name ChallengeAudio
extends Node
## Tiếng của mini game, sinh bằng code: bấm đúng (cao dần theo chuỗi), bấm sai, phép hỏng.

const MIX_RATE := 44100
const HIT_BASE_HZ := 520.0
## Mỗi chữ cao thêm bấy nhiêu nửa cung.
const HIT_STEP_SEMITONES := 2.0
const HIT_LENGTH := 0.08
const MISTAKE_HZ := 150.0
const MISTAKE_LENGTH := 0.1
const FAIL_HZ := Vector2(300.0, 80.0)
const FAIL_LENGTH := 0.35
const VOLUME_DB := -6.0

@export var challenge: CastChallenge

var _player: AudioStreamPlayer
var _hits: Array[AudioStreamWAV] = []
var _mistake: AudioStreamWAV
var _fail: AudioStreamWAV


func _ready() -> void:
	_player = AudioStreamPlayer.new()
	_player.bus = &"SFX"
	_player.volume_db = VOLUME_DB
	_player.max_polyphony = 4  # gõ một mạch không cắt tiếng trước
	add_child(_player)
	for i in RuneSequence.MAX_LENGTH:
		_hits.append(make_tone(hit_frequency(i), HIT_LENGTH))
	_mistake = make_tone(MISTAKE_HZ, MISTAKE_LENGTH)
	_fail = make_tone(FAIL_HZ.x, FAIL_LENGTH, FAIL_HZ.y)
	if challenge == null:
		push_warning("ChallengeAudio: chưa gán challenge.")
		return
	challenge.glyph_hit.connect(func(i: int, _ratio: float) -> void: _play(_hits[mini(i, _hits.size() - 1)]))
	challenge.mistake.connect(func(_key: int, _count: int) -> void: _play(_mistake))
	challenge.finished.connect(_on_finished)


static func hit_frequency(index: int) -> float:
	return HIT_BASE_HZ * pow(2.0, index * HIT_STEP_SEMITONES / 12.0)


## Sóng sin tắt dần, 16 bit mono; `end_hz` > 0 thì trượt cao độ.
static func make_tone(hz: float, length: float, end_hz: float = 0.0) -> AudioStreamWAV:
	var samples := int(length * MIX_RATE)
	var data := PackedByteArray()
	data.resize(samples * 2)
	var phase := 0.0
	for i in samples:
		var t := float(i) / samples
		phase += TAU * (lerpf(hz, end_hz, t) if end_hz > 0.0 else hz) / MIX_RATE
		var envelope := pow(1.0 - t, 2.0) * minf(i / 80.0, 1.0)
		data.encode_s16(i * 2, int(sin(phase) * envelope * 28000.0))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = MIX_RATE
	stream.data = data
	return stream


func _on_finished(result: ChallengeResult) -> void:
	if result.level == 0:
		_play(_fail)


func _play(stream: AudioStreamWAV) -> void:
	_player.stream = stream
	_player.play()
