class_name Loadout
extends Node
## Tổng hợp từ MỌI món đang mặc: vũ khí chính, có niệm phép được không, chỉ số cuối.
## Mỗi lần đồ đổi dựng một ảnh chụp MỚI (bất biến), rồi phát `changed`. Không biết giao diện.
## Chỉ số cuối = (gốc + Σ phần cộng) × Π phần nhân.

signal changed

const HAND_SLOTS: Array[StringName] = [&"hand_right", &"hand_left"]

## Ảnh chụp bất biến: dựng một lần trong `build`, không sửa sau đó.
class Snapshot extends RefCounted:
	var weapon: ItemData
	var casting: bool = false
	var _adds: Dictionary = {}  # Stat -> tổng phần cộng
	var _mults: Dictionary = {}  # Stat -> tích phần nhân

	static func build(equipment: Dictionary) -> Snapshot:
		var snap := Snapshot.new()
		for slot: StringName in Loadout.HAND_SLOTS:  # tay phải trước, rồi tay trái
			var item: ItemData = equipment.get(slot)
			if item == null:
				continue
			if snap.weapon == null and item.damage > 0.0:
				snap.weapon = item
			if item.enables_casting:
				snap.casting = true
		for item: ItemData in equipment.values():
			for mod: StatModifier in item.modifiers:
				snap._apply(mod)
		return snap

	func value_of(s: int, base: float) -> float:
		return (base + _adds.get(s, 0.0)) * _mults.get(s, 1.0)

	func _apply(mod: StatModifier) -> void:
		if mod.op == StatModifier.Op.ADD:
			_adds[mod.stat] = _adds.get(mod.stat, 0.0) + mod.value
		else:
			_mults[mod.stat] = _mults.get(mod.stat, 1.0) * mod.value

@export var inventory: Inventory

var _snapshot: Snapshot = Snapshot.new()


func _ready() -> void:
	if inventory:
		inventory.equipment_changed.connect(_on_equipment_changed)
	_rebuild()


## Vũ khí chính: tay phải trước, rồi tay trái; chỉ món có sát thương. Null nếu không có.
func main_weapon() -> ItemData:
	return _snapshot.weapon


## Có món `enables_casting` đang mặc ở tay không.
func can_cast() -> bool:
	return _snapshot.casting


func stat(s: StatModifier.Stat, base: float) -> float:
	return _snapshot.value_of(s, base)


func _on_equipment_changed(_slot: StringName, _item: ItemData) -> void:
	_rebuild()


func _rebuild() -> void:
	var equipment: Dictionary = inventory.equipment if inventory else {}
	_snapshot = Snapshot.build(equipment)
	changed.emit()
