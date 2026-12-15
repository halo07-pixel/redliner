class_name AmbientMusic
extends Node
## Nhạc nền thích ứng (crossfade mượt qua Tween) trên bus Music: idle / combat / enraged.

const BASE_DB := -10.0
const SILENT_DB := -40.0
const FADE_SECONDS := 1.4

@export var boss: Boss:
	set(value):
		boss = value
		if is_inside_tree():
			_bind_boss_internal(value)

var _a: AudioStreamPlayer
var _b: AudioStreamPlayer
var _loops: Dictionary = {}
var _mode: StringName = &""
var _tween: Tween
var _bound: Boss


func _ready() -> void:
	_a = AudioStreamPlayer.new()
	_a.bus = &"Music"
	_a.volume_db = BASE_DB
	add_child(_a)
	_b = AudioStreamPlayer.new()
	_b.bus = &"Music"
	_b.volume_db = SILENT_DB
	add_child(_b)
	for mode: StringName in [&"idle", &"combat", &"enraged"]:
		_loops[mode] = SoundSynth.make_ambient_loop(mode)
	set_mode(&"idle", 0.4)
	if boss:
		_bind_boss_internal(boss)


func _exit_tree() -> void:
	_disconnect_bound()
	if _tween and _tween.is_valid():
		_tween.kill()
	_tween = null
	for player_node: AudioStreamPlayer in [_a, _b]:
		if is_instance_valid(player_node):
			player_node.stop()
			player_node.stream = null
	_loops.clear()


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
	_bound.engaged.connect(_on_engaged)
	_bound.disengaged.connect(_on_disengaged)
	_bound.phase_changed.connect(_on_phase_changed)
	_bound.defeated.connect(_on_defeated)


func _disconnect_bound() -> void:
	if not is_instance_valid(_bound):
		_bound = null
		return
	if _bound.engaged.is_connected(_on_engaged):
		_bound.engaged.disconnect(_on_engaged)
	if _bound.disengaged.is_connected(_on_disengaged):
		_bound.disengaged.disconnect(_on_disengaged)
	if _bound.phase_changed.is_connected(_on_phase_changed):
		_bound.phase_changed.disconnect(_on_phase_changed)
	if _bound.defeated.is_connected(_on_defeated):
		_bound.defeated.disconnect(_on_defeated)
	_bound = null


func set_mode(mode: StringName, fade_secs: float = FADE_SECONDS) -> void:
	if mode == _mode or not _loops.has(mode):
		return
	_mode = mode
	var stream: AudioStreamWAV = _loops[mode]
	if _a == null or _b == null:
		return
	if _tween and _tween.is_valid():
		_tween.kill()
	if not _a.playing:
		_a.stream = stream
		_a.volume_db = SILENT_DB
		_a.play()
		_tween = create_tween()
		_tween.tween_property(_a, "volume_db", BASE_DB, fade_secs)
		return
	_b.stream = stream
	_b.volume_db = SILENT_DB
	_b.play()
	_tween = create_tween().set_parallel(true)
	_tween.tween_property(_a, "volume_db", SILENT_DB, fade_secs)
	_tween.tween_property(_b, "volume_db", BASE_DB, fade_secs)
	var old_a := _a
	_tween.chain().tween_callback(old_a.stop)
	_a = _b
	_b = old_a


func _on_engaged() -> void:
	set_mode(&"combat")


func _on_disengaged() -> void:
	set_mode(&"idle")


func _on_phase_changed(phase: int) -> void:
	if phase >= 2:
		set_mode(&"enraged")


func _on_defeated() -> void:
	set_mode(&"idle")
