class_name MatchLog
extends Node
## Ghi mỗi trận đã kết thúc (thắng/thua) một dòng CSV để cân bằng Boss. Chỉ nghe signal.
## Trận bị chơi lại giữa chừng không ghi.

const HEADER: PackedStringArray = ["ngay_gio", "che_do", "ket_qua", "giay", "sat_thuong_gay",
	"mau_boss_con_lai", "sat_thuong_nhan", "nhan_theo_boss", "mana_da_tieu", "mana_toi_da"]

@export var director: ArenaDirector
@export var log_path := "user://match_log.csv"
## Test headless bật để ghi; mặc định không ghi để test không làm bẩn log thật.
var write_headless := false

var _health: Health
var _mana: Mana
var _taken := 0.0
var _taken_by := {}
var _spent := 0.0
var _last_mana := 0.0


func _ready() -> void:
	if director == null or director.player == null:
		return
	director.state_changed.connect(_on_state_changed)
	_health = director.player.get_node_or_null("Health") as Health
	if _health:
		_health.damaged.connect(_on_damaged)
	_mana = director.player.get_node_or_null("Mana") as Mana
	if _mana:
		_last_mana = _mana.current
		_mana.changed.connect(_on_mana_changed)


func _on_damaged(amount: float, source: Node) -> void:
	_taken += amount
	var boss := source as Boss
	if boss == null and source != null:
		var from: Variant = source.get(&"source")  # đạn
		if from == null:
			from = source.get(&"owner_boss")  # vùng/sóng
		boss = from as Boss
	var who := boss.display_name if boss else "Khác"
	_taken_by[who] = float(_taken_by.get(who, 0.0)) + amount


func _on_mana_changed(current: float, _maximum: float) -> void:
	_spent += maxf(_last_mana - current, 0.0)
	_last_mana = current


func _on_state_changed(state: int) -> void:
	# Trận mới (FIGHTING) hoặc reset (READY) đều đếm lại. Đòn đầu trận đến sau signal FIGHTING.
	if state == ArenaDirector.MatchState.VICTORY or state == ArenaDirector.MatchState.DEFEAT:
		_write(state == ArenaDirector.MatchState.VICTORY)
	_taken = 0.0
	_taken_by.clear()
	_spent = 0.0


func _write(victory: bool) -> void:
	if DisplayServer.get_name() == "headless" and not write_headless:
		return
	var left := PackedStringArray()
	for boss in director.active_bosses():
		if boss.health and not boss.health.is_dead:
			left.append("%s %d%%" % [boss.display_name, ceili(boss.health.fraction() * 100.0)])
	var by := PackedStringArray()
	for who: String in _taken_by:
		by.append("%s %d" % [who, roundi(_taken_by[who])])
	var mode: String = ArenaDirector.Mode.keys()[director.mode]
	if director.void_phase:
		mode += "+VOID"
	var row := PackedStringArray([Time.get_datetime_string_from_system(false, true), mode,
		"thang" if victory else "thua", "%.1f" % director.elapsed_time, str(roundi(director.damage_dealt)),
		"; ".join(left), str(roundi(_taken)), "; ".join(by), str(roundi(_spent)),
		str(roundi(_mana.max_mana)) if _mana else ""])
	var exists := FileAccess.file_exists(log_path)
	var file := FileAccess.open(log_path, FileAccess.READ_WRITE if exists else FileAccess.WRITE)
	if file == null:
		push_warning("MatchLog: khong mo duoc %s" % log_path)
		return
	file.seek_end()
	if not exists:
		file.store_csv_line(HEADER)
	file.store_csv_line(row)
