class_name SkillBar
extends Node
## Thanh phép 5 ô (phím 1-5): mỗi ô trỏ tới một phép đã học. Mỗi phép tối đa một ô; gán vào ô đang có
## phép khác thì hai phép đổi chỗ. Phép mới học tự điền ô trống đầu tiên. Chỉ giữ dữ liệu và phát signal.

const SLOT_COUNT := 5

signal changed

@export var book: SpellBook

var _slots: Array[StringName] = []  # &"" = ô rỗng


func _init() -> void:
	_slots.resize(SLOT_COUNT)
	_slots.fill(&"")


func _ready() -> void:
	if book:
		book.learned.connect(_on_learned)
		for skill in book.known_skills():
			_auto_fill(skill.id)
	changed.emit()


## Gán phép vào ô. Trả về false nếu ô sai khoảng hoặc phép chưa học.
func assign(slot: int, id: StringName) -> bool:
	if not _valid_slot(slot) or book == null or not book.is_known(id):
		return false
	var from := _slots.find(id)
	if from == slot:
		return true
	var displaced := _slots[slot]
	_slots[slot] = id
	if from >= 0:
		_slots[from] = displaced
	changed.emit()
	return true


## Bỏ gán một ô. Trả về false nếu ô sai khoảng hoặc đã rỗng.
func unassign(slot: int) -> bool:
	if not _valid_slot(slot) or _slots[slot] == &"":
		return false
	_slots[slot] = &""
	changed.emit()
	return true


## Phép ở ô; null nếu ô rỗng, sai khoảng hoặc phép chưa học.
func skill_at(slot: int) -> SpellSkill:
	if not _valid_slot(slot) or book == null or not book.is_known(_slots[slot]):
		return null
	return book.skill_for(_slots[slot])


## Id phép ở ô (&"" nếu rỗng hoặc sai khoảng).
func id_at(slot: int) -> StringName:
	return _slots[slot] if _valid_slot(slot) else &""


func _valid_slot(slot: int) -> bool:
	return slot >= 0 and slot < SLOT_COUNT


func _on_learned(skill: SpellSkill) -> void:
	if _auto_fill(skill.id):
		changed.emit()


func _auto_fill(id: StringName) -> bool:
	if _slots.has(id):
		return false
	var free := _slots.find(&"")
	if free < 0:
		return false
	_slots[free] = id
	return true
