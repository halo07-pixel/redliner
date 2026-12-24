class_name BossAudio
extends Node
## Âm thanh không gian 3D của Boss (gầm Phase 2, đập đất, trúng đòn, gục ngã), phát qua bus SFX.

const POOL_SIZE := 4
const UNIT_SIZE := 6.0
const MAX_DISTANCE := 110.0
const SFX_DB := -2.0
const DASH_DB := -5.0
const DASH_PITCH := 0.7  ## Trầm hơn cú lướt của người chơi để phân biệt

@export var boss: Boss:
	set(value):
		boss = value
		if is_inside_tree():
			_bind_boss_internal(value)

var _pool: Array[AudioStreamPlayer3D] = []
var _next_player: int = 0
var _roar: AudioStreamWAV
var _dash: AudioStreamWAV
var _charge_sfx: AudioStreamWAV
var _slam: AudioStreamWAV
var _guard_sfx: AudioStreamWAV
var _summon_sfx: AudioStreamWAV
var _stagger_sfx: AudioStreamWAV
var _buff_sfx: AudioStreamWAV
var _impacts: Array[AudioStreamWAV] = []
var _bound: Boss


func _ready() -> void:
	for i in POOL_SIZE:
		var p := AudioStreamPlayer3D.new()
		p.bus = &"SFX"
		p.unit_size = UNIT_SIZE
		p.max_distance = MAX_DISTANCE
		p.volume_db = SFX_DB
		add_child(p)
		_pool.append(p)
	_roar = SoundSynth.make_boss_roar()
	_slam = SoundSynth.make_boss_slam()
	_dash = FlightAudio.make_dash_burst()
	_charge_sfx = SoundSynth.make_boss_tactical_sound(&"charge")
	_guard_sfx = SoundSynth.make_boss_tactical_sound(&"guard")
	_summon_sfx = SoundSynth.make_boss_tactical_sound(&"summon")
	_stagger_sfx = SoundSynth.make_boss_tactical_sound(&"stagger")
	_buff_sfx = SoundSynth.make_boss_tactical_sound(&"buff")
	for tier in [ImpactTier.Level.LIGHT, ImpactTier.Level.MEDIUM, ImpactTier.Level.HEAVY]:
		_impacts.append(SoundSynth.make_impact(tier))
	if boss:
		_bind_boss_internal(boss)


func bind_boss(new_boss: Boss) -> void:
	boss = new_boss
	if is_inside_tree():
		_bind_boss_internal(new_boss)


func _bind_boss_internal(new_boss: Boss) -> void:
	if _bound == new_boss and is_instance_valid(_bound):
		return
	_disconnect_bound()
	_bound = new_boss
	if _bound == null:
		return
	_bound.phase_changed.connect(_on_phase_changed)
	_bound.ground_impact.connect(_on_ground_impact)
	_bound.dashed.connect(_on_dashed)
	_bound.defeated.connect(_on_defeated)
	if _bound.has_signal(&"staggered"):
		_bound.connect(&"staggered", _on_staggered)
	if _bound.has_signal(&"tactical_cue"):
		_bound.connect(&"tactical_cue", _on_tactical_cue)
	if _bound.health:
		_bound.health.damaged.connect(_on_damaged)


func _disconnect_bound() -> void:
	if not is_instance_valid(_bound):
		_bound = null
		return
	if _bound.phase_changed.is_connected(_on_phase_changed):
		_bound.phase_changed.disconnect(_on_phase_changed)
	if _bound.dashed.is_connected(_on_dashed):
		_bound.dashed.disconnect(_on_dashed)
	if _bound.ground_impact.is_connected(_on_ground_impact):
		_bound.ground_impact.disconnect(_on_ground_impact)
	if _bound.defeated.is_connected(_on_defeated):
		_bound.defeated.disconnect(_on_defeated)
	if _bound.has_signal(&"staggered") and _bound.is_connected(&"staggered", _on_staggered):
		_bound.disconnect(&"staggered", _on_staggered)
	if _bound.has_signal(&"tactical_cue") and _bound.is_connected(&"tactical_cue", _on_tactical_cue):
		_bound.disconnect(&"tactical_cue", _on_tactical_cue)
	if _bound.health and _bound.health.damaged.is_connected(_on_damaged):
		_bound.health.damaged.disconnect(_on_damaged)
	_bound = null


func _on_phase_changed(phase: int) -> void:
	if phase >= 2 and is_instance_valid(_bound):
		_play_at(_roar, _bound.global_position + Vector3.UP * 1.8, 0.0, 1.0)


func _on_ground_impact(at: Vector3, strength: float) -> void:
	var pitch := lerpf(1.08, 0.88, clampf(strength, 0.0, 1.0))
	_play_at(_slam, at, -1.0, pitch)


func _on_dashed(_direction: Vector3, _duration: float) -> void:
	if is_instance_valid(_bound):
		_play_at(_dash, _bound.global_position + Vector3.UP * 1.2, DASH_DB, DASH_PITCH)


func _on_defeated() -> void:
	if is_instance_valid(_bound):
		_play_at(_roar, _bound.global_position + Vector3.UP * 1.5, -1.0, 0.72)


func _on_staggered(active: bool) -> void:
	if active and is_instance_valid(_bound):
		_play_at(_stagger_sfx, _bound.global_position + Vector3.UP * 1.6, 0.0, 0.95)


func _on_tactical_cue(cue: StringName) -> void:
	if not is_instance_valid(_bound):
		return
	var pos := _bound.global_position + Vector3.UP * 1.6
	match cue:
		&"guard":
			_play_at(_guard_sfx, pos, -1.0, 1.0)
		&"summon":
			_play_at(_summon_sfx, pos, -1.0, 1.0)
		&"buff":
			_play_at(_buff_sfx, pos, -1.0, 1.0)
		&"charge":
			_play_at(_charge_sfx, pos, 0.0, 1.0)


func _on_damaged(amount: float, _source: Node) -> void:
	if not is_instance_valid(_bound) or _impacts.is_empty():
		return
	var tier := ImpactTier.level_for(amount)
	_play_at(_impacts[mini(tier, _impacts.size() - 1)],
		_bound.global_position + Vector3.UP * 1.4, -3.0, randf_range(0.94, 1.06))


func _play_at(stream: AudioStreamWAV, at: Vector3, volume_db: float, pitch: float) -> void:
	if stream == null or _pool.is_empty():
		return
	var p := _pool[_next_player]
	_next_player = (_next_player + 1) % _pool.size()
	p.global_position = at
	p.stream = stream
	p.volume_db = volume_db
	p.pitch_scale = pitch
	p.play()
