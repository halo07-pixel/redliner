class_name SpellBook
extends Node
## Sách phép: các phép ĐÃ HỌC (theo id). Phép là thứ học được, không đến từ trang bị.
## `learn` là cửa duy nhất để mở phép; điều kiện học gắn vào đó sau. Chỉ giữ dữ liệu và phát signal.

signal learned(skill: SpellSkill)

## Mọi phép có trong game (mỗi phép một file `data/skills/*.tres`).
@export var catalog: Array[SpellSkill] = []
## Phép đã học sẵn lúc bắt đầu (id).
@export var starting_known: Array[StringName] = []

var _known: Array[StringName] = []  # theo thứ tự học


func _ready() -> void:
	for id in starting_known:
		learn(id)


## Học phép: id phải có trong catalog và chưa học. Trả về true nếu vừa học.
func learn(id: StringName) -> bool:
	if skill_for(id) == null or _known.has(id):
		return false
	_known.append(id)
	learned.emit(skill_for(id))
	return true


func is_known(id: StringName) -> bool:
	return _known.has(id)


## Các phép đã học, theo thứ tự học.
func known_skills() -> Array[SpellSkill]:
	var result: Array[SpellSkill] = []
	for id in _known:
		result.append(skill_for(id))
	return result


## Phép trong catalog theo id (đã học hay chưa đều trả), null nếu không có.
func skill_for(id: StringName) -> SpellSkill:
	if id == &"":
		return null
	for skill in catalog:
		if skill != null and skill.id == id:
			return skill
	return null
