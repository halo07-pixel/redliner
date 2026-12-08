class_name ChallengeAudio
extends Node
## Tiếng của mini game, sinh bằng code: tick đúng thời điểm nốt và tiếng theo mức chấm.

const MIX_RATE := 44100
const TICK_HZ := 880.0
const GRADE_HZ: Array[float] = [1320.0, 990.0, 180.0]
const STRAY_HZ := 130.0
const TICK_LENGTH := 0.05
const HIT_LENGTH := 0.09
const TICK_DB := -12.0
const HIT_DB := -6.0

@export var challenge: CastChallenge

var _tick: AudioStreamPlayer
var _hit: AudioStreamPlayer
var _grade_tones: Array[AudioStreamWAV] = []
var _stray_tone: AudioStreamWAV
var _cues := PackedFloat32Array()
var _next_cue: int = 0


func _ready() -> void:
	_tick = _make_player(TICK_DB)
	_tick.stream = make_tone(TICK_HZ, TICK_LENGTH)
	_hit = _make_player(HIT_DB)
	for hz in GRADE_HZ:
		_grade_tones.append(make_tone(hz, HIT_LENGTH))
	_stray_tone = make_tone(STRAY_HZ, TICK_LENGTH)
	if challenge == null:
		push_warning("ChallengeAudio: chưa gán challenge.")
		return
	challenge.started.connect(_on_started)
	challenge.note_judged.connect(func(_i: int, grade: int, _e: float) -> void: _play(_grade_tones[grade]))
	challenge.strayed.connect(func(_key: int) -> void: _play(_stray_tone))


func _process(_delta: float) -> void:
	if challenge == null or not challenge.is_running():
		return
	var elapsed := challenge.elapsed()
	while _next_cue < _cues.size() and elapsed >= _cues[_next_cue]:
		_tick.play()
		_next_cue += 1


## Thời điểm tick: lúc bấm mỗi nốt, thêm lúc nhả của HOLD.
static func cue_times(pattern: ChallengePattern) -> PackedFloat32Array:
	var times := PackedFloat32Array()
	for note in pattern.notes:
		times.append(note.time)
		if note.type == ChallengeNote.Type.HOLD:
			times.append(note.end_time())
	return times


## Sóng sin tắt dần, 16 bit mono.
static func make_tone(hz: float, length: float) -> AudioStreamWAV:
	var samples := int(length * MIX_RATE)
	var data := PackedByteArray()
	data.resize(samples * 2)
	for i in samples:
		var envelope := pow(1.0 - float(i) / samples, 2.0) * minf(i / 80.0, 1.0)
		data.encode_s16(i * 2, int(sin(TAU * hz * i / MIX_RATE) * envelope * 28000.0))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = MIX_RATE
	stream.data = data
	return stream


func _on_started(pattern: ChallengePattern) -> void:
	_cues = cue_times(pattern)
	_next_cue = 0


func _play(stream: AudioStreamWAV) -> void:
	_hit.stream = stream
	_hit.play()


func _make_player(volume_db: float) -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	player.volume_db = volume_db
	add_child(player)
	return player
