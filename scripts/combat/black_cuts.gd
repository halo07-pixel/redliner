class_name BlackCuts
extends Node
## Phán Quyết: đòn nhẹ của đại kiếm trúng để lại một vết cắt đen trên mục tiêu (tối đa `MAX_MARKS`, tự tan
## sau `MARK_LIFE`); đòn kết / tụ lực / nhảy bổ / phản đòn trúng thì sau một nhịp kích nổ tất cả,
## mỗi vết thêm `DAMAGE_PER_MARK` x sát thương đại kiếm. Chỉ gameplay; hình và tiếng nghe signal.

signal mark_added(target: Node3D, count: int)
signal detonation_started(target: Node3D, count: int, delay: float)
signal detonated(target: Node3D, count: int, damage: float)
signal marks_cleared(target: Node3D)  ## vết hết hạn hoặc mục tiêu gục trước khi nổ

const MAX_MARKS := 4
const MARK_LIFE := 6.0
const DAMAGE_PER_MARK := 0.25
const DETONATE_DELAY := 0.45

@export var combat: PlayerCombat
@export var loadout: Loadout
@export var player: Node3D

var _marks: Array[Dictionary] = []  # {target, hurtbox, count, left}
var _blasts: Array[Dictionary] = []  # {target, hurtbox, count, left, damage}


func _ready() -> void:
	if combat:
		combat.greatsword_hit.connect(_on_hit)


func mark_count(target: Node3D) -> int:
	var index := _find(target)
	return int(_marks[index].count) if index >= 0 else 0


func _find(target: Node3D) -> int:
	for i in _marks.size():
		if is_instance_valid(_marks[i].target) and _marks[i].target == target:
			return i
	return -1


func _on_hit(hurtbox: Hurtbox, heavy: bool) -> void:
	var health := hurtbox.health
	if health == null:
		return
	var target := health.get_parent() as Node3D
	if target == null or not (target.is_in_group(&"enemy") or target.is_in_group(&"lock_target")):
		return
	var index := _find(target)
	if heavy:
		if index < 0:
			return
		var blast := _marks[index]
		_marks.remove_at(index)
		blast.hurtbox = hurtbox
		blast.left = DETONATE_DELAY
		blast.damage = float(blast.count) * DAMAGE_PER_MARK * _weapon_damage()
		_blasts.append(blast)
		detonation_started.emit(target, int(blast.count), DETONATE_DELAY)
		return
	if health.is_dead:
		return
	if index < 0:
		_marks.append({"target": target, "hurtbox": hurtbox, "count": 0, "left": MARK_LIFE})
		index = _marks.size() - 1
	var mark := _marks[index]
	mark.count = mini(int(mark.count) + 1, MAX_MARKS)
	mark.left = MARK_LIFE
	mark_added.emit(target, int(mark.count))


func _weapon_damage() -> float:
	var item: ItemData = loadout.main_weapon() if loadout else null
	return loadout.stat(StatModifier.Stat.MELEE_DAMAGE, item.damage) if item else 0.0


func _alive(entry: Dictionary) -> bool:
	if not is_instance_valid(entry.target) or not is_instance_valid(entry.hurtbox):
		return false
	return not (entry.hurtbox as Hurtbox).health.is_dead


func _drop(entry: Dictionary) -> void:
	if is_instance_valid(entry.target):
		marks_cleared.emit(entry.target)


func _physics_process(delta: float) -> void:
	for i in range(_marks.size() - 1, -1, -1):
		var mark := _marks[i]
		mark.left -= delta
		if mark.left <= 0.0 or not _alive(mark):
			_marks.remove_at(i)
			_drop(mark)
	for i in range(_blasts.size() - 1, -1, -1):
		var blast := _blasts[i]
		blast.left -= delta
		if blast.left > 0.0:
			continue
		_blasts.remove_at(i)
		if not _alive(blast):
			_drop(blast)
			continue
		(blast.hurtbox as Hurtbox).hit(float(blast.damage), Vector3.ZERO, player)
		detonated.emit(blast.target, int(blast.count), float(blast.damage))
