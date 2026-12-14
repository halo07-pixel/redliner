class_name RuneSequence
extends RefCounted
## Chuỗi phím của phép, viết bằng chữ (ví dụ "ZZXVXB"). Hàm thuần: đọc và kiểm tra.

const MIN_LENGTH := 2
const MAX_LENGTH := 8


static func normalize(text: String) -> String:
	return text.strip_edges().to_upper()


## Lý do chuỗi không hợp lệ (tiếng Việt); rỗng nếu hợp lệ.
static func error_for(text: String) -> String:
	var sequence := normalize(text)
	if sequence.length() < MIN_LENGTH or sequence.length() > MAX_LENGTH:
		return "Chuỗi phải dài %d-%d phím." % [MIN_LENGTH, MAX_LENGTH]
	var pool := KeyPool.new()
	for character in sequence:
		if not pool.has(OS.find_keycode_from_string(character)):
			return "Ký tự '%s' không thuộc bộ phím Z X V B G C." % character
	return ""


## Chuỗi thật sự đem ra gõ. `all_z` bật thì mọi phím thành Z, độ dài giữ nguyên (ZXV -> ZZZ).
## Dữ liệu phép và kiểm trùng (`catalog_errors`) luôn dùng chuỗi gốc. Chuỗi lỗi giữ nguyên để
## `error_for` còn báo được.
static func effective(text: String, all_z: bool) -> String:
	var sequence := normalize(text)
	if not all_z or error_for(sequence) != "":
		return sequence
	return "Z".repeat(sequence.length())


## `physical_keycode` của từng phím theo thứ tự; rỗng nếu chuỗi không hợp lệ.
static func keys_for(text: String) -> PackedInt32Array:
	var keys := PackedInt32Array()
	if error_for(text) == "":
		for character in normalize(text):
			keys.append(OS.find_keycode_from_string(character))
	return keys


## Kiểm cả danh sách phép: chuỗi hợp lệ, đủ cặp chuỗi + challenge, không trùng chuỗi.
## Phép không có cả hai (kiểu nạp cũ) được bỏ qua.
static func catalog_errors(skills: Array) -> PackedStringArray:
	var errors := PackedStringArray()
	var owners: Dictionary = {}
	for skill: SpellSkill in skills:
		if skill == null or (skill.sequence == "" and skill.challenge == null):
			continue
		var error := error_for(skill.sequence)
		var sequence := normalize(skill.sequence)
		if error != "":
			errors.append("%s: %s" % [skill.id, error])
		elif skill.challenge == null:
			errors.append("%s: có chuỗi nhưng thiếu challenge." % skill.id)
		elif owners.has(sequence):
			errors.append("%s: trùng chuỗi %s với %s." % [skill.id, sequence, owners[sequence]])
		else:
			owners[sequence] = skill.id
	return errors
